import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import '../arabic/arabic_text_service.dart';
import '../arabic/text_engine.dart';
import '../arabic/text_spec.dart';
import '../fonts/font_manager.dart';
import '../utils/format.dart';
import 'overlay_items.dart';
import 'page_geometry.dart';
import 'pdf_input.dart';
import 'pdf_render_service.dart';

enum StampPosition { topLeft, topCenter, topRight, center, bottomLeft, bottomCenter, bottomRight, tiled }

class PageNumberOptions {
  const PageNumberOptions({
    this.position = StampPosition.bottomCenter,
    this.fontId = FontManager.defaultFontId,
    this.fontSize = 11,
    this.color = const Color(0xFF333333),
    this.pattern = '{n}',
    this.startAt = 1,
    this.arabicDigits = false,
    this.margin = 24,
    this.skipFirst = false,
  });

  final StampPosition position;
  final String fontId;
  final double fontSize;
  final Color color;

  /// `{n}` = page number, `{total}` = page count.
  final String pattern;
  final int startAt;
  final bool arabicDigits;
  final double margin;
  final bool skipFirst;
}

class WatermarkOptions {
  const WatermarkOptions({
    this.text,
    this.imageBytes,
    this.fontId = FontManager.defaultFontId,
    this.fontSize = 48,
    this.color = const Color(0xFFD32F2F),
    this.opacity = 0.25,
    this.rotation = -45,
    this.position = StampPosition.center,
    this.imageScale = 0.5,
  });

  final String? text;
  final Uint8List? imageBytes;
  final String fontId;
  final double fontSize;
  final Color color;
  final double opacity;

  /// Degrees, clockwise.
  final double rotation;
  final StampPosition position;

  /// Image width as a fraction of the page width.
  final double imageScale;
}

enum ImagePageSize { fit, a4, letter }

/// Writes content into PDFs with Syncfusion's PDF library, using the Arabic
/// text engine for every piece of text so shaping and embedding are correct.
class PdfStampService {
  static sf.PdfDocument load(PdfInput input) {
    final bytes = File(input.path).readAsBytesSync();
    final sf.PdfDocument doc;
    try {
      doc = sf.PdfDocument(inputBytes: bytes, password: input.password);
    } catch (e) {
      // Syncfusion reports both cases as ArgumentError / RangeError.
      if ('$e'.toLowerCase().contains('password') || '$e'.toLowerCase().contains('encrypt')) {
        throw const PdfPasswordRequiredException();
      }
      throw DamagedPdfException('$e');
    }
    // Rewrite the whole file instead of appending an incremental update.
    doc.fileStructure.incrementalUpdate = false;
    return doc;
  }

  static TextSpec _spec(
    String text,
    String fontId,
    double size,
    Color color, {
    TextAlignX align = TextAlignX.start,
    TextDir dir = TextDir.auto,
    bool bold = false,
    double? width,
  }) {
    final fm = FontManager.instance;
    final (path, synthBold) = fm.resolvePath(fm.byId(fontId), bold);
    return TextSpec(
      text: text,
      fontPath: path,
      fontSize: size,
      color: color,
      align: align,
      direction: dir,
      bold: synthBold,
      width: width,
    );
  }

  /// Saves [doc] removing the original password protection only if asked.
  static Uint8List _save(sf.PdfDocument doc) => Uint8List.fromList(doc.saveSync());

  // ---------------------------------------------------------------- editor

  /// Flattens editor [items] (already in paint order, hidden layers
  /// removed) into the document and returns the new bytes. [opacity] gives
  /// the opacity of each item's layer (missing = 1).
  static Future<Uint8List> applyOverlays(
    PdfInput input,
    List<OverlayItem> items, {
    Map<String, double> opacity = const {},
    Map<String, LayerBlend> blend = const {},
  }) async {
    final doc = load(input);
    final session = StampSession();
    final engine = await ArabicTextService.instance.engine();
    try {
      await engine.prepare([
        for (final t in items.whereType<TextItem>())
          if (t.text.trim().isNotEmpty) ...[
            _textItemSpec(t),
            if (t.shadowColor != null) _textItemSpec(t, color: t.shadowColor),
          ],
      ], session);
      final byPage = <int, List<OverlayItem>>{};
      for (final i in items) {
        byPage.putIfAbsent(i.page, () => []).add(i);
      }
      for (final entry in byPage.entries) {
        if (entry.key < 1 || entry.key > doc.pages.count) continue;
        final page = doc.pages[entry.key - 1];
        final geo = PageGeometry(page);
        for (final item in entry.value) {
          await _drawItem(
            geo,
            item,
            engine,
            session,
            (opacity[item.layerId] ?? 1).clamp(0.0, 1.0),
            blend[item.layerId] ?? LayerBlend.normal,
          );
        }
      }
      return _save(doc);
    } finally {
      doc.dispose();
      session.dispose();
    }
  }

