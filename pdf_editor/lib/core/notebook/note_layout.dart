import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'notebook_model.dart';
import 'paper.dart';

/// One line of a page's text.
class NoteLine {
  const NoteLine({
    required this.text,
    required this.start,
    required this.end,
    required this.paragraph,
    required this.width,
  });

  /// The line's characters, its line break included: the lines of a page
  /// joined in order give back the page's text exactly.
  final String text;

  /// Range in the page's text.
  final int start;
  final int end;

  /// Index of the paragraph ('\n'-separated) the line belongs to.
  final int paragraph;

  /// Width of the line's ink in points (trailing spaces excluded).
  final double width;

  /// What is printed: without the line break and trailing spaces.
  String get printed => text.trimRight();
}

/// A page's text spread over sheets.
class NotePagination {
  const NotePagination({required this.sheets, required this.linesPerSheet, required this.baseline});

  /// Lines on each sheet, in order. There is always at least one sheet.
  final List<List<NoteLine>> sheets;

  /// Text lines a sheet holds; the first holds [NoteLayout.headerLines] fewer.
  final int linesPerSheet;

  /// Distance from the top of a line's slot to its baseline, in points.
  final double baseline;

  int get sheetCount => sheets.length;

  /// Index (counting all text lines) of each paragraph's first line.
  Map<int, int> get firstLines {
    final out = <int, int>{};
    var i = 0;
    for (final l in lines) {
      out.putIfAbsent(l.paragraph, () => i);
      i++;
    }
    return out;
  }

  Iterable<NoteLine> get lines => sheets.expand((s) => s);
}

/// Where everything on a notebook sheet goes, in points.
///
/// Text is broken into lines here, once, with the same paragraph settings
/// the editor's text field uses; the editor and the PDF then put those very
/// lines on the very same slots. Every line is exactly one [PaperSpec.spacingPt]
/// tall, so the text sits on the paper's lines and a sheet holds a whole
/// number of lines.
class NoteLayout {
  /// Margins of a sheet.
  static const sideMargin = 36.0; // ½ in
  static const topMargin = 54.0; // ¾ in
  static const bottomMargin = 36.0;

  /// The first sheet starts with the page title and its date.
  static const headerLines = 2;

  static const ink = Color(0xFF1F2937);
  static const inkOnDark = Color(0xFFF1F5F9);

  /// Text colour that reads on [page].
  static Color textColor(PaperSpec p) => p.pageColor.computeLuminance() < 0.35 ? inkOnDark : ink;

  /// The writing area of a sheet.
  static Rect contentRect(PaperSpec p) {
    final s = p.size;
    return Rect.fromLTRB(sideMargin, topMargin, s.width - sideMargin, s.height - bottomMargin);
  }

  /// Lines of text one sheet holds.
  static int linesPerSheet(PaperSpec p) => math.max(headerLines + 1, (contentRect(p).height / p.spacingPt).floor());

  /// Text lines on the first sheet.
  static int firstSheetLines(PaperSpec p) => linesPerSheet(p) - headerLines;

  /// Top of line slot [slot] (0 = the title's) on a sheet.
  static double slotTop(PaperSpec p, int slot) => contentRect(p).top + slot * p.spacingPt;

  static double fontSize(PaperSpec p) => p.spacingPt * 0.56;
  static double titleSize(PaperSpec p) => p.spacingPt * 0.85;
  static double dateSize(PaperSpec p) => p.spacingPt * 0.42;

  /// Text is laid out in layout units: points times this. Flutter rounds a
  /// line's height to whole units, and 7.1 mm is 20.13 pt; at this scale a
  /// paper spacing is a whole number of units, so every line is exactly one
  /// spacing tall and text stays on the paper's lines all the way down a
  /// sheet. The editor lays its text out at this scale and shows it scaled
  /// back; pagination measures at the same scale, so both break the same.
  static double layoutScale(PaperSpec p) {
    final sp = p.spacingPt;
    if ((sp - sp.roundToDouble()).abs() < 1e-6) return 1;
    return sp.ceilToDouble() / sp;
  }

  /// The body text style, in layout units.
  static TextStyle bodyStyle(PaperSpec p, String family) => textStyle(p, family, fontSize(p), textColor(p));

  /// A one-spacing line of [size]-point text, in layout units. Every property that changes line breaks is
  /// set here and nothing is inherited: a text field merges its style onto
  /// the theme's (Material's body text adds letter spacing), and the editor
  /// must lay text out exactly as pagination and the PDF do.
  static TextStyle textStyle(PaperSpec p, String family, double size, Color color, {bool bold = false}) => TextStyle(
    inherit: false,
    fontFamily: family,
    fontSize: size * layoutScale(p),
    height: p.spacingPt / size,
    color: color,
    fontWeight: bold ? FontWeight.bold : FontWeight.normal,
    fontStyle: FontStyle.normal,
    letterSpacing: 0,
    wordSpacing: 0,
    textBaseline: TextBaseline.alphabetic,
    decoration: TextDecoration.none,
  );

  /// Forces every line to exactly one spacing (in layout units).
  static StrutStyle strut(PaperSpec p, String family, double size) => StrutStyle(
    fontFamily: family,
    fontSize: size * layoutScale(p),
    height: p.spacingPt / size,
    forceStrutHeight: true,
  );

  static StrutStyle bodyStrut(PaperSpec p, String family) => strut(p, family, fontSize(p));

