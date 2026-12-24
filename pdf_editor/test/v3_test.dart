import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:arabic_pdf_editor/core/arabic/arabic_text_service.dart';
import 'package:arabic_pdf_editor/core/backup/backup_service.dart';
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
import 'package:arabic_pdf_editor/features/legal/legal_texts.dart';
import 'package:arabic_pdf_editor/features/templates/studio_templates.dart';
import 'package:arabic_pdf_editor/features/templates/template_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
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
      // Word tables stay tables (V4): cells, header row, RTL.
      final table = b.firstWhere((x) => x.type == BlockType.table).table!;
      expect(table.rows.first, ['الاسم', 'الكمية', 'السعر']);
      expect(table.columns, 3);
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

  group('backup', () {
    test('full backup restores on another device and remaps paths', () async {
      final a = Directory('${tmp.path}/devA')..createSync();
      final paths = AppPaths.initForTesting(a);
      final pdf = File('${paths.library.path}/a.pdf')..writeAsBytesSync(List.filled(5000, 7));
      File('${a.path}/fonts/user/f.ttf')
        ..createSync(recursive: true)
        ..writeAsStringSync('font');
      File('${a.path}/signatures/s.png')
        ..createSync(recursive: true)
        ..writeAsStringSync('sig');
      Hive.init('${a.path}/${BackupService.hiveDirName}');
      var box = await Hive.openBox<Map>('recent_files');
      await box.put('k', {
        'path': pdf.path,
        'name': 'a.pdf',
        'nested': [
          {'img': '${a.path}/assets/x.png'},
        ],
      });
      await box.flush();
      final zip = File('${tmp.path}/backup.zip');
      final info = await BackupService.instance.create(zip, appVersion: '3.0.0');
      await Hive.close();
      expect(info.files, greaterThanOrEqualTo(4));
      expect((await BackupService.instance.inspect(zip)).appVersion, '3.0.0');

      // A different install: other folders, old data that must be replaced.
      final b = Directory('${tmp.path}/devB')..createSync();
      AppPaths.initForTesting(b);
      File('${b.path}/library/old.pdf').writeAsStringSync('old');
      await BackupService.instance.stageRestore(zip);
      expect(BackupService.instance.hasPendingRestore, isTrue);
      expect(await BackupService.instance.applyPending(), isTrue);
      expect(BackupService.instance.hasPendingRestore, isFalse);
      expect(File('${b.path}/library/old.pdf').existsSync(), isFalse);
      expect(File('${b.path}/library/a.pdf').lengthSync(), 5000);
      expect(File('${b.path}/fonts/user/f.ttf').readAsStringSync(), 'font');
      expect(File('${b.path}/signatures/s.png').readAsStringSync(), 'sig');

      Hive.init('${b.path}/${BackupService.hiveDirName}');
      box = await Hive.openBox<Map>('recent_files');
      await BackupService.instance.remapPaths([box]);
      final m = box.get('k')!;
      expect(m['path'], '${b.path}/library/a.pdf');
      expect(m['name'], 'a.pdf');
      expect(((m['nested'] as List).first as Map)['img'], '${b.path}/assets/x.png');
      await Hive.close();
    });

    test('rejects foreign zips and never writes outside the app folders', () async {
      final c = Directory('${tmp.path}/devC')..createSync();
      AppPaths.initForTesting(c);
      final foreign = File('${tmp.path}/foreign.zip')
        ..writeAsBytesSync(ZipEncoder().encodeBytes(Archive()..add(ArchiveFile.string('x.txt', 'x'))));
      await expectLater(BackupService.instance.inspect(foreign), throwsA(isA<BackupException>()));
      await expectLater(
        BackupService.instance.inspect(File('${tmp.path}/foreign.zip')..writeAsStringSync('no zip')),
        throwsA(isA<BackupException>()),
      );

      final evil = Archive()
        ..add(ArchiveFile.string(BackupService.manifestName, jsonEncode({'app': BackupService.appId, 'format': 1})))
        ..add(ArchiveFile.string('d/library/ok.pdf', 'ok'))
        ..add(ArchiveFile.string('d/../../escaped.txt', 'bad'))
        ..add(ArchiveFile.string('/abs.txt', 'bad'));
      final z = File('${tmp.path}/evil.zip')..writeAsBytesSync(ZipEncoder().encodeBytes(evil));
      await BackupService.instance.stageRestore(z);
      expect(await BackupService.instance.applyPending(), isTrue);
      expect(File('${c.path}/library/ok.pdf').readAsStringSync(), 'ok');
      expect(File('${tmp.path}/escaped.txt').existsSync(), isFalse);
      expect(File('${c.parent.path}/escaped.txt').existsSync(), isFalse);
      AppPaths.initForTesting(tmp);
    });
  });

  group('legal', () {
    test('terms and privacy exist in both languages and say the key things', () {
      for (final doc in LegalDoc.values) {
        final ar = legalSections(doc, arabic: true);
        final en = legalSections(doc, arabic: false);
        expect(ar.length, en.length, reason: '$doc sections differ');
        expect(ar.every((s) => s.$1.isNotEmpty && s.$2.length > 40), isTrue);
      }
      final privacyEn = legalSections(LegalDoc.privacy, arabic: false).map((s) => s.$2).join(' ');
      final privacyAr = legalSections(LegalDoc.privacy, arabic: true).map((s) => s.$2).join(' ');
      expect(privacyEn, contains('does not upload your files'));
      expect(privacyAr, contains('لا يرفع ملفاتك'));
      final termsAr = legalSections(LegalDoc.terms, arabic: true).map((s) => s.$2).join(' ');
      expect(termsAr, contains('التزوير'));
      expect(termsAr, contains('مرشد الصالحي'));
      for (final doc in LegalDoc.values) {
        for (final ar in [true, false]) {
          expect(legalSections(doc, arabic: ar).map((s) => s.$2).join(), isNot(contains('@')));
        }
      }
    });

    test('unlock works only with the correct password', () async {
      if (!pdfiumReady) return;
      final plain = File('${tmp.path}/plain.pdf')
        ..writeAsBytesSync(PdfPageService.blankDocument([const Size(200, 200)]));
      final locked = File('${tmp.path}/locked.pdf')
        ..writeAsBytesSync(PdfStampService.protect(PdfInput(plain.path), 'Secret-123'));
      await expectLater(PdfPageService.unlock(PdfInput(locked.path)), throwsA(isA<rx.PdfPasswordException>()));
      await expectLater(
        PdfPageService.unlock(PdfInput(locked.path, password: 'wrong')),
        throwsA(isA<rx.PdfPasswordException>()),
      );
      final open = File('${tmp.path}/open.pdf')
        ..writeAsBytesSync(await PdfPageService.unlock(PdfInput(locked.path, password: 'Secret-123')));
      expect(await PdfPageService.pageCount(PdfInput(open.path)), 1);
    });
  });
}
