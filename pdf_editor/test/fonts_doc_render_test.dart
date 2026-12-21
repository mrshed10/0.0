import 'dart:io';

import 'package:arabic_pdf_editor/core/arabic/arabic_text_service.dart';
import 'package:arabic_pdf_editor/core/document/doc_model.dart';
import 'package:arabic_pdf_editor/core/document/doc_render_service.dart';
import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/fonts/font_name_reader.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_input.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_render_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

AppFont _font(String id, String family, String file, [String? bold]) => AppFont(
  id: id,
  displayName: family,
  family: family,
  path: File('assets/fonts/$file').absolute.path,
  boldPath: bold == null ? null : File('assets/fonts/$bold').absolute.path,
  builtin: true,
);

void main() {
  setUpAll(() {
    FontManager.instance.debugSetFonts([
      _font(FontManager.defaultFontId, 'NotoNaskhArabic', 'NotoNaskhArabic-Regular.ttf'),
      _font('amiri', 'Amiri', 'Amiri-Regular.ttf'),
      _font('cairo', 'Cairo', 'Cairo-Regular.ttf', 'Cairo-Bold.ttf'),
      _font('tajawal', 'Tajawal', 'Tajawal-Regular.ttf', 'Tajawal-Bold.ttf'),
    ]);
    ArabicTextService.instance.preferred = 'compat';
    AppPaths.initForTesting(Directory.systemTemp.createTempSync('fonts_doc'));
  });

  test('bundled Cairo and Tajawal are static fonts covering Arabic and Latin', () {
    for (final f in ['Cairo-Regular', 'Cairo-Bold', 'Tajawal-Regular', 'Tajawal-Bold']) {
      final bytes = File('assets/fonts/$f.ttf').readAsBytesSync();
      expect(FontNameReader.kind(bytes), isNot(FontFileKind.invalid), reason: f);
      final cov = FontNameReader.coverage(bytes);
      for (final ch in 'مرحباً بالعالم Hello 123'.runes.where((r) => r != 0x20)) {
        expect(cov.contains(ch), isTrue, reason: '$f lacks U+${ch.toRadixString(16)}');
      }
    }
  });

  test('a document in Cairo and Tajawal renders on A4', () async {
    final doc = RichDoc(
      id: 'f',
      title: 'خطوط',
      updated: DateTime(2026),
      setup: PageSetup(fontId: 'cairo', pageNumbers: true),
      blocks: [
        DocBlock(
          id: 'h',
          type: BlockType.heading1,
          runs: const [TextRun('عنوان بخط القاهرة', RunStyle(fontId: 'cairo'))],
        ),
        DocBlock(
          id: 'p',
          runs: const [TextRun('فقرة عربية بخط تجوال مع أرقام 2026.', RunStyle(fontId: 'tajawal'))],
        ),
        DocBlock(id: 'b', type: BlockType.bullet, runs: const [TextRun('عنصر قائمة نقطية')]),
        DocBlock(id: 'n', type: BlockType.numbered, runs: const [TextRun('عنصر قائمة مرقمة')]),
      ],
    );
    DocRenderService.forceFallback = true;
    final bytes = await DocRenderService.render(doc);
    final out = Platform.environment['PDF_TEST_OUT'];
    if (out != null) File('$out/fonts_document.pdf').writeAsBytesSync(bytes);
    final pdf = sf.PdfDocument(inputBytes: bytes);
    expect(pdf.pages.count, 1);
    expect(pdf.pages[0].size.width, closeTo(595.28, 1));
    pdf.dispose();
    final raw = String.fromCharCodes(bytes);
    expect(raw, contains('Cairo'));
    expect(raw, contains('Tajawal'));
  });

  test('A4 pages export as exactly 2480 × 3508 px PNG (300 DPI)', () async {
    try {
      await rx.pdfrxInitialize();
    } catch (e) {
      markTestSkipped('PDFium unavailable: $e');
      return;
    }
    for (final landscape in [false, true]) {
      final doc = RichDoc(
        id: 'x$landscape',
        title: 'صورة',
        updated: DateTime(2026),
        setup: PageSetup(landscape: landscape),
        blocks: [
          DocBlock(id: 'p', runs: const [TextRun('تصدير كصورة')]),
        ],
      );
      DocRenderService.forceFallback = true;
      final bytes = await DocRenderService.render(doc);
      final pdfPath = '${AppPaths.instance.work.path}/export_$landscape.pdf';
      File(pdfPath).writeAsBytesSync(bytes);
      final px = PageSetup.pixelSize(doc.setup.pageSize);
      final files = await PdfRenderService.exportImages(
        PdfInput(pdfPath),
        pages: const [1],
        format: ExportImageFormat.png,
        exactPixels: px,
      );
      final png = img.decodePng(files.single.readAsBytesSync())!;
      expect((png.width, png.height), landscape ? (3508, 2480) : (2480, 3508));
    }
  });
}
