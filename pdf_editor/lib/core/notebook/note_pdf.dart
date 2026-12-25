import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/painting.dart' show StrutStyle, TextStyle;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import '../pdf/pdf_dedupe.dart';
import '../arabic/arabic_text_service.dart';
import '../arabic/text_engine.dart';
import '../arabic/text_spec.dart';
import '../fonts/font_manager.dart';
import 'note_ink.dart';
import 'note_layout.dart';
import 'note_tags.dart';
import 'notebook_model.dart';
import 'paper.dart';

/// Called for every piece of text put on a sheet, with its box and the
/// height of its baseline (tests check placement).
typedef NoteDrawHook = void Function(int sheet, String text, Rect box, double baselineY);

/// A notebook page as PDF: one PDF page per sheet, at the paper's size in
/// points, with the paper drawn under the text.
class NotePdf {
  static Future<Uint8List> render(
    NotePage page, {
    Locale? locale,
    TextEngine? engine,
    NoteDrawHook? onDraw,
    void Function(int sheet, int paragraph, Rect box, bool todo)? onTag,
    void Function(int sheet, String id, List<Offset> points)? onStroke,
    void Function(int sheet, String id, Rect box)? onBox,
    Uint8List? Function(String file)? images,
    Uint8List? Function(String file)? pdfs,
  }) async {
    final fm = FontManager.instance;
    final font = fm.byId(page.fontId);
    final p = page.paper;
    final pages = NoteLayout.paginate(page, font.family, locale: locale);
    final eng = engine ?? await ArabicTextService.instance.engine();
    final ascent = _ascentRatio(font.family);
    final pdf = sf.PdfDocument();
    final session = StampSession();
    try {
      final section = pdf.sections!.add();
      final size = p.size;
      section.pageSettings
        ..margins.all = 0
        ..size = size
        ..orientation = size.width > size.height ? sf.PdfPageOrientation.landscape : sf.PdfPageOrientation.portrait;
      final content = NoteLayout.contentRect(p);
      final color = NoteLayout.textColor(p);
      final dir = page.rtl ? TextDir.rtl : TextDir.ltr;

      // Every text of the page, gathered by a first pass: the native engine
      // then renders them together, and the PDF embeds each font once
      // rather than once per line.
      final pending = <TextSpec>[];
      var gather = true;

      // Draws [text] on [slot] with its baseline where the editor has it;
      // a finished to-do's line is struck through.
      Future<void> put(
        sf.PdfGraphics? g,
        int sheet,
        int slot,
        String text,
        TextSpec base,
        double baseline, {
        bool struck = false,
      }) async {
        if (text.trim().isEmpty) return;
        final spec = TextSpec(
          text: text,
          fontPath: base.fontPath,
          fontSize: base.fontSize,
          bold: base.bold,
          color: base.color,
          align: TextAlignX.start,
          direction: dir,
        );
        if (gather || g == null) {
          pending.add(spec);
          return;
        }
        final m = await eng.measure(spec, session);
        final baselineY = NoteLayout.slotTop(p, slot) + baseline;
        final top = baselineY - ascent * m.height;
        final left = page.rtl ? content.right - m.width : content.left;
        await eng.draw(g, spec, Offset(left, top), session);
        if (struck) {
          final y = baselineY - spec.fontSize * 0.3;
          g.drawLine(
            sf.PdfPen(_c(base.color), width: spec.fontSize * 0.07),
            Offset(left, y),
            Offset(left + m.width, y),
          );
        }
        onDraw?.call(sheet, text, Rect.fromLTWH(left, top, m.width, m.height), baselineY);
      }

      final (bodyPath, bodySynth) = fm.resolvePath(font, false);
      final body = TextSpec(
        text: '',
        fontPath: bodyPath,
        fontSize: NoteLayout.fontSize(p),
        bold: bodySynth,
        color: color,
      );
      final done = page.doneTodos;
      final doneBody = TextSpec(
        text: '',
        fontPath: bodyPath,
        fontSize: body.fontSize,
        bold: bodySynth,
        color: TagGlyphs.doneText,
      );
      final drawing = page.drawing;
      final (boldPath, boldSynth) = fm.resolvePath(font, true);
      // Table cells: (box, cell, spec), laid out with the rest of the text.
      List<(Rect, TextSpec)> cells(NoteTable t) => [
        for (var r = 0; r < t.rows; r++)
          for (var c = 0; c < t.columns; c++)
            if (t.cells[r][c].trim().isNotEmpty)
              (
                t.cellRect(r, c, rtl: page.rtl),
                TextSpec(
                  text: t.cells[r][c],
                  fontPath: t.header && r == 0 ? boldPath : bodyPath,
                  fontSize: tableFontSize(p, t),
                  bold: t.header && r == 0 ? boldSynth : bodySynth,
                  color: color,
                  align: TextAlignX.start,
                  direction: dir,
                  width: math.max(4, t.rect.width / t.columns - 2 * tableCellPad),
                ),
              ),
      ];

      await _header(null, page, font.family, put);
      for (final sheet in pages.sheets) {
        for (final line in sheet) {
          await put(null, 0, 0, line.printed, done.contains(line.paragraph) ? doneBody : body, 0);
        }
      }
      for (final b in drawing.boxes) {
        if (b is NoteTable) pending.addAll(cells(b).map((c) => c.$2));
      }
      await eng.prepare(pending, session);
      gather = false;

      // What is drawn on the writing area, per sheet.
      final textInk = <int, List<(NoteStroke, List<Offset>)>>{};
      for (final st in drawing.strokesOn(NoteSurface.text)) {
        for (final (sheet, pts) in NoteLayout.splitBySheet(p, st.points)) {
          (textInk[sheet] ??= []).add((st, pts));
        }
      }
      final textBoxes = <int, List<(NoteBox, Rect)>>{};
      for (final b in drawing.boxesOn(NoteSurface.text)) {
        final (sheet, at) = NoteLayout.sheetOf(p, b.rect.center);
        (textBoxes[sheet] ??= []).add((b, b.rect.shift(at - b.rect.center)));
      }
      final sheetCount = textSheets(page, pages);

      final bitmaps = <String, sf.PdfBitmap?>{};
      sf.PdfBitmap? bitmap(String file) => bitmaps.putIfAbsent(file, () {
        final f = images?.call(file);
        if (f == null) return null;
        try {
          return sf.PdfBitmap(f);
        } catch (_) {
          return null;
        }
      });

      Future<void> drawBox(sf.PdfGraphics g, NoteBox b, Rect rect) async {
        final turned = b.rotation % 360 != 0;
        final at = turned ? rect.shift(-rect.center) : rect;
        if (turned) {
          g.save();
          g.translateTransform(rect.center.dx, rect.center.dy);
          g.rotateTransform(b.rotation);
        }
        switch (b) {
          case NoteImage():
            final bm = bitmap(b.file);
            if (bm != null) g.drawImage(bm, at);
          case NoteTable():
            final shift = at.topLeft - b.rect.topLeft;
            final pen = sf.PdfPen(_c(TableStyle.border), width: 0.8);
            if (b.header) {
              final h = at.height / b.rows;
              g.drawRectangle(
                brush: sf.PdfSolidBrush(_c(TableStyle.headerFill)),
                bounds: Rect.fromLTWH(at.left, at.top, at.width, h),
              );
            }
            for (var r = 0; r <= b.rows; r++) {
              final y = at.top + at.height * r / b.rows;
              g.drawLine(pen, Offset(at.left, y), Offset(at.right, y));
            }
            for (var c = 0; c <= b.columns; c++) {
              final x = at.left + at.width * c / b.columns;
              g.drawLine(pen, Offset(x, at.top), Offset(x, at.bottom));
            }
            for (final (cell, spec) in cells(b)) {
              final box = cell.shift(shift);
              final m = await eng.measure(spec, session);
              final left = page.rtl ? box.right - tableCellPad - m.width : box.left + tableCellPad;
              await eng.draw(g, spec, Offset(left, box.center.dy - m.height / 2), session);
            }
        }
        if (turned) g.restore();
      }

      final firstLines = pages.firstLines;
      var lineIndex = 0;
      for (var s = 0; s < sheetCount; s++) {
        final g = section.pages.add().graphics;
        drawPaper(g, p, page.rtl, pages.baseline);
        final ink = textInk[s] ?? const [];
        // Highlighter under the text, so it never covers a letter.
        for (final (st, pts) in ink) {
          if (!st.highlighter) continue;
          drawStroke(g, st, pts);
          onStroke?.call(s, st.id, pts);
        }
        if (s == 0) await _header(g, page, font.family, put);
        final first = s == 0 ? NoteLayout.headerLines : 0;
        for (final (i, line) in (s < pages.sheetCount ? pages.sheets[s] : const <NoteLine>[]).indexed) {
          final struck = done.contains(line.paragraph);
          await put(g, s, first + i, line.printed, struck ? doneBody : body, pages.baseline, struck: struck);
          // Tags: vector icons in the margin, beside the paragraph's first
          // line; no text, so the PDF's text layer is just the notes.
          if (firstLines[line.paragraph] == lineIndex) {
            final tag = NoteTags.at(page.tags, line.paragraph);
            if (tag != null) {
              for (final (box, todo) in TagGlyphs.boxes(p, tag, first + i, pages.baseline, page.rtl)) {
                drawShapes(g, TagGlyphs.shapes(tag, todo, box));
                onTag?.call(s, line.paragraph, box, todo);
              }
            }
          }
          lineIndex++;
        }
        for (final (b, rect) in textBoxes[s] ?? const <(NoteBox, Rect)>[]) {
          await drawBox(g, b, rect);
          onBox?.call(s, b.id, rect);
        }
        for (final (st, pts) in ink) {
          if (st.highlighter) continue;
          drawStroke(g, st, pts);
          onStroke?.call(s, st.id, pts);
        }
      }

      // Inserted PDFs: each page at its own size, as it was (its text stays
      // text), with what was written on it on top.
      var sheet = sheetCount;
      for (final a in drawing.attachments) {
        final bytes = pdfs?.call(a.file);
        sf.PdfDocument? src;
        if (bytes != null) {
          try {
            src = sf.PdfDocument(inputBytes: bytes);
            session.keepAlive(src);
          } catch (_) {
            src = null;
          }
        }
        for (var i = 0; i < a.pages.length; i++, sheet++) {
          final size = a.pages[i];
          final sec = pdf.sections!.add();
          sec.pageSettings
            ..margins.all = 0
            ..size = size
            ..orientation = size.width > size.height ? sf.PdfPageOrientation.landscape : sf.PdfPageOrientation.portrait;
          final g = sec.pages.add().graphics;
          if (src != null && i < src.pages.count) _drawSourcePage(g, src.pages[i], size);
          final surface = NoteSurface.pdf(a.id, i);
          // Marker ink multiplies with the page under it, like a real one.
          for (final st in drawing.strokesOn(surface)) {
            if (!st.highlighter) continue;
            drawStroke(g, st, st.points, multiply: true);
            onStroke?.call(sheet, st.id, st.points);
          }
          for (final b in drawing.boxesOn(surface)) {
            await drawBox(g, b, b.rect);
            onBox?.call(sheet, b.id, b.rect);
          }
          for (final st in drawing.strokesOn(surface)) {
            if (st.highlighter) continue;
            drawStroke(g, st, st.points);
            onStroke?.call(sheet, st.id, st.points);
          }
        }
      }
      // Native text brings its fonts along once per few lines: keep one copy.
      return PdfDedupe.run(Uint8List.fromList(await pdf.save()));
    } finally {
      pdf.dispose();
      session.dispose();
    }
  }

