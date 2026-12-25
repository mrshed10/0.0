import 'dart:math' as math;

import 'package:arabic_pdf_editor/core/document/page_size.dart';
import 'package:arabic_pdf_editor/core/notebook/note_layout.dart';
import 'package:arabic_pdf_editor/core/notebook/note_pdf.dart';
import 'package:arabic_pdf_editor/core/notebook/notebook_model.dart';
import 'package:arabic_pdf_editor/core/notebook/paper.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'notebook_fixtures.dart';

void main() {
  setUpAll(loadNotebookFonts);

  NotePage pageWith(String text, {PaperSpec? paper, bool rtl = true}) => NotePage(
    id: 'p',
    created: DateTime(2026, 12, 25, 9, 30),
    updated: DateTime(2026, 12, 25),
    title: 'ملاحظات المحاضرة',
    text: text,
    rtl: rtl,
    paper: paper,
  );

  NotePagination paginate(NotePage p) => NoteLayout.paginate(p, notebookFamily);

  group('paper sizes in points (72 pt = 1 in)', () {
    test('inch-based sizes are whole points', () {
      final letter = PaperSpec.sized('letter');
      expect(letter.size, const Size(612, 792)); // 8.5 × 11 in
      final legal = PaperSpec.sized('legal');
      expect(legal.size, const Size(612, 1008)); // 8.5 × 14 in
    });

    test('ISO sizes convert from millimetres', () {
      final a4 = PaperSpec.sized('a4').size;
      expect(a4.width, closeTo(595.28, 0.01)); // 210 mm
      expect(a4.height, closeTo(841.89, 0.01)); // 297 mm
      final a5 = PaperSpec.sized('a5').size;
      expect(a5.width, closeTo(419.53, 0.01));
      expect(a5.height, closeTo(595.28, 0.01));
      final b5 = PaperSpec.sized('b5').size;
      expect(b5.width, closeTo(498.90, 0.01)); // 176 mm
      expect(b5.height, closeTo(708.66, 0.01)); // 250 mm
      // The default paper is A4.
      expect(PaperSpec().size, a4);
    });

    test('unit conversions', () {
      expect(Paper.inToPt(1), 72);
      expect(Paper.mmToPt(25.4), closeTo(72, 1e-9));
      expect(Paper.cmToPt(2.54), closeTo(72, 1e-9));
      expect(Paper.ptToMm(72), closeTo(25.4, 1e-9));
    });

    test('custom sizes, in any unit, and landscape', () {
      final p = PaperSpec()..setCustom(6, 9, PageUnit.inch);
      expect(p.sizeId, PageSizePreset.customId);
      expect(p.size.width, closeTo(432, 1e-9)); // 6 in
      expect(p.size.height, closeTo(648, 1e-9)); // 9 in
      p.setCustom(20, 10, PageUnit.cm); // wider than tall: kept portrait, turned
      expect(p.landscape, isTrue);
      expect(p.size.width, closeTo(566.93, 0.01));
      expect(p.size.height, closeTo(283.46, 0.01));
      p.setCustom(100, 150, PageUnit.mm);
      expect(p.landscape, isFalse);
      expect(p.size.width, closeTo(283.46, 0.01));

      final l = PaperSpec.sized('letter')..landscape = true;
      expect(l.size, const Size(792, 612));
    });

    test('line, grid and dot spacing', () {
      expect(PaperSpacing.narrow.points, 18); // ¼ in
      expect(PaperSpacing.quarterInch.points, 18);
      expect(PaperSpacing.metric5.points, closeTo(14.173, 0.001)); // 5 mm
      expect(PaperSpacing.college.points, closeTo(20.126, 0.001)); // 7.1 mm
      expect(PaperSpacing.wide.points, closeTo(24.661, 0.001)); // 8.7 mm
      expect(PaperSpacing.byPoints(18)?.id, 'narrow');
    });

    test('a sheet holds a whole number of lines', () {
      final a4 = PaperSpec.sized('a4');
      final content = NoteLayout.contentRect(a4);
      expect(content.height, closeTo(841.89 - 54 - 36, 0.01));
      expect(NoteLayout.linesPerSheet(a4), (content.height / PaperSpacing.college.points).floor());
      expect(NoteLayout.linesPerSheet(a4), 37);
      expect(NoteLayout.firstSheetLines(a4), 35);
      final narrow = PaperSpec.sized('letter')..spacingPt = 18;
      expect(NoteLayout.linesPerSheet(narrow), ((792 - 90) / 18).floor()); // 39
    });
  });

  group('long Arabic text over several sheets', () {
    final text = longArabicText();

    test('every character lands on exactly one line, in order', () {
      final r = paginate(pageWith(text));
      expect(r.sheetCount, greaterThan(3));
      expect(r.lines.map((l) => l.text).join(), text);
      // Ranges tile the text with no gap or overlap.
      var at = 0;
      for (final l in r.lines) {
        expect(l.start, at);
        expect(l.end, at + l.text.length);
        at = l.end;
      }
      expect(at, text.length);
    });

    test('no line is wider than the writing area', () {
      final page = pageWith(text);
      final width = NoteLayout.contentRect(page.paper).width;
      final r = paginate(page);
      for (final l in r.lines) {
        expect(l.width, lessThanOrEqualTo(width + 0.01), reason: l.text);
      }
      // Lines are full: most use most of the width (the text wraps, it is
      // not broken early).
      final wrapped = r.lines.where((l) => !l.text.endsWith('\n')).toList();
      final full = wrapped.where((l) => l.width > width * 0.7).length;
      expect(full / wrapped.length, greaterThan(0.9));
    });

    test('sheets are full, the first two lines short for the title', () {
      final page = pageWith(text);
      final r = paginate(page);
      final per = NoteLayout.linesPerSheet(page.paper);
      expect(r.linesPerSheet, per);
      expect(r.sheets.first.length, per - NoteLayout.headerLines);
      for (final s in r.sheets.sublist(1, r.sheetCount - 1)) {
        expect(s.length, per);
      }
      expect(r.sheets.last, isNotEmpty);
      final total = r.lines.length;
      expect(r.sheetCount, ((total + NoteLayout.headerLines) / per).ceil());
    });

    test('a line never spans two paragraphs; paragraphs keep their order', () {
      final r = paginate(pageWith(text));
      final paragraphs = text.split('\n');
      for (final l in r.lines) {
        expect('\n'.allMatches(l.text.substring(0, math.max(0, l.text.length - 1))), isEmpty);
        expect(paragraphs[l.paragraph], contains(l.printed.trimLeft()));
      }
      final indexes = r.lines.map((l) => l.paragraph).toList();
      for (var i = 1; i < indexes.length; i++) {
        expect(indexes[i] - indexes[i - 1], inInclusiveRange(0, 1));
      }
      expect(indexes.last, paragraphs.length - 1);
    });

    test('a word longer than a line is broken, not lost', () {
      final word = List.filled(60, 'تجربة').join();
      final r = paginate(pageWith('بداية $word نهاية'));
      expect(r.lines.length, greaterThan(2));
      expect(r.lines.map((l) => l.text).join(), 'بداية $word نهاية');
    });

    test('smaller paper or wider lines take more sheets', () {
      final a4 = paginate(pageWith(text)).sheetCount;
      final a5 = paginate(pageWith(text, paper: PaperSpec.sized('a5'))).sheetCount;
      expect(a5, greaterThan(a4 * 2));
      final wide = paginate(pageWith(text, paper: PaperSpec()..spacingPt = PaperSpacing.wide.points)).sheetCount;
      expect(wide, greaterThan(a4));
      // Landscape: wider lines, fewer per sheet.
      final land = paginate(pageWith(text, paper: PaperSpec()..landscape = true));
      expect(land.linesPerSheet, lessThan(NoteLayout.linesPerSheet(PaperSpec())));
    });

    test('empty and nearly empty pages', () {
      final empty = paginate(pageWith(''));
      expect(empty.sheetCount, 1);
      expect(empty.lines.single.text, '');
      final trailing = paginate(pageWith('سطر\n'));
      expect(trailing.lines.map((l) => l.text).toList(), ['سطر\n', '']);
    });

    test('placeOf maps text lines to sheets and slots', () {
      final p = PaperSpec();
      final first = NoteLayout.firstSheetLines(p), per = NoteLayout.linesPerSheet(p);
      expect(NoteLayout.placeOf(p, 0), (0, NoteLayout.headerLines));
      expect(NoteLayout.placeOf(p, first - 1), (0, per - 1));
      expect(NoteLayout.placeOf(p, first), (1, 0));
      expect(NoteLayout.placeOf(p, first + per), (2, 0));
    });
  });

  group('pdf', () {
    test('one PDF page per sheet, at the paper size in points', () async {
      final page = pageWith(longArabicText(paragraphs: 30));
      final r = paginate(page);
      final pdf = sf.PdfDocument(inputBytes: await NotePdf.render(page));
      expect(pdf.pages.count, r.sheetCount);
      for (var i = 0; i < pdf.pages.count; i++) {
        expect(pdf.pages[i].size.width, closeTo(595.28, 0.5));
        expect(pdf.pages[i].size.height, closeTo(841.89, 0.5));
      }
      pdf.dispose();

      final letter = pageWith('ورقة واحدة', paper: PaperSpec.sized('letter')..landscape = true);
      final one = sf.PdfDocument(inputBytes: await NotePdf.render(letter));
      expect(one.pages.count, 1);
      expect(one.pages[0].size, const Size(792, 612));
      one.dispose();
    });

    test('each sheet prints its own lines, in order, on their slots', () async {
      final page = pageWith(longArabicText(paragraphs: 30));
      final r = paginate(page);
      final drawn = <(int, String, Rect, double)>[];
      await NotePdf.render(page, onDraw: (s, t, b, y) => drawn.add((s, t, b, y)));
      // Title and date first, on the first sheet.
      expect(drawn[0].$1, 0);
      expect(drawn[0].$2, page.title);
      expect(drawn[1].$2, NotePdf.dateLabel(page));
      final body = drawn.sublist(2);
      final expected = [
        for (final (s, lines) in r.sheets.indexed)
          for (final l in lines)
            if (l.printed.trim().isNotEmpty) (s, l.printed),
      ];
      expect([for (final d in body) (d.$1, d.$2)], expected);

      final content = NoteLayout.contentRect(page.paper);
      // Each line's baseline is exactly where the editor has it: on its slot.
      var bi = 0;
      for (final (s, lines) in r.sheets.indexed) {
        for (final (i, l) in lines.indexed) {
          if (l.printed.trim().isEmpty) continue;
          final slot = (s == 0 ? NoteLayout.headerLines : 0) + i;
          expect(body[bi].$1, s);
          expect(body[bi].$4, closeTo(NoteLayout.slotTop(page.paper, slot) + r.baseline, 1e-9));
          bi++;
        }
      }
      for (var s = 0; s < r.sheetCount; s++) {
        final onSheet = body.where((d) => d.$1 == s).map((d) => d.$3).toList();
        for (final b in onSheet) {
          // Right-aligned for Arabic, inside the page.
          expect(b.right, closeTo(content.right, 0.01));
          expect(b.left, greaterThanOrEqualTo(content.left - 2));
          expect(b.bottom, lessThanOrEqualTo(page.paper.size.height));
        }
      }
    });

    test('English pages are left-aligned', () async {
      final page = pageWith('Lecture notes\nSecond line', rtl: false);
      final drawn = <Rect>[];
      await NotePdf.render(page, onDraw: (s, t, b, y) => drawn.add(b));
      final content = NoteLayout.contentRect(page.paper);
      for (final b in drawn) {
        expect(b.left, content.left);
      }
    });

    test('paper geometry: ruled lines under each slot, margin on the reading side', () {
      final p = PaperSpec();
      final lines = NotePdf.paperLines(p, true, 14);
      expect(lines.length, NoteLayout.linesPerSheet(p));
      expect(lines.first.$1.dy, closeTo(NoteLayout.slotTop(p, 0) + NoteLayout.ruleOffset(p, 14), 1e-9));
      expect(lines[1].$1.dy - lines[0].$1.dy, closeTo(p.spacingPt, 1e-9));
      expect(NotePdf.marginLine(p, true)!.$1.dx, greaterThan(NoteLayout.contentRect(p).right));
      expect(NotePdf.marginLine(p, false)!.$1.dx, lessThan(NoteLayout.contentRect(p).left));

      final grid = PaperSpec(style: PaperStyle.grid, spacingPt: PaperSpacing.metric5.points);
      final g = NotePdf.paperLines(grid, true, 14);
      final verticals = g.where((l) => l.$1.dx == l.$2.dx).map((l) => l.$1.dx).toList();
      // A grid line on the start edge of the writing area.
      expect(verticals.any((x) => (x - NoteLayout.contentRect(grid).right).abs() < 1e-6), isTrue);
      final dots = PaperSpec(style: PaperStyle.dots, spacingPt: PaperSpacing.metric5.points);
      expect(NotePdf.paperLines(dots, true, 14), isEmpty);
      expect(NotePdf.paperDots(dots, true).length, greaterThan(1000));
    });
  });

  group('model', () {
    test('notebooks and pages round trip', () {
      final nb = Notebook(id: 'n', title: 'الفصل الأول', updated: DateTime(2026), color: const Color(0xFF00838F));
      nb.sections.add(
        NoteSection(
          id: 's',
          title: 'الرياضيات',
          color: NotebookOps.sectionColors[1],
          pages: [
            PageRef(id: 'a', title: 'أ'),
            PageRef(id: 'b', title: 'ب', level: 1),
          ],
        ),
      );
      final back = Notebook.fromMap(nb.toMap());
      expect(back.toMap(), nb.toMap());
      expect(back.pageIds, ['a', 'b']);

      final page = pageWith(
        'نص',
        paper: PaperSpec(style: PaperStyle.dots, pageColor: const Color(0xFFFFF8E1)),
      );
      final p2 = NotePage.fromMap(page.toMap());
      expect(p2.toMap(), page.toMap());
      expect(p2.paper.style, PaperStyle.dots);
    });

    test('pages and subpages', () {
      final s = NoteSection(id: 's', title: '', color: NotebookOps.sectionColors.first);
      for (final id in ['a', 'b', 'c']) {
        NotebookOps.insertPage(s, PageRef(id: id));
      }
      NotebookOps.insertPage(s, PageRef(id: 'a1'), after: 'a', sub: true);
      NotebookOps.insertPage(s, PageRef(id: 'a2'), after: 'a', sub: true);
      String order() => s.pages.map((p) => '${p.id}${p.level}').join(' ');
      expect(order(), 'a0 a11 a21 b0 c0');
      // A page added after a page goes after its subpages.
      NotebookOps.insertPage(s, PageRef(id: 'x'), after: 'a');
      expect(order(), 'a0 a11 a21 x0 b0 c0');
      // Moving a page moves its subpages with it.
      expect(NotebookOps.move(s, 'a', 1), isTrue);
      expect(order(), 'x0 a0 a11 a21 b0 c0');
      expect(NotebookOps.move(s, 'a2', -1), isTrue);
      expect(order(), 'x0 a0 a21 a11 b0 c0');
      expect(NotebookOps.move(s, 'a2', -1), isFalse); // first subpage
      // Indent and outdent.
      expect(NotebookOps.indent(s, 'b'), isTrue);
      expect(order(), 'x0 a0 a21 a11 b1 c0');
      expect(NotebookOps.indent(s, 'x'), isFalse); // nothing above
      expect(NotebookOps.outdent(s, 'b'), isTrue);
      // Deleting a page deletes its subpages.
      expect(NotebookOps.removePage(s, 'a'), ['a', 'a2', 'a1']);
      expect(order(), 'x0 b0 c0');
    });
  });

  test('the fixture font is real', () {
    // Guard: with the test font every glyph is a square box and line breaks
    // would mean nothing. A real Arabic font draws alif far narrower than meem.
    double w(String t) => paginate(pageWith(t)).lines.first.width;
    expect(w('اااااااا'), lessThan(w('مممممممم') * 0.7));
  });
}
