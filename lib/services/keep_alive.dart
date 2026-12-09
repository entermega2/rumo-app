import 'dart:io';

import 'package:flutter/services.dart';

/// Serviço em primeiro plano (Android) que mantém a ligação à bengala
/// e a partilha de localização ativas com o ecrã desligado.
class CaneKeepAlive {
  static const _ch = MethodChannel('pt.senselab.rumo/keepalive');
  bool running = false;

  Future<void> start(String text) async {
    if (!Platform.isAndroid || running) return;
    try {
      running = (await _ch.invokeMethod<bool>('start', {'text': text})) ?? false;
    } catch (_) {
      running = false;
    }
  }

  Future<void> stop() async {
    if (!Platform.isAndroid) return;
    try {
      await _ch.invokeMethod('stop');
    } catch (_) {}
    running = false;
  }
}