  static sf.PdfPen _pen(Color c, double width, {bool round = true, bool dashed = false}) {
    final pen = sf.PdfPen(toPdfColor(c.withValues(alpha: 1)), width: width);
    if (round) {
      pen
        ..lineCap = sf.PdfLineCap.round
        ..lineJoin = sf.PdfLineJoin.round;
    }
    if (dashed) {
      pen
        ..dashStyle = sf.PdfDashStyle.custom
        ..dashPattern = [3, 2.5];
    }
    return pen;
  }

  static Future<void> _drawItem(
    PageGeometry geo,
    OverlayItem item,
    TextEngine engine,
    StampSession session,
    double layerAlpha,
    LayerBlend layerBlend,
  ) async {
    final itemAlpha = layerAlpha * item.opacity.clamp(0.0, 1.0);
    if (itemAlpha <= 0) return;
    // The item's own blend mode wins; otherwise the layer's; otherwise the
    // tool's default (multiply for highlighters).
    final chosen = item.blend != LayerBlend.normal ? item.blend : layerBlend;
    void alpha(sf.PdfGraphics g, double a, {sf.PdfBlendMode mode = sf.PdfBlendMode.normal}) {
      final v = (a * itemAlpha).clamp(0.0, 1.0);
      final m = chosen != LayerBlend.normal ? pdfBlend(chosen) : mode;
      if (v < 1 || m != sf.PdfBlendMode.normal) g.setTransparency(v, mode: m);
    }

    // Rotated items are drawn in a frame turned around their center.
    Future<void> draw(Future<void> Function(sf.PdfGraphics g) body) => geo.drawInDisplaySpace((g) async {
      if (item.rotatable && item.rotation != 0) {
        final c = item.bounds.center;
        final st = g.save();
        g.translateTransform(c.dx, c.dy);
        g.rotateTransform(item.rotation);
        g.translateTransform(-c.dx, -c.dy);
        await body(g);
        g.restore(st);
      } else {
        await body(g);
      }
    });

    switch (item) {
      case TextItem t:
        if (t.text.trim().isEmpty) return;
        final spec = _textItemSpec(t);
        await draw((g) async {
          final st = g.save();
          alpha(g, t.color.a);
          if (t.shadowColor != null && t.shadowColor!.a > 0) {
            final shadow = g.save();
            alpha(g, t.shadowColor!.a * t.color.a);
            await engine.draw(g, _textItemSpec(t, color: t.shadowColor), t.position + t.shadowOffset, session);
            g.restore(shadow);
            alpha(g, t.color.a);
          }
          await engine.draw(g, spec, t.position, session);
          g.restore(st);
        });
      case MarkupItem m:
        await draw((g) async {
          final color = toPdfColor(m.color.withValues(alpha: 1));
          switch (m.kind) {
            case MarkupKind.highlight:
              alpha(g, m.color.a.clamp(0.15, 0.6), mode: sf.PdfBlendMode.multiply);
              g.drawRectangle(brush: sf.PdfSolidBrush(color), bounds: m.rect);
            case MarkupKind.underline:
              alpha(g, m.color.a);
              g.drawLine(_pen(m.color, math.max(1.0, m.rect.height * 0.08)), m.rect.bottomLeft, m.rect.bottomRight);
            case MarkupKind.strike:
              alpha(g, m.color.a);
              final y = m.rect.center.dy;
              g.drawLine(
                _pen(m.color, math.max(1.0, m.rect.height * 0.08)),
                Offset(m.rect.left, y),
                Offset(m.rect.right, y),
              );
          }
        });
      case InkItem ink:
        if (ink.points.length < 2) return;
        await draw((g) async {
          if (ink.marker) {
            alpha(g, ink.color.a, mode: sf.PdfBlendMode.multiply);
          } else {
            alpha(g, ink.color.a);
          }
          if (ink.pressures != null) {
            // Pressure strokes: the variable-width outline, filled once.
            final path = sf.PdfPath(fillMode: sf.PdfFillMode.winding);
            path.addPolygon(ink.pressureOutline());
            g.drawPath(path, brush: sf.PdfSolidBrush(toPdfColor(ink.color.withValues(alpha: 1))));
            return;
          }
          final pen = _pen(ink.color, ink.width, round: !ink.marker);
          if (ink.marker) pen.lineJoin = sf.PdfLineJoin.round;
          final path = sf.PdfPath();
          for (var i = 1; i < ink.points.length; i++) {
            path.addLine(ink.points[i - 1], ink.points[i]);
          }
          g.drawPath(path, pen: pen);
        });
      case ShapeItem s:
        await draw((g) async {
          final r = s.rect;
          if (s.fillColor != null && !s.isLinear && s.fillColor!.a > 0) {
            final st = g.save();
            alpha(g, s.fillColor!.a);
            final brush = sf.PdfSolidBrush(toPdfColor(s.fillColor!.withValues(alpha: 1)));
            if (s.shape == ShapeKind.ellipse) {
              g.drawEllipse(r, brush: brush);
            } else {
              g.drawRectangle(bounds: r, brush: brush);
            }
            g.restore(st);
          }
          if (s.strokeWidth <= 0 || s.strokeColor.a == 0) return;
          alpha(g, s.strokeColor.a);
          final pen = _pen(s.strokeColor, s.strokeWidth, dashed: s.dashed, round: !s.dashed);
          switch (s.shape) {
            case ShapeKind.rectangle:
              g.drawRectangle(bounds: r, pen: pen);
            case ShapeKind.ellipse:
              g.drawEllipse(r, pen: pen);
            case ShapeKind.line:
              g.drawLine(pen, s.start, s.end);
            case ShapeKind.arrow:
              final (a, b) = s.arrowHead();
              final d = s.end - s.start;
              final len = d.distance;
              // Stop the shaft inside the head so the tip stays sharp.
              final shaftEnd = len == 0 ? s.end : s.end - d / len * math.min(s.arrowHeadSize * 0.5, len * 0.3);
              g.drawLine(pen, s.start, shaftEnd);
              g.drawPolygon([s.end, a, b], brush: sf.PdfSolidBrush(toPdfColor(s.strokeColor.withValues(alpha: 1))));
          }
        });
      case ImageItem im:
        final bytes = await _imageBytesForPdf(await File(im.imagePath).readAsBytes());
        await draw((g) async {
          alpha(g, 1);
          g.drawImage(sf.PdfBitmap(bytes), im.rect);
        });
      case NoteItem n:
        // Notes become real PDF comments (sticky notes) readable in any viewer.
        final r = geo.rectToUnrotated(n.bounds);
        geo.page.annotations.add(
          sf.PdfPopupAnnotation(
            r,
            n.text,
            color: toPdfColor(n.color),
            icon: sf.PdfPopupIcon.note,
            author: 'Arabic PDF Editor',
          ),
        );
    }
  }

