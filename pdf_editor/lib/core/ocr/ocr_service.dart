import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../storage/app_paths.dart';

/// Languages the bundled Tesseract models cover.
enum OcrLanguage {
  arabic('ara'),
  english('eng'),
  both('ara+eng');

  const OcrLanguage(this.code);
  final String code;
}

class OcrResult {
  const OcrResult(this.text, this.confidence);
  final String text;

  /// Mean word confidence, 0..100.
  final int confidence;
}

/// Offline text recognition (Tesseract on the device). There is no network
/// call and no cloud model: the trained data ships inside the app.
class OcrService {
  OcrService._();
  static final instance = OcrService._();

  static const _channel = MethodChannel('arabic_pdf/ocr');
  static const _models = ['ara', 'eng'];

  Future<String>? _ready;

  /// Folder that holds `tessdata/`; the models are copied out of the asset
  /// bundle the first time (the engine needs real files).
  Future<String> _dataPath() => _ready ??= () async {
    final root = Directory(p.join(AppPaths.instance.support.path, 'ocr'));
    final dir = Directory(p.join(root.path, 'tessdata'));
    await dir.create(recursive: true);
    for (final m in _models) {
      final f = File(p.join(dir.path, '$m.traineddata'));
      final data = await rootBundle.load('assets/tessdata/$m.traineddata');
      if (!f.existsSync() || f.lengthSync() != data.lengthInBytes) {
        await f.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
      }
    }
    return root.path;
  }();

  /// Recognizes the text in the image at [path].
  Future<OcrResult> recognize(String path, OcrLanguage lang, {bool singleBlock = false}) async {
    final dataPath = await _dataPath();
    final r = await _channel.invokeMapMethod<String, Object?>('recognize', {
      'path': path,
      'dataPath': dataPath,
      'lang': lang.code,
      // 3 = automatic page segmentation, 6 = one uniform block of text.
      'psm': singleBlock ? 6 : 3,
    });
    return OcrResult(cleanText(r?['text'] as String? ?? ''), (r?['confidence'] as num?)?.toInt() ?? 0);
  }

  Future<void> cancel() => _channel.invokeMethod('cancel');

  /// Tidies raw engine output: trims trailing spaces, collapses runs of
  /// blank lines and removes the form feed Tesseract appends.
  @visibleForTesting
  static String cleanText(String raw) {
    // Tesseract wraps Latin runs inside Arabic lines in LRM/RLM marks; they are
    // invisible but break editing and searching, so drop them.
    final lines = raw
        .replaceAll(RegExp('[\f\r\u200E\u200F\u202A-\u202E]'), '')
        .split('\n')
        .map((l) => l.trimRight())
        .toList();
    final out = <String>[];
    for (final l in lines) {
      if (l.trim().isEmpty && (out.isEmpty || out.last.isEmpty)) continue;
      out.add(l.trim().isEmpty ? '' : l);
    }
    while (out.isNotEmpty && out.last.isEmpty) {
      out.removeLast();
    }
    return out.join('\n');
  }
}