  static Future<void> _header(
    sf.PdfGraphics? g,
    NotePage page,
    String family,
    Future<void> Function(sf.PdfGraphics?, int, int, String, TextSpec, double) put,
  ) async {
    final fm = FontManager.instance;
    final p = page.paper;
    final font = fm.byId(page.fontId);
    final (titlePath, titleSynth) = fm.resolvePath(font, true);
    final title = TextSpec(
      text: '',
      fontPath: titlePath,
      fontSize: NoteLayout.titleSize(p),
      bold: titleSynth,
      color: NoteLayout.textColor(p),
    );
    final (datePath, dateSynth) = fm.resolvePath(font, false);
    final date = TextSpec(
      text: '',
      fontPath: datePath,
      fontSize: NoteLayout.dateSize(p),
      bold: dateSynth,
      color: NoteLayout.textColor(p).withValues(alpha: 0.6),
    );
    await put(g, 0, 0, page.title, title, baselineOf(p, family, NoteLayout.titleSize(p), bold: true));
    await put(g, 0, 1, dateLabel(page), date, baselineOf(p, family, NoteLayout.dateSize(p)));
  }

  /// The date under a page's title; plain digits, so it needs no locale
  /// data.
  static String dateLabel(NotePage page) {
    String two(int v) => v.toString().padLeft(2, '0');
    final d = page.created;
    return '${d.year}/${two(d.month)}/${two(d.day)}  ${two(d.hour)}:${two(d.minute)}';
  }