  static TextSpec _textItemSpec(TextItem t, {Color? color}) {
    final base = _spec(
      t.text,
      t.fontId,
      t.fontSize,
      (color ?? t.color).withValues(alpha: 1),
      align: t.align,
      dir: t.direction,
      bold: t.bold,
      width: t.width,
    );
    return TextSpec(
      text: base.text,
      fontPath: base.fontPath,
      fontSize: base.fontSize,
      color: base.color,
      align: base.align,
      direction: base.direction,
      bold: base.bold,
      lineHeight: t.lineHeight,
      letterSpacing: t.letterSpacing,
      width: base.width,
    );
  }

  static sf.PdfBlendMode pdfBlend(LayerBlend b) => switch (b) {
    LayerBlend.normal => sf.PdfBlendMode.normal,
    LayerBlend.multiply => sf.PdfBlendMode.multiply,
    LayerBlend.screen => sf.PdfBlendMode.screen,
    LayerBlend.overlay => sf.PdfBlendMode.overlay,
    LayerBlend.darken => sf.PdfBlendMode.darken,
    LayerBlend.lighten => sf.PdfBlendMode.lighten,
    LayerBlend.colorDodge => sf.PdfBlendMode.colorDodge,
    LayerBlend.colorBurn => sf.PdfBlendMode.colorBurn,
    LayerBlend.hardLight => sf.PdfBlendMode.hardLight,
    LayerBlend.softLight => sf.PdfBlendMode.softLight,
    LayerBlend.difference => sf.PdfBlendMode.difference,
    LayerBlend.exclusion => sf.PdfBlendMode.exclusion,
  };

