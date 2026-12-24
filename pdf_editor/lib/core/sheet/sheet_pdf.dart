import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import '../arabic/arabic_text_service.dart';
import '../arabic/bidi.dart';
import '../arabic/text_engine.dart';
import '../arabic/text_spec.dart';
import '../document/page_size.dart';
import '../fonts/font_manager.dart';
import 'sheet_engine.dart';
import 'sheet_model.dart';

/// One printed page of a sheet: a slice of rows and a band of columns.
class SheetPage {
  SheetPage(this.sheet, this.rows, this.cols, this.header);
  final int sheet;
  final List<int> rows;
  final List<int> cols;

  /// The first row repeated at the top.
  final bool header;
}

/// How a sheet will print.
class SheetPrintLayout {
  SheetPrintLayout(this.size, this.scale, this.pages);
  final Size size;

  /// Shrink factor applied to the whole grid (1 = actual size).
  final double scale;
  final List<SheetPage> pages;
}

/// Exports sheets to PDF: scaled to the page width when asked, the header
/// row repeated on every page, text drawn through the Arabic text engine so
/// it stays copyable and searchable.
class SheetPdf {
  SheetPdf._();

  static const pad = 3.0;
  static const footer = 16.0;
  static const _grid = Color(0xFFBDBDBD);

  static Size pageSize(PrintSetup p) {
    final s = (PageSizePreset.byId(p.paper) ?? PageSizePreset.a4).points;
    final wide = s.width > s.height;
    return p.landscape != wide ? s.flipped : s;
  }

  /// Splits sheet [si] into pages.
  static SheetPrintLayout layout(Workbook b, int si, Calc calc) {
    final s = b.sheets[si];
    final p = s.print;
    final size = pageSize(p);
    final cw = size.width - 2 * p.margin;
    final ch = size.height - 2 * p.margin - (p.pageNumbers ? footer : 0);
    final lastRow = s.lastRow, lastCol = s.lastCol;
    if (lastRow < 0 || lastCol < 0) return SheetPrintLayout(size, 1, []);
    final hidden = SheetOps.hiddenRows(s, calc, si);
    final widths = [for (var c = 0; c <= lastCol; c++) s.colWidth(c)];
    final total = widths.fold<double>(0, (a, w) => a + w);
    final scale = p.fitWidth && total > cw ? cw / total : 1.0;
    // Column bands (only when not fitting the width).
    final bands = <List<int>>[];
    var band = <int>[];
    var used = 0.0;
    for (var c = 0; c <= lastCol; c++) {
      final w = widths[c] * scale;
      if (band.isNotEmpty && used + w > cw + 0.01) {
        bands.add(band);
        band = [];
        used = 0;
      }
      band.add(c);
      used += w;
    }
    if (band.isNotEmpty) bands.add(band);
    final header = p.repeatHeader && lastRow >= 1;
    final headH = header ? s.rowHeight(0) * scale : 0.0;
    final pages = <SheetPage>[];
    // The header prints on every page, the first included.
    final avail = ch - headH;
    for (final cols in bands) {
      var rows = <int>[];
      var y = 0.0;
      for (var r = header ? 1 : 0; r <= lastRow; r++) {
        if (hidden.contains(r)) continue;
        final h = s.rowHeight(r) * scale;
        if (rows.isNotEmpty && y + h > avail + 0.01) {
          pages.add(SheetPage(si, rows, cols, header));
          rows = [];
          y = 0;
        }
        rows.add(r);
        y += h;
      }
      if (rows.isNotEmpty || header) pages.add(SheetPage(si, rows, cols, header));
    }
    return SheetPrintLayout(size, scale, pages);
  }

  /// Total pages of [sheets] (all sheets when null).
  static int pageCount(Workbook b, {Calc? calc, List<int>? sheets}) {
    calc ??= Calc(b);
    var n = 0;
    for (final si in sheets ?? [for (var i = 0; i < b.sheets.length; i++) i]) {
      n += layout(b, si, calc).pages.length;
    }
    return n;
  }

