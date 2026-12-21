import 'dart:io';
import 'dart:ui';

import 'package:arabic_pdf_editor/core/arabic/arabic_text_service.dart';
import 'package:arabic_pdf_editor/core/cv/cv_document.dart';
import 'package:arabic_pdf_editor/core/cv/cv_model.dart';
import 'package:arabic_pdf_editor/core/cv/cv_samples.dart';
import 'package:arabic_pdf_editor/core/document/doc_model.dart';
import 'package:arabic_pdf_editor/core/document/doc_render_service.dart';
import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/ocr/ocr_service.dart';
import 'package:arabic_pdf_editor/core/pdf/flatten_service.dart';
import 'package:arabic_pdf_editor/core/pdf/overlay_items.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_input.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/features/editor/editor_controller.dart';
import 'package:arabic_pdf_editor/features/ocr/ocr_screen.dart';
import 'package:arabic_pdf_editor/features/templates/studio_templates.dart';
import 'package:arabic_pdf_editor/features/templates/template_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// V2: true redaction, CV builder, studio templates and OCR helpers.
/// Set `PDF_TEST_OUT=<dir>` to keep the generated PDFs.
void main() {
  late Directory tmp;
  var pdfiumReady = false;

  void keep(String name, List<int> bytes) {
    final dir = Platform.environment['PDF_TEST_OUT'];
    if (dir != null) File('$dir/$name').writeAsBytesSync(bytes);
  }

  String extract(List<int> bytes) {
    final doc = sf.PdfDocument(inputBytes: bytes);
    try {
      return sf.PdfTextExtractor(doc).extractText();
    } finally {
      doc.dispose();
    }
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
    tmp = Directory.systemTemp.createTempSync('v2');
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

  group('redaction', () {
    test('redact items are opaque, round-trip and sort on top', () {
      final r = RedactItem(id: 'r', page: 1, start: const Offset(10, 10), end: const Offset(60, 30))
        ..opacity = 0.2
        ..blend = LayerBlend.multiply
        ..color = const Color(0x80FFFFFF);
      expect(r.opacity, 1);
      expect(r.blend, LayerBlend.normal);
      expect(r.color, const Color(0xFFFFFFFF));
      final back = OverlayItem.fromMap(r.toMap());
      expect(back, isA<RedactItem>());
      expect((back as RedactItem).rect, r.rect);
      expect(back.color, const Color(0xFFFFFFFF));

      final c = EditorController(defaultFontId: FontManager.defaultFontId);
      c.add(r, select: false);
      final top = c.addLayer();
      c.add(ShapeItem(id: 's', page: 1, shape: ShapeKind.rectangle, start: Offset.zero, end: const Offset(5, 5)));
      expect(top.id, c.activeLayerId);
      // The redaction is on the lower layer but still painted last.
      expect(c.itemsOnPage(1).last.id, 'r');
      c.updateLayer(c.layers.first, () => c.layers.first.visible = false);
      expect(c.renderOrder.map((i) => i.id), contains('r'));
      expect(c.hasRedactions, isTrue);
    });

    test('redacted text is gone from the exported file', () async {
      if (!pdfiumReady) return markTestSkipped('PDFium not available');
      final doc = sf.PdfDocument()..pageSettings.margins.all = 0;
      final font = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 18);
      doc.pages.add().graphics
        ..drawString('PUBLIC heading', font, bounds: const Rect.fromLTWH(40, 40, 400, 30))
        ..drawString('SECRET 4111-2222', font, bounds: const Rect.fromLTWH(40, 120, 400, 30));
      doc.pages.add().graphics.drawString('Second page stays text', font, bounds: const Rect.fromLTWH(40, 40, 400, 30));
      final path = '${tmp.path}/secret.pdf';
      File(path).writeAsBytesSync(doc.saveSync());
      doc.dispose();
      expect(extract(File(path).readAsBytesSync()), contains('SECRET'));

      final out = await FlattenService.flatten(PdfInput(path), [
        RedactItem(id: 'r', page: 1, start: const Offset(36, 116), end: const Offset(300, 146)),
      ]);
      keep('v2_redacted.pdf', out);
      final text = extract(out);
      expect(text, isNot(contains('SECRET')));
      expect(text, isNot(contains('4111')));
      // Page 1 became an image (no text at all); page 2 is untouched.
      expect(text, isNot(contains('PUBLIC')));
      expect(text, contains('Second page stays text'));
      final res = sf.PdfDocument(inputBytes: out);
      expect(res.pages.count, 2);
      expect(res.pages[0].size.width, closeTo(595, 1));
      res.dispose();
      // The box really covers the secret line: its pixels are black.
      final shown = await rx.PdfDocument.openData(out);
      final page = shown.pages.first;
      final im = await page.render(
        width: page.width.round(),
        height: page.height.round(),
        fullWidth: page.width,
        fullHeight: page.height,
      );
      int lum(int x, int y) {
        final i = (y * im!.width + x) * 4;
        return im.pixels[i] + im.pixels[i + 1] + im.pixels[i + 2];
      }

      expect(lum(150, 131), lessThan(60));
      expect(lum(500, 131), greaterThan(700));
      im!.dispose();
      await shown.dispose();
    });

    test('no redaction: pages keep their text', () async {
      if (!pdfiumReady) return markTestSkipped('PDFium not available');
      final doc = sf.PdfDocument();
      doc.pages.add().graphics.drawString(
        'Keep me',
        sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 18),
        bounds: const Rect.fromLTWH(40, 40, 400, 30),
      );
      final path = '${tmp.path}/plain.pdf';
      File(path).writeAsBytesSync(doc.saveSync());
      doc.dispose();
      final out = await FlattenService.flatten(PdfInput(path), [
        ShapeItem(
          id: 's',
          page: 1,
          shape: ShapeKind.rectangle,
          start: const Offset(30, 30),
          end: const Offset(200, 80),
        ),
      ]);
      expect(extract(out), contains('Keep me'));
    });
  });

  group('cv builder', () {
    test('data survives a map round trip', () {
      final cv = CvData(id: 'a', updated: DateTime(2026), sector: CvSector.health, template: CvTemplate.hybrid);
      applyCvSample(cv);
      cv.hidden.add(CvSection.hobbies);
      cv.design.accent = const Color(0xFF00695C);
      final back = CvData.fromMap(cv.toMap());
      expect(back.toMap(), cv.toMap());
      expect(back.experience.length, 2);
      expect(back.shows(CvSection.hobbies), isFalse);
      back.clearContent();
      expect(back.fullName, isEmpty);
      expect(back.experience, isEmpty);
      expect(back.design.accent, const Color(0xFF00695C));
    });

    test('every template and sector builds in both languages', () {
      for (final arabic in [true, false]) {
        for (final sector in CvSector.values) {
          for (final t in CvTemplate.values) {
            final cv = CvData(id: 'x', updated: DateTime(2026), arabic: arabic, sector: sector, template: t);
            applyCvSample(cv);
            final doc = CvDocument(cv).buildCv();
            expect(doc.setup.rtl, arabic);
            final text = doc.blocks.map((b) => b.plainText).join('\n');
            expect(text, contains(cv.jobTitle));
            expect(doc.blocks.where((b) => b.type == BlockType.heading2).length, 10);
            // Section order follows the layout.
            final headings = [
              for (final b in doc.blocks)
                if (b.type == BlockType.heading2) b.plainText,
            ];
            final first = CvDocument(cv).sectionTitle(CvDocument.order(t).first);
            expect(headings.first, first);
            final letter = CvDocument(cv).buildLetter();
            expect(letter.blocks.map((b) => b.plainText).join(), contains(cv.letter.subject));
          }
        }
      }
    });

    test('functional CV lists roles without their task bullets', () {
      final cv = CvData(id: 'f', updated: DateTime(2026), arabic: false, template: CvTemplate.functional);
      applyCvSample(cv);
      final text = CvDocument(cv).buildCv().blocks.map((b) => b.plainText).join('\n');
      expect(text, contains(cv.experience.first.title));
      expect(text, isNot(contains(cv.experience.first.details.split('\n').first)));
      cv.template = CvTemplate.chronological;
      final full = CvDocument(cv).buildCv().blocks.map((b) => b.plainText).join('\n');
      expect(full, contains(cv.experience.first.details.split('\n').first));
    });

    test('renders to A4 with real text; one-page mode shrinks it', () async {
      final cv = CvData(id: 'r', updated: DateTime(2026), arabic: false, sector: CvSector.tech);
      applyCvSample(cv);
      // Make it long enough to overflow one page.
      cv.experience.addAll([for (var i = 0; i < 5; i++) cv.experience.first.copy()..title = 'Extra role $i']);
      final normal = CvDocument(cv).buildCv();
      final bytes = await DocRenderService.render(normal);
      keep('v2_cv_en.pdf', bytes);
      final pdf = sf.PdfDocument(inputBytes: bytes);
      expect(pdf.pages[0].size.width, closeTo(PageSetup.a4.width, 1));
      final pages = pdf.pages.count;
      pdf.dispose();
      expect(extract(bytes), contains('Your Full Name'));
      expect(pages, greaterThan(1));

      cv.design.onePage = true;
      final fitted = await CvDocument.fitted(cv);
      expect(fitted.setup.fontSize, lessThan(cv.design.fontSize));
      expect(await CvDocument.pageCount(fitted), lessThanOrEqualTo(pages));
    });

    test('Arabic CV renders right-to-left', () async {
      final cv = CvData(id: 'ar', updated: DateTime(2026), arabic: true, template: CvTemplate.academic);
      applyCvSample(cv);
      final doc = CvDocument(cv).buildCv();
      expect(
        doc.blocks.where((b) => b.type.isText).every((b) => DocRenderService.resolvedDir(b, doc.setup).name == 'rtl'),
        isTrue,
      );
      final bytes = await DocRenderService.render(doc);
      keep('v2_cv_ar.pdf', bytes);
      expect(bytes.length, greaterThan(1000));
      final letter = await DocRenderService.render(CvDocument(cv).buildLetter());
      keep('v2_letter_ar.pdf', letter);
    });
  });

  group('studio templates', () {
    test('every template builds editable items inside its pages', () {
      for (final arabic in [true, false]) {
        for (final t in StudioTemplate.values) {
          final style = TemplateStyle(
            arabic: arabic,
            accent: const Color(0xFF1565C0),
            headingFont: 'cairo',
            bodyFont: FontManager.defaultFontId,
            logoPath: '/logo.png',
          );
          final doc = buildTemplate(t, style, backName: 'bg', contentName: 'fg');
          expect(doc.layers.length, 2);
          final items = [for (final l in doc.layers) ...l.items];
          expect(items.whereType<TextItem>().length, greaterThan(3), reason: t.name);
          final size = doc.pages.first;
          for (final i in items.whereType<TextItem>()) {
            expect(i.page, inInclusiveRange(1, doc.pages.length));
            expect(i.position.dx, greaterThanOrEqualTo(-0.5), reason: '${t.name} ${i.text}');
            expect(i.position.dx + i.width, lessThanOrEqualTo(size.width + 0.5), reason: '${t.name} ${i.text}');
            expect(i.direction.name, arabic ? 'rtl' : 'ltr');
          }
          if (t != StudioTemplate.contract) expect(items.whereType<ImageItem>(), isNotEmpty, reason: t.name);
        }
      }
    });

    test('Arabic layout mirrors the English one', () {
      TemplateDoc build(bool arabic) => buildTemplate(
        StudioTemplate.invoice,
        TemplateStyle(arabic: arabic, accent: const Color(0xFF000000), headingFont: 'cairo', bodyFont: 'cairo'),
        backName: 'bg',
        contentName: 'fg',
      );
      final en = build(false).layers[1].items.whereType<TextItem>().toList();
      final ar = build(true).layers[1].items.whereType<TextItem>().toList();
      final w = build(true).pages.first.width;
      for (var i = 0; i < en.length; i++) {
        expect(ar[i].position.dx, closeTo(w - en[i].position.dx - en[i].width, 0.01));
      }
    });
  });

  group('ocr helpers', () {
    test('engine output is tidied', () {
      expect(OcrService.cleanText('line one  \r\n\n\n\nline two\n\f\n'), 'line one\n\nline two');
      expect(OcrService.cleanText('\n\nسطر\n'), 'سطر');
      expect(OcrService.cleanText('وظيفة \u200Ejgho\u200F تطبيقات'), 'وظيفة jgho تطبيقات');
      expect(ocrMostlyArabic('coll al يسم لمن نص عريض'), isTrue);
      expect(ocrMostlyArabic('Invoice 2026 فاتورة'), isFalse);
    });

    test('paragraphs join wrapped lines', () {
      expect(ocrParagraphs('a b\nc d\n\ne f\n'), ['a b c d', 'e f']);
      expect(ocrParagraphs(''), isEmpty);
    });

    test('long text is split into pages that fit', () {
      final text = List.generate(200, (i) => 'Line number $i of the scanned text').join('\n');
      final chunks = paginateText(
        text,
        (t) => TextItem(
          id: 'm',
          page: 1,
          position: Offset.zero,
          width: 500,
          text: t,
          fontId: FontManager.defaultFontId,
          fontSize: 12,
        ),
        700,
      );
      expect(chunks.length, greaterThan(1));
      expect(chunks.join('\n'), text);
    });
  });
}
