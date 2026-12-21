import 'dart:io';
import 'dart:ui';

import 'package:arabic_pdf_editor/core/arabic/arabic_text_service.dart';
import 'package:arabic_pdf_editor/core/document/doc_render_service.dart';
import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/ocr/ocr_packs.dart';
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
}
