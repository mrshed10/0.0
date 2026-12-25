import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/painting.dart' show StrutStyle, TextStyle;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import '../arabic/arabic_text_service.dart';
import '../arabic/text_engine.dart';
import '../arabic/text_spec.dart';
import '../fonts/font_manager.dart';
import 'note_layout.dart';
import 'notebook_model.dart';
import 'paper.dart';

/// Called for every piece of text put on a sheet, with its box and the
/// height of its baseline (tests check placement).
typedef NoteDrawHook = void Function(int sheet, String text, Rect box, double baselineY);

/// A notebook page as PDF: one PDF page per sheet, at the paper's size in
/// points, with the paper drawn under the text.
class NotePdf {
  static Future<Uint8List> render(NotePage page, {Locale? locale, TextEngine? engine, NoteDrawHook? onDraw}) async {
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

      // Draws [text] on [slot] with its baseline where the editor has it.
      Future<void> put(sf.PdfGraphics g, int sheet, int slot, String text, TextSpec base, double baseline) async {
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
        final m = await eng.measure(spec, session);
        final baselineY = NoteLayout.slotTop(p, slot) + baseline;
        final top = baselineY - ascent * m.height;
        final left = page.rtl ? content.right - m.width : content.left;
        await eng.draw(g, spec, Offset(left, top), session);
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
      for (var s = 0; s < pages.sheetCount; s++) {
        final g = section.pages.add().graphics;
        drawPaper(g, p, page.rtl, pages.baseline);
        if (s == 0) await _header(g, page, font.family, put);
        final first = s == 0 ? NoteLayout.headerLines : 0;
        for (final (i, line) in pages.sheets[s].indexed) {
          await put(g, s, first + i, line.printed, body, pages.baseline);
        }
      }
      return Uint8List.fromList(await pdf.save());
    } finally {
      pdf.dispose();
      session.dispose();
    }
  }

  static Future<void> _header(
    sf.PdfGraphics g,
    NotePage page,
    String family,
    Future<void> Function(sf.PdfGraphics, int, int, String, TextSpec, double) put,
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
