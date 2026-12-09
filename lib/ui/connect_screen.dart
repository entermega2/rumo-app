import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../ble/protocol.dart';
import 'theme.dart';
import 'widgets.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});
  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final List<ScanResult> _results = [];
  StreamSubscription<List<ScanResult>>? _sub;
  bool _scanning = false;
  bool _showAll = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
  }

  bool _isRumo(ScanResult r) {
    final name = r.advertisementData.advName.isNotEmpty ? r.advertisementData.advName : r.device.platformName;
    return name.toUpperCase().contains('RUMO') ||
        r.advertisementData.serviceUuids.contains(Guid(RumoUuids.service));
  }

  Future<void> _scan() async {
    final app = context.read<AppState>();
    setState(() {
      _error = null;
      _results.clear();
    });
    if (!await app.ensureBlePermissions()) {
      setState(() => _error = 'Sem autorização para usar o Bluetooth. Dê a autorização nas definições do telemóvel.');
      app.voice.say(_error!);
      return;
    }
    try {
      if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
        try {
          await FlutterBluePlus.turnOn();
        } catch (_) {}
        await FlutterBluePlus.adapterState
            .where((s) => s == BluetoothAdapterState.on)
            .first
            .timeout(const Duration(seconds: 8));
      }
    } catch (_) {
      setState(() => _error = 'O Bluetooth está desligado. Ligue-o e tente de novo.');
      app.voice.say(_error!);
      return;
    }
    await _sub?.cancel();
    _sub = FlutterBluePlus.scanResults.listen((list) {
      if (!mounted) return;
      setState(() {
        _results
          ..clear()
          ..addAll(list);
        _results.sort((a, b) => b.rssi.compareTo(a.rssi));
      });
    });
    setState(() => _scanning = true);
    app.voice.say('A procurar a bengala.');
    try {
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 12));
      await FlutterBluePlus.isScanning.where((s) => !s).first;
    } catch (e) {
      setState(() => _error = 'Não foi possível procurar: $e');
    }
    if (!mounted) return;
    setState(() => _scanning = false);
    final n = _results.where(_isRumo).length;
    app.voice.say(n == 0 ? 'Não encontrei nenhuma bengala RUMO.' : 'Encontrei $n bengala${n == 1 ? '' : 's'}.');
  }

  Future<void> _pick(ScanResult r) async {
    final app = context.read<AppState>();
    await FlutterBluePlus.stopScan();
    final name = r.advertisementData.advName.isNotEmpty
        ? r.advertisementData.advName
        : (r.device.platformName.isNotEmpty ? r.device.platformName : 'RUMO');
    await app.pairWith(r.device.remoteId.str, name);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _sub?.cancel();
    FlutterBluePlus.stopScan();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final list = _showAll ? _results : _results.where(_isRumo).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Ligar à bengala')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Para emparelhar uma bengala nova, ponha-a na base de carga e mantenha o botão premido 10 segundos, até ouvir um bip.',
              style: TextStyle(fontSize: 18, color: Colors.white70),
            ),
            const SizedBox(height: 16),
            if (_error != null)
              Semantics(
                liveRegion: true,
                child: Text(_error!, style: const TextStyle(fontSize: 18, color: rumoRed)),
              ),
            if (_scanning)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: LinearProgressIndicator(semanticsLabel: 'A procurar'),
              ),
            for (final r in list)
              BigButton(
                label: r.advertisementData.advName.isNotEmpty
                    ? r.advertisementData.advName
                    : (r.device.platformName.isNotEmpty ? r.device.platformName : r.device.remoteId.str),
                detail: _isRumo(r) ? 'Bengala RUMO. Toque para ligar.' : 'Outro aparelho. Sinal ${r.rssi} dBm.',
                icon: Icons.bluetooth,
                onTap: () => _pick(r),
              ),
            if (!_scanning && list.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Nenhuma bengala encontrada.', style: TextStyle(fontSize: 18)),
              ),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _scanning ? null : _scan, child: const Text('Procurar de novo')),
            const SizedBox(height: 12),
            SwitchListTile(
              title: const Text('Mostrar todos os aparelhos', style: TextStyle(fontSize: 18)),
              subtitle: const Text('Útil para testar firmware sem o nome RUMO.'),
              value: _showAll,
              onChanged: (v) => setState(() => _showAll = v),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () async {
                await app.setDemoMode(true);
                if (context.mounted) Navigator.of(context).pop();
              },
              child: const Text('Usar o modo de demonstração'),
            ),
          ],
        ),
      ),
    );
  }
}
