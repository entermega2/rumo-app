import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../services/store.dart';
import 'theme.dart';
import 'widgets.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key});
  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  late final AppState app = context.read<AppState>();
  late final TextEditingController _name = TextEditingController(text: app.store.userName);

  Future<void> _save() async {
    app.store.userName = _name.text.trim();
    await app.saveSettings();
    if (mounted) setState(() {});
  }

  Future<void> _edit([int? index]) async {
    final c = index != null ? app.store.contacts[index] : null;
    final n = TextEditingController(text: c?.name ?? '');
    final p = TextEditingController(text: c?.phone ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(c == null ? 'Novo contacto' : 'Editar contacto'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: n, decoration: const InputDecoration(labelText: 'Nome'), textCapitalization: TextCapitalization.words),
          const SizedBox(height: 12),
          TextField(controller: p, decoration: const InputDecoration(labelText: 'Telemóvel'), keyboardType: TextInputType.phone),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(120, 52)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (ok != true || p.text.trim().isEmpty) return;
    final contact = EmergencyContact(n.text.trim().isEmpty ? p.text.trim() : n.text.trim(), p.text.trim());
    setState(() {
      if (index == null) {
        app.store.contacts.add(contact);
      } else {
        app.store.contacts[index] = contact;
      }
    });
    await _save();
    app.voice.say('Contacto ${contact.name} guardado.');
  }

  Future<void> _move(int i, int d) async {
    final j = i + d;
    if (j < 0 || j >= app.store.contacts.length) return;
    setState(() {
      final c = app.store.contacts.removeAt(i);
      app.store.contacts.insert(j, c);
    });
    await _save();
    app.voice.say('${app.store.contacts[j].name} passou para a posição ${j + 1}.');
  }

  Future<void> _remove(int i) async {
    final c = app.store.contacts[i];
    setState(() => app.store.contacts.removeAt(i));
    await _save();
    app.voice.say('Contacto ${c.name} apagado.');
  }

  Future<void> _linkCaregiver() async {
    final code = await app.backend.createLinkCode();
    if (!mounted) return;
    final text = code == null
        ? 'Não foi possível criar o código. Verifique a ligação à internet.'
        : 'Código para o cuidador: ${code.split('').join(' ')}. Válido durante 24 horas. O cuidador introduz este código no painel web da RUMO.';
    app.voice.say(text, interrupt: true);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ligar um cuidador'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (code != null)
            Text(code, style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800, letterSpacing: 6, color: rumoYellow)),
          const SizedBox(height: 12),
          Text(text, style: const TextStyle(fontSize: 17)),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fechar'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = app.store;
    return Scaffold(
      appBar: AppBar(title: const Text('Contactos e alertas')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const SectionTitle('O seu nome'),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Nome que os contactos vão ver'),
              textCapitalization: TextCapitalization.words,
              onSubmitted: (_) => _save(),
              onEditingComplete: _save,
            ),
            const SectionTitle('Contactos de emergência'),
            const Text(
              'Recebem SMS quando não há internet. A ordem conta no modo por prioridade.',
              style: TextStyle(fontSize: 17, color: Colors.white70),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < s.contacts.length; i++)
              Card(
                color: rumoCard,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(children: [
                    ListTile(
                      title: Text('${i + 1}. ${s.contacts[i].name}', style: const TextStyle(fontSize: 20)),
                      subtitle: Text(s.contacts[i].phone, style: const TextStyle(fontSize: 17)),
                      onTap: () => _edit(i),
                    ),
                    Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                      IconButton(tooltip: 'Subir ${s.contacts[i].name}', iconSize: 30, onPressed: i == 0 ? null : () => _move(i, -1), icon: const Icon(Icons.arrow_upward)),
                      IconButton(tooltip: 'Descer ${s.contacts[i].name}', iconSize: 30, onPressed: i == s.contacts.length - 1 ? null : () => _move(i, 1), icon: const Icon(Icons.arrow_downward)),
                      IconButton(tooltip: 'Apagar ${s.contacts[i].name}', iconSize: 30, onPressed: () => _remove(i), icon: const Icon(Icons.delete_outline)),
                    ]),
                  ]),
                ),
              ),
            BigButton(label: 'Adicionar contacto', icon: Icons.person_add, onTap: () => _edit()),
            const SectionTitle('Como avisar em caso de queda'),
            RadioListTile<AlertMode>(
              title: const Text('Todos ao mesmo tempo', style: TextStyle(fontSize: 19)),
              subtitle: const Text('Recomendado. O pedido de ajuda (SOS) é sempre enviado a todos.'),
              value: AlertMode.simultaneous,
              groupValue: s.alertMode,
              onChanged: (v) async {
                setState(() => s.alertMode = v!);
                await _save();
              },
            ),
            RadioListTile<AlertMode>(
              title: const Text('Por prioridade', style: TextStyle(fontSize: 19)),
              subtitle: Text('Um de cada vez, pela ordem da lista, com ${s.priorityTimeoutS} segundos para cada um responder.'),
              value: AlertMode.priority,
              groupValue: s.alertMode,
              onChanged: (v) async {
                setState(() => s.alertMode = v!);
                await _save();
              },
            ),
            if (s.alertMode == AlertMode.priority) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text('Tempo para cada contacto: ${s.priorityTimeoutS} s', style: const TextStyle(fontSize: 18)),
              ),
              Slider(
                value: s.priorityTimeoutS.toDouble(),
                min: 15,
                max: 120,
                divisions: 21,
                label: '${s.priorityTimeoutS} s',
                semanticFormatterCallback: (v) => '${v.round()} segundos',
                onChanged: (v) => setState(() => s.priorityTimeoutS = v.round()),
                onChangeEnd: (_) => _save(),
              ),
            ],
            const SectionTitle('Cuidadores com o painel web'),
            Text(
              app.backend.enabled
                  ? 'Os cuidadores veem a sua localização e os alertas no painel web. Crie um código para ligar um cuidador.'
                  : 'Esta versão da app não está ligada ao servidor, por isso os alertas seguem por SMS.',
              style: const TextStyle(fontSize: 17, color: Colors.white70),
            ),
            const SizedBox(height: 12),
            BigButton(
              label: 'Ligar um cuidador',
              detail: 'Cria um código de 6 algarismos.',
              icon: Icons.link,
              onTap: app.backend.enabled ? _linkCaregiver : null,
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }
}
