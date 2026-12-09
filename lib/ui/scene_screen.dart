import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../services/scene.dart';
import 'theme.dart';
import 'widgets.dart';

/// Descrição do ambiente a pedido: tira uma foto e lê o resultado em voz alta.
class SceneScreen extends StatefulWidget {
  const SceneScreen({super.key});
  @override
  State<SceneScreen> createState() => _SceneScreenState();
}

class _SceneScreenState extends State<SceneScreen> {
  late final AppState app = context.read<AppState>();
  final _describer = SceneDescriber();
  CameraController? _cam;
  StreamSubscription<void>? _reqSub;
  bool _busy = false;
  String _result = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    app.sceneScreenShown = true;
    _reqSub = app.sceneRequests.listen((_) => _describe());
    _initCamera();
  }

  Future<void> _initCamera() async {
    final p = await Permission.camera.request();
    if (!p.isGranted) {
      _fail('Sem autorização para usar a câmara. Dê a autorização nas definições do telemóvel.');
      return;
    }
    try {
      final cams = await availableCameras();
      final back = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cams.first);
      final ctrl = CameraController(back, ResolutionPreset.high, enableAudio: false);
      await ctrl.initialize();
      try {
        await ctrl.setFlashMode(FlashMode.off);
      } catch (_) {}
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() => _cam = ctrl);
      await Future.delayed(const Duration(milliseconds: 600));
      await _describe();
    } catch (e) {
      _fail('Não foi possível abrir a câmara.');
    }
  }

  void _fail(String msg) {
    if (!mounted) return;
    setState(() => _error = msg);
    app.voice.say(msg, interrupt: true);
  }

  Future<void> _describe() async {
    final cam = _cam;
    if (cam == null || !cam.value.isInitialized || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    unawaited(app.voice.say('A analisar.', interrupt: true));
    try {
      final shot = await cam.takePicture();
      final text = await _describer.describe(shot.path, frontMm: app.cane.connected ? app.cane.sensors.frontMm : null);
      try {
        await File(shot.path).delete();
      } catch (_) {}
      if (!mounted) return;
      setState(() => _result = text);
      await app.voice.say(text, interrupt: true);
    } catch (e) {
      _fail('Não foi possível descrever o ambiente.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    app.sceneScreenShown = false;
    _reqSub?.cancel();
    _cam?.dispose();
    _describer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cam = _cam;
    return Scaffold(
      appBar: AppBar(title: const Text('Descrever o ambiente')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: AspectRatio(
                  aspectRatio: 3 / 4,
                  child: cam != null && cam.value.isInitialized
                      ? CameraPreview(cam)
                      : Container(color: rumoCard, child: const Center(child: CircularProgressIndicator())),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Semantics(
              liveRegion: true,
              child: Text(
                _error ?? (_busy ? 'A analisar…' : (_result.isEmpty ? 'A preparar a câmara…' : _result)),
                style: TextStyle(fontSize: 22, color: _error != null ? rumoRed : Colors.white),
              ),
            ),
            const SizedBox(height: 16),
            BigButton(
              label: 'Descrever de novo',
              detail: 'Ou dois toques no botão da bengala.',
              icon: Icons.refresh,
              color: rumoYellow,
              textColor: Colors.black,
              onTap: _busy || cam == null ? null : _describe,
            ),
            if (_result.isNotEmpty)
              BigButton(
                label: 'Repetir',
                icon: Icons.replay,
                onTap: () => app.voice.say(_result, interrupt: true),
              ),
          ],
        ),
      ),
    );
  }
}
