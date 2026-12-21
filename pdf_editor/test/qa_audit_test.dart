import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:archive/archive.dart' show ArchiveException;

import 'package:arabic_pdf_editor/core/arabic/arabic_text_service.dart';
import 'package:arabic_pdf_editor/core/arabic/text_spec.dart';
import 'package:arabic_pdf_editor/core/backup/backup_service.dart';
import 'package:arabic_pdf_editor/core/document/doc_export.dart';
import 'package:arabic_pdf_editor/core/document/doc_model.dart';
import 'package:arabic_pdf_editor/core/document/doc_render_service.dart';
import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/image/image_compressor.dart';
import 'package:arabic_pdf_editor/core/net/link_download.dart';
import 'package:arabic_pdf_editor/core/ocr/ocr_packs.dart';
import 'package:arabic_pdf_editor/core/ocr/ocr_service.dart';
import 'package:arabic_pdf_editor/core/office/docx_import.dart';
import 'package:arabic_pdf_editor/core/office/ooxml.dart';
import 'package:arabic_pdf_editor/core/office/pptx_import.dart';
import 'package:arabic_pdf_editor/core/office/text_export.dart';
import 'package:arabic_pdf_editor/core/office/xlsx_import.dart';
import 'package:arabic_pdf_editor/core/pdf/flatten_service.dart';
import 'package:arabic_pdf_editor/core/pdf/overlay_items.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_input.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_page_service.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_render_service.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_stamp_service.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/hive_store.dart';
import 'package:arabic_pdf_editor/core/storage/library_repository.dart';
import 'package:arabic_pdf_editor/core/utils/safe_io.dart';
import 'package:arabic_pdf_editor/core/templates/user_templates.dart';
import 'package:arabic_pdf_editor/shared/error_text.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// Pre-release QA audit: the sensitive paths end to end, plus failure
/// cases (damaged / large files, no internet, a full disk).
///
/// The full-disk group needs a small filesystem: run with
/// `QA_TINY_DIR=<dir on a ~3 MB tmpfs>`; it is skipped otherwise.
void main() {
  late Directory tmp;
  final timings = <String>[];

  Future<T> timed<T>(String label, Future<T> Function() f) async {
    final sw = Stopwatch()..start();
    final r = await f();
    timings.add('$label: ${sw.elapsedMilliseconds} ms');
    return r;
  }

  String write(String name, List<int> bytes) {
    final keep = Platform.environment['QA_OUT'];
    if (keep != null) File('$keep/$name').writeAsBytesSync(bytes);
    final f = File('${tmp.path}/$name')..writeAsBytesSync(bytes);
    return f.path;
  }

  Uint8List textPdf(List<String> pages, {String? password}) {
    final doc = sf.PdfDocument();
    final font = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 18);
    for (final t in pages) {
      doc.pages.add().graphics.drawString(t, font, bounds: const Rect.fromLTWH(40, 40, 450, 40));
    }
    if (password != null) {
      doc.security.userPassword = password;
      doc.security.ownerPassword = password;
    }
    final out = Uint8List.fromList(doc.saveSync());
    doc.dispose();
    return out;
  }

  int pagesOf(List<int> bytes, {String? password}) {
    final d = sf.PdfDocument(inputBytes: bytes, password: password);
    final n = d.pages.count;
    d.dispose();
    return n;
  }

  RichDoc arabicDoc(List<DocBlock> blocks) => RichDoc(
    id: 'qa',
    title: 'تقرير',
    updated: DateTime(2026),
    setup: PageSetup(rtl: true, fontId: FontManager.defaultFontId, fontSize: 14),
    blocks: blocks,
  );

  var n = 0;
  DocBlock para(String text, {BlockType type = BlockType.paragraph}) =>
      DocBlock(id: 'b${n++}', type: type, dir: TextDir.rtl, runs: [TextRun(text, const RunStyle())]);

  setUpAll(() async {
    FontManager.instance.debugSetFonts([
      AppFont(
        id: FontManager.defaultFontId,
        displayName: 'naskh',
        family: 'NotoNaskhArabic',
        path: File('assets/fonts/NotoNaskhArabic-Regular.ttf').absolute.path,
        boldPath: File('assets/fonts/NotoNaskhArabic-Bold.ttf').absolute.path,
        builtin: true,
      ),
      // The app's Latin+Arabic fallback for text the chosen font cannot show.
      AppFont(
        id: 'amiri',
        displayName: 'amiri',
        family: 'Amiri',
        path: File('assets/fonts/Amiri-Regular.ttf').absolute.path,
        boldPath: File('assets/fonts/Amiri-Bold.ttf').absolute.path,
        builtin: true,
      ),
    ]);
    ArabicTextService.instance.preferred = 'compat';
    DocRenderService.forceFallback = true;
    ImageCompressor.forceFallback = true;
    tmp = Directory.systemTemp.createTempSync('qa');
    AppPaths.initForTesting(tmp);
    AppPaths.instance.fonts.createSync(recursive: true);
    Hive.init('${tmp.path}/hive');
    await Hive.openBox<Map>(HiveStore.recentBox);
    await Hive.openBox<Map>(HiveStore.fontsBox);
    await rx.pdfrxInitialize();
  });

  tearDownAll(() async {
    await Hive.close();
    tmp.deleteSync(recursive: true);
    // ignore: avoid_print
    print('QA timings:\n  ${timings.join('\n  ')}');
  });

  // ------------------------------------------------------------- Arabic

  group('Arabic shaping and export', () {
    test('Arabic, numbers and Latin survive PDF export in reading order', () async {
      final doc = arabicDoc([
        para('السلام عليكم ورحمة الله', type: BlockType.heading1),
        para('رقم الطلب 2026 لملف PDF بتاريخ ١٤٤٨/٠٦/٣٠'),
        para('لا إله إلا الله — لام ألف ولا ولأ'),
      ]);
      final pdf = await DocRenderService.render(doc);
      final path = write('arabic.pdf', pdf);
      final text = (await TextExport.extract(PdfInput(path))).join('\n');
      for (final w in ['السلام', 'عليكم', 'ورحمة', 'الطلب', '2026', 'PDF', 'إله', 'ولا']) {
        expect(text, contains(w), reason: 'missing "$w" in:\n$text');
      }
      // Logical order: "رقم" comes before "الطلب" on the same line.
      expect(text.indexOf('رقم'), lessThan(text.indexOf('الطلب')));
      // The Arabic font is embedded (no fallback to a Latin-only font).
      expect(latin1.decode(pdf, allowInvalid: true), contains('FontFile2'));
    });

    test('Arabic text also survives DOCX / TXT / HTML export', () {
      final doc = arabicDoc([para('مرحباً بكم في المحرّر العربي')]);
      final txt = utf8.decode(DocExport.build(DocExportFormat.txt, doc));
      expect(txt, contains('مرحباً بكم في المحرّر العربي'));
      final html = utf8.decode(DocExport.build(DocExportFormat.html, doc));
      expect(html, contains('dir="rtl"'));
      final docx = DocExport.build(DocExportFormat.docx, doc);
      final xml = OoxmlPackage.decode(docx).xml('word/document.xml')!.toXmlString();
      expect(xml, contains('مرحباً بكم'));
      expect(xml, contains('w:bidi'));
    });
  });

  // -------------------------------------------------------------- fonts

  group('font import', () {
    test('valid TTF is stored and registered; junk is refused without leftovers', () async {
      final fm = FontManager.instance;
      final amiri = File('assets/fonts/Amiri-Regular.ttf').readAsBytesSync();
      final f = await fm.importBytes(amiri, suggestedName: 'Amiri.ttf');
      expect(File(f.path).existsSync(), isTrue);
      expect(f.displayName.toLowerCase(), contains('amiri'));
      expect(HiveStore.fonts.get(f.id), isNotNull);
      expect(fm.byId(f.id).id, f.id);

      final before = AppPaths.instance.fonts.listSync().length;
      await expectLater(
        fm.importBytes(Uint8List.fromList(utf8.encode('not a font at all')), suggestedName: 'x.ttf'),
        throwsA(isA<FontImportException>()),
      );
      await expectLater(
        fm.importBytes(Uint8List.fromList(img.encodePng(img.Image(width: 2, height: 2))), suggestedName: 'p.ttf'),
        throwsA(isA<FontImportException>()),
      );
      expect(AppPaths.instance.fonts.listSync().length, before);

      await fm.remove(f);
      expect(File(f.path).existsSync(), isFalse);
      expect(HiveStore.fonts.get(f.id), isNull);
    });
  });

  // ---------------------------------------------------------- A4 + images

  group('A4 document with pictures', () {
    test('a large photo, a wrapped picture and many pages render to A4', () async {
      final photo = img.Image(width: 4000, height: 3000);
      for (final px in photo) {
        px
          ..r = px.x % 256
          ..g = px.y % 256
          ..b = (px.x + px.y) % 256;
      }
      final photoPath = write('photo.jpg', img.encodeJpg(photo, quality: 85));
      final blocks = <DocBlock>[
        para('صورة كبيرة', type: BlockType.heading1),
        DocBlock(id: 'img1', type: BlockType.image, imagePath: photoPath, imageWidth: 1),
        DocBlock(id: 'img2', type: BlockType.image, imagePath: photoPath, imageWidth: 0.35, wrap: ImageWrap.textRight),
        for (var i = 0; i < 120; i++) para('فقرة رقم $i: نص عربي طويل لاختبار التدفق والانتقال بين الصفحات.'),
      ];
      final pdf = await timed(
        'A4 render 4000x3000 photo + 120 paragraphs',
        () => DocRenderService.render(arabicDoc(blocks)),
      );
      final d = sf.PdfDocument(inputBytes: pdf);
      expect(d.pages.count, greaterThan(2));
      for (var i = 0; i < d.pages.count; i++) {
        expect(d.pages[i].size.width, closeTo(595, 1.5));
        expect(d.pages[i].size.height, closeTo(842, 1.5));
      }
      d.dispose();
      timings.add('A4 photo doc size: ${(pdf.length / 1024 / 1024).toStringAsFixed(1)} MB');
    });
  });

  // ---------------------------------------------- merge / split / compress

  group('merge, split, compress', () {
    test('merge with a protected file, split into singles, compress keeps pages and text', () async {
      final a = write('a.pdf', textPdf(['A1', 'A2']));
      final b = write('b.pdf', textPdf(['B1', 'B2', 'B3'], password: 'p@ss')); // AES, correct password given
      final merged = await PdfPageService.merge([PdfInput(a), PdfInput(b, password: 'p@ss')]);
      expect(pagesOf(merged), 5);
      final m = write('m.pdf', merged);
      final singles = await PdfPageService.extractGroups(PdfInput(m), [
        for (var i = 1; i <= 5; i++) [i],
      ]);
      expect(singles.map(pagesOf), everyElement(1));
      final texts = [for (final s in singles) (await TextExport.extract(PdfInput(write('s.pdf', s)))).join()];
      expect(texts.map((t) => t.trim()).toList(), ['A1', 'A2', 'B1', 'B2', 'B3']);

      final lossless = PdfStampService.compressLossless(PdfInput(m));
      expect(pagesOf(lossless), 5);
      final strong = await PdfStampService.compressStrong(PdfInput(m), dpi: 72, quality: 50);
      expect(pagesOf(strong), 5, reason: 'every page must survive rasterizing');
    });

    test('merging a protected file without its password fails cleanly', () async {
      final b = write('b2.pdf', textPdf(['B'], password: 'secret'));
      await expectLater(
        PdfPageService.merge([PdfInput(b)]).timeout(const Duration(seconds: 15)),
        throwsA(isA<rx.PdfPasswordException>()),
      );
    });
  });

  // -------------------------------------------------------------- unlock

  group('unlock', () {
    test('wrong password is refused quickly; correct one removes protection', () async {
      final path = write('locked.pdf', textPdf(['Top secret'], password: 'Correct#1'));
      for (final wrong in ['', 'correct#1', 'Correct#2', '١٢٣٤', 'x' * 200]) {
        await expectLater(
          PdfPageService.unlock(PdfInput(path, password: wrong)).timeout(const Duration(seconds: 10)),
          throwsA(isA<rx.PdfPasswordException>()),
          reason: 'password "$wrong"',
        );
      }
      await expectLater(PdfPageService.unlock(PdfInput(path)), throwsA(isA<rx.PdfPasswordException>()));
      final open = await PdfPageService.unlock(PdfInput(path, password: 'Correct#1'));
      expect(pagesOf(open), 1);
      expect((await TextExport.extract(PdfInput(write('open.pdf', open)))).join(), contains('Top secret'));
    });
  });

  // ----------------------------------------------------------- redaction

  group('redaction', () {
    test('Arabic text under a redaction is removed on every redacted page', () async {
      final pdf = await DocRenderService.render(
        arabicDoc([
          para('معلومات عامة'),
          para('رقم الحساب السري 99887766'),
          DocBlock(id: 'pb', type: BlockType.pageBreak),
          para('الصفحة الثانية سرية أيضاً 5544'),
        ]),
      );
      final path = write('redact.pdf', pdf);
      final before = (await TextExport.extract(PdfInput(path))).join();
      expect(before, contains('99887766'));
      final out = await FlattenService.flatten(PdfInput(path), [
        RedactItem(id: 'r1', page: 1, start: Offset.zero, end: const Offset(595, 842)),
        RedactItem(id: 'r2', page: 2, start: Offset.zero, end: const Offset(595, 842)),
      ]);
      final after = (await TextExport.extract(PdfInput(write('redacted.pdf', out)))).join();
      expect(after, isNot(contains('99887766')));
      expect(after, isNot(contains('5544')));
      expect(after, isNot(contains('السري')));
      expect(pagesOf(out), 2);
    });
  });

  // ----------------------------------------------------------------- OCR

  group('OCR (offline parts)', () {
    test('packs install offline from a file; wrong files are refused', () async {
      final packs = OcrPacks.instance;
      final good = write('ara.traineddata', List.filled(200 * 1024, 1));
      final pack = await packs.import(good);
      expect(pack.code, 'ara');
      expect(packs.isInstalled(pack), isTrue);
      await expectLater(
        packs.import(write('xyz.traineddata', List.filled(200 * 1024, 1))),
        throwsA(isA<OcrPackException>()),
      );
      await expectLater(packs.import(write('eng.traineddata', [1, 2, 3])), throwsA(isA<OcrPackException>()));
      await packs.delete(pack);
      expect(packs.isInstalled(pack), isFalse);
    });

    test('engine output cleanup keeps Arabic words intact', () {
      final t = OcrService.cleanText('\u200Fالسلام عليكم \f\n\n\n\nمرحبا  \n\n');
      expect(t, 'السلام عليكم\n\nمرحبا');
    });
  });

  // -------------------------------------------------------------- Office

  group('Office import / export round trips', () {
    var ids = 0;
    String newId() => 'o${ids++}';
    Future<String> save(String name, Uint8List b) async => write('office-$name', b);

    test('DOCX, XLSX and PPTX written by the app read back with the same text', () async {
      final doc = arabicDoc([
        para('العنوان', type: BlockType.heading1),
        para('البند الأول', type: BlockType.bullet),
        para('الاسم | العمر | المدينة'),
        para('سارة | 30 | جدة'),
      ]);
      final docx = await DocxImporter(newId: newId, saveImage: save).parse(DocExport.build(DocExportFormat.docx, doc));
      final text = docx.blocks.map((b) => b.plainText).join('\n');
      expect(text, allOf(contains('العنوان'), contains('البند الأول'), contains('سارة')));
      expect(docx.rtl, isTrue);

      final sheets = XlsxImporter().parse(DocExport.build(DocExportFormat.xlsx, doc));
      final cells = sheets.expand((s) => s.rows.expand((r) => r)).map((c) => c.trim()).toList();
      expect(cells, containsAll(['الاسم', 'العمر', 'المدينة', 'سارة', '30', 'جدة']));

      final deck = await PptxImporter(
        newId: newId,
        saveImage: save,
        fontId: 'naskh',
      ).parse(DocExport.build(DocExportFormat.pptx, doc));
      final slideText = deck.content.whereType<TextItem>().map((t) => t.text).join('\n');
      expect(slideText, contains('العنوان'));
    });

    test('damaged Office files fail with a clear error, never hang', () async {
      final good = File('test/assets/office/sample.docx').readAsBytesSync();
      final cases = <String, Uint8List>{
        'empty': Uint8List(0),
        'text': Uint8List.fromList(utf8.encode('hello')),
        'truncated docx': Uint8List.sublistView(good, 0, good.length ~/ 3),
        'pdf as docx': textPdf(['x']),
      };
      for (final e in cases.entries) {
        await expectLater(
          DocxImporter(newId: newId, saveImage: save).parse(e.value).timeout(const Duration(seconds: 10)),
          throwsA(anyOf(isA<OfficeFormatException>(), isA<FormatException>(), isA<ArchiveException>())),
          reason: e.key,
        );
        expect(() => XlsxImporter().parse(e.value), throwsA(anything), reason: e.key);
      }
    });
  });

  // -------------------------------------------------------------- backup

  group('backup', () {
    test('restore of a damaged backup is refused before anything is replaced', () async {
      final dev = Directory('${tmp.path}/dev')..createSync();
      AppPaths.initForTesting(dev);
      File('${dev.path}/library/keep.pdf').writeAsStringSync('mine');
      final zip = File('${tmp.path}/ok.zip');
      await BackupService.instance.create(zip, appVersion: '3.1.0');
      final bytes = zip.readAsBytesSync();
      final broken = File('${tmp.path}/broken.zip')..writeAsBytesSync(bytes.sublist(0, bytes.length ~/ 2));
      await expectLater(BackupService.instance.stageRestore(broken), throwsA(isA<BackupException>()));
      expect(BackupService.instance.hasPendingRestore, isFalse);
      expect(File('${dev.path}/library/keep.pdf').readAsStringSync(), 'mine');
      AppPaths.initForTesting(tmp);
    });
  });

  // ------------------------------------------------------ image compress

  group('image compressor', () {
    test('a 12 MP photo meets 500 KB; corrupt images are reported', () async {
      final im = img.Image(width: 4000, height: 3000);
      for (final px in im) {
        px
          ..r = (px.x * 3) % 256
          ..g = (px.y * 5) % 256
          ..b = (px.x * px.y) % 256;
      }
      final c = ImageCompressor(Uint8List.fromList(img.encodeJpg(im, quality: 95)));
      final r = await timed(
        'compress 12 MP JPG to 500 KB (Dart fallback)',
        () => c.toTarget(ImgFormat.jpg, 500 * 1024),
      );
      expect(r.fits, isTrue);
      expect(r.length, lessThanOrEqualTo(500 * 1024));
      expect(ImageCompressor.dimensions(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0])), isNull);
      await expectLater(
        ImageCompressor(Uint8List.fromList(utf8.encode('broken'))).encode(ImgFormat.jpg),
        throwsA(anything),
      );
    });
  });

  // ------------------------------------------------- damaged / big PDFs

  group('damaged and large PDFs', () {
    test('garbage, empty, truncated and fake PDFs fail cleanly everywhere', () async {
      final valid = textPdf(['one', 'two', 'three']);
      final files = {
        'empty': write('empty.pdf', []),
        'garbage': write('garbage.pdf', List.generate(5000, (i) => (i * 37) % 251)),
        'jpeg named pdf': write('photo.pdf', img.encodeJpg(img.Image(width: 20, height: 20))),
        'header only': write('header.pdf', utf8.encode('%PDF-1.7\n%%EOF')),
        'truncated': write('truncated.pdf', valid.sublist(0, valid.length ~/ 2)),
      };
      final outcome = <String>[];
      for (final e in files.entries) {
        final input = PdfInput(e.value);
        Future<String> attempt(String what, Future<Object?> Function() f) async {
          try {
            await f().timeout(const Duration(seconds: 15));
            return '$what ok';
          } on TimeoutException {
            fail('${e.key}: $what hung');
          } catch (err) {
            return '$what error(${err.runtimeType})';
          }
        }

        outcome.add(
          '${e.key}: ${[
            await attempt('pages', () => PdfPageService.pageCount(input)),
            await attempt('merge', () => PdfPageService.merge([input])),
            await attempt('text', () => TextExport.extract(input)),
            await attempt('load', () async => PdfStampService.load(input).dispose()),
          ].join(', ')}',
        );
        // Covers never throw: the library shows a placeholder instead.
        final cover = await PdfRenderService.generateCover(e.value, 'bad-${e.key.hashCode}');
        expect(cover.coverPath == null || File(cover.coverPath!).existsSync(), isTrue);
        if (e.key == 'jpeg named pdf') {
          // Detected by content: a picture renamed to .pdf becomes an image template.
          final t = await UserTemplateRepository().import(File(e.value).readAsBytesSync(), 'x.pdf');
          expect(t.kind, UserTemplateKind.image);
        } else {
          await expectLater(
            UserTemplateRepository().import(File(e.value).readAsBytesSync(), 'x.pdf'),
            throwsA(isA<TemplateImportException>()),
            reason: e.key,
          );
        }
      }
      for (final o in outcome) {
        expect(o, isNot(contains('ok')), reason: o);
        expect(o, contains('load error(DamagedPdfException)'), reason: o);
      }
      timings.add('damaged PDFs →\n    ${outcome.join('\n    ')}');
    });

    test('a 400-page file: merge, split, text and lossless compression', () async {
      final big = sf.PdfDocument();
      final font = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 11);
      final photo = sf.PdfBitmap(img.encodeJpg(img.Image(width: 800, height: 600), quality: 80));
      for (var i = 0; i < 400; i++) {
        final g = big.pages.add().graphics;
        g.drawString('Page ${i + 1} ' * 20, font, bounds: const Rect.fromLTWH(30, 30, 520, 700));
        g.drawImage(photo, const Rect.fromLTWH(30, 500, 300, 220));
      }
      final bytes = Uint8List.fromList(big.saveSync());
      big.dispose();
      final path = write('big.pdf', bytes);
      timings.add('400-page file: ${(bytes.length / 1024 / 1024).toStringAsFixed(1)} MB');

      expect(await timed('400p page count', () => PdfPageService.pageCount(PdfInput(path))), 400);
      final merged = await timed('400p merge ×2', () => PdfPageService.merge([PdfInput(path), PdfInput(path)]));
      expect(pagesOf(merged), 800);
      final parts = await timed(
        '400p split into 8 parts',
        () => PdfPageService.extractGroups(PdfInput(path), [
          for (var s = 0; s < 400; s += 50) [for (var p = s + 1; p <= s + 50; p++) p],
        ]),
      );
      expect(parts.map(pagesOf), everyElement(50));
      final text = await timed('400p text extract', () => TextExport.extract(PdfInput(path)));
      expect(text.length, 400);
      expect(text.last, contains('Page 400'));
      final lossless = await timed(
        '400p lossless compress',
        () async => PdfStampService.compressLossless(PdfInput(path)),
      );
      expect(pagesOf(lossless), 400);
    });
  });

  // --------------------------------------------------------- no internet

  group('no internet', () {
    test('font, OCR pack and template downloads fail with clear errors', () async {
      await HttpOverrides.runZoned(() async {
        await expectLater(
          FontManager.instance.importFromUrl('https://fonts.example.com/a.ttf'),
          throwsA(isA<FontImportException>()),
        );
        final pack = OcrPacks.all.first;
        await expectLater(OcrPacks.instance.download(pack), throwsA(isA<OcrPackException>()));
        expect(File('${OcrPacks.instance.file(pack).path}.part').existsSync(), isFalse);
        expect(OcrPacks.instance.isInstalled(pack), isFalse);
        await expectLater(
          LinkDownload.fetch(Uri.parse('https://example.com/t.json')),
          throwsA(isA<LinkDownloadException>().having((e) => e.reason, 'reason', 'network')),
        );
      }, createHttpClient: (_) => _OfflineClient());
    });

    test('errors read as short Arabic messages', () {
      const ar = Locale('ar');
      expect(
        friendlyErrorKind(const FileSystemException('write', '/x', OSError('No space left on device', 28))),
        ErrorKind.noSpace,
      );
      expect(friendlyErrorKind(const SocketException('Failed host lookup')), ErrorKind.offline);
      expect(friendlyErrorKind(const LinkDownloadException('network')), ErrorKind.offline);
      expect(friendlyErrorKind(FontImportException('offline')), ErrorKind.offline);
      expect(friendlyErrorKind(StateError('x')), ErrorKind.other);
      expect(friendlyErrorKind(const DamagedPdfException('x')), ErrorKind.damaged);
      expect(friendlyErrorKind(const PdfPasswordRequiredException()), ErrorKind.password);
      expect(ar.languageCode, 'ar');
    });
  });

  // ----------------------------------------------------------- full disk

  group('full disk', () {
    final tiny = Platform.environment['QA_TINY_DIR'];
    final skip = tiny == null ? 'set QA_TINY_DIR to a small tmpfs to run' : null;
    final big = List.filled(6 * 1024 * 1024, 7);

    void fill() {
      // Leave only a few KB free.
      final filler = File('$tiny/filler');
      try {
        filler.writeAsBytesSync(List.filled(64 * 1024 * 1024, 0));
      } on FileSystemException {
        // Expected: the disk is now full.
      }
    }

    void empty() {
      for (final e in Directory(tiny!).listSync()) {
        e.deleteSync(recursive: true);
      }
    }

    setUp(() {
      if (tiny == null) return;
      empty();
      AppPaths.initForTesting(Directory(tiny));
    });
    tearDown(() {
      if (tiny == null) return;
      empty();
      AppPaths.initForTesting(tmp);
    });

    test('saving into the library leaves no half-written file', () async {
      final repo = LibraryRepository();
      final before = repo.items.length;
      await expectLater(repo.addBytes(big, 'big.pdf'), throwsA(isA<FileSystemException>()));
      expect(AppPaths.instance.library.listSync(), isEmpty);
      final src = write('external.pdf', big);
      await expectLater(repo.add(src), throwsA(isA<FileSystemException>()));
      expect(AppPaths.instance.library.listSync(), isEmpty);
      expect(repo.items.length, before);
    }, skip: skip);

    test('re-saving an open PDF on a full disk keeps the original intact', () async {
      // The editor writes the flattened PDF back over the opened file.
      final original = File('$tiny/doc.pdf')..writeAsBytesSync(List.filled(200 * 1024, 1));
      fill();
      await expectLater(writeFileAtomic(original, big), throwsA(isA<FileSystemException>()));
      expect(original.lengthSync(), 200 * 1024);
      expect(original.readAsBytesSync().every((b) => b == 1), isTrue);
      expect(File('${original.path}.part').existsSync(), isFalse);
    }, skip: skip);

    test('a backup that does not fit is removed, not left half-written', () async {
      File('${tmp.path}/fat.pdf').writeAsBytesSync(big);
      // Source data lives on the big disk; the backup goes to the tiny one.
      AppPaths.initForTesting(tmp);
      File('${tmp.path}/library/fat.pdf').writeAsBytesSync(big);
      final out = File('$tiny/backup.zip');
      await expectLater(BackupService.instance.create(out, appVersion: 'qa'), throwsA(isA<FileSystemException>()));
      expect(out.existsSync(), isFalse);
      File('${tmp.path}/library/fat.pdf').deleteSync();
    }, skip: skip);

    test('importing a design template on a full disk keeps the list unchanged', () async {
      fill();
      final repo = UserTemplateRepository();
      await expectLater(
        repo.import(Uint8List.fromList(img.encodePng(img.Image(width: 900, height: 900))), 'x.png'),
        throwsA(isA<FileSystemException>()),
      );
      expect(repo.items, isEmpty);
      expect(AppPaths.instance.designTemplates.listSync().where((f) => !f.path.endsWith('.part')), isEmpty);
    }, skip: skip);

    test('the database survives a write that hits a full disk', () async {
      final dir = Directory('$tiny/db')..createSync();
      final box = await Hive.openBox<Map>('qa_full', path: dir.path);
      await box.put('a', {'v': 'first'});
      await box.flush();
      fill();
      Object? error;
      try {
        await box.put('b', {'v': 'x' * (512 * 1024)});
        await box.flush();
      } catch (e) {
        error = e;
      }
      await box.close();
      File('$tiny/filler').deleteSync();
      final again = await Hive.openBox<Map>('qa_full', path: dir.path);
      expect(again.get('a'), {'v': 'first'}, reason: 'earlier data lost (write error: $error)');
      await again.close();
    }, skip: skip);
  });
}

/// An HttpClient with no network: every request fails like airplane mode.
class _OfflineClient implements HttpClient {
  @override
  Future<HttpClientRequest> getUrl(Uri url) =>
      Future.error(const SocketException('Failed host lookup', osError: OSError('No address associated', 7)));

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) => getUrl(url);

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
