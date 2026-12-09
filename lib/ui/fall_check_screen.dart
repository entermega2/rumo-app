import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/alert_manager.dart';
import 'theme.dart';

/// "A bengala caiu. Está bem?" — dois botões enormes e contagem decrescente.
class FallCheckScreen extends StatefulWidget {
  const FallCheckScreen({super.key});
  @override
  State<FallCheckScreen> createState() => _FallCheckScreenState();
}

class _FallCheckScreenState extends State<FallCheckScreen> {
  late final AlertManager alerts = context.read<AlertManager>();
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    alerts.fallScreenShown = true;
  }

  @override
  void dispose() {
    alerts.fallScreenShown = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = context.watch<AlertManager>();
    if (a.phase != AlertPhase.fallCheck && !_closing) {
      _closing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        // Remove este ecrã mesmo que outro já esteja por cima.
        final route = ModalRoute.of(context);
        if (route != null && route.isActive) Navigator.of(context).removeRoute(route);
      });
    }
    return PopScope(
      canPop: a.phase != AlertPhase.fallCheck,
      child: Scaffold(
        backgroundColor: const Color(0xFF2B0A0B),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
                Semantics(
                  header: true,
                  liveRegion: true,
                  child: const Text('A bengala caiu.\nEstá bem?',
                      style: TextStyle(fontSize: 40, fontWeight: FontWeight.w800, height: 1.15)),
                ),
                const SizedBox(height: 12),
                Semantics(
                  label: 'Se não responder, o pedido de ajuda é enviado dentro de ${a.fallCountdown} segundos.',
                  excludeSemantics: true,
                  child: Text('Pedido de ajuda automático em ${a.fallCountdown} s',
                      style: const TextStyle(fontSize: 22, color: Colors.white70)),
                ),
                const Spacer(),
                SizedBox(
                  height: 140,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: rumoGreen, foregroundColor: Colors.black),
                    onPressed: () => a.userOk(),
                    child: const Text('Estou bem', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 140,
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: rumoRed, foregroundColor: Colors.white),
                    onPressed: () => a.raise('fall'),
                    child: const Text('Preciso de ajuda', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
