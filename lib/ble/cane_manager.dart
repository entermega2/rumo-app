import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'protocol.dart';

enum LinkState { disconnected, connecting, connected }

/// Ligação à bengala: BLE real ou modo de demonstração (simulado).
class CaneManager extends ChangeNotifier {
  final _events = StreamController<CaneEvent>.broadcast();
  Stream<CaneEvent> get events => _events.stream;

  LinkState linkState = LinkState.disconnected;
  CaneStatus? status;
  SensorReading sensors = const SensorReading(null, null);
  CaneConfig config = CaneConfig();
  String? deviceId;
  String? deviceName;
  bool simulated = false;

  /// Chamados quando a ligação cai (depois de ter estado ligada) e quando volta.
  VoidCallback? onLinkLost;
  VoidCallback? onLinkRestored;

  bool _wantConnected = false;
  bool _connecting = false;
  bool _everConnected = false;
  BluetoothDevice? _device;
  BluetoothCharacteristic? _cmdChar;
  BluetoothCharacteristic? _cfgChar;
  final List<StreamSubscription> _subs = [];
  StreamSubscription<BluetoothConnectionState>? _connSub;
  Timer? _reconnectTimer;
  Timer? _simTimer;
  int _simSeq = 0;
  int? _lastSeq;

  bool get connected => linkState == LinkState.connected;

  void _setLink(LinkState s) {
    if (linkState == s) return;
    linkState = s;
    notifyListeners();
  }

  // ---------------------------------------------------------------- BLE real

  Future<void> connect(String id, {String? name}) async {
    await _teardown();
    simulated = false;
    _wantConnected = true;
    _everConnected = false;
    deviceId = id;
    if (name != null && name.isNotEmpty) deviceName = name;
    _device = BluetoothDevice.fromId(id);
    _connSub = _device!.connectionState.listen((s) async {
      if (s == BluetoothConnectionState.connected) {
        await _onConnected();
      } else if (s == BluetoothConnectionState.disconnected) {
        if (_connecting) return;
        final was = linkState == LinkState.connected;
        _clearSubs();
        _setLink(LinkState.disconnected);
        if (was) onLinkLost?.call();
        if (_wantConnected) _scheduleReconnect();
      }
    });
    await _tryConnect();
  }

  Future<void> _tryConnect() async {
    final d = _device;
    if (d == null || _connecting) return;
    _connecting = true;
    _setLink(LinkState.connecting);
    try {
      await d.connect(timeout: const Duration(seconds: 15), autoConnect: false);
    } catch (e) {
      debugPrint('RUMO connect: $e');
      _setLink(LinkState.disconnected);
      if (_wantConnected) _scheduleReconnect();
    } finally {
      _connecting = false;
    }
  }

  void _scheduleReconnect() {
    if (_reconnectTimer?.isActive ?? false) return;
    _reconnectTimer = Timer(const Duration(seconds: 5), () {
      if (_wantConnected && !simulated && linkState != LinkState.connected) {
        _tryConnect();
      }
    });
  }

  Future<void> _onConnected() async {
    final d = _device;
    if (d == null) return;
    try {
      if (Platform.isAndroid) {
        try {
          await d.requestMtu(64);
        } catch (_) {}
      }
      final services = await d.discoverServices();
      final svc = services.where((s) => s.uuid == Guid(RumoUuids.service)).firstOrNull;
      if (svc == null) throw StateError('Serviço RUMO não encontrado');
      BluetoothCharacteristic? ch(String u) =>
          svc.characteristics.where((x) => x.uuid == Guid(u)).firstOrNull;

      _clearSubs();
      final st = ch(RumoUuids.status);
      if (st != null) {
        _subs.add(st.onValueReceived.listen(_onStatus));
        await st.setNotifyValue(true);
        _onStatus(await st.read());
      }
      final se = ch(RumoUuids.sensors);
      if (se != null) {
        _subs.add(se.onValueReceived.listen(_onSensors));
        await se.setNotifyValue(true);
      }
      final ev = ch(RumoUuids.events);
      if (ev != null) {
        _subs.add(ev.onValueReceived.listen(_onEvent));
        await ev.setNotifyValue(true);
      }
      _cmdChar = ch(RumoUuids.commands);
      _cfgChar = ch(RumoUuids.config);
      if (_cfgChar != null) {
        final c = CaneConfig.parse(await _cfgChar!.read());
        if (c != null) config = c;
      }
      if (deviceName == null || deviceName!.isEmpty) {
        deviceName = d.platformName.isNotEmpty ? d.platformName : 'RUMO';
      }
      final restored = _everConnected;
      _everConnected = true;
      _setLink(LinkState.connected);
      if (restored) onLinkRestored?.call();
    } catch (e) {
      debugPrint('RUMO setup: $e');
      try {
        await d.disconnect();
      } catch (_) {}
    }
  }

