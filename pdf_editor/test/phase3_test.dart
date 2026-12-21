import 'dart:io';
import 'dart:ui';

import 'package:arabic_pdf_editor/core/arabic/arabic_text_service.dart';
import 'package:arabic_pdf_editor/core/arabic/text_spec.dart';
import 'package:arabic_pdf_editor/core/editor/edit_project_store.dart';
import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/pdf/overlay_items.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_input.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_page_service.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_stamp_service.dart';
import 'package:arabic_pdf_editor/features/editor/editor_controller.dart';
import 'package:arabic_pdf_editor/shared/image_edit/image_edit_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// Layers, drawing tools, image crop/perspective and page composition.
/// Set `PDF_TEST_OUT=<dir>` to keep the generated PDFs.
void main() {
  late Directory tmp;
  var pdfiumReady = false;

  void keep(String name, List<int> bytes) {
    final dir = Platform.environment['PDF_TEST_OUT'];
    if (dir != null) File('$dir/$name').writeAsBytesSync(bytes);
  }

  String makePdf(String name, int pages) {
    final doc = sf.PdfDocument();
    for (var i = 0; i < pages; i++) {
      doc.pages.add().graphics.drawString(
        '$name ${i + 1}',
        sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 24),
        bounds: const Rect.fromLTWH(40, 40, 300, 40),
      );
    }
    final path = '${tmp.path}/$name.pdf';
    File(path).writeAsBytesSync(doc.saveSync());
    doc.dispose();
    return path;
  }

  setUpAll(() async {
    FontManager.instance.debugSetFonts([
      AppFont(
        id: FontManager.defaultFontId,
        displayName: 'Naskh',
        family: 'NotoNaskhArabic',
        path: File('assets/fonts/NotoNaskhArabic-Regular.ttf').absolute.path,
        boldPath: File('assets/fonts/NotoNaskhArabic-Bold.ttf').absolute.path,
        builtin: true,
      ),
    ]);
    ArabicTextService.instance.preferred = 'compat';
    tmp = Directory.systemTemp.createTempSync('phase3');
    try {
      await rx.pdfrxInitialize();
      pdfiumReady = true;
    } catch (e) {
      // ignore: avoid_print
      print('PDFium unavailable on this host: $e');
    }
  });

  tearDownAll(() => tmp.deleteSync(recursive: true));

  group('overlay items', () {
    test('every kind survives a map round trip', () {
      final items = <OverlayItem>[
        TextItem(
          id: 't',
          page: 1,
          layerId: 'L1',
          position: const Offset(10, 20),
          width: 120,
          text: 'مرحباً بالعالم',
          fontId: 'naskh',
          fontSize: 18,
          color: const Color(0xFF123456),
          align: TextAlignX.center,
          direction: TextDir.rtl,
          bold: true,
        ),
        MarkupItem(
          id: 'm',
          page: 2,
          layerId: 'L1',
          kind: MarkupKind.strike,
          rect: const Rect.fromLTWH(1, 2, 3, 4),
          color: const Color(0x80FF0000),
        ),
        InkItem(
          id: 'i',
          page: 1,
          layerId: 'L2',
          points: const [Offset(0, 0), Offset(5, 5)],
          color: const Color(0x7300FF00),
          width: 12,
          marker: true,
        ),
        ImageItem(id: 'im', page: 3, layerId: 'L2', rect: const Rect.fromLTWH(5, 5, 50, 30), imagePath: '/x.png'),
        NoteItem(id: 'n', page: 1, layerId: 'L2', position: const Offset(7, 8), text: 'ملاحظة'),
        ShapeItem(
          id: 's',
          page: 1,
          layerId: 'L2',
          shape: ShapeKind.arrow,
          start: const Offset(10, 10),
          end: const Offset(100, 60),
          strokeColor: const Color(0xFF0000FF),
          fillColor: const Color(0x33FF0000),
          strokeWidth: 3,
          dashed: true,
        ),
      ];
      for (final i in items) {
        final back = OverlayItem.fromMap(i.toMap())!;
        expect(back.runtimeType, i.runtimeType);
        expect(back.toMap(), i.toMap(), reason: i.typeKey);
      }
      expect(OverlayItem.fromMap({'kind': 'future', 'id': 'x', 'page': 1}), isNull);
    });

    test('shape hit testing', () {
      final rect = ShapeItem(
        id: 'r',
        page: 1,
        shape: ShapeKind.rectangle,
        start: Offset.zero,
        end: const Offset(100, 50),
      );
      expect(rect.hit(const Offset(100, 25), 4), isTrue); // on the edge
      expect(rect.hit(const Offset(50, 25), 4), isFalse); // inside, unfilled
      rect.fillColor = const Color(0xFF000000);
      expect(rect.hit(const Offset(50, 25), 4), isTrue);
      final line = ShapeItem(id: 'l', page: 1, shape: ShapeKind.line, start: Offset.zero, end: const Offset(100, 100));
      expect(line.hit(const Offset(50, 52), 4), isTrue);
      expect(line.hit(const Offset(50, 70), 4), isFalse);
      final oval = ShapeItem(
        id: 'o',
        page: 1,
        shape: ShapeKind.ellipse,
        start: Offset.zero,
        end: const Offset(100, 100),
      );
      expect(oval.hit(const Offset(100, 50), 3), isTrue);
      expect(oval.hit(const Offset(50, 50), 3), isFalse);
    });

    test('partial eraser splits a stroke in two', () {
      final ink = InkItem(
        id: 'a',
        page: 1,
        points: const [Offset(0, 0), Offset(100, 0)],
        color: const Color(0xFF000000),
        width: 2,
      );
      final pieces = ink.eraseAround(const Offset(50, 0), 5);
      expect(pieces, hasLength(2));
      expect(pieces.first.last.dx, lessThan(45));
      expect(pieces.last.first.dx, greaterThan(55));
      // Nothing hit: the original points come back unchanged.
      final untouched = ink.eraseAround(const Offset(50, 40), 5);
      expect(identical(untouched.single, ink.points), isTrue);
    });
  });

  group('editor layers', () {
    InkItem ink(EditorController c, double x) => InkItem(
      id: c.newId(),
      page: 1,
      points: [Offset(x, 10), Offset(x + 20, 10)],
      color: const Color(0xFF000000),
      width: 2,
    );

    test('items go to the active layer; order, hide, lock, merge, undo', () {
      final c = EditorController(defaultFontId: 'naskh', layerName: (n) => 'طبقة $n');
      expect(c.layers.single.name, 'طبقة 1');
      final a = ink(c, 0);
      c.add(a);
      final top = c.addLayer();
      expect(c.layers.map((l) => l.name), ['طبقة 1', 'طبقة 2']);
      final b = ink(c, 0);
      c.add(b);
      expect(b.layerId, top.id);
      expect(c.itemsOnPage(1).map((i) => i.id), [a.id, b.id]);

      // Top layer is hit first; locked layers are skipped.
      expect(c.hitTest(const Offset(10, 10))!.id, b.id);
      c.updateLayer(top, () => top.locked = true);
      expect(c.hitTest(const Offset(10, 10))!.id, a.id);
      expect(c.activeEditable, isFalse);

      // Moving the layer below changes the paint order.
      c.moveLayer(1, 0);
      expect(c.itemsOnPage(1).map((i) => i.id), [b.id, a.id]);
      c.undo();
      expect(c.itemsOnPage(1).map((i) => i.id), [a.id, b.id]);

      // Hidden layers are not flattened.
      final topNow = c.layers.last;
      c.updateLayer(topNow, () => topNow.visible = false);
      expect(c.renderOrder.map((i) => i.id), [a.id]);
      c.updateLayer(topNow, () => topNow.visible = true);

      // Merging bakes the upper layer's relative opacity into its colors.
      c.updateLayer(topNow, () {
        topNow.locked = false;
        topNow.opacity = 0.5;
      });
      c.mergeDown(topNow.id);
      expect(c.layers, hasLength(1));
      final merged = c.items.firstWhere((i) => i.id == b.id) as InkItem;
      expect(merged.opacity, closeTo(0.5, 0.01));
      expect(c.itemsOnPage(1).map((i) => i.id), [a.id, b.id]);

      c.undo();
      expect(c.layers, hasLength(2));
      expect((c.items.firstWhere((i) => i.id == b.id) as InkItem).color.a, 1);
    });

    test('duplicate, z-order, delete layer, partial erase', () {
      final c = EditorController(defaultFontId: 'naskh');
      final a = ink(c, 0), b = ink(c, 50);
      c.add(a);
      c.add(b);
      final copy = c.duplicate(a);
      expect(c.items.map((i) => i.id), [a.id, copy.id, b.id]);
      expect((copy as InkItem).points.first, const Offset(12, 22));
      c.reorderItem(a, toFront: true);
      expect(c.items.last.id, a.id);
      c.reorderItem(a, toFront: false);
      expect(c.items.first.id, a.id);

      c.checkpoint();
      expect(c.erasePartial(const Offset(10, 10), 3), isTrue);
      expect(c.items.whereType<InkItem>().length, 4); // a split in two

      final second = c.addLayer();
      c.add(ink(c, 200));
      c.deleteLayer(second.id);
      expect(c.layers, hasLength(1));
      expect(c.items.length, 4);
    });

    test('projects round-trip through the store', () async {
      final store = MemoryEditProjectStore();
      final c = EditorController(defaultFontId: 'naskh');
      c.add(ink(c, 0));
      final l2 = c.addLayer();
      c.updateLayer(l2, () => l2.opacity = 0.3);
      c.add(ShapeItem(id: c.newId(), page: 2, shape: ShapeKind.ellipse, start: Offset.zero, end: const Offset(9, 9)));
      await store.save('doc', c.toProject());

      final d = EditorController(defaultFontId: 'naskh');
      d.loadProject(store.load('doc')!);
      expect(d.layers.map((l) => l.id), c.layers.map((l) => l.id));
      expect(d.layers.last.opacity, 0.3);
      expect(d.activeLayerId, l2.id);
      expect(d.items.map((i) => i.toMap()), c.items.map((i) => i.toMap()));
      expect(d.canUndo, isFalse);
    });
  });

  group('flattening', () {
    test('shapes, marker and layer opacity are written to the PDF', () async {
      final src = makePdf('S', 1);
      final items = <OverlayItem>[
        ShapeItem(
          id: 'r',
          page: 1,
          layerId: 'base',
          shape: ShapeKind.rectangle,
          start: const Offset(50, 100),
          end: const Offset(250, 200),
          strokeColor: const Color(0xFFD32F2F),
          fillColor: const Color(0x552196F3),
          strokeWidth: 3,
        ),
        ShapeItem(
          id: 'e',
          page: 1,
          layerId: 'base',
          shape: ShapeKind.ellipse,
          start: const Offset(300, 100),
          end: const Offset(500, 220),
          strokeColor: const Color(0xFF388E3C),
          strokeWidth: 2,
          dashed: true,
        ),
        ShapeItem(
          id: 'a',
          page: 1,
          layerId: 'top',
          shape: ShapeKind.arrow,
          start: const Offset(60, 300),
          end: const Offset(400, 360),
          strokeColor: const Color(0xFF000000),
          strokeWidth: 4,
        ),
        InkItem(
          id: 'm',
          page: 1,
          layerId: 'top',
          points: const [Offset(40, 50), Offset(300, 52)],
          color: const Color(0x73FFEB3B),
          width: 18,
          marker: true,
        ),
        TextItem(
          id: 't',
          page: 1,
          layerId: 'top',
          position: const Offset(60, 420),
          width: 400,
          text: 'طبقة شبه شفافة',
          fontId: FontManager.defaultFontId,
          fontSize: 22,
        ),
      ];
      final bytes = await PdfStampService.applyOverlays(PdfInput(src), items, opacity: {'top': 0.5});
      keep('phase3_flatten.pdf', bytes);
      final d = sf.PdfDocument(inputBytes: bytes);
      expect(d.pages.count, 1);
      final text = sf.PdfTextExtractor(d).extractText();
      expect(text, contains('S 1'));
      d.dispose();
      // Transparency groups were written for the 50% layer.
      expect(String.fromCharCodes(bytes), contains('/ca 0.5'));
    });

    test('studio: rotation, item opacity, blend, shadow and pressure ink', () async {
      final src = makePdf('S', 1);
      final text =
          TextItem(
              id: 't',
              page: 1,
              layerId: 'base',
              position: const Offset(80, 200),
              width: 300,
              text: 'نص مُدار بظل',
              fontId: FontManager.defaultFontId,
              fontSize: 24,
              letterSpacing: 0.05,
              lineHeight: 1.4,
              shadowColor: const Color(0x80000000),
            )
            ..rotation = 30
            ..opacity = 0.6;
      final ink = InkItem(
        id: 'i',
        page: 1,
        layerId: 'base',
        points: const [Offset(40, 500), Offset(120, 520), Offset(220, 480)],
        pressures: const [0.2, 1.0, 0.5],
        color: const Color(0xFF1565C0),
        width: 6,
      )..blend = LayerBlend.multiply;
      expect(ink.widthAt(0), closeTo(6 * (0.25 + 0.75 * 0.2), 1e-9));

      // Round trip keeps the new appearance fields.
      final back = OverlayItem.fromMap(text.toMap()) as TextItem;
      expect(back.rotation, 30);
      expect(back.opacity, closeTo(0.6, 1e-9));
      expect(back.letterSpacing, closeTo(0.05, 1e-9));
      expect(back.lineHeight, closeTo(1.4, 1e-9));
      expect(back.shadowColor, const Color(0x80000000));
      final inkBack = OverlayItem.fromMap(ink.toMap()) as InkItem;
      expect(inkBack.blend, LayerBlend.multiply);
      expect(inkBack.pressures, [0.2, 1.0, 0.5]);

      // Rotation keeps the hit area attached to the rotated box.
      final c = text.bounds.center;
      final rotatedCorner = rotatePoint(text.bounds.topLeft + const Offset(4, 4), c, 30);
      expect(text.unrotate(rotatedCorner).dx, closeTo(text.bounds.left + 4, 1e-6));

      final bytes = await PdfStampService.applyOverlays(PdfInput(src), [text, ink], blend: {'base': LayerBlend.screen});
      keep('phase3_studio.pdf', bytes);
      final raw = String.fromCharCodes(bytes);
      expect(raw, contains('/ca 0.6'));
      expect(raw, contains('/Multiply'));
      final d = sf.PdfDocument(inputBytes: bytes);
      expect(d.pages.count, 1);
      d.dispose();
    });
  });

  group('image edit', () {
    img.Image sample() {
      // 4x2: left half red, right half blue.
      final im = img.Image(width: 4, height: 2);
      for (var y = 0; y < 2; y++) {
        for (var x = 0; x < 4; x++) {
          im.setPixelRgb(x, y, x < 2 ? 255 : 0, 0, x < 2 ? 0 : 255);
        }
      }
      return im;
    }

    const full = [Offset(0, 0), Offset(1, 0), Offset(1, 1), Offset(0, 1)];

    test('rotation is clockwise, crop is in rotated coordinates', () {
      final rotated = applyImageEdit(
        sample(),
        const ImageEditSpec(
          quarterTurns: 1,
          mode: ImageEditMode.crop,
          crop: Rect.fromLTWH(0, 0, 1, 0.5),
          corners: full,
          filter: ImageFilterKind.original,
        ),
      );
      // Clockwise: the left (red) half ends up on top; the crop keeps it.
      expect(rotated.width, 2);
      expect(rotated.height, 2);
      expect(rotated.getPixel(0, 0).r, 255);
      expect(rotated.getPixel(1, 1).b, 0);
    });

    test('perspective rectifies a quad into a rectangle', () {
      final src = img.Image(width: 200, height: 200);
      img.fill(src, color: img.ColorRgb8(255, 255, 255));
      // A dark quad (a "document" photographed at an angle).
      img.fillPolygon(
        src,
        vertices: [img.Point(40, 30), img.Point(170, 50), img.Point(160, 180), img.Point(30, 160)],
        color: img.ColorRgb8(20, 20, 20),
      );
      final out = applyImageEdit(
        src,
        const ImageEditSpec(
          quarterTurns: 0,
          mode: ImageEditMode.perspective,
          crop: Rect.fromLTWH(0, 0, 1, 1),
          corners: [Offset(0.2, 0.15), Offset(0.85, 0.25), Offset(0.8, 0.9), Offset(0.15, 0.8)],
          filter: ImageFilterKind.gray,
        ),
      );
      expect(out.width, inInclusiveRange(125, 140));
      expect(out.height, inInclusiveRange(125, 140));
      // The whole output is the inside of the quad.
      for (final (x, y) in [(5, 5), (out.width - 5, 5), (out.width ~/ 2, out.height ~/ 2), (5, out.height - 5)]) {
        expect(out.getPixel(x, y).r, lessThan(60), reason: '($x,$y)');
      }
    });

    test('identity spec is detected', () {
      const spec = ImageEditSpec(
        quarterTurns: 4,
        mode: ImageEditMode.perspective,
        crop: Rect.fromLTWH(0, 0, 1, 1),
        corners: full,
        filter: ImageFilterKind.original,
      );
      expect(spec.isIdentity, isTrue);
    });
  });

  group('studio pages and images', () {
    test('adjustment matrix matches the per-pixel result', () {
      expect(adjustmentMatrix(0, 0, 0), isNull);
      final m = adjustmentMatrix(0.2, 0.3, -1)!; // brighter, more contrast, gray
      final im = img.Image(width: 1, height: 1)..setPixelRgb(0, 0, 200, 40, 90);
      final out = applyColorMatrix(im, m);
      final px = out.getPixel(0, 0);
      // Saturation -1: all channels equal.
      expect(px.r, px.g);
      expect(px.g, px.b);
      const lum = 0.2126 * 200 + 0.7152 * 40 + 0.0722 * 90;
      expect(px.r.toDouble(), closeTo(((lum - 128) * 1.3 + 128 + 20).clamp(0, 255), 1));
      // Composition applies the first matrix, then the second.
      final gray = filterMatrix(ImageFilterKind.gray)!;
      final both = composeColorMatrix(gray, adjustmentMatrix(0.5, 0, 0)!);
      expect(both[4], closeTo(50, 1e-9));
      expect(both[0], closeTo(0.299, 1e-9));
    });

    test('blank canvas: size, orientation, background; image page', () async {
      final bytes = PdfPageService.blankDocument(
        const [Size(842, 595), Size(405, 720)],
        backgrounds: const [Color(0xFF102030), Color(0xFFFFFFFF)],
      );
      keep('studio_blank.pdf', bytes);
      final d = sf.PdfDocument(inputBytes: bytes);
      expect(d.pages.count, 2);
      expect(d.pages[0].size.width, closeTo(842, 0.5));
      expect(d.pages[0].size.height, closeTo(595, 0.5));
      expect(d.pages[1].size.width, closeTo(405, 0.5));
      d.dispose();
      if (pdfiumReady) {
        final doc = await rx.PdfDocument.openData(bytes);
        final page = doc.pages[0];
        final r = (await page.render(width: 40, height: 28, fullWidth: 40, fullHeight: 28))!;
        // BGRA: center pixel is the dark background.
        final i = (14 * 40 + 20) * 4;
        expect(r.pixels[i + 2], closeTo(0x10, 3));
        expect(r.pixels[i + 1], closeTo(0x20, 3));
        expect(r.pixels[i], closeTo(0x30, 3));
        r.dispose();
        await doc.dispose();
      }

      final png = img.encodePng(img.Image(width: 300, height: 200)..clear(img.ColorRgb8(200, 10, 10)));
      final page = PdfStampService.imagePagePdf(png, const Size(600, 400));
      final p2 = sf.PdfDocument(inputBytes: page);
      expect(p2.pages.count, 1);
      expect(p2.pages[0].size, const Size(600, 400));
      p2.dispose();
    });

    test('colored blank pages inside a composition', () async {
      if (!pdfiumReady) return markTestSkipped('PDFium not available');
      final a = makePdf('A', 1);
      final bytes = await PdfPageService.compose(
        [PdfInput(a)],
        const [PageEdit(1), PageEdit(0, blankSize: Size(200, 200), blankColor: Color(0xFF00FF00))],
      );
      final doc = await rx.PdfDocument.openData(bytes);
      expect(doc.pages.length, 2);
      final r = (await doc.pages[1].render(width: 10, height: 10, fullWidth: 10, fullHeight: 10))!;
      expect(r.pixels[(5 * 10 + 5) * 4 + 1], greaterThan(240)); // green
      expect(r.pixels[(5 * 10 + 5) * 4 + 2], lessThan(15));
      r.dispose();
      await doc.dispose();
    });
  });

  group('page composition', () {
    test('blank pages, pages from another file, crop and rotated crop', () async {
      if (!pdfiumReady) return markTestSkipped('PDFium not available');
      final a = makePdf('A', 2);
      final b = makePdf('B', 3);
      final bytes = await PdfPageService.compose(
        [PdfInput(a), PdfInput(b)],
        const [
          PageEdit(1),
          PageEdit(0, blankSize: Size(300, 400)),
          PageEdit(2, source: 1),
          PageEdit(2, crop: Rect.fromLTRB(0, 0, 0.5, 0.5)),
          // Rotated clockwise, keep the top-right quarter as displayed
          // (the original top-left corner, where the text is).
          PageEdit(1, quarterTurns: 1, crop: Rect.fromLTRB(0.5, 0, 1, 0.5)),
        ],
      );
      keep('phase3_compose.pdf', bytes);
      final d = sf.PdfDocument(inputBytes: bytes);
      final ex = sf.PdfTextExtractor(d);
      expect(d.pages.count, 5);
      expect(d.pages[1].size, const Size(300, 400));
      expect(ex.extractText(startPageIndex: 2, endPageIndex: 2), contains('B 2'));
      final w = d.pages[0].size.width, h = d.pages[0].size.height;
      expect(d.pages[3].size.width, closeTo(w / 2, 0.5));
      expect(d.pages[3].size.height, closeTo(h / 2, 0.5));
      expect(ex.extractText(startPageIndex: 3, endPageIndex: 3), contains('A 2'));
      expect(d.pages[4].rotation, sf.PdfPageRotateAngle.rotateAngle90);
      expect(ex.extractText(startPageIndex: 4, endPageIndex: 4), contains('A 1'));
      d.dispose();

      // The rotated crop shows the text corner: render it and look for ink.
      final doc = await rx.PdfDocument.openData(bytes, sourceName: 'check');
      final page = doc.pages[4];
      expect(page.width, greaterThan(page.height)); // displayed landscape
      final image = await page.render(fullWidth: page.width, fullHeight: page.height);
      var dark = 0;
      for (var i = 0; i < image!.pixels.length; i += 4) {
        if (image.pixels[i] < 100 && image.pixels[i + 1] < 100 && image.pixels[i + 2] < 100) dark++;
      }
      image.dispose();
      await doc.dispose();
      expect(dark, greaterThan(50));
    });

    test('rotating a page rotates its crop', () {
      const e = PageEdit(1, crop: Rect.fromLTRB(0, 0, 0.5, 0.25));
      final r = e.rotated(1);
      expect(r.quarterTurns, 1);
      expect(r.crop, const Rect.fromLTRB(0.75, 0, 1, 0.5));
      expect(r.rotated(3).crop, e.crop);
    });
  });
}
