import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import 'ble/cane_manager.dart';
import 'services/alert_manager.dart';
import 'services/backend.dart';
import 'services/keep_alive.dart';
import 'services/location.dart';
import 'services/store.dart';
import 'services/voice.dart';
import 'ui/alert_screen.dart';
import 'ui/fall_check_screen.dart';
import 'ui/scene_screen.dart';

/// Liga todos os serviços da app.
class AppState extends ChangeNotifier with WidgetsBindingObserver {
  static final navigatorKey = GlobalKey<NavigatorState>();

  final store = Store();
  final voice = Voice();
  final cane = CaneManager();
  final backend = Backend();
  final location = LocationService();
  final keepAlive = CaneKeepAlive();
  late final AlertManager alerts;

  bool inForeground = true;
  bool sceneScreenShown = false;
  final _sceneRequests = StreamController<void>.broadcast();
  Stream<void> get sceneRequests => _sceneRequests.stream;

  Timer? _tick;
  Timer? _linkLostTimer;
  String? _linkLostAlertId;
  int _tickCount = 0;
  LinkState _lastLink = LinkState.disconnected;

  Future<void> init() async {
    WidgetsBinding.instance.addObserver(this);
    await store.load();
    await voice.init();
    alerts = AlertManager(this);

    cane.events.listen(alerts.onCaneEvent);
    cane.onLinkLost = _onLinkLost;
    cane.onLinkRestored = _onLinkRestored;
    cane.addListener(_onCaneChanged);

    if (store.demoMode) await cane.connectSimulated();

    // O resto arranca depois do primeiro ecrã (pedidos de autorização, rede).
    WidgetsBinding.instance.addPostFrameCallback((_) => _startAfterUi());
  }

  Future<void> _startAfterUi() async {
    if (!store.demoMode && store.savedDeviceId != null) unawaited(connectSaved());
    try {
      await backend.init().timeout(const Duration(seconds: 15));
    } catch (_) {}
    _syncProfile();
    notifyListeners();
    _tick = Timer.periodic(const Duration(minutes: 5), (_) => _onTick());
    unawaited(_onTick());
  }

  // ----------------------------------------------------------------- bengala

  Future<bool> ensureBlePermissions() async {
    if (!Platform.isAndroid) return true;
    final res = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();
    final ok = (res[Permission.bluetoothScan]?.isGranted ?? false) &&
        (res[Permission.bluetoothConnect]?.isGranted ?? false);
    try {
      await Permission.notification.request();
    } catch (_) {}
    return ok;
  }

  Future<void> connectSaved() async {
    final id = store.savedDeviceId;
    if (id == null) return;
    if (!await ensureBlePermissions()) return;
    try {
      if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on && Platform.isAndroid) {
        await FlutterBluePlus.turnOn();
      }
    } catch (_) {}
    await cane.connect(id, name: store.savedDeviceName);
  }

  Future<void> pairWith(String id, String name) async {
    store.savedDeviceId = id;
    store.savedDeviceName = name;
    store.demoMode = false;
    await store.save();
    await cane.connect(id, name: name);
  }

  Future<void> forgetCane() async {
    store.savedDeviceId = null;
    store.savedDeviceName = null;
    await store.save();
    await cane.disconnect();
    await keepAlive.stop();
    notifyListeners();
  }

  Future<void> setDemoMode(bool on) async {
    store.demoMode = on;
    await store.save();
    if (on) {
      await cane.connectSimulated();
    } else {
      await cane.disconnect();
      if (store.savedDeviceId != null) unawaited(connectSaved());
    }
    notifyListeners();
  }

  void _onCaneChanged() {
    final s = cane.linkState;
    if (s != _lastLink) {
      _lastLink = s;
      if (s == LinkState.connected) {
        keepAlive.start(cane.simulated ? 'Modo de demonstração' : 'Ligada à bengala ${cane.deviceName ?? ''}'.trim());
        if (!cane.simulated) voice.say('Bengala ligada.');
        backend.heartbeat(caneConnected: true, caneBattery: cane.status?.battery);
      }
    }
  }

  void _onLinkLost() {
    voice.say('Atenção: perdeu-se a ligação à bengala. A bengala continua a detetar obstáculos.', interrupt: true);
    _linkLostTimer?.cancel();
    _linkLostTimer = Timer(Duration(minutes: store.linkLostAlertMin), () async {
      if (cane.connected) return;
      final pos = await location.current();
      _linkLostAlertId = backend.createAlert(
        type: 'link_lost',
        mode: 'simultaneous',
        userName: store.userName,
        position: pos,
      );
    });
    backend.heartbeat(caneConnected: false);
  }

  void _onLinkRestored() {
    _linkLostTimer?.cancel();
    if (_linkLostAlertId != null) {
      backend.updateAlert(_linkLostAlertId!, {'status': 'resolved'});
      _linkLostAlertId = null;
    }
    voice.say('Ligação à bengala recuperada.');
  }

  // ------------------------------------------------------------ localização

  Future<void> _onTick() async {
    _tickCount++;
    if (!backend.enabled) await backend.ensure();
    if (!backend.enabled) return;
    if (store.shareLocation) {
      final p = await location.current();
      if (p != null) backend.pushLocation(p);
    }
    // Heartbeat a cada 15 min (3 × 5 min).
    if (_tickCount % 3 == 1) {
      backend.heartbeat(caneConnected: cane.connected, caneBattery: cane.status?.battery);
    }
  }

  void _syncProfile() {
    backend.upsertProfile({
      'name': store.userName,
      'alertMode': store.alertMode == AlertMode.priority ? 'priority' : 'simultaneous',
      'priorityTimeoutS': store.priorityTimeoutS,
      'locationSharing': store.shareLocation,
      'contacts': store.contacts.map((c) => c.toJson()).toList(),
    });
  }

  Future<void> saveSettings() async {
    await store.save();
    _syncProfile();
    notifyListeners();
  }

  // ----------------------------------------------------------------- ecrãs

  NavigatorState? get _nav => navigatorKey.currentState;

  void openFallCheck() {
    if (alerts.fallScreenShown) return;
    _nav?.push(MaterialPageRoute(builder: (_) => const FallCheckScreen(), fullscreenDialog: true));
  }

  void openAlert() {
    if (alerts.alertScreenShown) return;
    _nav?.push(MaterialPageRoute(builder: (_) => const AlertScreen(), fullscreenDialog: true));
  }

  /// Duplo toque na bengala: descrever o ambiente.
  void requestScene() {
    if (alerts.active) return;
    if (!inForeground) {
      voice.say('Para descrever o ambiente, abra a app RUMO.');
      return;
    }
    if (sceneScreenShown) {
      _sceneRequests.add(null);
    } else {
      _nav?.push(MaterialPageRoute(builder: (_) => const SceneScreen()));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    inForeground = state == AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tick?.cancel();
    _linkLostTimer?.cancel();
    _sceneRequests.close();
    cane.dispose();
    alerts.dispose();
    super.dispose();
  }
}