  void _onStatus(List<int> v) {
    final s = CaneStatus.parse(v);
    if (s == null) return;
    status = s;
    notifyListeners();
  }

  void _onSensors(List<int> v) {
    final s = SensorReading.parse(v);
    if (s == null) return;
    sensors = s;
    notifyListeners();
  }

  void _onEvent(List<int> v) {
    final e = CaneEvent.parse(v);
    if (e == null) return;
    // Uma indicação repetida (p. ex. depois de religar) não gera um segundo alerta.
    if (_lastSeq == e.seq) {
      if (!e.type.isSafety) send(CaneCommand.ack(e.seq, 0));
      return;
    }
    _lastSeq = e.seq;
    if (!e.type.isSafety) send(CaneCommand.ack(e.seq, 0));
    _events.add(e);
  }

  void _clearSubs() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _cmdChar = null;
    _cfgChar = null;
  }

  Future<void> _teardown() async {
    _wantConnected = false;
    _reconnectTimer?.cancel();
    _simTimer?.cancel();
    _simTimer = null;
    _clearSubs();
    await _connSub?.cancel();
    _connSub = null;
    final d = _device;
    _device = null;
    if (d != null) {
      try {
        await d.disconnect();
      } catch (_) {}
    }
    status = null;
    sensors = const SensorReading(null, null);
    _setLink(LinkState.disconnected);
  }

  /// Desliga de propósito (não conta como perda de ligação).
  Future<void> disconnect() async {
    await _teardown();
    simulated = false;
    notifyListeners();
  }

  Future<bool> send(List<int> cmd) async {
    if (simulated) {
      debugPrint('RUMO (simulação) comando: $cmd');
      return true;
    }
    final c = _cmdChar;
    if (c == null || !connected) return false;
    try {
      await c.write(cmd, withoutResponse: false);
      return true;
    } catch (e) {
      debugPrint('RUMO write: $e');
      return false;
    }
  }

  Future<bool> writeConfig(CaneConfig c) async {
    config = c.copy();
    notifyListeners();
    if (simulated) return true;
    final ch = _cfgChar;
    if (ch == null || !connected) return false;
    try {
      await ch.write(c.toBytes(), withoutResponse: false);
      return true;
    } catch (e) {
      debugPrint('RUMO config: $e');
      return false;
    }
  }

  // ------------------------------------------------------- modo demonstração

  Future<void> connectSimulated() async {
    await _teardown();
    simulated = true;
    deviceName = 'RUMO (demonstração)';
    status = const CaneStatus(battery: 86);
    final rnd = Random();
    var t = 0.0;
    _simTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      t += 0.15;
      final front = (1800 + 1300 * sin(t)).round();
      final top = rnd.nextInt(10) < 2 ? 1200 + rnd.nextInt(400) : null;
      sensors = SensorReading(front, top);
      notifyListeners();
    });
    _setLink(LinkState.connected);
  }

  void simulateEvent(CaneEventType type, {int param = 0}) {
    if (!simulated) return;
    _simSeq = (_simSeq + 1) & 0xFF;
    _events.add(CaneEvent(_simSeq, type, param));
  }

  @override
  void dispose() {
    _teardown();
    _events.close();
    super.dispose();
  }
}
