import 'dart:io';

import 'package:flutter/services.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'text_engine.dart';
import 'text_spec.dart';

/// Primary engine: lays the text out with Android's native text stack
/// (Minikin + HarfBuzz shaping + ICU BiDi, i.e. the same quality as any
/// Android app) into a tiny vector PDF produced by Skia's PDF backend, which
/// subsets and embeds the font. That one-page PDF is then stamped onto the
/// target page as a Form XObject, so the result stays vector, selectable and
/// self-contained.
class NativeTextEngine implements TextEngine {
  static const _channel = MethodChannel('arabic_pdf/text_engine');

  @override
  String get id => 'native';

  bool? _available;

  @override
  Future<bool> isAvailable() async {
    if (_available != null) return _available!;
    if (!Platform.isAndroid) return _available = false;
    try {
      _available = await _channel.invokeMethod<bool>('isAvailable') ?? false;
    } catch (_) {
      _available = false;
    }
    return _available!;
  }

  Future<_NativeBlock> _render(TextSpec spec, StampSession session) async {
    final key =
        'n|${spec.text}|${spec.fontPath}|${spec.fontSize}|${spec.color.toARGB32()}|'
        '${spec.align.name}|${spec.direction.name}|${spec.bold}|${spec.lineHeight}|${spec.width}';
    final cached = session.cache[key];
    if (cached is _NativeBlock) return cached;

    final res = await _channel.invokeMapMethod<String, Object?>('renderTextPdf', {
      'text': spec.text,
      'fontPath': spec.fontPath,
      'fontSize': spec.fontSize,
      'color': spec.color.toARGB32(),
      'align': spec.align.name,
      'direction': spec.direction.name,
      'bold': spec.bold,
      'lineHeight': spec.lineHeight,
      'width': spec.width,
    });
    if (res == null) throw StateError('Native text engine returned nothing');
    final bytes = res['pdf'] as Uint8List;
    final doc = PdfDocument(inputBytes: bytes);
    session.keepAlive(doc);
    final block = _NativeBlock(
      doc.pages[0].createTemplate(),
      Size((res['width'] as num).toDouble(), (res['height'] as num).toDouble()),
    );
    session.cache[key] = block;
    return block;
  }

  @override
  Future<Size> measure(TextSpec spec, StampSession session) async => (await _render(spec, session)).size;

  @override
  Future<Size> draw(PdfGraphics graphics, TextSpec spec, Offset topLeft, StampSession session) async {
    final block = await _render(spec, session);
    graphics.drawPdfTemplate(block.template, topLeft, block.size);
    return block.size;
  }
}

class _NativeBlock {
  _NativeBlock(this.template, this.size);
  final PdfTemplate template;
  final Size size;
}
