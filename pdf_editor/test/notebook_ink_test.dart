import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:arabic_pdf_editor/core/notebook/note_ink.dart';
import 'package:arabic_pdf_editor/core/notebook/note_layout.dart';
import 'package:arabic_pdf_editor/core/notebook/note_pdf.dart';
import 'package:arabic_pdf_editor/core/notebook/note_tags.dart';
import 'package:arabic_pdf_editor/core/notebook/notebook_model.dart';
import 'package:arabic_pdf_editor/core/notebook/paper.dart';
import 'package:arabic_pdf_editor/features/notebook/ink_editor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'notebook_fixtures.dart';

NoteStroke stroke(String id, List<Offset> pts, {String surface = NoteSurface.text, bool hl = false, double w = 2}) =>
    NoteStroke(id: id, surface: surface, points: pts, color: const Color(0xFF1565C0), width: w, highlighter: hl);

List<Offset> line(Offset a, Offset b, [int n = 20]) => [for (var i = 0; i <= n; i++) Offset.lerp(a, b, i / n)!];

void main() {
  group('model', () {
    test('surfaces', () {
      expect(NoteSurface.parsePdf(NoteSurface.text), isNull);
      expect(NoteSurface.parsePdf(NoteSurface.pdf('a:b', 3)), ('a:b', 3));
      expect(NoteSurface.parsePdf('pdf:x'), isNull);
    });

    test('a highlighter never paints opaque', () {
      final s = stroke('a', [Offset.zero], hl: true);
      expect(s.paint.a, closeTo(NoteStroke.highlighterAlpha, 0.01));
      s.color = const Color(0x22FF0000);
      expect(s.paint.a, closeTo(0x22 / 255, 0.01));
      expect(stroke('b', [Offset.zero]).paint.a, 1);
    });

    test('round trip, with nothing stored for an empty drawing', () {
      final d = NoteDrawing(
        strokes: [
          stroke('s1', line(const Offset(10, 10), const Offset(80, 40), 4)),
          stroke('s2', [const Offset(5, 5)], hl: true, surface: NoteSurface.pdf('att', 1), w: 12),
        ],
        boxes: [
          NoteImage(
            id: 'i',
            surface: NoteSurface.text,
            rect: const Rect.fromLTWH(10, 200, 120, 80),
            rotation: 30,
            file: 'x.png',
          ),
          NoteTable(
            id: 't',
            surface: NoteSurface.text,
            rect: const Rect.fromLTWH(20, 400, 200, 60),
            cells: [
              ['المادة', 'الدرجة'],
              ['Physics 101', '95'],
            ],
            header: false,
          ),
        ],
        attachments: [
          NoteAttachment(id: 'att', file: 'f.pdf', name: 'slides.pdf', pages: const [Size(842, 595), Size(595, 842)]),
        ],
      );
      final page = NotePage(id: 'p', created: DateTime(2026), updated: DateTime(2026), drawing: d);
      final back = NotePage.fromMap(page.toMap()).drawing;
      expect(back.toMap(), d.toMap());
      expect(back.strokes[1].highlighter, isTrue);
      expect((back.boxes[0] as NoteImage).rotation, 30);
      expect((back.boxes[1] as NoteTable).cells[1][0], 'Physics 101');
      expect((back.boxes[1] as NoteTable).header, isFalse);
      expect(back.attachments.single.pages[0], const Size(842, 595));
      expect(back.files, {'x.png', 'f.pdf'});
      expect(NotePage(id: 'q', created: DateTime(2026), updated: DateTime(2026)).toMap().containsKey('ink'), isFalse);
      // Pages saved before 5.3 open with an empty drawing.
      expect(NotePage.fromMap({'id': 'old', 'text': 'x'}).drawing.isEmpty, isTrue);
    });

    test('eraser: whole strokes, or just the part it passes over', () {
      final d = NoteDrawing(
        strokes: [
          stroke('a', line(const Offset(0, 0), const Offset(100, 0))),
          stroke('b', line(const Offset(0, 50), const Offset(100, 50))),
          stroke('c', line(const Offset(0, 0), const Offset(100, 0)), surface: NoteSurface.pdf('x', 0)),
        ],
      );
      expect(d.eraseStrokes(NoteSurface.text, const Offset(50, 200), 5), isFalse);
      expect(d.eraseStrokes(NoteSurface.text, const Offset(50, 3), 4), isTrue);
      expect(d.strokes.map((s) => s.id), ['b', 'c'], reason: 'only the touched stroke, only on its surface');

      var n = 0;
      expect(d.erasePartial(NoteSurface.text, const Offset(50, 50), 6, () => 'n${n++}'), isTrue);
      final pieces = d.strokesOn(NoteSurface.text).toList();
      expect(pieces.map((s) => s.id), ['b', 'n0']);
      expect(pieces[0].points.last.dx, lessThan(50 - 6));
      expect(pieces[1].points.first.dx, greaterThan(50 + 6));
      expect(pieces[0].points.first, Offset.zero.translate(0, 50));
      expect(pieces[1].points.last, const Offset(100, 50));
      // The pieces keep the stroke's place in the drawing order.
      expect(d.strokes.last.id, 'c');
      // A cut off end leaves one piece; a dot under the eraser goes.
      d.strokes.add(stroke('dot', [const Offset(300, 300)]));
      d.erasePartial(NoteSurface.text, const Offset(300, 300), 3, () => 'm');
      expect(d.strokes.where((s) => s.id == 'dot'), isEmpty);
    });

    test('lasso takes strokes mostly inside and boxes by their centre', () {
      final d = NoteDrawing(
        strokes: [
          stroke('in', line(const Offset(20, 20), const Offset(60, 60))),
          stroke('half', line(const Offset(60, 60), const Offset(300, 60))),
          stroke('other', line(const Offset(20, 20), const Offset(60, 60)), surface: NoteSurface.pdf('a', 0)),
        ],
        boxes: [
          NoteImage(id: 'img', surface: NoteSurface.text, rect: const Rect.fromLTWH(70, 10, 60, 30), file: 'f'),
          NoteImage(id: 'far', surface: NoteSurface.text, rect: const Rect.fromLTWH(400, 400, 60, 30), file: 'f'),
        ],
      );
      final poly = [const Offset(0, 0), const Offset(150, 0), const Offset(150, 100), const Offset(0, 100)];
      expect(d.lasso(NoteSurface.text, poly), {'in', 'img'});
      expect(d.lasso(NoteSurface.text, poly.take(2).toList()), isEmpty);
      expect(
        pointInPolygon(const Offset(75, 50), [const Offset(0, 0), const Offset(150, 0), const Offset(75, 100)]),
        isTrue,
      );
      expect(
        pointInPolygon(const Offset(5, 90), [const Offset(0, 0), const Offset(150, 0), const Offset(75, 100)]),
        isFalse,
      );
    });

    test('transform moves, scales and turns strokes and boxes alike', () {
      final d = NoteDrawing(
        strokes: [
          stroke('s', [const Offset(10, 0), const Offset(20, 0)], w: 2),
        ],
        boxes: [
          NoteTable(
            id: 't',
            surface: NoteSurface.text,
            rect: const Rect.fromLTWH(-10, -5, 20, 10),
            cells: NoteTable.blank(2, 2),
          ),
        ],
      );
      d.transform({'s', 't'}, const NoteTransform(scale: 2, degrees: 90, offset: Offset(5, 5)));
      final s = d.strokes.single;
      expect(s.points[0].dx, closeTo(5, 1e-9));
      expect(s.points[0].dy, closeTo(25, 1e-9));
      expect(s.points[1].dy, closeTo(45, 1e-9));
      expect(s.width, 4);
      final t = d.boxes.single;
      expect(t.rect.center, const Offset(5, 5));
      expect(t.rect.size, const Size(40, 20));
      expect(t.rotation, 90);
      // Turned 90°, the box stands upright.
      expect(t.bounds.width, closeTo(20, 1e-9));
      expect(t.bounds.height, closeTo(40, 1e-9));
      expect(t.contains(const Offset(5, 22)), isTrue);
      expect(t.contains(const Offset(22, 5)), isFalse);
      expect(NoteTransform.identity.isIdentity, isTrue);
    });

    test('duplicate, delete and dropping an inserted PDF with its notes', () {
      final pdf = NoteSurface.pdf('a', 0);
      final d = NoteDrawing(
        strokes: [
          stroke('s', line(Offset.zero, const Offset(10, 10))),
          stroke('p', [Offset.zero], surface: pdf),
        ],
        boxes: [NoteImage(id: 'i', surface: pdf, rect: const Rect.fromLTWH(0, 0, 10, 10), file: 'f')],
        attachments: [
          NoteAttachment(id: 'a', file: 'a.pdf', name: 'a', pages: const [Size(100, 100)]),
        ],
      );
      var n = 0;
      final copies = d.duplicate({'s'}, const Offset(5, 5), () => 'c${n++}');
      expect(copies, {'c0'});
      expect(d.strokes.firstWhere((s) => s.id == 'c0').points.first, const Offset(5, 5));
      expect(d.boundsOf({'s', 'c0'})!.bottomRight.dx, greaterThan(15));
      expect(d.remove({'c0'}), isTrue);
      expect(d.remove({'nope'}), isFalse);
      d.removeAttachment('a');
      expect(d.attachments, isEmpty);
      expect(d.strokes.map((s) => s.id), ['s']);
      expect(d.boxes, isEmpty);
    });

    test('undo and redo restore whole drawings, capped', () {
      final h = InkHistory(limit: 3);
      var d = NoteDrawing();
      expect(h.canUndo, isFalse);
      for (var i = 0; i < 5; i++) {
        h.push(d);
        d = d.copy()..strokes.add(stroke('$i', [Offset(i * 1.0, 0)]));
      }
      expect(d.strokes.length, 5);
      d = h.undo(d)!;
      d = h.undo(d)!;
      expect(d.strokes.map((s) => s.id), ['0', '1', '2']);
      expect(h.canRedo, isTrue);
      d = h.redo(d)!;
      expect(d.strokes.length, 4);
      d = h.undo(d)!;
      d = h.undo(d)!;
      expect(h.canUndo, isFalse, reason: 'only the last 3 changes are kept');
      expect(h.undo(d), isNull);
      // A new change clears what could be redone.
      h.push(d);
      expect(h.canRedo, isFalse);
      // The history keeps copies: changing the drawing never changes them.
      final keep = NoteDrawing(
        strokes: [
          stroke('k', [Offset.zero]),
        ],
      );
      final hh = InkHistory()..push(keep);
      keep.strokes.first.points = [const Offset(9, 9)];
      expect(hh.undo(keep)!.strokes.first.points, [Offset.zero]);
    });

    test('the smoothed curve starts and ends at the samples', () {
      expect(strokeCurve([Offset.zero]), isEmpty);
      final pts = line(Offset.zero, const Offset(100, 30), 7);
      final c = strokeCurve(pts);
      expect(c.first.$1, pts.first);
      expect(c.last.$3, pts.last);
      for (var i = 1; i < c.length; i++) {
        expect(c[i].$1, c[i - 1].$3);
      }
    });
  });

  group('editor', () {
    InkEditor editor({void Function()? changed}) => InkEditor(
      NotePage(id: 'p', created: DateTime(2026), updated: DateTime(2026)),
      onChanged: changed ?? () {},
    );

    test('a stroke is one undo step; a cancelled one leaves nothing', () {
      var saves = 0;
      final e = editor(changed: () => saves++)..tool = NoteTool.pen;
      e.down(NoteSurface.text, const Offset(10, 10));
      e.move(NoteSurface.text, const Offset(10.2, 10)); // too short to keep
      e.move(NoteSurface.text, const Offset(30, 10));
      e.move(NoteSurface.pdf('x', 0), const Offset(90, 90)); // another surface: ignored
      e.up();
      expect(e.drawing.strokes.single.points, [const Offset(10, 10), const Offset(30, 10)]);
      expect(saves, 1);
      e.down(NoteSurface.text, const Offset(50, 50));
      e.move(NoteSurface.text, const Offset(80, 50));
      e.cancel();
      expect(e.drawing.strokes, hasLength(1));
      expect(saves, 1);
      e.undo();
      expect(e.drawing.strokes, isEmpty);
      e.redo();
      expect(e.drawing.strokes, hasLength(1));
      // The typing tool draws nothing.
      e.tool = NoteTool.type;
      e.down(NoteSurface.text, const Offset(1, 1));
      e.up();
      expect(e.drawing.strokes, hasLength(1));
    });

    test('the eraser and handles reach as far on screen whatever the scale', () {
      final e = editor()..tool = NoteTool.pen;
      e.down(NoteSurface.text, const Offset(0, 0));
      e.move(NoteSurface.text, const Offset(100, 0));
      e.up();
      e.tool = NoteTool.eraser;
      e.pointsPerPixel = (_) => 0.5; // zoomed in: 12 px is 6 points
      e.down(NoteSurface.text, const Offset(50, 9));
      e.up();
      expect(e.drawing.strokes, hasLength(1));
      e.pointsPerPixel = (_) => 1.5; // a phone: 12 px is 18 points
      e.down(NoteSurface.text, const Offset(50, 9));
      e.up();
      expect(e.drawing.strokes, isEmpty);
    });

    test('dragging the turn handle turns the selection about its centre', () {
      final e = editor()..tool = NoteTool.pen;
      e.down(NoteSurface.text, const Offset(100, 100));
      e.move(NoteSurface.text, const Offset(200, 100));
      e.up();
      e.tool = NoteTool.lasso;
      e.down(NoteSurface.text, const Offset(150, 101)); // a tap on it
      e.up();
      expect(e.selected, hasLength(1));
      final (box, rotate, _) = e.handles()!;
      final c = box.center;
      e.down(NoteSurface.text, rotate);
      // A quarter turn clockwise, around the centre.
      e.move(NoteSurface.text, c + Offset((rotate - c).distance, 0));
      e.up();
      final pts = e.drawing.strokes.single.points;
      expect(pts.first.dx, closeTo(150, 1e-6));
      expect(pts.first.dy, closeTo(50, 1e-6));
      expect(pts.last.dy, closeTo(150, 1e-6));
      e.undo();
      expect(e.drawing.strokes.single.points.first, const Offset(100, 100));
      expect(e.selected, isEmpty, reason: 'undo drops the selection');
    });
  });

  group('writing area → sheets', () {
    final p = PaperSpec();
    final top = NoteLayout.contentRect(p).top, sp = p.spacingPt, per = NoteLayout.linesPerSheet(p);

    test('a point keeps its slot and its place in the slot', () {
      expect(NoteLayout.sheetOf(p, const Offset(50, 100)), (0, const Offset(50, 100)));
      final y = top + (per + 2.5) * sp;
      final (s, at) = NoteLayout.sheetOf(p, Offset(70, y));
      expect(s, 1);
      expect(at.dy, closeTo(top + 2.5 * sp, 1e-9));
      expect(NoteLayout.sheetOf(p, Offset(0, top + (2 * per + 1) * sp)).$1, 2);
    });

    test('matches where the text puts its lines', () {
      // Slot g of the editor is text line g − header; both land on the
      // same sheet and height.
      for (final g in [0, per - 1, per, per + 7, 3 * per + 4]) {
        final y = top + (g + 0.5) * sp;
        final (sheet, at) = NoteLayout.sheetOf(p, Offset(0, y));
        if (g < NoteLayout.headerLines) continue;
        final (s2, slot) = NoteLayout.placeOf(p, g - NoteLayout.headerLines);
        expect(sheet, s2, reason: 'slot $g');
        expect(at.dy, closeTo(NoteLayout.slotTop(p, slot) + 0.5 * sp, 1e-9), reason: 'slot $g');
      }
    });

    test('a line across a sheet break is cut there', () {
      final a = Offset(100, top + (per - 1) * sp), b = Offset(300, top + (per + 1) * sp);
      final parts = NoteLayout.splitBySheet(p, [a, b]);
      expect(parts.map((e) => e.$1), [0, 1]);
      final bottom = top + per * sp;
      expect((parts[0].$2.last - Offset(200, bottom)).distance, lessThan(1e-9));
      expect((parts[1].$2.first - Offset(200, top)).distance, lessThan(1e-9));
      expect(parts[1].$2.last.dy, closeTo(top + sp, 1e-9));
      // Back up again, and over two breaks at once.
      final c = Offset(100, top + (2 * per + 1) * sp);
      expect(NoteLayout.splitBySheet(p, [b, c, a]).map((e) => e.$1), [1, 2, 1, 0]);
      expect(NoteLayout.splitBySheet(p, [a]).single.$2, [a]);
    });
  });

  group('pdf', () {
    setUpAll(() async {
      await loadNotebookFonts();
      await rx.pdfrxInitialize();
    });

    NotePage page({String? text, NoteDrawing? drawing, List<NoteTag>? tags}) => NotePage(
      id: 'p',
      created: DateTime(2026, 12, 25, 9, 30),
      updated: DateTime(2026, 12, 25),
      title: 'Ink',
      text: text ?? 'سطر أول OneNote\nالسطر الثاني Physics 101',
      tags: tags,
      drawing: drawing,
    );

    /// A slide-sized PDF with searchable words and a red box.
    Uint8List slides() {
      final doc = sf.PdfDocument();
      doc.pageSettings
        ..size = const Size(400, 300)
        ..orientation = sf.PdfPageOrientation.landscape
        ..margins.all = 0;
      for (var i = 0; i < 2; i++) {
        final g = doc.pages.add().graphics;
        g.drawString(
          'Slide ${i + 1} vectors',
          sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 18),
          bounds: const Rect.fromLTWH(20, 20, 300, 30),
        );
        g.drawRectangle(brush: sf.PdfSolidBrush(sf.PdfColor(220, 0, 0)), bounds: const Rect.fromLTWH(300, 200, 60, 60));
      }
      final out = Uint8List.fromList(doc.saveSync());
      doc.dispose();
      return out;
    }

    Future<List<(String, img.Image)>> look(Uint8List pdf) async {
      final doc = await rx.PdfDocument.openData(pdf);
      try {
        return [
          for (final pg in doc.pages)
            await () async {
              final text = (await pg.loadText())?.fullText ?? '';
              final r = (await pg.render(fullWidth: pg.width, fullHeight: pg.height))!;
              final im = img.Image.fromBytes(
                width: r.width,
                height: r.height,
                bytes: r.pixels.buffer,
                order: img.ChannelOrder.bgra,
              );
              r.dispose();
              return (text, im);
            }(),
        ];
      } finally {
        await doc.dispose();
      }
    }

    test('ink lands where it was drawn; the text layer is unchanged', () async {
      final p = PaperSpec();
      final top = NoteLayout.contentRect(p).top, sp = p.spacingPt, per = NoteLayout.linesPerSheet(p);
      final pen = stroke('pen', line(Offset(100, top + 5 * sp), Offset(300, top + 5 * sp)), w: 3);
      // Down past the first sheet: the export grows a sheet for it.
      final late = stroke('late', line(Offset(100, top + (per + 3) * sp), Offset(200, top + (per + 3) * sp)));
      final hl = stroke('hl', line(Offset(60, top + 2.5 * sp), Offset(500, top + 2.5 * sp)), hl: true, w: 14)
        ..color = const Color(0xFFFFEB3B);
      final drawn = <(int, String, List<Offset>)>[];
      final plain = await NotePdf.render(page());
      final inked = await NotePdf.render(
        page(drawing: NoteDrawing(strokes: [hl, pen, late])),
        onStroke: (s, id, pts) => drawn.add((s, id, pts)),
      );
      expect(drawn.map((d) => (d.$1, d.$2)), [(0, 'hl'), (0, 'pen'), (1, 'late')]);
      expect(drawn[2].$3.first.dy, closeTo(top + 3 * sp, 1e-9));

      final a = await look(plain), b = await look(inked);
      expect(a.length, 1);
      expect(b.length, 2);
      expect(b[0].$1, a[0].$1, reason: 'ink adds no text');
      expect(b[0].$1, contains('OneNote'));
      final im = b[0].$2;
      final k = im.width / p.size.width;
      // The pen is opaque blue, where it was drawn.
      final px = im.getPixel((200 * k).round(), ((top + 5 * sp) * k).round());
      expect(px.b, greaterThan(150));
      expect(px.r, lessThan(60));
      // The highlighter is see-through yellow: lighter than solid, still yellow.
      final h = im.getPixel((540 * k).round() ~/ 1.2, ((top + 2.5 * sp) * k).round());
      expect(h.r, greaterThan(200));
      expect(h.b, lessThan(215));
      expect(h.b, greaterThan(100));
      final second = b[1].$2;
      final q = second.getPixel((150 * k).round(), ((top + 3 * sp) * k).round());
      expect(q.b, greaterThan(150));
    });

    test('the highlighter is drawn under the text, the pen over it', () async {
      final p = PaperSpec();
      final sp = p.spacingPt;
      // Across the whole first text line.
      final y = NoteLayout.slotTop(p, NoteLayout.headerLines) + sp / 2;
      final mark = stroke('m', line(Offset(20, y), Offset(p.size.width - 20, y)), hl: true, w: sp);
      // Pixels tell the order: inside a letter the colour stays dark.
      final bytes = await NotePdf.render(page(drawing: NoteDrawing(strokes: [mark])));
      final im = (await look(bytes)).first.$2;
      final k = im.width / p.size.width;
      var darkest = 255;
      for (var x = 40; x < p.size.width - 40; x++) {
        final c = im.getPixel((x * k).round(), (y * k).round());
        darkest = math.min(darkest, c.r.toInt());
      }
      expect(darkest, lessThan(110), reason: 'letters stay dark: the highlight is under them');
    });

    test('inserted PDF pages follow, at their size, with their text and notes on top', () async {
      final att = NoteAttachment(
        id: 'a',
        file: 'slides.pdf',
        name: 'slides.pdf',
        pages: const [Size(400, 300), Size(400, 300)],
      );
      final on1 = NoteSurface.pdf('a', 1);
      final d = NoteDrawing(
        attachments: [att],
        strokes: [
          stroke('ink', line(const Offset(40, 150), const Offset(200, 150)), surface: on1, w: 4),
          stroke('hl', line(const Offset(290, 230), const Offset(370, 230)), surface: on1, hl: true, w: 20),
        ],
      );
      final src = slides();
      final drawn = <(int, String)>[];
      final bytes = await NotePdf.render(
        page(drawing: d),
        pdfs: (f) => f == 'slides.pdf' ? src : null,
        onStroke: (s, id, _) => drawn.add((s, id)),
      );
      expect(drawn, [(2, 'hl'), (2, 'ink')]);
      final pages = await look(bytes);
      expect(pages.length, 3);
      expect(pages[1].$1, contains('Slide 1 vectors'));
      expect(pages[2].$1, contains('Slide 2 vectors'));
      expect(pages[0].$1, contains('OneNote'));
      final doc = sf.PdfDocument(inputBytes: bytes);
      expect(doc.pages[1].size, const Size(400, 300));
      expect(doc.pages[0].size.width, closeTo(PaperSpec().size.width, 0.01));
      expect(doc.pages[0].size.height, closeTo(PaperSpec().size.height, 0.01));
      doc.dispose();
      final im = pages[2].$2;
      final k = im.width / 400;
      final ink = im.getPixel((120 * k).round(), (150 * k).round());
      expect(ink.b, greaterThan(150));
      // The highlighter over the red box multiplies with it: still red-dark.
      final over = im.getPixel((330 * k).round(), (230 * k).round());
      expect(over.r, greaterThan(100));
      expect(over.g, lessThan(60));
      // A missing file still gives its (blank) pages and the notes on them.
      final missing = await look(await NotePdf.render(page(drawing: d), pdfs: (_) => null));
      expect(missing.length, 3);
      expect(missing[2].$1, isNot(contains('Slide')));
    });

    test('pictures and tables are placed and turned; table text is searchable', () async {
      final p = PaperSpec();
      final top = NoteLayout.contentRect(p).top, sp = p.spacingPt, per = NoteLayout.linesPerSheet(p);
      final picture = img.Image(width: 40, height: 20);
      img.fill(picture, color: img.ColorRgb8(0, 160, 0));
      final png = Uint8List.fromList(img.encodePng(picture));
      final table = NoteTable(
        id: 't',
        surface: NoteSurface.text,
        rect: Rect.fromLTWH(80, top + 8 * sp, 300, 3 * sp),
        cells: [
          ['المادة', 'Grade'],
          ['الفيزياء', 'Physics 101'],
          ['', '95'],
        ],
      );
      final photo = NoteImage(
        id: 'i',
        surface: NoteSurface.text,
        rect: Rect.fromLTWH(100, top + (per + 2) * sp, 120, 60),
        rotation: 90,
        file: 'g.png',
      );
      final boxes = <(int, String, Rect)>[];
      final bytes = await NotePdf.render(
        page(drawing: NoteDrawing(boxes: [table, photo])),
        images: (f) => f == 'g.png' ? png : null,
        onBox: (s, id, r) => boxes.add((s, id, r)),
      );
      expect(boxes.map((b) => (b.$1, b.$2)), [(0, 't'), (1, 'i')]);
      final pages = await look(bytes);
      expect(pages.length, 2);
      for (final w in ['Grade', 'Physics 101', '95']) {
        expect(pages[0].$1, contains(w));
      }
      final im = pages[1].$2;
      final k = im.width / p.size.width;
      final c = boxes[1].$3.center;
      // Turned 90°: green above and below the centre, past its unturned height.
      for (final dy in [-50.0, 0.0, 50.0]) {
        final px = im.getPixel((c.dx * k).round(), ((c.dy + dy) * k).round());
        expect(px.g, greaterThan(120), reason: 'dy $dy');
        expect(px.r, lessThan(60));
      }
      final side = im.getPixel(((c.dx + 50) * k).round(), (c.dy * k).round());
      expect(side.g, greaterThan(200), reason: 'not green beside it');
      expect(side.r, greaterThan(200));
    });

    test('everything still goes through one batch; fonts stay shared', () async {
      final d = NoteDrawing(
        boxes: [
          NoteTable(
            id: 't',
            surface: NoteSurface.text,
            rect: const Rect.fromLTWH(60, 300, 300, 60),
            cells: [
              ['a', 'ب'],
              ['ج', 'd'],
            ],
            // A bold header row brings the bold face: a font of its own.
            header: false,
          ),
        ],
        strokes: [for (var i = 0; i < 60; i++) stroke('$i', line(Offset(40, 200.0 + i), Offset(300, 200.0 + i), 30))],
      );
      final plain = await NotePdf.render(page(text: longArabicText(paragraphs: 30)));
      final inked = await NotePdf.render(page(text: longArabicText(paragraphs: 30), drawing: d));
      // Ink and a small table add little on top of the text.
      expect(inked.length, lessThan(plain.length + 120 * 1024));
      expect(
        String.fromCharCodes(inked).split('/FontFile2').length - 1,
        String.fromCharCodes(plain).split('/FontFile2').length - 1,
        reason: 'no font is embedded twice',
      );
    });

    test('the rotated source page of an inserted PDF is shown upright', () async {
      final doc = sf.PdfDocument();
      doc.pageSettings
        ..size = const Size(300, 400)
        ..margins.all = 0;
      final pg = doc.pages.add();
      pg.graphics.drawRectangle(
        brush: sf.PdfSolidBrush(sf.PdfColor(0, 0, 220)),
        bounds: const Rect.fromLTWH(0, 0, 300, 50),
      );
      pg.rotation = sf.PdfPageRotateAngle.rotateAngle90;
      final src = Uint8List.fromList(doc.saveSync());
      doc.dispose();
      // How PDFium shows the original.
      final want = (await look(src)).single.$2;
      final att = NoteAttachment(
        id: 'r',
        file: 'r.pdf',
        name: 'r',
        pages: [Size(want.width.toDouble(), want.height.toDouble())],
      );
      final got = (await look(
        await NotePdf.render(
          page(drawing: NoteDrawing(attachments: [att])),
          pdfs: (_) => src,
        ),
      ))[1].$2;
      expect((got.width, got.height), (want.width, want.height));
      var differ = 0;
      for (var y = 0; y < want.height; y += 7) {
        for (var x = 0; x < want.width; x += 7) {
          if ((want.getPixel(x, y).b - got.getPixel(x, y).b).abs() > 40) differ++;
        }
      }
      expect(differ, lessThan(5));
    });
  });
}
