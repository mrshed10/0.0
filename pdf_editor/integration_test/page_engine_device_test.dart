import 'dart:io';

import 'package:arabic_pdf_editor/core/document/doc_model.dart';
import 'package:arabic_pdf_editor/core/document/doc_render_service.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/office/text_export.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_input.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_render_service.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/hive_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// On-device check of the V4 page engine with the native renderer: paper
/// sizes, automatic pagination, live page count, header/footer with page
/// count, paper color, border and watermark.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory out;

  setUpAll(() async {
    await AppPaths.init();
    await HiveStore.init();
    await FontManager.instance.init();
    out = Directory(p.join(AppPaths.instance.documents.path, 'selftest'))..createSync(recursive: true);
  });

  const para =
      'هذا نص عربي طويل يتدفق تلقائياً على صفحات متتالية عند امتلاء المساحة الآمنة، مع كلمات English وأرقام 2026. ';

  RichDoc doc(PageSetup s, {int paragraphs = 10, int repeat = 10}) => RichDoc(
    id: 'pages',
    title: 'محرك الصفحات',
    updated: DateTime(2026),
    setup: s,
    blocks: [
      DocBlock(id: 'h', type: BlockType.heading1, runs: const [TextRun('تقرير الصفحات')]),
      for (var i = 0; i < paragraphs; i++)
        DocBlock(id: 'p$i', align: BlockAlign.justify, runs: [TextRun(para * repeat)]),
      DocBlock(id: 'br', type: BlockType.pageBreak),
      DocBlock(id: 'end', runs: const [TextRun('الصفحة الأخيرة بعد فاصل يدوي')]),
    ],
  );

  testWidgets('native pagination follows size, spacing and breaks; the live count matches', (tester) async {
    await tester.runAsync(() async {
      final base = await DocRenderService.pageCount(doc(PageSetup()));
      final spaced = await DocRenderService.pageCount(doc(PageSetup(lineHeight: 2.2)));
      final bigger = await DocRenderService.pageCount(doc(PageSetup(fontSize: 18)));
      final a5 = await DocRenderService.pageCount(doc(PageSetup()..selectSize('a5')));
      final a3 = await DocRenderService.pageCount(doc(PageSetup()..selectSize('a3')));
      debugPrint('QA pages base=$base spaced=$spaced bigger=$bigger a5=$a5 a3=$a3');
      expect(base, greaterThanOrEqualTo(3));
      expect(spaced, greaterThan(base));
      expect(bigger, greaterThan(base));
      expect(a5, greaterThan(base));
      expect(a3, lessThan(base));
      final sw = Stopwatch()..start();
      final bytes = await DocRenderService.render(doc(PageSetup()));
      debugPrint('QA render ${sw.elapsedMilliseconds} ms');
      final pdf = sf.PdfDocument(inputBytes: bytes);
      expect(pdf.pages.count, base);
      pdf.dispose();
    });
  });

  testWidgets('paper sizes render at their exact size', (tester) async {
    await tester.runAsync(() async {
      for (final id in ['a0', 'b5', 'dl', 'letter', 'tabloid', '4r', 'card', 'arch_d']) {
        final s = PageSetup()..selectSize(id);
        final bytes = await DocRenderService.render(doc(s, paragraphs: 1, repeat: 2));
        final pdf = sf.PdfDocument(inputBytes: bytes);
        final size = pdf.pages[0].size;
        pdf.dispose();
        expect(size.width, closeTo(s.pageSize.width, 1), reason: id);
        expect(size.height, closeTo(s.pageSize.height, 1), reason: id);
      }
      // A custom size in centimetres.
      final custom = PageSetup(
        sizeId: PageSizePreset.customId,
        customWidthMm: PageUnit.cm.toMm(15),
        customHeightMm: PageUnit.cm.toMm(20),
      );
      final pdf = sf.PdfDocument(inputBytes: await DocRenderService.render(doc(custom, paragraphs: 1, repeat: 2)));
      expect(pdf.pages[0].size.width, closeTo(150 * PageSetup.mm, 1));
      pdf.dispose();
    });
  });

  testWidgets('header, footer, page count, paper color, border and watermark', (tester) async {
    await tester.runAsync(() async {
      final s = PageSetup(
        pageColor: const Color(0xFFFFF59D),
        borderStyle: PageBorderStyle.double,
        borderColor: const Color(0xFFD32F2F),
        borderWidth: 2,
        borderInsetMm: 6,
        watermark: 'مسودة',
        header: 'التقرير السنوي',
        headerAlign: BlockAlign.start,
        footer: 'سري',
        pageNumbers: true,
        numberFormat: PageNumberFormat.pageOfTotal,
        numberPosition: NumberPosition.bottomEnd,
        skipFirstPage: true,
      )..selectSize('letter');
      final bytes = await DocRenderService.render(doc(s, paragraphs: 6));
      final path = p.join(out.path, 'page_engine.pdf');
      File(path).writeAsBytesSync(bytes);
      final pdf = sf.PdfDocument(inputBytes: bytes);
      final n = pdf.pages.count;
      expect(pdf.pages[0].size, const Size(612, 792));
      pdf.dispose();
      expect(n, greaterThanOrEqualTo(3));

      final pages = await TextExport.extract(PdfInput(path));
      debugPrint('QA page 2 text: ${pages[1].substring(0, pages[1].length.clamp(0, 200))}');
      String digits(int v) => '$v'.split('').map((d) => String.fromCharCode(0x0660 + int.parse(d))).join();
      expect(pages[0], isNot(contains('التقرير السنوي')));
      for (var i = 1; i < n; i++) {
        expect(pages[i], contains('التقرير السنوي'), reason: 'header on page ${i + 1}');
        expect(pages[i], contains('سري'), reason: 'footer on page ${i + 1}');
        expect(pages[i], contains('صفحة ${digits(i + 1)} من ${digits(n)}'), reason: 'number on page ${i + 1}');
      }
      // The watermark is decoration, not text.
      expect(pages.join(), isNot(contains('مسودة')));

      final files = await PdfRenderService.exportImages(
        PdfInput(path),
        pages: const [2],
        format: ExportImageFormat.png,
        exactPixels: PageSetup.pixelSize(s.pageSize, 72),
      );
      final png = img.decodePng(files.single.readAsBytesSync())!;
      final paper = png.getPixel(png.width - 3, png.height ~/ 2);
      expect(paper.r, closeTo(0xFF, 8));
      expect(paper.b, closeTo(0x9D, 12));
      final inset = (6 * 72 / 25.4).round();
      final line = png.getPixel(inset, png.height ~/ 2);
      expect(line.r, greaterThan(150));
      expect(line.g, lessThan(140));
    });
  });
}
