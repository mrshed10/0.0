import 'dart:io';

import 'package:flutter/services.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../pdf/text_layer.dart';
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

  static String _key(TextSpec spec) =>
      'n|${spec.text}|${spec.fontPath}|${spec.fontSize}|${spec.color.toARGB32()}|'
      '${spec.align.name}|${spec.direction.name}|${spec.bold}|${spec.lineHeight}|${spec.letterSpacing}|${spec.width}';

  static Map<String, Object?> _args(TextSpec spec) => {
    'text': spec.text,
    'fontPath': spec.fontPath,
    'fontSize': spec.fontSize,
    'color': spec.color.toARGB32(),
    'align': spec.align.name,
    'direction': spec.direction.name,
    'bold': spec.bold,
    'lineHeight': spec.lineHeight,
    'letterSpacing': spec.letterSpacing,
    'width': spec.width,
  };

  /// Renders all [specs] as pages of one native PDF: Skia then shares each
  /// font between the blocks, so the stamped document embeds it once.
  @override
  Future<void> prepare(List<TextSpec> specs, StampSession session) async {
    final todo = <String, TextSpec>{};
    for (final s in specs) {
      final k = _key(s);
      if (session.cache[k] is! _NativeBlock) todo[k] = s;
    }
    if (todo.isEmpty) return;
    final res = await _channel.invokeMapMethod<String, Object?>('renderTextPdfBatch', {
      'items': [for (final s in todo.values) _args(s)],
    });
    if (res == null) throw StateError('Native text engine returned nothing');
    // Hide the glyphs' broken Unicode mapping; draw() adds a text layer.
    final doc = PdfDocument(inputBytes: TextLayer.suppress(res['pdf'] as Uint8List));
    session.keepAlive(doc);
    final sizes = res['sizes'] as List;
    final pads = res['pads'] as List? ?? const [];
    final lines = NativeLine.pagesFrom(res['lines']);
    var i = 0;
    for (final k in todo.keys) {
      final size = sizes[i] as List;
      session.cache[k] = _NativeBlock(
        doc.pages[i].createTemplate(),
        Size((size[0] as num).toDouble(), (size[1] as num).toDouble()),
        i < lines.length ? lines[i] : const [],
        i < pads.length ? (pads[i] as num).toDouble() : 0,
      );
      i++;
    }
  }

  Future<_NativeBlock> _render(TextSpec spec, StampSession session) async {
    final key = _key(spec);
    final cached = session.cache[key];
    if (cached is _NativeBlock) return cached;

    final res = await _channel.invokeMapMethod<String, Object?>('renderTextPdf', _args(spec));
    if (res == null) throw StateError('Native text engine returned nothing');
    final doc = PdfDocument(inputBytes: TextLayer.suppress(res['pdf'] as Uint8List));
    session.keepAlive(doc);
    final block = _NativeBlock(
      doc.pages[0].createTemplate(),
      Size((res['width'] as num).toDouble(), (res['height'] as num).toDouble()),
      NativeLine.listFrom(res['lines']),
      (res['pad'] as num?)?.toDouble() ?? 0,
    );
    session.cache[key] = block;
    return block;
  }

  @override
  Future<Size> measure(TextSpec spec, StampSession session) async => (await _render(spec, session)).size;

  @override
  Future<Size> draw(PdfGraphics graphics, TextSpec spec, Offset topLeft, StampSession session) async {
    final block = await _render(spec, session);
    // Android's PDF output leaves black text without a colour of its own,
    // so the template would take the last fill colour used on the page
    // (a shaded table cell, say). Set black first with a speck outside the
    // page, which still sets the fill colour but never shows.
    graphics.drawRectangle(brush: PdfSolidBrush(PdfColor(0, 0, 0)), bounds: const Rect.fromLTWH(-40, -40, 1, 1));
    // The template has a margin around the layout box for glyph parts that
    // reach past the font's ascent or descent.
    final p = block.pad;
    graphics.drawPdfTemplate(
      block.template,
      topLeft - Offset(p, p),
      Size(block.size.width + 2 * p, block.size.height + 2 * p),
    );
    // Invisible, correctly ordered text over the lines: copy/search/export.
    TextLayer.draw(graphics, block.lines, topLeft, session);
    return block.size;
  }
}

class _NativeBlock {
  _NativeBlock(this.template, this.size, this.lines, this.pad);
  final PdfTemplate template;

  /// The layout box, without [pad].
  final Size size;
  final List<NativeLine> lines;
  final double pad;
}
