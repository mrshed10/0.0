import 'dart:io';

import 'package:arabic_pdf_editor/core/arabic/text_spec.dart';
import 'package:arabic_pdf_editor/core/document/doc_model.dart';
import 'package:arabic_pdf_editor/core/document/doc_render_service.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/office/text_export.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_input.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_render_service.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/hive_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// On-device check of V4 phase 2 with the native renderer: contents page
/// numbers and internal links, footnotes at the bottom of their page, web
/// links, repeated table headers, shapes, text boxes and superscript.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory out;

  setUpAll(() async {
    await AppPaths.init();
    await HiveStore.init();
    await FontManager.instance.init();
    out = Directory(p.join(AppPaths.instance.documents.path, 'selftest'))..createSync(recursive: true);
  });

  const para = 'هذا نص عربي يتدفق على الصفحات مع كلمات English وأرقام 2026 لاختبار وضع المستند. ';

  RichDoc doc() => RichDoc(
    id: 'word',
    title: 'وضع المستند',
    updated: DateTime(2026),
    setup: PageSetup(footer: 'صفحة {page} من {pages}', headingColor: const Color(0xFF1F3A5F)),
    notes: {'n1': 'هذه حاشية سفلية في أسفل الصفحة', 'n2': 'Second footnote'},
    blocks: [
      DocBlock(id: 't', type: BlockType.title, runs: const [TextRun('التقرير السنوي')]),
      DocBlock(id: 'toc', type: BlockType.toc, runs: const [TextRun('المحتويات')]),
      DocBlock(id: 'br', type: BlockType.pageBreak),
      DocBlock(id: 'h1', type: BlockType.heading1, runs: const [TextRun('المقدمة')]),
      DocBlock(
        id: 'p1',
        shade: const Color(0xFFE3F2FD),
        boxBorder: const Color(0xFF546E7A),
        runs: const [
          TextRun('معادلة E=mc'),
          TextRun('2', RunStyle(script: TextScript.sup)),
          TextRun(' مع حاشية'),
          TextRun('1', RunStyle(note: 'n1', script: TextScript.sup)),
          TextRun(' ورابط '),
          TextRun('الموقع', RunStyle(link: 'example.com')),
        ],
      ),
      DocBlock(
        id: 'tb',
        type: BlockType.table,
        table: TableData(
          rows: [
            ['البند', 'الكمية', 'Price'],
            for (var i = 0; i < 45; i++) ['صنف رقم $i', '$i', '${i * 2}.5'],
          ],
        ),
      ),
      DocBlock(id: 'h2', type: BlockType.heading2, runs: const [TextRun('النتائج')]),
      for (var i = 0; i < 3; i++) DocBlock(id: 'r$i', align: BlockAlign.justify, runs: [TextRun(para * 6)]),
      DocBlock(
        id: 'p2',
        dir: TextDir.ltr,
        runs: const [
          TextRun('English paragraph'),
          TextRun('2', RunStyle(note: 'n2', script: TextScript.sup)),
        ],
      ),
      DocBlock(
        id: 'sh',
        type: BlockType.shape,
        imageWidth: 0.3,
        shape: ShapeData(kind: DocShapeKind.star),
      ),
      DocBlock(
        id: 'box',
        type: BlockType.textBox,
        imageWidth: 0.5,
        boxBorder: const Color(0xFF546E7A),
        shade: const Color(0xFFFFF8E1),
        runs: const [TextRun('مربع نص حر داخل المستند')],
      ),
    ],
  );

  testWidgets('native word mode: contents, footnotes, links, tables', (tester) async {
    await tester.runAsync(() async {
      final d = doc();
      final m = await DocRenderService.measure(d);
      debugPrint('QA word pages=${m.pages} headings=${m.headingPages}');
      expect(m.headingPages['h1'], 2);
      expect(m.headingPages['h2'], greaterThanOrEqualTo(3));
      final bytes = await DocRenderService.render(d);
      final path = p.join(out.path, 'word_mode.pdf');
      File(path).writeAsBytesSync(bytes);
      final pages = await TextExport.extract(PdfInput(path));
      String text(int i) => pages[i];
      final pdf = sf.PdfDocument(inputBytes: bytes);
      try {
        expect(pdf.pages.count, m.pages);
        // Contents lists the headings with their page numbers.
        final first = text(0);
        debugPrint('QA toc page: ${first.replaceAll('\n', ' | ')}');
        expect(first, contains('المقدمة'));
        expect(first, contains('النتائج'));
        // Footnote at the bottom of page 2 (with its text), not at the end.
        final second = text(1);
        expect(second, contains('هذه حاشية سفلية في أسفل الصفحة'));
        // The table header repeats on the next page.
        final third = text(2);
        expect(third, contains('Price'));
        expect(second, contains('Price'));
        // Links: a web link and internal contents links.
        var web = 0, internal = 0;
        for (var i = 0; i < pdf.pages.count; i++) {
          final a = pdf.pages[i].annotations;
          for (var k = 0; k < a.count; k++) {
            final x = a[k];
            if (x is sf.PdfUriAnnotation || x is sf.PdfTextWebLink) web++;
            if (x is sf.PdfDocumentLinkAnnotation) internal++;
          }
        }
        debugPrint('QA links web=$web internal=$internal');
        expect(web, greaterThanOrEqualTo(1));
        expect(internal, greaterThanOrEqualTo(2));
        final all = [for (var i = 0; i < pages.length; i++) text(i)].join('\n');
        expect(all, contains('Second footnote'));
        expect(all, contains('مربع نص حر داخل المستند'));
      } finally {
        pdf.dispose();
      }
      // Page images for a visual check.
      final pngs = await PdfRenderService.exportImages(
        PdfInput(path),
        pages: [for (var i = 1; i <= 3; i++) i],
        format: ExportImageFormat.png,
        dpi: 110,
      );
      debugPrint('QA word pngs ${pngs.map((f) => f.path).join(',')}');
      // `--dart-define=HOLD=true` keeps the app installed briefly so the
      // page images can be pulled for a visual check.
      if (const bool.fromEnvironment('HOLD')) await Future<void>.delayed(const Duration(seconds: 90));
    });
  });
}
