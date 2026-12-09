import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/alert_manager.dart';
import 'theme.dart';
import 'widgets.dart';

class AlertScreen extends StatefulWidget {
  const AlertScreen({super.key});
  @override
  State<AlertScreen> createState() => _AlertScreenState();
}

class _AlertScreenState extends State<AlertScreen> {
  late final AlertManager alerts = context.read<AlertManager>();
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    alerts.alertScreenShown = true;
  }

  @override
  void dispose() {
    alerts.alertScreenShown = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.watch<AlertManager>();
    if (a.phase == AlertPhase.idle && !_closing) {
      _closing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // Remove este ecrã mesmo que outro já esteja por cima.
        final route = ModalRoute.of(context);
        if (route != null && route.isActive) Navigator.of(context).removeRoute(route);
      });
    }
    final title = switch (a.phase) {
      AlertPhase.sending => 'A pedir ajuda',
      AlertPhase.waiting => 'Pedido enviado',
      AlertPhase.helpComing => 'Ajuda a caminho',
      AlertPhase.noResponse => 'Ninguém respondeu',
      _ => 'Pedido de ajuda',
    };
    final bg = switch (a.phase) {
      AlertPhase.helpComing => const Color(0xFF0E2A16),
      AlertPhase.noResponse => const Color(0xFF3A0B0D),
      _ => const Color(0xFF2B0A0B),
    };

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(backgroundColor: bg, title: Text(a.type == 'fall' ? 'Possível queda' : 'SOS')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Semantics(
              liveRegion: true,
              header: true,
              child: Text(title, style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 10),
            Text(a.message, style: const TextStyle(fontSize: 22, color: Colors.white70)),
            const SizedBox(height: 24),
            BigButton(
              label: 'Ligar 112',
              detail: 'Abre o marcador com o 112. Só tem de confirmar a chamada.',
              icon: Icons.call,
              color: rumoRed,
              onTap: a.call112,
            ),
            if (a.phase == AlertPhase.noResponse)
              BigButton(label: 'Parar a sirene', icon: Icons.volume_off, onTap: a.stopSiren),
            if (a.viaSms && a.phase == AlertPhase.waiting)
              BigButton(
                label: 'Alguém já respondeu',
                detail: 'Indica que a ajuda está a caminho e evita a sirene.',
                icon: Icons.check_circle,
                onTap: a.markHelpComing,
              ),
            if (a.phase == AlertPhase.helpComing)
              BigButton(
                label: 'Já estou bem acompanhado',
                detail: 'Fecha o pedido de ajuda.',
                icon: Icons.check_circle,
                color: rumoGreen,
                textColor: Colors.black,
                onTap: () async {
                  await a.finish();
                },
              )
            else
              BigButton(
                label: 'Cancelar o pedido',
                detail: 'Foi engano ou já não precisa de ajuda.',
                icon: Icons.close,
                onTap: () => a.cancel(),
              ),
            BigButton(
              label: 'Voltar ao início',
              detail: 'O pedido continua ativo.',
              icon: Icons.home,
              onTap: () => Navigator.of(context).maybePop(),
            ),
          ],
        ),
      ),
    );
  }
}