  /// Baseline of a one-spacing line of [size] text in its slot.
  static double baselineOf(PaperSpec p, String family, double size, {bool bold = false}) {
    final style = NoteLayout.textStyle(p, family, size, const Color(0xFF000000), bold: bold);
    final para = NoteLayout.paragraph('x', style, NoteLayout.strut(p, family, size), TextDirection.ltr, 1000);
    final k = NoteLayout.layoutScale(p);
    final b = para.getLineMetricsAt(0)?.baseline ?? p.spacingPt * 0.7 * k;
    para.dispose();
    return b / k;
  }

  /// The font's ascent as a share of its line height; text engines lay a
  /// single line out that tall, baseline at this share.
  static double _ascentRatio(String family) {
    final para = NoteLayout.paragraph(
      'أبgh',
      TextStyle(fontFamily: family, fontSize: 100),
      const StrutStyle(),
      TextDirection.rtl,
      10000,
    );
    final m = para.getLineMetricsAt(0);
    para.dispose();
    if (m == null || m.ascent + m.descent <= 0) return 0.75;
    return m.ascent / (m.ascent + m.descent);
  }

  /// Sheets of the writing area: as many as the text takes, or more if
  /// something is drawn or placed further down.
  static int textSheets(NotePage page, NotePagination pages) {
    final p = page.paper;
    var n = pages.sheetCount;
    for (final st in page.drawing.strokesOn(NoteSurface.text)) {
      for (final pt in st.points) {
        n = math.max(n, NoteLayout.sheetOf(p, pt).$1 + 1);
      }
    }
    for (final b in page.drawing.boxesOn(NoteSurface.text)) {
      n = math.max(n, NoteLayout.sheetOf(p, b.rect.center).$1 + 1);
    }
    return n;
  }

