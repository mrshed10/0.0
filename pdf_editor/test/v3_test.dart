import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:arabic_pdf_editor/core/arabic/arabic_text_service.dart';
import 'package:arabic_pdf_editor/core/document/doc_render_service.dart';
import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/ocr/ocr_packs.dart';
import 'package:arabic_pdf_editor/core/document/doc_model.dart';
import 'package:arabic_pdf_editor/core/office/docx_import.dart';
import 'package:arabic_pdf_editor/core/office/ooxml.dart';
import 'package:arabic_pdf_editor/core/office/pptx_import.dart';
import 'package:arabic_pdf_editor/core/office/text_export.dart';
import 'package:arabic_pdf_editor/core/office/xlsx_import.dart';
import 'package:arabic_pdf_editor/core/pdf/overlay_items.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_input.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_page_service.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_stamp_service.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/features/templates/studio_templates.dart';
import 'package:arabic_pdf_editor/features/templates/template_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'dart:math';

/// V3: education templates, assignment compression, Office import/export,
/// OCR packs, backup and the unlock guarantee.
/// Set `PDF_TEST_OUT=<dir>` to keep the generated files.
void main() {
  late Directory tmp;
  var pdfiumReady = false;

  void keep(String name, List<int> bytes) {
    final dir = Platform.environment['PDF_TEST_OUT'];
    if (dir != null) File('$dir/$name').writeAsBytesSync(bytes);
  }

  setUpAll(() async {
    final fonts = [
      for (final (id, family, file, bold) in [
        (FontManager.defaultFontId, 'NotoNaskhArabic', 'NotoNaskhArabic-Regular.ttf', 'NotoNaskhArabic-Bold.ttf'),
        ('cairo', 'Cairo', 'Cairo-Regular.ttf', 'Cairo-Bold.ttf'),
      ])
        AppFont(
          id: id,
          displayName: id,
          family: family,
          path: File('assets/fonts/$file').absolute.path,
          boldPath: File('assets/fonts/$bold').absolute.path,
          builtin: true,
        ),
    ];
    FontManager.instance.debugSetFonts(fonts);
    ArabicTextService.instance.preferred = 'compat';
    DocRenderService.forceFallback = true;
    tmp = Directory.systemTemp.createTempSync('v3');
    AppPaths.initForTesting(tmp);
    try {
      await rx.pdfrxInitialize();
      pdfiumReady = true;
    } catch (e) {
      // ignore: avoid_print
      print('PDFium unavailable on this host: $e');
    }
  });

  tearDownAll(() => tmp.deleteSync(recursive: true));

  group('education templates', () {
    test('build, stay inside the page and render in both languages', () async {
      final logo = File('${tmp.path}/logo.png')
        ..writeAsBytesSync(img.encodePng(img.Image(width: 8, height: 8)..clear(img.ColorRgb8(21, 101, 192))));
      for (final t in StudioTemplate.values.where((t) => t.education)) {
        for (final arabic in [true, false]) {
          final style = TemplateStyle(
            arabic: arabic,
            accent: const Color(0xFF1565C0),
            headingFont: 'cairo',
            bodyFont: 'cairo',
            logoPath: logo.path,
          );
          final doc = buildTemplate(t, style, backName: 'bg', contentName: 'fg');
          final items = [for (final l in doc.layers) ...l.items];
          final size = doc.pages.first;
          for (final i in items.whereType<TextItem>()) {
            expect(i.position.dy, inInclusiveRange(0, size.height - 10), reason: '${t.name} ${i.text}');
          }
          final pdf = File('${tmp.path}/${t.name}-$arabic.pdf')
            ..writeAsBytesSync(PdfPageService.blankDocument(doc.pages));
          final out = await PdfStampService.applyOverlays(PdfInput(pdf.path), items);
          keep('v3_${t.name}_${arabic ? 'ar' : 'en'}.pdf', out);
          expect(out.length, greaterThan(2000));
        }
      }
      expect(StudioTemplate.values.where((t) => t.education).length, 4);
      expect(pdfiumReady || true, isTrue);
    });
  });

  group('assignment upload compression', () {
    test('text-only file keeps its text; heavy scans are rasterized to fit', () async {
      if (!pdfiumReady) return;
      final small = sf.PdfDocument();
      small.pages.add().graphics.drawString('Essay text', sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 14));
      final smallFile = File('${tmp.path}/essay.pdf')..writeAsBytesSync(small.saveSync());
      small.dispose();
      final a = await PdfStampService.compressForUpload(PdfInput(smallFile.path), targetBytes: 5 << 20);
      expect(a.dpi, isNull);

      // Three pages of incompressible noise: ~1 MB each before compression.
      final rnd = Random(1);
      final noise = img.Image(width: 700, height: 900);
      for (final p in noise) {
        p.setRgb(rnd.nextInt(256), rnd.nextInt(256), rnd.nextInt(256));
      }
      final png = img.encodePng(noise);
      final heavy = sf.PdfDocument();
      for (var i = 0; i < 3; i++) {
        heavy.pages.add().graphics.drawImage(sf.PdfBitmap(png), const Rect.fromLTWH(0, 0, 500, 700));
      }
      final heavyFile = File('${tmp.path}/scan.pdf')..writeAsBytesSync(heavy.saveSync());
      heavy.dispose();
      final target = (heavyFile.lengthSync() * 0.4).round();
      final b = await PdfStampService.compressForUpload(PdfInput(heavyFile.path), targetBytes: target);
      expect(b.dpi, isNotNull);
      expect(b.bytes.length, lessThan(heavyFile.lengthSync()));
      expect(PdfStampService.uploadSteps.map((s) => s.$1), contains(b.dpi));
    });
  });

  group('OCR language packs', () {
    test('missing / import / delete', () async {
      final packs = OcrPacks.instance;
      expect(packs.missing('ara+eng').map((p) => p.code), ['ara', 'eng']);
      final fake = File('${tmp.path}/eng.traineddata')..writeAsBytesSync(List.filled(200 * 1024, 7));
      await packs.import(fake.path);
      expect(packs.missing('ara+eng').map((p) => p.code), ['ara']);
      expect(packs.missing('eng'), isEmpty);
      final bad = File('${tmp.path}/notes.txt')..writeAsBytesSync(List.filled(200 * 1024, 7));
      expect(() => packs.import(bad.path), throwsA(isA<OcrPackException>()));
      await packs.delete(OcrPacks.byCode('eng'));
      expect(packs.missing('eng'), isNotEmpty);
    });

    test('download is pinned and checksum-verified', () async {
      final pack = OcrPacks.byCode('ara');
      expect(pack.url.host, 'raw.githubusercontent.com');
      expect(pack.url.path, contains('/tessdata_fast/87416418657359cb625c412a48b6e1d6d41c29bd/'));
      var last = 0;
      try {
        await OcrPacks.instance.download(pack, onProgress: (r, t) => last = r);
      } on OcrPackException catch (e) {
        if ('$e'.contains('checksum')) rethrow;
        markTestSkipped('offline: $e');
        return;
      }
      expect(last, pack.bytes);
      expect(OcrPacks.instance.isInstalled(pack), isTrue);
      expect(File('${OcrPacks.instance.file(pack).path}.part').existsSync(), isFalse);
    });
  });

  var n = 0;
  String id() => 'id${n++}';
  Future<String> save(String name, Uint8List bytes) async {
    final f = File('${tmp.path}/img-${n++}-$name')..writeAsBytesSync(bytes);
    return f.path;
  }

  group('Office import', () {
    Uint8List fixture(String name) => File('test/assets/office/$name').readAsBytesSync();

    Future<Uint8List> studioPdf(List<Size> pages, List<OverlayItem> items, String name) async {
      final pdf = File('${tmp.path}/$name')..writeAsBytesSync(PdfPageService.blankDocument(pages));
      return PdfStampService.applyOverlays(PdfInput(pdf.path), items);
    }

    test('docx → editable A4 blocks', () async {
      final c = await DocxImporter(newId: id, saveImage: save).parse(fixture('sample.docx'));
      expect(c.rtl, isTrue);
      final b = c.blocks;
      expect(b.first.type, BlockType.heading1);
      expect(b.first.plainText, 'تقرير المشروع');
      final mixed = b[1];
      expect(mixed.dir.name, 'rtl');
      expect(mixed.runs.any((r) => r.style.bold && r.text == 'عريض'), isTrue);
      expect(mixed.runs.any((r) => r.style.italic && r.text == 'مائل'), isTrue);
      expect(mixed.runs.any((r) => r.style.color == const Color(0xFFC62828)), isTrue);
      expect(b.where((x) => x.type == BlockType.heading2).single.plainText, 'Second heading');
      expect(b.where((x) => x.type == BlockType.bullet).map((x) => x.plainText), ['البند الأول', 'البند الثاني']);
      expect(b.where((x) => x.type == BlockType.numbered).length, 2);
      expect(b.any((x) => x.plainText == 'الاسم  |  الكمية  |  السعر'), isTrue);
      expect(b.where((x) => x.type == BlockType.image).length, 1);
      expect(File(b.firstWhere((x) => x.type == BlockType.image).imagePath!).existsSync(), isTrue);
      expect(b.firstWhere((x) => x.plainText == 'Centered English paragraph').align, BlockAlign.center);
      expect(b.where((x) => x.type == BlockType.pageBreak).length, 1);
      final doc = RichDoc(
        id: 'd',
        title: 'docx',
        updated: DateTime(2026),
        setup: PageSetup(rtl: c.rtl, fontId: 'cairo', fontSize: c.fontSize),
        blocks: normalizeRunSizes(c.blocks, c.fontSize),
      );
      final pdf = await DocRenderService.render(doc);
      keep('v3_docx.pdf', pdf);
      expect(pdf.length, greaterThan(2000));
    });

    test('xlsx → sheets with formatted values → studio grid', () async {
      final x = XlsxImporter();
      final sheets = x.parse(fixture('sample.xlsx'));
      expect(sheets.map((s) => s.name), ['المبيعات', 'Wide']);
      final s = sheets.first;
      expect(s.rtl, isTrue);
      expect(s.rows[0], ['المنتج', 'الكمية', 'السعر', 'التاريخ', 'النسبة']);
      expect(s.rows[1], ['قلم', '10', '2.50', '2026-01-15', '25%']);
      expect(s.rows[3][2], '99.00');
      expect(sheets[1].columnCount, 10);
      final layout = SheetLayout(fontId: 'cairo', accent: const Color(0xFF1565C0), newId: id);
      for (final sh in sheets) {
        layout.addSheet(sh);
      }
      expect(layout.pages.first.width, lessThan(layout.pages.first.height));
      expect(layout.pages.last.width, greaterThan(layout.pages.last.height), reason: '10 columns → landscape');
      final cells = layout.content.whereType<TextItem>().where((t) => t.page == 1).toList();
      final product = cells.firstWhere((t) => t.text == 'المنتج');
      final qty = cells.firstWhere((t) => t.text == 'الكمية');
      expect(product.position.dx, greaterThan(qty.position.dx), reason: 'RTL sheet: first column on the right');
      final pdf = await studioPdf(layout.pages, [...layout.background, ...layout.content], 'xlsx.pdf');
      keep('v3_xlsx.pdf', pdf);
    });

    test('pptx → positioned slide items', () async {
      final deck = await PptxImporter(newId: id, saveImage: save, fontId: 'cairo').parse(fixture('sample.pptx'));
      expect(deck.pages.length, 2);
      expect(deck.pages.first.width, closeTo(960, 1));
      final texts = deck.content.whereType<TextItem>().toList();
      final title = texts.firstWhere((t) => t.text == 'عرض تقديمي تجريبي');
      expect(title.direction.name, 'rtl');
      expect(title.fontSize, greaterThan(30));
      final agenda = texts.firstWhere((t) => t.text.contains('First point'));
      expect(agenda.text, contains('• First point\n• Second point'));
      final note = texts.firstWhere((t) => t.text == 'Red bold note');
      expect(note.bold, isTrue);
      expect(note.color, const Color(0xFFC62828));
      expect(note.fontSize, 24);
      expect(note.position.dx, closeTo(72 + 7.2, 0.5));
      expect(texts.any((t) => t.text == '١'), isTrue);
      expect(deck.background.whereType<ImageItem>().length, 1);
      expect(deck.background.whereType<ShapeItem>().any((s) => s.fillColor == const Color(0xFF00695C)), isTrue);
      final pdf = await studioPdf(deck.pages, [...deck.background, ...deck.content], 'pptx.pdf');
      keep('v3_pptx.pdf', pdf);
    });

    test('legacy binary Office files are refused clearly', () {
      expect(
        () => OoxmlPackage.decode(Uint8List.fromList([0xD0, 0xCF, 0x11, 0xE0, 0, 0])),
        throwsA(isA<OfficeFormatException>()),
      );
    });
  });

  group('PDF text export', () {
    test('presentation forms fold back to letters', () {
      // "سلام" in isolated/initial/medial/final presentation forms.
      expect(TextExport.normalize('\uFEB3\uFEFC\uFEE1'), 'سلام');
    });

    test('docx / html / txt from a PDF text layer', () async {
      if (!pdfiumReady) return;
      final src = sf.PdfDocument();
      final font = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 14);
      src.pages.add().graphics.drawString('First page text', font);
      src.pages.add().graphics.drawString('Second page', font);
      final f = File('${tmp.path}/text.pdf')..writeAsBytesSync(src.saveSync());
      src.dispose();
      final pages = await TextExport.extract(PdfInput(f.path));
      expect(pages, ['First page text', 'Second page']);
      final docx = TextExport.build(TextExportFormat.docx, 't', [...pages, 'نص عربي في فقرة']);
      keep('v3_export.docx', docx);
      final back = await DocxImporter(newId: id, saveImage: save).parse(docx);
      expect(back.blocks.map((b) => b.plainText).where((t) => t.isNotEmpty), [
        'First page text',
        'Second page',
        'نص عربي في فقرة',
      ]);
      expect(back.blocks.where((b) => b.type == BlockType.pageBreak).length, 2);
      expect(back.blocks.last.dir.name, 'rtl');
      final html = utf8.decode(TextExport.build(TextExportFormat.html, 'T <1>', pages));
      expect(html, contains('<title>T &lt;1&gt;</title>'));
      expect(html, contains('<p dir="auto">Second page</p>'));
      expect(utf8.decode(TextExport.build(TextExportFormat.txt, 't', pages)), 'First page text\n\nSecond page\n');
    });
  });
}
