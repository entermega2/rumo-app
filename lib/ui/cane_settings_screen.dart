import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../ble/protocol.dart';
import 'widgets.dart';

class CaneSettingsScreen extends StatefulWidget {
  const CaneSettingsScreen({super.key});
  @override
  State<CaneSettingsScreen> createState() => _CaneSettingsScreenState();
}

class _CaneSettingsScreenState extends State<CaneSettingsScreen> {
  late final AppState app = context.read<AppState>();
  late CaneConfig c = app.cane.config.copy();
  bool _saving = false;

  String _m(int cm) => '${(cm / 100).toStringAsFixed(2).replaceAll('.', ',')} metros';

  Widget _slider({
    required String title,
    required int value,
    required double min,
    required double max,
    required int divisions,
    required String Function(int) fmt,
    required ValueChanged<int> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$title: ${fmt(value)}', style: const TextStyle(fontSize: 19)),
        Slider(
          value: value.toDouble().clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          label: fmt(value),
          semanticFormatterCallback: (v) => fmt(v.round()),
          onChanged: (v) => setState(() => onChanged(v.round())),
        ),
      ]),
    );
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final ok = await app.cane.writeConfig(c);
    if (!mounted) return;
    setState(() => _saving = false);
    final msg = ok ? 'Definições guardadas na bengala.' : 'Não foi possível guardar. Verifique se a bengala está ligada.';
    app.voice.say(msg, interrupt: true);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg, style: const TextStyle(fontSize: 18))));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustar a bengala')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const SectionTitle('Vibração'),
            SwitchListTile(
              title: const Text('Vibração ligada', style: TextStyle(fontSize: 19)),
              value: c.haptics,
              onChanged: (v) => setState(() => c.haptics = v),
            ),
            _slider(
              title: 'Intensidade',
              value: c.vibration,
              min: 10,
              max: 100,
              divisions: 9,
              fmt: (v) => '$v por cento',
              onChanged: (v) => c.vibration = v,
            ),
            OutlinedButton(
              onPressed: () => app.cane.send(CaneCommand.testVibration(0x0F)),
              child: const Text('Testar a vibração'),
            ),
            const SectionTitle('Distâncias de aviso'),
            _slider(
              title: 'À frente',
              value: c.frontCm,
              min: 50,
              max: 400,
              divisions: 14,
              fmt: _m,
              onChanged: (v) => c.frontCm = v,
            ),
            SwitchListTile(
              title: const Text('Aviso de obstáculos altos', style: TextStyle(fontSize: 19)),
              subtitle: const Text('Ramos, toldos e sinais à altura da cabeça.'),
              value: c.topSensor,
              onChanged: (v) => setState(() => c.topSensor = v),
            ),
            if (c.topSensor)
              _slider(
                title: 'Em cima',
                value: c.topCm,
                min: 50,
                max: 250,
                divisions: 8,
                fmt: _m,
                onChanged: (v) => c.topCm = v,
              ),
            const SectionTitle('Som e quedas'),
            _slider(
              title: 'Volume do sinal sonoro',
              value: c.buzzer,
              min: 0,
              max: 100,
              divisions: 10,
              fmt: (v) => '$v por cento',
              onChanged: (v) => c.buzzer = v,
            ),
            _slider(
              title: 'Tempo para responder depois de uma queda',
              value: c.fallPromptS,
              min: 15,
              max: 60,
              divisions: 9,
              fmt: (v) => '$v segundos',
              onChanged: (v) => c.fallPromptS = v,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'A guardar…' : 'Guardar na bengala'),
            ),
          ],
        ),
      ),
    );
  }
}