  /// Pages of the PDF: the writing area's sheets, then the inserted PDFs'.
  static int sheetCount(NotePage page, NotePagination pages) =>
      textSheets(page, pages) + page.drawing.attachments.fold(0, (n, a) => n + a.pages.length);

  /// Inner padding of a table cell, points.
  static const tableCellPad = 3.0;

  /// Text size in [t]'s cells: the page's, or less in short rows.
  static double tableFontSize(PaperSpec p, NoteTable t) =>
      math.min(NoteLayout.fontSize(p), t.rect.height / t.rows * 0.55).clamp(4.0, 72.0);

  /// Draws a stroke's smoothed line; a highlighter's translucent (and, over
  /// an inserted page, multiplied with it).
  static void drawStroke(sf.PdfGraphics g, NoteStroke st, List<Offset> pts, {bool multiply = false}) {
    if (pts.isEmpty) return;
    final c = st.paint;
    final solid = sf.PdfColor((c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round());
    g.save();
    if (c.a < 1) g.setTransparency(c.a, mode: multiply ? sf.PdfBlendMode.multiply : sf.PdfBlendMode.normal);
    final curve = strokeCurve(pts);
    if (curve.isEmpty) {
      g.drawEllipse(
        Rect.fromCircle(center: pts.first, radius: st.width / 2),
        brush: sf.PdfSolidBrush(solid),
      );
    } else {
      final path = sf.PdfPath();
      for (final (a, q, b) in curve) {
        // The quadratic piece as the cubic PDF draws.
        path.addBezier(a, a + (q - a) * (2 / 3), b + (q - b) * (2 / 3), b);
      }
      final pen = sf.PdfPen(solid, width: st.width)
        ..lineCap = sf.PdfLineCap.round
        ..lineJoin = sf.PdfLineJoin.round;
      g.drawPath(path, pen: pen);
    }
    g.restore();
  }

  /// Draws page [src] of an inserted PDF filling [size] (its displayed
  /// size), turned as its /Rotate says.
  static void _drawSourcePage(sf.PdfGraphics g, sf.PdfPage src, Size size) {
    final t = src.createTemplate();
    final turn = switch (src.rotation) {
      sf.PdfPageRotateAngle.rotateAngle90 => 90,
      sf.PdfPageRotateAngle.rotateAngle180 => 180,
      sf.PdfPageRotateAngle.rotateAngle270 => 270,
      _ => 0,
    };
    if (turn == 0) {
      g.drawPdfTemplate(t, Offset.zero, size);
      return;
    }
    // The unturned page; turned clockwise into the displayed box.
    final raw = turn == 180 ? size : Size(size.height, size.width);
    g.save();
    switch (turn) {
      case 90:
        g.translateTransform(size.width, 0);
      case 180:
        g.translateTransform(size.width, size.height);
      default:
        g.translateTransform(0, size.height);
    }
    g.rotateTransform(turn.toDouble());
    g.drawPdfTemplate(t, Offset.zero, raw);
    g.restore();
  }

  /// Draws tag icon shapes.
  static void drawShapes(sf.PdfGraphics g, List<TagShape> shapes) {
    for (final sh in shapes) {
      if (sh.fill) {
        g.drawPolygon(sh.points, brush: sf.PdfSolidBrush(_c(sh.color)));
        continue;
      }
      final pen = sf.PdfPen(_c(sh.color), width: sh.width)
        ..lineCap = sf.PdfLineCap.round
        ..lineJoin = sf.PdfLineJoin.round;
      if (sh.closed) {
        g.drawPolygon(sh.points, pen: pen);
      } else {
        for (var k = 1; k < sh.points.length; k++) {
          g.drawLine(pen, sh.points[k - 1], sh.points[k]);
        }
      }
    }
  }

  /// Page colour, then lines, squares or dots. The editor's paper painter
  /// draws the same geometry.
  static void drawPaper(sf.PdfGraphics g, PaperSpec p, bool rtl, double baseline) {
    final size = p.size;
    g.drawRectangle(brush: sf.PdfSolidBrush(_c(p.pageColor)), bounds: Offset.zero & size);
    final pen = sf.PdfPen(_c(p.lineColor), width: 0.6);
    for (final l in paperLines(p, rtl, baseline)) {
      g.drawLine(pen, l.$1, l.$2);
    }
    if (p.style == PaperStyle.dots) {
      final brush = sf.PdfSolidBrush(_c(p.lineColor));
      for (final d in paperDots(p, rtl)) {
        g.drawEllipse(Rect.fromCircle(center: d, radius: 0.9), brush: brush);
      }
    }
    final margin = marginLine(p, rtl);
    if (margin != null) {
      g.drawLine(sf.PdfPen(_c(PaperSpec.marginLineColor), width: 0.8), margin.$1, margin.$2);
    }
  }

  /// The paper's lines in points: ruled lines under each text slot, or a
  /// grid aligned with the slots and the reading-start edge.
  static List<(Offset, Offset)> paperLines(PaperSpec p, bool rtl, double baseline) {
    final size = p.size;
    final content = NoteLayout.contentRect(p);
    final sp = p.spacingPt;
    switch (p.style) {
      case PaperStyle.blank || PaperStyle.dots:
        return const [];
      case PaperStyle.ruled:
        final off = NoteLayout.ruleOffset(p, baseline);
        return [
          for (var k = 0; k < NoteLayout.linesPerSheet(p); k++)
            (Offset(0, NoteLayout.slotTop(p, k) + off), Offset(size.width, NoteLayout.slotTop(p, k) + off)),
        ];
      case PaperStyle.grid:
        return [
          for (final y in _steps(content.top, sp, size.height)) (Offset(0, y), Offset(size.width, y)),
          for (final x in _steps(rtl ? content.right : content.left, sp, size.width))
            (Offset(x, 0), Offset(x, size.height)),
        ];
    }
  }

  static List<Offset> paperDots(PaperSpec p, bool rtl) {
    final size = p.size, content = NoteLayout.contentRect(p), sp = p.spacingPt;
    return [
      for (final y in _steps(content.top, sp, size.height))
        for (final x in _steps(rtl ? content.right : content.left, sp, size.width)) Offset(x, y),
    ];
  }

  /// The margin line of ruled paper, at the reading-start side.
  static (Offset, Offset)? marginLine(PaperSpec p, bool rtl) {
    if (p.style != PaperStyle.ruled || !p.marginLine) return null;
    final c = NoteLayout.contentRect(p);
    final x = rtl ? c.right + 6 : c.left - 6;
    return (Offset(x, 0), Offset(x, p.size.height));
  }

  /// Positions [origin] + k·[step] inside [0, extent].
  static List<double> _steps(double origin, double step, double extent) {
    final first = origin - (origin / step).floor() * step;
    return [for (var v = first; v <= extent + 0.001; v += step) v];
  }

  static sf.PdfColor _c(Color c) =>
      sf.PdfColor((c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round(), (c.a * 255).round());
}