  /// Image bytes PdfBitmap can embed (JPEG or PNG).
  static Future<Uint8List> imageBytesForPdf(Uint8List bytes) => _imageBytesForPdf(bytes);

  /// PdfBitmap supports JPEG and PNG; anything else is converted to PNG.
  static Future<Uint8List> _imageBytesForPdf(Uint8List bytes) async {
    final isJpeg = bytes.length > 3 && bytes[0] == 0xFF && bytes[1] == 0xD8;
    final isPng = bytes.length > 8 && bytes[0] == 0x89 && bytes[1] == 0x50;
    if (isJpeg || isPng) return bytes;
    return compute(_convertToPng, bytes);
  }

  // ---------------------------------------------------------- page numbers

  static Future<Uint8List> addPageNumbers(PdfInput input, PageNumberOptions o) async {
    final doc = load(input);
    final session = StampSession();
    final engine = await ArabicTextService.instance.engine();
    try {
      final total = doc.pages.count;
      final specs = <int, TextSpec>{};
      for (var i = 0; i < total; i++) {
        if (o.skipFirst && i == 0) continue;
        final number = o.startAt + i - (o.skipFirst ? 1 : 0);
        var label = o.pattern.replaceAll('{n}', '$number').replaceAll('{total}', '${total - (o.skipFirst ? 1 : 0)}');
        if (o.arabicDigits) label = toArabicIndicDigits(label);
        specs[i] = _spec(label, o.fontId, o.fontSize, o.color);
      }
      await engine.prepare(specs.values.toList(), session);
      for (final MapEntry(key: i, value: spec) in specs.entries) {
        final geo = PageGeometry(doc.pages[i]);
        final size = await engine.measure(spec, session);
        final pos = _place(o.position, geo.displaySize, size, o.margin);
        await geo.drawInDisplaySpace((g) => engine.draw(g, spec, pos, session));
      }
      return _save(doc);
    } finally {
      doc.dispose();
      session.dispose();
    }
  }

  static Offset _place(StampPosition pos, Size page, Size box, double margin) {
    final left = margin;
    final cx = (page.width - box.width) / 2;
    final right = page.width - margin - box.width;
    final top = margin;
    final cy = (page.height - box.height) / 2;
    final bottom = page.height - margin - box.height;
    return switch (pos) {
      StampPosition.topLeft => Offset(left, top),
      StampPosition.topCenter => Offset(cx, top),
      StampPosition.topRight => Offset(right, top),
      StampPosition.center || StampPosition.tiled => Offset(cx, cy),
      StampPosition.bottomLeft => Offset(left, bottom),
      StampPosition.bottomCenter => Offset(cx, bottom),
      StampPosition.bottomRight => Offset(right, bottom),
    };
  }

  // -------------------------------------------------------------- watermark

