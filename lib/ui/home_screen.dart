import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../ble/cane_manager.dart';
import '../ble/protocol.dart';
import '../services/alert_manager.dart';
import 'alert_screen.dart';
import 'cane_settings_screen.dart';
import 'connect_screen.dart';
import 'contacts_screen.dart';
import 'scene_screen.dart';
import 'settings_screen.dart';
import 'theme.dart';
import 'widgets.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  void _go(BuildContext c, Widget w) => Navigator.of(c).push(MaterialPageRoute(builder: (_) => w));

  Future<void> _askSos(BuildContext context, AppState app) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Pedir ajuda?'),
        content: const Text('Os seus contactos vão receber um pedido de ajuda com a sua localização.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar', style: TextStyle(fontSize: 20))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: rumoRed, foregroundColor: Colors.white, minimumSize: const Size(140, 56)),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Pedir ajuda'),
          ),
        ],
      ),
    );
    if (ok == true) await app.alerts.raise('sos');
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cane = context.watch<CaneManager>();
    final alerts = context.watch<AlertManager>();
    final st = cane.status;

    String title;
    String detail;
    Color dot;
    switch (cane.linkState) {
      case LinkState.connected:
        title = cane.simulated ? 'Modo de demonstração' : 'Bengala ligada';
        dot = rumoGreen;
        final parts = <String>[];
        if (st != null) parts.add('Bateria ${st.battery} %${st.charging ? ', a carregar' : ''}');
        if (st?.compassLock ?? false) parts.add('Bloqueio de rumo ativo');
        if (st?.sensorFault ?? false) parts.add('Falha num sensor');
        detail = parts.isEmpty ? 'Pronta' : parts.join('. ');
      case LinkState.connecting:
        title = 'A ligar à bengala…';
        dot = rumoYellow;
        detail = cane.deviceName ?? '';
      case LinkState.disconnected:
        title = 'Bengala desligada';
        dot = rumoRed;
        detail = app.store.savedDeviceId == null
            ? 'Toque em Ligar à bengala para emparelhar.'
            : 'A bengala continua a funcionar sozinha. A tentar religar.';
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('RUMO'),
        actions: [
          IconButton(
            tooltip: 'Definições',
            iconSize: 32,
            icon: const Icon(Icons.settings),
            onPressed: () => _go(context, const SettingsScreen()),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Semantics(
              liveRegion: true,
              label: '$title. $detail',
              excludeSemantics: true,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: rumoCard, borderRadius: BorderRadius.circular(18)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Container(width: 16, height: 16, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                      const SizedBox(width: 12),
                      Expanded(child: Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800))),
                    ]),
                    const SizedBox(height: 8),
                    Text(detail, style: const TextStyle(fontSize: 18, color: Colors.white70)),
                    if (cane.connected) ...[
                      const SizedBox(height: 12),
                      Text('Frente: ${metres(cane.sensors.frontMm)}   ·   Cima: ${metres(cane.sensors.topMm)}',
                          style: const TextStyle(fontSize: 18, color: Colors.white70)),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (alerts.alertOpen)
              BigButton(
                label: 'Pedido de ajuda em curso',
                detail: alerts.message,
                icon: Icons.warning_amber_rounded,
                color: rumoRed,
                onTap: () => _go(context, const AlertScreen()),
              ),
            if (app.store.userName.isEmpty || app.store.contacts.isEmpty)
              BigButton(
                label: 'Configurar a app',
                detail: 'Falta o seu nome ou os contactos de emergência.',
                icon: Icons.person_add_alt_1,
                color: const Color(0xFF2A2A10),
                onTap: () => _go(context, const ContactsScreen()),
              ),
            BigButton(
              label: 'Descrever o ambiente',
              detail: 'Usa a câmara. Também com dois toques no botão da bengala.',
              icon: Icons.visibility,
              color: rumoYellow,
              textColor: Colors.black,
              onTap: () => _go(context, const SceneScreen()),
            ),
            BigButton(
              label: 'Encontrar a bengala',
              detail: 'A bengala apita durante alguns segundos.',
              icon: Icons.volume_up,
              onTap: cane.connected
                  ? () async {
                      await cane.send(CaneCommand.findCane());
                      app.voice.say('A bengala está a apitar.', interrupt: true);
                    }
                  : null,
            ),
            BigButton(
              label: 'Pedir ajuda',
              detail: 'Envia um alerta com a sua localização aos seus contactos.',
              icon: Icons.sos,
              color: const Color(0xFF3A1214),
              onTap: () => _askSos(context, app),
            ),
            BigButton(
              label: 'Contactos de emergência',
              detail: '${app.store.contacts.length} contacto${app.store.contacts.length == 1 ? '' : 's'}',
              icon: Icons.contacts,
              onTap: () => _go(context, const ContactsScreen()),
            ),
            BigButton(
              label: 'Ajustar a bengala',
              detail: 'Vibração, distâncias de aviso e som.',
              icon: Icons.tune,
              onTap: cane.connected ? () => _go(context, const CaneSettingsScreen()) : null,
            ),
            BigButton(
              label: cane.connected ? 'Trocar de bengala' : 'Ligar à bengala',
              detail: cane.connected ? cane.deviceName : 'Procurar a bengala por Bluetooth.',
              icon: Icons.bluetooth_searching,
              onTap: () => _go(context, const ConnectScreen()),
            ),
          ],
        ),
      ),
    );
  }
}
