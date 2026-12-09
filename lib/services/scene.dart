import 'dart:io';
import 'dart:ui' as ui;

import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';
import 'package:google_mlkit_object_detection/google_mlkit_object_detection.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Descrição do ambiente no próprio telemóvel (funciona sem internet).
class SceneDescriber {
  ImageLabeler? _labeler;
  TextRecognizer? _text;
  ObjectDetector? _objects;

  void _ensure() {
    _labeler ??= ImageLabeler(options: ImageLabelerOptions(confidenceThreshold: 0.6));
    _text ??= TextRecognizer(script: TextRecognitionScript.latin);
    _objects ??= ObjectDetector(
      options: ObjectDetectorOptions(
        mode: DetectionMode.single,
        classifyObjects: true,
        multipleObjects: true,
      ),
    );
  }

  /// [frontMm] é a distância à frente medida pela bengala, se houver.
  Future<String> describe(String imagePath, {int? frontMm}) async {
    _ensure();
    final input = InputImage.fromFilePath(imagePath);
    final info = await _imageInfo(imagePath);

    final labels = await _labeler!.processImage(input);
    final objects = await _objects!.processImage(input);
    final text = await _text!.processImage(input);

    final parts = <String>[];
    if (info.dark) parts.add('A imagem está muito escura, a descrição pode falhar.');

    // Objeto ao centro da imagem: junta a distância medida pela bengala.
    final w = info.width.toDouble();
    DetectedObject? centre;
    for (final o in objects) {
      final cx = o.boundingBox.center.dx;
      if (w > 0 && cx > w / 3 && cx < 2 * w / 3) {
        if (centre == null || o.boundingBox.width * o.boundingBox.height >
            centre.boundingBox.width * centre.boundingBox.height) {
          centre = o;
        }
      }
    }

    final names = <String>[];
    for (final l in labels) {
      final pt = _pt[l.label.toLowerCase()];
      if (pt == null && _ignore.contains(l.label.toLowerCase())) continue;
      final n = pt ?? l.label.toLowerCase();
      if (!names.contains(n)) names.add(n);
      if (names.length >= 4) break;
    }

    if (centre != null) {
      final what = centre.labels.isNotEmpty
          ? (_objPt[centre.labels.first.text.toLowerCase()] ?? 'um objeto')
          : (names.isNotEmpty ? names.first : 'um objeto');
      final dist = frontMm != null ? ', a cerca de ${_metres(frontMm)}' : '';
      parts.add('À frente: $what$dist.');
    } else if (frontMm != null) {
      parts.add('A bengala mede um obstáculo a ${_metres(frontMm)}.');
    }

    if (names.isNotEmpty) {
      parts.add('Vejo: ${names.join(', ')}.');
    } else if (centre == null) {
      parts.add('Não reconheci objetos.');
    }

    final t = text.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.length >= 3) {
      final short = t.length > 160 ? '${t.substring(0, 160)}…' : t;
      parts.add('Texto: $short');
    }
    return parts.join(' ');
  }

  static String _metres(int mm) {
    if (mm < 1000) return '${(mm / 10).round()} centímetros';
    final m = (mm / 1000);
    final s = m.toStringAsFixed(1).replaceAll('.', ',');
    return s.endsWith(',0') ? '${s.substring(0, s.length - 2)} metros' : '$s metros';
  }

  Future<_ImgInfo> _imageInfo(String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final desc = await ui.ImageDescriptor.encoded(buffer);
      var w = desc.width, h = desc.height;
      // As fotos do telemóvel ao peito são verticais; o ML Kit corrige a rotação EXIF.
      if (w > h) {
        final t = w;
        w = h;
        h = t;
      }
      final codec = await desc.instantiateCodec(targetWidth: 48);
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      var dark = false;
      if (data != null) {
        final px = data.buffer.asUint8List();
        var sum = 0, n = 0;
        for (var i = 0; i + 2 < px.length; i += 4) {
          sum += (px[i] * 299 + px[i + 1] * 587 + px[i + 2] * 114) ~/ 1000;
          n++;
        }
        dark = n > 0 && sum / n < 35;
      }
      frame.image.dispose();
      codec.dispose();
      desc.dispose();
      buffer.dispose();
      return _ImgInfo(w, h, dark);
    } catch (_) {
      return const _ImgInfo(0, 0, false);
    }
  }

  void dispose() {
    _labeler?.close();
    _text?.close();
    _objects?.close();
  }

  static const _objPt = {
    'fashion good': 'roupa ou acessório',
    'food': 'comida',
    'home good': 'um objeto de casa',
    'place': 'um local',
    'plant': 'uma planta',
  };

  static const _ignore = {
    'pattern', 'font', 'darkness', 'sky', 'event', 'fun', 'smile', 'selfie', 'flesh',
    'skin', 'hand', 'eyelash', 'jacket', 'sleeve', 'cool', 'musical instrument',
  };

  static const _pt = {
    'person': 'pessoa', 'crowd': 'várias pessoas', 'team': 'várias pessoas',
    'car': 'carro', 'bus': 'autocarro', 'bicycle': 'bicicleta', 'motorcycle': 'mota',
    'vehicle': 'veículo', 'wheel': 'roda', 'chair': 'cadeira', 'table': 'mesa',
    'desk': 'secretária', 'couch': 'sofá', 'bed': 'cama', 'door': 'porta',
    'window': 'janela', 'stairs': 'escadas', 'building': 'edifício', 'tree': 'árvore',
    'plant': 'planta', 'flower': 'flor', 'dog': 'cão', 'cat': 'gato', 'bird': 'pássaro',
    'road': 'estrada', 'shelf': 'prateleira', 'cupboard': 'armário', 'bag': 'saco',
    'shoe': 'sapato', 'glasses': 'óculos', 'computer': 'computador', 'monitor': 'ecrã',
    'television': 'televisão', 'screenshot': 'ecrã', 'mobile phone': 'telemóvel',
    'cup': 'chávena', 'bottle': 'garrafa', 'food': 'comida', 'fruit': 'fruta',
    'bench': 'banco', 'fence': 'vedação', 'pole': 'poste', 'bridge': 'ponte',
    'river': 'rio', 'lake': 'lago', 'beach': 'praia', 'shop': 'loja',
    'supermarket': 'supermercado', 'kitchen': 'cozinha', 'bathroom': 'casa de banho',
    'paper': 'papel', 'poster': 'cartaz', 'menu': 'menu', 'receipt': 'talão',
    'whiteboard': 'quadro branco', 'umbrella': 'guarda-chuva', 'traffic light': 'semáforo',
    'tile': 'azulejo', 'wall': 'parede', 'floor': 'chão', 'ceiling': 'teto',
    'lamp': 'candeeiro', 'curtain': 'cortina', 'mirror': 'espelho', 'clock': 'relógio',
    'book': 'livro', 'cushion': 'almofada', 'toy': 'brinquedo', 'baby': 'bebé',
    'child': 'criança', 'room': 'divisão interior', 'interior design': 'interior',
    'skyscraper': 'arranha-céus', 'tower': 'torre', 'cobblestone': 'calçada',
    'sidewalk': 'passeio', 'stadium': 'estádio', 'train': 'comboio', 'airplane': 'avião',
    'boat': 'barco', 'net': 'rede', 'cabinet': 'armário', 'bicycle wheel': 'roda de bicicleta',
  };
}

class _ImgInfo {
  final int width;
  final int height;
  final bool dark;
  const _ImgInfo(this.width, this.height, this.dark);
}