  static Future<Uint8List> addWatermark(PdfInput input, WatermarkOptions o) async {
    final doc = load(input);
    final session = StampSession();
    final engine = await ArabicTextService.instance.engine();
    try {
      sf.PdfBitmap? bitmap;
      if (o.imageBytes != null) bitmap = sf.PdfBitmap(await _imageBytesForPdf(o.imageBytes!));
      final spec = o.text == null || o.text!.trim().isEmpty
          ? null
          : _spec(o.text!, o.fontId, o.fontSize, o.color.withValues(alpha: 1), align: TextAlignX.center);
      for (var i = 0; i < doc.pages.count; i++) {
        final geo = PageGeometry(doc.pages[i]);
        final page = geo.displaySize;
        Size box;
        if (bitmap != null) {
          final w = page.width * o.imageScale;
          box = Size(w, w * bitmap.height / bitmap.width);
        } else if (spec != null) {
          box = await engine.measure(spec, session);
        } else {
          break;
        }
        final centers = <Offset>[];
        if (o.position == StampPosition.tiled) {
          final stepX = math.max(box.width * 1.6, 120.0);
          final stepY = math.max(box.height * 3.0, 120.0);
          var row = 0;
          for (var y = stepY / 2; y < page.height + stepY; y += stepY, row++) {
            for (var x = (row.isOdd ? stepX / 2 : 0.0); x < page.width + stepX; x += stepX) {
              centers.add(Offset(x, y));
            }
          }
        } else {
          final tl = _place(o.position, page, box, 36);
          centers.add(tl + Offset(box.width / 2, box.height / 2));
        }
        await geo.drawInDisplaySpace((g) async {
          for (final c in centers) {
            final st = g.save();
            g.setTransparency(o.opacity.clamp(0.02, 1.0));
            g.translateTransform(c.dx, c.dy);
            if (o.rotation != 0) g.rotateTransform(o.rotation);
            final tl = Offset(-box.width / 2, -box.height / 2);
            if (bitmap != null) {
              g.drawImage(bitmap, tl & box);
            } else {
              await engine.draw(g, spec!, tl, session);
            }
            g.restore(st);
          }
        });
      }
      return _save(doc);
    } finally {
      doc.dispose();
      session.dispose();
    }
  }

  // --------------------------------------------------------------- security

  static Uint8List protect(PdfInput input, String password) {
    final doc = load(input);
    try {
      doc.security.algorithm = sf.PdfEncryptionAlgorithm.aesx256Bit;
      doc.security.userPassword = password;
      doc.security.ownerPassword = password;
      return _save(doc);
    } finally {
      doc.dispose();
    }
  }

  // ------------------------------------------------------------ compression

  /// Re-compresses streams and rewrites the file with object streams.
  static Uint8List compressLossless(PdfInput input) {
    final doc = load(input);
    try {
      doc.compressionLevel = sf.PdfCompressionLevel.best;
      doc.fileStructure.incrementalUpdate = false;
      doc.fileStructure.crossReferenceType = sf.PdfCrossReferenceType.crossReferenceStream;
      return _save(doc);
    } finally {
      doc.dispose();
    }
  }

  /// Readable steps tried by [compressForUpload], best quality first. Even
  /// the last one keeps body text legible on screen and in print.
  static const uploadSteps = <(double, int)>[(150, 75), (130, 70), (110, 65), (96, 60)];

  /// "Assignment upload" preset for LMS portals (Blackboard, Moodle, ...):
  /// lossless first so text stays selectable (plagiarism checkers need it);
  /// only if that is still above [targetBytes] are pages rasterized, stepping
  /// down through [uploadSteps] until the file fits. Returns the smallest
  /// result and the DPI used (null = text kept).
  static Future<({Uint8List bytes, double? dpi})> compressForUpload(
    PdfInput input, {
    required int targetBytes,
    void Function(int, int)? onProgress,
  }) async {
    final lossless = compressLossless(input);
    if (lossless.length <= targetBytes) return (bytes: lossless, dpi: null);
    ({Uint8List bytes, double? dpi}) best = (bytes: lossless, dpi: null);
    for (final (dpi, quality) in uploadSteps) {
      final bytes = await compressStrong(input, dpi: dpi, quality: quality, onProgress: onProgress);
      if (bytes.length < best.bytes.length) best = (bytes: bytes, dpi: dpi);
      if (bytes.length <= targetBytes) break;
    }
    return best;
  }

