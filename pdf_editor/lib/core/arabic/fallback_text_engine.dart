import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../fonts/font_name_reader.dart';
import 'bidi.dart';
import 'text_engine.dart';
import 'text_spec.dart';

/// Pure-Dart engine used when the native engine is unavailable (tests,
/// non-Android platforms) or when the user selects it.
///
/// It relies on Syncfusion's built-in Arabic shaper (contextual forms +
/// lam-alef ligatures) and BiDi reordering with the TrueType font embedded.
/// Letters connect correctly, but mark (harakat) positioning is simpler than
/// HarfBuzz, so the native engine is preferred for vocalised text.
class FallbackTextEngine implements TextEngine {
  FallbackTextEngine({this.fallbackFontPath});

  /// Font with broad Arabic + Latin coverage used when the requested font
  /// lacks glyphs for the text (this engine cannot switch fonts mid-line).
  String? fallbackFontPath;

  static final Map<String, Set<int>> _coverage = {};

  /// Returns [path] if it covers every visible character of [text],
  /// otherwise the fallback font.
  String _fontFor(String path, String text) {
    final fallback = fallbackFontPath;
    if (fallback == null || fallback == path) return path;
    final cov = _coverage.putIfAbsent(path, () => FontNameReader.coverage(File(path).readAsBytesSync()));
    if (cov.isEmpty) return path;
    for (final r in text.runes) {
      if (r <= 0x20 || (r >= 0x200B && r <= 0x200F) || (r >= 0x202A && r <= 0x202E)) continue;
      if (!cov.contains(r)) return fallback;
    }
    return path;
  }

  @override
  String get id => 'compat';

  @override
  Future<bool> isAvailable() async => true;

  PdfFont _font(TextSpec spec, StampSession session) {
    final path = _fontFor(spec.fontPath, spec.text);
    final key = 'f|$path|${spec.fontSize}|${spec.bold}';
    final cached = session.cache[key];
    if (cached is PdfFont) return cached;
    final bytes = File(path).readAsBytesSync();
    final font = PdfTrueTypeFont(bytes, spec.fontSize, style: spec.bold ? PdfFontStyle.bold : PdfFontStyle.regular);
    session.cache[key] = font;
    return font;
  }

  PdfStringFormat _format(TextSpec spec) {
    final rtl = Bidi.resolve(spec.direction, spec.text) == TextDir.rtl;
    // Syncfusion aligns in visual terms: map start/end through the direction.
    final PdfTextAlignment alignment;
    switch (spec.align) {
      case TextAlignX.center:
        alignment = PdfTextAlignment.center;
      case TextAlignX.start:
        alignment = rtl ? PdfTextAlignment.right : PdfTextAlignment.left;
      case TextAlignX.end:
        alignment = rtl ? PdfTextAlignment.left : PdfTextAlignment.right;
    }
    return PdfStringFormat(
      textDirection: rtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
      alignment: alignment,
      lineSpacing: spec.fontSize * (spec.lineHeight - 1).clamp(0, 3),
      characterSpacing: spec.letterSpacing * spec.fontSize,
    );
  }

  @override
  Future<void> prepare(List<TextSpec> specs, StampSession session) async {}

  @override
  Future<Size> measure(TextSpec spec, StampSession session) async {
    final font = _font(spec, session);
    final format = _format(spec);
    if (spec.width == null) {
      var w = 0.0;
      var h = 0.0;
      for (final line in spec.text.split('\n')) {
        final s = font.measureString(line.isEmpty ? ' ' : line, format: format);
        w = math.max(w, s.width);
        h += s.height;
      }
      return Size(w + 1, h);
    }
    final s = font.measureString(spec.text, layoutArea: Size(spec.width!, 0), format: format);
    return Size(spec.width!, s.height);
  }

  @override
  Future<Size> draw(PdfGraphics graphics, TextSpec spec, Offset topLeft, StampSession session) async {
    final size = await measure(spec, session);
    final font = _font(spec, session);
    final c = spec.color;
    final brush = PdfSolidBrush(
      PdfColor((c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round(), (c.a * 255).round()),
    );
    graphics.drawString(
      spec.text,
      font,
      brush: brush,
      bounds: Rect.fromLTWH(topLeft.dx, topLeft.dy, size.width, size.height + spec.fontSize),
      format: _format(spec),
    );
    return size;
  }
}
