import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import '../arabic/arabic_text_service.dart';
import '../arabic/text_engine.dart';
import '../arabic/text_spec.dart';
import '../fonts/font_manager.dart';
import '../pdf/pdf_stamp_service.dart';
import 'slide_model.dart';

/// Exports a deck to PDF, one page per slide at the slide's size. Text goes
/// through the Arabic text engine so it stays copyable and searchable.
class SlidePdf {
  SlidePdf._();

  static sf.PdfColor _c(Color c) => sf.PdfColor((c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round());

  /// [slides] limits the export to those slide indexes.
  static Future<Uint8List> render(Deck d, {List<int>? slides}) async {
    final engine = await ArabicTextService.instance.engine();
    final pdf = sf.PdfDocument();
    final session = StampSession();
    final images = <String, sf.PdfBitmap?>{};
    Future<sf.PdfBitmap?> bitmap(String? path) async {
      if (path == null) return null;
      if (images.containsKey(path)) return images[path];
      sf.PdfBitmap? b;
      try {
        b = sf.PdfBitmap(await PdfStampService.imageBytesForPdf(await File(path).readAsBytes()));
      } catch (_) {
        b = null;
      }
      return images[path] = b;
    }

    try {
      final section = pdf.sections!.add();
      section.pageSettings
        ..margins.all = 0
        ..size = d.size
        ..orientation = d.width > d.height ? sf.PdfPageOrientation.landscape : sf.PdfPageOrientation.portrait;
      for (final i in slides ?? [for (var i = 0; i < d.slides.length; i++) i]) {
        final s = d.slides[i];
        final g = section.pages.add().graphics;
        await _background(g, d, s, bitmap);
        for (final e in s.elements) {
          await _element(g, d, e, engine, session, bitmap);
        }
      }
      if (pdf.pages.count == 0) pdf.pages.add();
      return Uint8List.fromList(await pdf.save());
    } finally {
      pdf.dispose();
      session.dispose();
    }
  }

  static Future<void> _background(
    sf.PdfGraphics g,
    Deck d,
    Slide s,
    Future<sf.PdfBitmap?> Function(String?) bitmap,
  ) async {
    final page = Offset.zero & d.size;
    final bg = s.background.resolve(d.theme);
    switch (bg.kind) {
      case BgKind.gradient:
        gradient(g, page, bg.c1, bg.c2, bg.angle);
      case BgKind.image:
        final b = await bitmap(bg.image);
        g.drawRectangle(brush: sf.PdfSolidBrush(_c(bg.c1)), bounds: page);
        if (b != null) {
          final st = g.save();
          g.setClip(bounds: page);
          g.drawImage(b, coverRect(Size(b.width.toDouble(), b.height.toDouble()), page));
          g.restore(st);
        }
        if (bg.dim > 0) {
          final st = g.save();
          g.setTransparency(bg.dim.clamp(0.0, 0.9));
          g.drawRectangle(brush: sf.PdfSolidBrush(sf.PdfColor(0, 0, 0)), bounds: page);
          g.restore(st);
        }
      case BgKind.solid || BgKind.theme:
        g.drawRectangle(brush: sf.PdfSolidBrush(_c(bg.c1)), bounds: page);
    }
  }

  /// [src] scaled to cover [box], centred.
  static Rect coverRect(Size src, Rect box) {
    if (src.isEmpty) return box;
    final k = math.max(box.width / src.width, box.height / src.height);
    final w = src.width * k, h = src.height * k;
    return Rect.fromCenter(center: box.center, width: w, height: h);
  }

  /// How many bands a gradient from [a] to [b] over [span] points needs:
  /// one per 8-bit level of the channel that changes most, the finest an
  /// 8-bit colour can step, but no band narrower than a quarter point.
  static int gradientBands(Color a, Color b, double span) {
    int ch(double v) => (v * 255).round();
    final delta = [
      (ch(a.r) - ch(b.r)).abs(),
      (ch(a.g) - ch(b.g)).abs(),
      (ch(a.b) - ch(b.b)).abs(),
      (ch(a.a) - ch(b.a)).abs(),
    ].reduce(math.max);
    return math.max(2, math.min(delta + 1, (span / 0.25).floor()));
  }

  /// A linear gradient as thin overlapping bands ([angle] in degrees, 0 =
  /// left to right, 90 = top to bottom).
  static void gradient(sf.PdfGraphics g, Rect box, Color a, Color b, double angle) {
    final st = g.save();
    g.setClip(bounds: box);
    final c = box.center;
    g.translateTransform(c.dx, c.dy);
    g.rotateTransform(angle);
    // Along the rotated x axis the box spans this much.
    final rad = angle * math.pi / 180;
    final span = (box.width * math.cos(rad)).abs() + (box.height * math.sin(rad)).abs();
    final across = (box.width * math.sin(rad)).abs() + (box.height * math.cos(rad)).abs() + 4;
    final bands = gradientBands(a, b, span);
    final step = span / bands;
    for (var i = 0; i < bands; i++) {
      final t = bands == 1 ? 0.0 : i / (bands - 1);
      final col = Color.lerp(a, b, t)!;
      g.drawRectangle(
        brush: sf.PdfSolidBrush(_c(col)),
        bounds: Rect.fromLTWH(-span / 2 + i * step, -across / 2, step + 0.6, across),
      );
    }
    g.restore(st);
  }

  static Future<void> _element(
    sf.PdfGraphics g,
    Deck d,
    SlideEl e,
    TextEngine engine,
    StampSession session,
    Future<sf.PdfBitmap?> Function(String?) bitmap,
  ) async {
    final t = d.theme;
    final st = g.save();
    if (e.rotation != 0) {
      final c = e.frame.center;
      g.translateTransform(c.dx, c.dy);
      g.rotateTransform(e.rotation);
      g.translateTransform(-c.dx, -c.dy);
    }
    if (e.opacity < 1) g.setTransparency(e.opacity.clamp(0.02, 1.0));
    final r = e.frame;
    final fill = e.fill?.resolve(t);
    final strokeCol = e.stroke?.resolve(t);
    final pen = strokeCol != null && e.strokeWidth > 0 && strokeCol.a > 0
        ? (sf.PdfPen(_c(strokeCol), width: e.strokeWidth)..lineJoin = sf.PdfLineJoin.round)
        : null;
    final brush = fill != null && fill.a > 0 ? sf.PdfSolidBrush(_c(fill)) : null;

    switch (e.kind) {
      case ElKind.image:
        final b = await bitmap(e.imagePath);
        if (b != null) g.drawImage(b, r);
        if (pen != null) g.drawRectangle(pen: pen, bounds: r);
      case ElKind.shape when e.isLinear:
        final col = strokeCol ?? e.color.resolve(t);
        final w = math.max(0.5, e.strokeWidth == 0 ? 2.0 : e.strokeWidth);
        final p = sf.PdfPen(_c(col), width: w)..lineCap = sf.PdfLineCap.round;
        final (a, b) = e.lineEnds;
        if (e.shape == ShapeType.arrow) {
          final (h1, h2, base) = arrowHead(a, b, w);
          g.drawLine(p, a, base);
          g.drawPolygon([b, h1, h2], brush: sf.PdfSolidBrush(_c(col)));
        } else {
          g.drawLine(p, a, b);
        }
      case ElKind.shape || ElKind.text:
        if (brush != null || pen != null) {
          switch (e.kind == ElKind.text ? ShapeType.rect : e.shape) {
            case ShapeType.ellipse:
              g.drawEllipse(r, pen: pen, brush: brush);
            case ShapeType.rect:
              g.drawRectangle(pen: pen, brush: brush, bounds: r);
            case final shape:
              g.drawPath(shapePath(shape, r), pen: pen, brush: brush);
          }
        }
    }
    g.restore(st);

    if (!e.hasText || e.printedText.trim().isEmpty) return;
    final spec = textSpec(e, t);
    final size = await engine.measure(spec, session);
    final inner = r.deflate(SlideEl.inset);
    final y = switch (e.vAlign) {
      VAlign.top => inner.top,
      VAlign.middle => inner.center.dy - size.height / 2,
      VAlign.bottom => inner.bottom - size.height,
    };
    final ts = g.save();
    if (e.rotation != 0) {
      final c = e.frame.center;
      g.translateTransform(c.dx, c.dy);
      g.rotateTransform(e.rotation);
      g.translateTransform(-c.dx, -c.dy);
    }
    if (e.opacity < 1) g.setTransparency(e.opacity.clamp(0.02, 1.0));
    await engine.draw(g, spec, Offset(inner.left, y), session);
    g.restore(ts);
  }

  static TextSpec textSpec(SlideEl e, DeckTheme t) {
    final fm = FontManager.instance;
    final (path, synth) = fm.resolvePath(fm.byId(e.fontFor(t)), e.bold);
    return TextSpec(
      text: e.printedText,
      fontPath: path,
      fontSize: e.fontSize,
      bold: synth,
      color: e.color.resolve(t),
      align: e.align,
      direction: e.dir,
      lineHeight: e.lineHeight,
      width: math.max(4, e.frame.width - 2 * SlideEl.inset),
    );
  }

  /// Head corners and the point where the shaft should stop.
  static (Offset, Offset, Offset) arrowHead(Offset a, Offset b, double width) {
    final d = b - a;
    final len = d.distance;
    if (len == 0) return (b, b, b);
    final u = d / len;
    final n = Offset(-u.dy, u.dx);
    final size = math.min(math.max(9.0, width * 4), len * 0.6);
    final base = b - u * size;
    return (base + n * size * 0.5, base - n * size * 0.5, b - u * size * 0.6);
  }

  /// Outline of a closed shape type in [r].
  static List<Offset> polygon(ShapeType s, Rect r) => switch (s) {
    ShapeType.triangle => [r.topCenter, r.bottomRight, r.bottomLeft],
    ShapeType.diamond => [r.topCenter, r.centerRight, r.bottomCenter, r.centerLeft],
    _ => [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft],
  };

  /// Corner radius of a rounded rectangle (PowerPoint's default).
  static double cornerRadius(Rect r) => math.min(r.width, r.height) * 0.1667;

  static sf.PdfPath shapePath(ShapeType s, Rect r) {
    final path = sf.PdfPath();
    if (s == ShapeType.roundRect) {
      final k = cornerRadius(r);
      const c = 0.5523;
      path.startFigure();
      path.addLine(Offset(r.left + k, r.top), Offset(r.right - k, r.top));
      path.addBezier(
        Offset(r.right - k, r.top),
        Offset(r.right - k + k * c, r.top),
        Offset(r.right, r.top + k - k * c),
        Offset(r.right, r.top + k),
      );
      path.addLine(Offset(r.right, r.top + k), Offset(r.right, r.bottom - k));
      path.addBezier(
        Offset(r.right, r.bottom - k),
        Offset(r.right, r.bottom - k + k * c),
        Offset(r.right - k + k * c, r.bottom),
        Offset(r.right - k, r.bottom),
      );
      path.addLine(Offset(r.right - k, r.bottom), Offset(r.left + k, r.bottom));
      path.addBezier(
        Offset(r.left + k, r.bottom),
        Offset(r.left + k - k * c, r.bottom),
        Offset(r.left, r.bottom - k + k * c),
        Offset(r.left, r.bottom - k),
      );
      path.addLine(Offset(r.left, r.bottom - k), Offset(r.left, r.top + k));
      path.addBezier(
        Offset(r.left, r.top + k),
        Offset(r.left, r.top + k - k * c),
        Offset(r.left + k - k * c, r.top),
        Offset(r.left + k, r.top),
      );
      path.closeFigure();
      return path;
    }
    path.addPolygon(polygon(s, r));
    return path;
  }
}