  static sf.PdfColor _c(Color c) => sf.PdfColor((c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round());

  static Future<Uint8List> render(
    Workbook b, {
    Calc? calc,
    List<int>? sheets,
    String? fontId,
    bool arabicNames = true,
    String Function(int page, int total)? pageLabel,
  }) async {
    calc ??= Calc(b);
    final engine = await ArabicTextService.instance.engine();
    final fm = FontManager.instance;
    final font = (fm.byId(fontId ?? FontManager.defaultFontId)).path;
    final pdf = sf.PdfDocument();
    pdf.pageSettings.margins.all = 0;
    final session = StampSession();
    try {
      final list = sheets ?? [for (var i = 0; i < b.sheets.length; i++) i];
      final layouts = {for (final si in list) si: layout(b, si, calc)};
      final total = layouts.values.fold<int>(0, (a, l) => a + l.pages.length);
      var pageNo = 0;
      for (final si in list) {
        final lay = layouts[si]!;
        if (lay.pages.isEmpty) continue;
        final section = pdf.sections!.add();
        section.pageSettings
          ..margins.all = 0
          ..size = lay.size
          ..orientation = lay.size.width > lay.size.height
              ? sf.PdfPageOrientation.landscape
              : sf.PdfPageOrientation.portrait;
        for (final page in lay.pages) {
          pageNo++;
          final g = section.pages.add().graphics;
          await _drawPage(b, si, calc, lay, page, g, engine, session, font, arabicNames);
          if (b.sheets[si].print.pageNumbers) {
            final label = pageLabel?.call(pageNo, total) ?? '${b.sheets[si].name}  ·  $pageNo / $total';
            final spec = TextSpec(
              text: label,
              fontPath: font,
              fontSize: 8,
              color: const Color(0xFF757575),
              align: TextAlignX.center,
              width: lay.size.width - 2 * b.sheets[si].print.margin,
            );
            await engine.draw(
              g,
              spec,
              Offset(b.sheets[si].print.margin, lay.size.height - b.sheets[si].print.margin - 11),
              session,
            );
          }
        }
      }
      if (pdf.pages.count == 0) pdf.pages.add();
      return Uint8List.fromList(await pdf.save());
    } finally {
      pdf.dispose();
      session.dispose();
    }
  }

  static Future<void> _drawPage(
    Workbook b,
    int si,
    Calc calc,
    SheetPrintLayout lay,
    SheetPage page,
    sf.PdfGraphics g,
    TextEngine engine,
    StampSession session,
    String font,
    bool arabicNames,
  ) async {
    final s = b.sheets[si];
    final p = s.print;
    final k = lay.scale;
    final x0 = p.margin, y0 = p.margin;
    final cw = lay.size.width - 2 * p.margin;
    final rows = [if (page.header) 0, ...page.rows];
    final cols = page.cols;
    // Positions (unmirrored) of rows and columns on this page.
    final rowY = <int, double>{};
    var y = y0;
    for (final r in rows) {
      rowY[r] = y;
      y += s.rowHeight(r) * k;
    }
    final colX = <int, double>{};
    var x = 0.0;
    for (final c in cols) {
      colX[c] = x;
      x += s.colWidth(c) * k;
    }
    final bandW = x;
    double left(int c, double w) => s.rtl ? x0 + cw - colX[c]! - w : x0 + colX[c]!;

    Rect? cellRect(int r, int c) {
      final m = s.mergeAt(r, c);
      if (m == null) return Rect.fromLTWH(left(c, s.colWidth(c) * k), rowY[r]!, s.colWidth(c) * k, s.rowHeight(r) * k);
      if (m.top != r || m.left != c) return null;
      var w = 0.0, h = 0.0;
      for (var cc = m.left; cc <= m.right; cc++) {
        if (colX.containsKey(cc)) w += s.colWidth(cc) * k;
      }
      for (var rr = m.top; rr <= m.bottom; rr++) {
        if (rowY.containsKey(rr)) h += s.rowHeight(rr) * k;
      }
      final startX = colX[c]!;
      final lx = s.rtl ? x0 + cw - startX - w : x0 + startX;
      return Rect.fromLTWH(lx, rowY[r]!, w, h);
    }

    // A merge whose corner is above / before this page is drawn from the
    // first cell of it that is on the page.
    final cells = <(int, int, Rect)>[];
    final seenMerges = <CellRange>{};
    for (final r in rows) {
      for (final c in cols) {
        final m = s.mergeAt(r, c);
        if (m != null) {
          if (seenMerges.contains(m)) continue;
          seenMerges.add(m);
          if (m.top != r || m.left != c) {
            var w = 0.0, h = 0.0;
            for (var cc = m.left; cc <= m.right; cc++) {
              if (colX.containsKey(cc) && cc >= c) w += s.colWidth(cc) * k;
            }
            for (var rr = m.top; rr <= m.bottom; rr++) {
              if (rowY.containsKey(rr) && rr >= r) h += s.rowHeight(rr) * k;
            }
            final lx = s.rtl ? x0 + cw - colX[c]! - w : x0 + colX[c]!;
            cells.add((m.top, m.left, Rect.fromLTWH(lx, rowY[r]!, w, h)));
            continue;
          }
        }
        final rect = cellRect(r, c);
        if (rect != null) cells.add((r, c, rect));
      }
    }

    final gridPen = sf.PdfPen(_c(_grid), width: 0.4);
    final borderPen = sf.PdfPen(sf.PdfColor(33, 33, 33), width: 0.7);
    for (final (r, c, rect) in cells) {
      final st = s.style(r, c);
      if (st.fill != null) g.drawRectangle(brush: sf.PdfSolidBrush(_c(st.fill!)), bounds: rect);
    }
    if (p.gridlines) {
      for (final (_, _, rect) in cells) {
        g.drawRectangle(pen: gridPen, bounds: rect);
      }
    }
    for (final (r, c, rect) in cells) {
      if (s.style(r, c).border) g.drawRectangle(pen: borderPen, bounds: rect);
    }
    // The repeated header gets a rule under it.
    if (page.header && page.rows.isNotEmpty) {
      final hy = rowY[0]! + s.rowHeight(0) * k;
      final lx = s.rtl ? x0 + cw - bandW : x0;
      g.drawLine(sf.PdfPen(sf.PdfColor(97, 97, 97), width: 0.8), Offset(lx, hy), Offset(lx + bandW, hy));
    }

    // Text.
    final jobs = <({TextSpec spec, Rect clip, Offset at, double w, CellStyle st, bool wrap})>[];
    final pendingMeasure = <TextSpec>[];
    final texts = <(int, int, Rect, String, CellStyle, TextAlignX)>[];
    for (final (r, c, rect) in cells) {
      final text = calc.display(si, r, c, arabicNames: arabicNames);
      if (text.isEmpty) continue;
      final st = s.style(r, c);
      var box = rect;
      final align = calc.alignOf(si, r, c);
      // Text that does not fit spills into empty neighbours in the reading
      // direction, as on screen.
      if (!st.wrap && align == TextAlignX.start && calc.valueAt(si, r, c) is String && s.mergeAt(r, c) == null) {
        var w = rect.width;
        final i = cols.indexOf(c);
        for (var j = i + 1; j < cols.length; j++) {
          final n = cols[j];
          if (s.raw(r, n).isNotEmpty || s.mergeAt(r, n) != null) break;
          w += s.colWidth(n) * k;
        }
        box = s.rtl
            ? Rect.fromLTRB(rect.right - w, rect.top, rect.right, rect.bottom)
            : Rect.fromLTWH(rect.left, rect.top, w, rect.height);
      }
      texts.add((r, c, box, text, st, align));
      pendingMeasure.add(
        TextSpec(
          text: text,
          fontPath: font,
          fontSize: st.size * k,
          bold: st.bold,
          color: st.color ?? const Color(0xFF000000),
          width: st.wrap ? math.max(4, box.width - 2 * pad * k) : null,
          align: TextAlignX.start,
        ),
      );
    }
    if (pendingMeasure.isEmpty) return;
    await engine.prepare(pendingMeasure, session);
    for (final (i, (_, _, box, text, st, align)) in texts.indexed) {
      var spec = pendingMeasure[i];
      final size = await engine.measure(spec, session);
      // Visual side from the sheet direction: start is the right edge of a
      // right-to-left sheet.
      final visual = switch (align) {
        TextAlignX.center => 0,
        TextAlignX.start => s.rtl ? 1 : -1,
        TextAlignX.end => s.rtl ? -1 : 1,
      };
      final inner = box.deflate(pad * k);
      double tx;
      if (st.wrap) {
        final textRtl = Bidi.firstStrong(text) == TextDir.rtl;
        final a = visual == 0 ? TextAlignX.center : ((visual == 1) == textRtl ? TextAlignX.start : TextAlignX.end);
        spec = TextSpec(
          text: text,
          fontPath: font,
          fontSize: spec.fontSize,
          bold: st.bold,
          color: spec.color,
          width: spec.width,
          align: a,
        );
        tx = inner.left;
      } else {
        tx = switch (visual) {
          -1 => inner.left,
          1 => inner.right - size.width,
          _ => inner.center.dx - size.width / 2,
        };
      }
      final th = size.height;
      final ty = switch (st.vAlign) {
        VAlign.top => inner.top,
        VAlign.middle => box.center.dy - th / 2,
        VAlign.bottom => inner.bottom - th,
      };
      jobs.add((spec: spec, clip: box, at: Offset(tx, ty), w: size.width, st: st, wrap: st.wrap));
    }
    if (jobs.any((j) => j.wrap)) await engine.prepare([for (final j in jobs) j.spec], session);
    for (final j in jobs) {
      g.save();
      g.setClip(bounds: j.clip);
      await engine.draw(g, j.spec, j.at, session);
      if (!j.wrap && (j.st.underline || j.st.strike)) {
        final pen = sf.PdfPen(_c(j.st.color ?? const Color(0xFF000000)), width: math.max(0.5, j.spec.fontSize / 16));
        final h = j.spec.fontSize * 1.25;
        for (final (on, f) in [(j.st.underline, 0.92), (j.st.strike, 0.55)]) {
          if (on) g.drawLine(pen, Offset(j.at.dx, j.at.dy + h * f), Offset(j.at.dx + j.w, j.at.dy + h * f));
        }
      }
      g.restore();
    }
  }
}