  /// Rasterizes every page to JPEG at [dpi]/[quality]: much smaller for
  /// scans and photos, but text is no longer selectable.
  static Future<Uint8List> compressStrong(
    PdfInput input, {
    double dpi = 110,
    int quality = 60,
    void Function(int, int)? onProgress,
  }) async {
    final src = await PdfRenderService.open(input);
    final out = sf.PdfDocument();
    try {
      out.compressionLevel = sf.PdfCompressionLevel.best;
      for (var i = 0; i < src.pages.length; i++) {
        final page = src.pages[i];
        final rendered = await PdfRenderService.renderPage(page, dpi, maxPixels: 3000);
        if (rendered == null) {
          // Keep the page count and order intact even if one page can't be rasterised.
          _addBlankPage(out, Size(page.width, page.height));
          continue;
        }
        final jpg = await PdfRenderService.encodeJpegFromBgra(
          rendered.pixels,
          rendered.width,
          rendered.height,
          quality,
        );
        rendered.dispose();
        _addImagePage(out, jpg, Size(page.width, page.height), Size(page.width, page.height), 0);
        onProgress?.call(i + 1, src.pages.length);
      }
      return Uint8List.fromList(out.saveSync());
    } finally {
      out.dispose();
      await src.dispose();
    }
  }

  /// A one-page PDF of [pageSize] (points) filled with [image].
  static Uint8List imagePagePdf(Uint8List image, Size pageSize) {
    final doc = sf.PdfDocument();
    try {
      _addImagePage(doc, image, pageSize, pageSize, 0);
      return Uint8List.fromList(doc.saveSync());
    } finally {
      doc.dispose();
    }
  }

  static void _addBlankPage(sf.PdfDocument doc, Size pageSize) {
    final section = doc.sections!.add();
    section.pageSettings.size = pageSize;
    section.pageSettings.margins.all = 0;
    section.pageSettings.orientation = pageSize.width > pageSize.height
        ? sf.PdfPageOrientation.landscape
        : sf.PdfPageOrientation.portrait;
    section.pages.add();
  }

  static void _addImagePage(sf.PdfDocument doc, Uint8List imageBytes, Size pageSize, Size imageSize, double margin) {
    final section = doc.sections!.add();
    section.pageSettings.size = pageSize;
    section.pageSettings.margins.all = 0;
    section.pageSettings.orientation = pageSize.width > pageSize.height
        ? sf.PdfPageOrientation.landscape
        : sf.PdfPageOrientation.portrait;
    final page = section.pages.add();
    final avail = Size(pageSize.width - 2 * margin, pageSize.height - 2 * margin);
    final s = math.min(avail.width / imageSize.width, avail.height / imageSize.height);
    final w = imageSize.width * s, h = imageSize.height * s;
    page.graphics.drawImage(
      sf.PdfBitmap(imageBytes),
      Rect.fromLTWH((pageSize.width - w) / 2, (pageSize.height - h) / 2, w, h),
    );
  }

  // ---------------------------------------------------------- images → pdf

  static Future<Uint8List> imagesToPdf(
    List<Uint8List> images, {
    ImagePageSize pageSize = ImagePageSize.a4,
    double margin = 18,
  }) async {
    final doc = sf.PdfDocument();
    try {
      for (final raw in images) {
        final bytes = await _imageBytesForPdf(raw);
        final bmp = sf.PdfBitmap(bytes);
        final imageSize = Size(bmp.width.toDouble(), bmp.height.toDouble());
        final landscape = imageSize.width > imageSize.height;
        Size page;
        double m = margin;
        switch (pageSize) {
          case ImagePageSize.fit:
            // Longest side 842pt (A4 height) keeping the aspect ratio.
            final s = 842 / math.max(imageSize.width, imageSize.height);
            page = Size(imageSize.width * s, imageSize.height * s);
            m = 0;
          case ImagePageSize.a4:
            page = landscape ? const Size(842, 595) : const Size(595, 842);
          case ImagePageSize.letter:
            page = landscape ? const Size(792, 612) : const Size(612, 792);
        }
        _addImagePage(doc, bytes, page, imageSize, m);
      }
      return Uint8List.fromList(doc.saveSync());
    } finally {
      doc.dispose();
    }
  }
}

Uint8List _convertToPng(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('Unsupported image');
  return img.encodePng(decoded);
}
