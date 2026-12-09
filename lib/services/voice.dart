import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Fala (síntese de voz do sistema) e reconhecimento de voz para respostas curtas.
class Voice {
  final FlutterTts _tts = FlutterTts();
  final SpeechToText _stt = SpeechToText();
  bool _sttReady = false;
  String? _sttLocale;

  Future<void> init() async {
    try {
      await _tts.setLanguage('pt-PT');
      await _tts.setSpeechRate(0.5);
      await _tts.setVolume(1.0);
      await _tts.awaitSpeakCompletion(true);
    } catch (e) {
      debugPrint('TTS: $e');
    }
  }

  /// Diz [text]. Com [interrupt], corta o que estiver a ser dito.
  Future<void> say(String text, {bool interrupt = false}) async {
    try {
      if (interrupt) await _tts.stop();
      await _tts.speak(text);
    } catch (e) {
      debugPrint('TTS: $e');
    }
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }

  Future<bool> _ensureStt() async {
    if (_sttReady) return true;
    try {
      _sttReady = await _stt.initialize(onError: (_) {}, onStatus: (_) {});
      if (_sttReady) {
        final locales = await _stt.locales();
        final pt = locales.where((l) => l.localeId.toLowerCase().startsWith('pt')).toList();
        if (pt.isNotEmpty) {
          _sttLocale = pt
              .firstWhere((l) => l.localeId.toUpperCase().endsWith('PT'), orElse: () => pt.first)
              .localeId;
        }
      }
    } catch (e) {
      debugPrint('STT: $e');
      _sttReady = false;
    }
    return _sttReady;
  }

  /// Ouve uma resposta curta. Devolve o texto reconhecido ou null.
  Future<String?> listen({Duration duration = const Duration(seconds: 6)}) async {
    if (!await _ensureStt()) return null;
    final done = Completer<String?>();
    try {
      await _stt.listen(
        localeId: _sttLocale,
        listenFor: duration,
        pauseFor: const Duration(seconds: 3),
        onResult: (r) {
          if (r.finalResult && !done.isCompleted) done.complete(r.recognizedWords);
        },
      );
    } catch (e) {
      debugPrint('STT listen: $e');
      return null;
    }
    Future.delayed(duration + const Duration(seconds: 1), () async {
      if (!done.isCompleted) {
        try {
          await _stt.stop();
        } catch (_) {}
        if (!done.isCompleted) done.complete(null);
      }
    });
    return done.future;
  }

  Future<void> cancelListening() async {
    try {
      await _stt.cancel();
    } catch (_) {}
  }
}

/// Interpreta respostas "sim/não" em português.
enum YesNo { yes, no, unknown }

YesNo parseAnswer(String? words) {
  if (words == null) return YesNo.unknown;
  final w = ' ${words.toLowerCase()} ';
  const help = [' ajuda', ' socorro', ' não estou', ' nao estou', ' mal ', ' dói', ' doi ', ' caí', ' cai '];
  const ok = [' estou bem', ' bem ', ' sim', ' ok ', ' okay', ' tudo bem', ' cancelar', ' cancela'];
  if (help.any(w.contains)) return YesNo.no;
  if (ok.any(w.contains)) return YesNo.yes;
  if (w.contains(' não ') || w.contains(' nao ')) return YesNo.no;
  return YesNo.unknown;
}