  /// Where a ruled line goes in a slot: just under the text's baseline, so
  /// writing sits on the line as on paper.
  static double ruleOffset(PaperSpec p, double baseline) => math.min(p.spacingPt, baseline + p.spacingPt * 0.08);

  /// The paragraph a text field lays out for [text], built as
  /// [TextPainter] builds it.
  static ui.Paragraph paragraph(
    String text,
    TextStyle style,
    StrutStyle strut,
    TextDirection dir,
    double width, {
    Locale? locale,
  }) {
    final ps = style.getParagraphStyle(
      textAlign: TextAlign.start,
      textDirection: dir,
      textScaler: TextScaler.noScaling,
      locale: locale,
      strutStyle: strut,
    );
    final b = ui.ParagraphBuilder(ps)
      ..pushStyle(style.getTextStyle(textScaler: TextScaler.noScaling))
      ..addText(text);
    return b.build()..layout(ui.ParagraphConstraints(width: width));
  }

  /// Breaks [page]'s text into lines and spreads them over sheets.
  ///
  /// [family] is the Flutter font family of the page's font; [locale] the
  /// one the editor's text field runs under.
  static NotePagination paginate(NotePage page, String family, {Locale? locale}) {
    final p = page.paper;
    final text = page.text;
    final para = paragraph(
      text,
      bodyStyle(p, family),
      bodyStrut(p, family),
      page.rtl ? TextDirection.rtl : TextDirection.ltr,
      contentRect(p).width * layoutScale(p),
      locale: locale,
    );
    final count = math.max(1, para.numberOfLines);
    // First code unit of each line.
    final starts = List<int>.filled(count, -1);
    var last = 0;
    for (var i = 0; i < text.length; i++) {
      final k = para.getLineNumberAt(i) ?? last;
      last = k;
      if (k < count && starts[k] < 0) starts[k] = i;
    }
    // Lines without characters: the empty one after a final line break.
    for (var k = count - 1; k >= 0; k--) {
      if (starts[k] < 0) starts[k] = k + 1 < count ? starts[k + 1] : text.length;
    }
    starts[0] = 0;
    final k = layoutScale(p);
    final baseline = (para.getLineMetricsAt(0)?.baseline ?? p.spacingPt * 0.7 * k) / k;

    final lines = <NoteLine>[];
    var paragraphIndex = 0;
    for (var k = 0; k < count; k++) {
      final s = starts[k], e = k + 1 < count ? starts[k + 1] : text.length;
      lines.add(
        NoteLine(
          text: text.substring(s, e),
          start: s,
          end: e,
          paragraph: paragraphIndex,
          width: (para.getLineMetricsAt(k)?.width ?? 0) / layoutScale(p),
        ),
      );
      paragraphIndex += '\n'.allMatches(text.substring(s, e)).length;
    }
    para.dispose();

    final first = firstSheetLines(p), per = linesPerSheet(p);
    final sheets = <List<NoteLine>>[lines.take(first).toList()];
    for (var i = first; i < lines.length; i += per) {
      sheets.add(lines.sublist(i, math.min(lines.length, i + per)));
    }
    return NotePagination(sheets: sheets, linesPerSheet: per, baseline: baseline);
  }

  /// Where a point of the editor's continuous writing area lands in the
  /// PDF: its sheet, and its place on that sheet. The editor runs the
  /// sheets' slots on without their margins, so a point keeps its slot and
  /// its place within the slot.
  static (int sheet, Offset at) sheetOf(PaperSpec p, Offset canvas) {
    final top = contentRect(p).top, sp = p.spacingPt, per = linesPerSheet(p);
    final slot = (canvas.dy - top) / sp;
    if (slot < per) return (0, canvas);
    final sheet = 1 + ((slot - per) / per).floor();
    return (sheet, Offset(canvas.dx, canvas.dy - (sheet * per) * sp));
  }

  /// A line drawn on the writing area as pieces per sheet: it is cut where
  /// it crosses into the next sheet, and both pieces reach the cut.
  static List<(int sheet, List<Offset> points)> splitBySheet(PaperSpec p, List<Offset> canvas) {
    final out = <(int, List<Offset>)>[];
    if (canvas.isEmpty) return out;
    final top = contentRect(p).top, height = linesPerSheet(p) * p.spacingPt;
    var (sheet, first) = sheetOf(p, canvas.first);
    var current = [first];
    for (var i = 1; i < canvas.length; i++) {
      final (s, at) = sheetOf(p, canvas[i]);
      if (s != sheet) {
        // Where the segment crosses each sheet boundary between the two.
        final a = canvas[i - 1], b = canvas[i];
        final step = s > sheet ? 1 : -1;
        for (var k = sheet; k != s; k += step) {
          final boundary = k + (step > 0 ? 1 : 0); // sheet whose top is crossed
          final y = top + boundary * height;
          final t = ((y - a.dy) / (b.dy - a.dy)).clamp(0.0, 1.0);
          final x = a.dx + (b.dx - a.dx) * t;
          current.add(Offset(x, step > 0 ? top + height : top));
          out.add((k, current));
          current = [Offset(x, step > 0 ? top : top + height)];
        }
        sheet = s;
      }
      current.add(at);
    }
    out.add((sheet, current));
    return out;
  }

  /// The slot on its sheet of text line [i] (counting from the page's first
  /// line), and that sheet.
  static (int sheet, int slot) placeOf(PaperSpec p, int i) {
    final first = firstSheetLines(p);
    if (i < first) return (0, headerLines + i);
    final j = i - first, per = linesPerSheet(p);
    return (1 + j ~/ per, j % per);
  }
}
