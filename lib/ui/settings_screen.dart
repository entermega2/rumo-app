import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../ble/cane_manager.dart';
import '../ble/protocol.dart';
import '../services/backend.dart';
import 'theme.dart';
import 'widgets.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final cane = context.watch<CaneManager>();
    final s = app.store;

    String server;
    if (!Backend.configured) {
      server = 'Não configurado nesta versão. Os alertas seguem por SMS.';
    } else if (app.backend.enabled) {
      server = 'Ligado.';
    } else {
      server = 'Sem ligação. A app tenta de novo sozinha.';
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Definições')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const SectionTitle('Localização'),
            SwitchListTile(
              title: const Text('Partilhar a localização com os cuidadores', style: TextStyle(fontSize: 19)),
              subtitle: const Text('De 5 em 5 minutos e em cada alerta. O histórico é apagado ao fim de 24 horas.'),
              value: s.shareLocation,
              onChanged: (v) async {
                s.shareLocation = v;
                await app.saveSettings();
                app.voice.say(v ? 'Partilha de localização ligada.' : 'Partilha de localização em pausa.');
              },
            ),
            const SectionTitle('Bengala'),
            ListTile(
              title: Text(s.savedDeviceName ?? 'Nenhuma bengala emparelhada', style: const TextStyle(fontSize: 19)),
              subtitle: Text(switch (cane.linkState) {
                LinkState.connected => 'Ligada',
                LinkState.connecting => 'A ligar…',
                LinkState.disconnected => 'Desligada',
              }),
            ),
            if (s.savedDeviceId != null)
              OutlinedButton(
                onPressed: () async {
                  await app.forgetCane();
                  app.voice.say('Bengala esquecida.');
                },
                child: const Text('Esquecer esta bengala'),
              ),
            const SizedBox(height: 8),
            SwitchListTile(
              title: const Text('Modo de demonstração', style: TextStyle(fontSize: 19)),
              subtitle: const Text('Simula uma bengala, para experimentar a app sem hardware.'),
              value: s.demoMode,
              onChanged: (v) => app.setDemoMode(v),
            ),
            if (s.demoMode && cane.simulated) ...[
              const Text('Simular um evento da bengala:', style: TextStyle(fontSize: 18)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final e in const [
                  (CaneEventType.sceneRequest, 'Dois toques'),
                  (CaneEventType.possibleFall, 'Queda'),
                  (CaneEventType.sos, 'SOS'),
                  (CaneEventType.lowBattery, 'Bateria fraca'),
                  (CaneEventType.caneDropped, 'Bengala caiu'),
                ])
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(150, 56)),
                    onPressed: () => cane.simulateEvent(e.$1, param: e.$1 == CaneEventType.lowBattery ? 15 : 0),
                    child: Text(e.$2),
                  ),
              ]),
            ],
            const SectionTitle('Servidor dos cuidadores'),
            Text(server, style: const TextStyle(fontSize: 18, color: Colors.white70)),
            if (app.backend.error != null && !app.backend.enabled)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(app.backend.error!, style: const TextStyle(fontSize: 14, color: rumoRed)),
              ),
            const SectionTitle('Sobre'),
            const Text(
              'RUMO Smart Cane · SenseLab\nVersão 0.1 (protótipo). A RUMO complementa a bengala branca e o treino de orientação e mobilidade; não os substitui.',
              style: TextStyle(fontSize: 17, color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }
}
