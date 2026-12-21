import 'package:arabic_pdf_editor/core/pdf/pdf_input.dart';
import 'package:arabic_pdf_editor/core/office/text_export.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:arabic_pdf_editor/core/arabic/text_spec.dart';
import 'package:arabic_pdf_editor/core/document/doc_model.dart';
import 'package:arabic_pdf_editor/core/document/doc_render_service.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/hive_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// On-device check for the A4 document creator (native layout).
/// Outputs are written to `<app documents>/selftest`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory out;

  setUpAll(() async {
    await AppPaths.init();
    await HiveStore.init();
    await FontManager.instance.init();
    out = Directory(p.join(AppPaths.instance.documents.path, 'selftest'))..createSync(recursive: true);
  });

  testWidgets('document creator renders a multi-page A4 PDF natively', (tester) async {
    final photo = p.join(out.path, 'photo.png');
    {
      final recorder = ui.PictureRecorder();
      final c = Canvas(recorder);
      c.drawRect(const Rect.fromLTWH(0, 0, 400, 240), Paint()..color = const Color(0xFF90CAF9));
      c.drawCircle(const Offset(200, 120), 80, Paint()..color = const Color(0xFFFFB300));
      final im = await tester.runAsync(() => recorder.endRecording().toImage(400, 240));
      final png = await tester.runAsync(() => im!.toByteData(format: ui.ImageByteFormat.png));
      File(photo).writeAsBytesSync(png!.buffer.asUint8List());
    }
    const body =
        'هذه فقرة عربية مُشكَّلة لاختبار المحرّك: «إِنَّ مَعَ العُسْرِ يُسْرًا». تحتوي على أرقام ١٢٣ و 456 '
        'وكلمات English داخل السطر نفسه، ويجب أن تظهر الحروف متصلة والاتجاه صحيحاً عند الانتقال بين الأسطر والصفحات. ';
    final doc = RichDoc(
      id: 'selftest',
      title: 'تقرير تجريبي',
      updated: DateTime.now(),
      setup: PageSetup(pageNumbers: true),
      blocks: [
        DocBlock(
          id: 'h1',
          type: BlockType.heading1,
          align: BlockAlign.center,
          runs: const [TextRun('تقرير الاختبار الشامل')],
        ),
        DocBlock(
          id: 'p1',
          align: BlockAlign.justify,
          runs: const [
            TextRun('نص عادي ثم '),
            TextRun('نص عريض', RunStyle(bold: true)),
            TextRun(' ثم '),
            TextRun('ملوّن ومظلّل', RunStyle(color: Color(0xFFC62828), highlight: Color(0xFFFFF59D))),
            TextRun(' ثم '),
            TextRun('خط أميري أكبر', RunStyle(fontId: 'amiri', size: 16)),
            TextRun(' ثم '),
            TextRun('مسطّر', RunStyle(underline: true)),
            TextRun(' و'),
            TextRun('مشطوب', RunStyle(strike: true)),
            TextRun('.'),
          ],
        ),
        DocBlock(id: 'h2', type: BlockType.heading2, runs: const [TextRun('قائمة مرقّمة')]),
        for (final t in ['البند الأول', 'البند الثاني', 'البند الثالث'])
          DocBlock(id: t, type: BlockType.numbered, runs: [TextRun(t)]),
        DocBlock(id: 'b1', type: BlockType.bullet, dir: TextDir.ltr, runs: const [TextRun('English bullet item')]),
        DocBlock(id: 'q', type: BlockType.quote, runs: const [TextRun('اقتباس: العلم نور والجهل ظلام.')]),
        DocBlock(id: 'img', type: BlockType.image, imagePath: photo, imageWidth: 0.5, align: BlockAlign.center),
        DocBlock(id: 'div', type: BlockType.divider),
        for (var i = 0; i < 10; i++)
          DocBlock(id: 'long$i', align: BlockAlign.justify, runs: const [TextRun(body + body)]),
        DocBlock(id: 'br', type: BlockType.pageBreak),
        DocBlock(id: 'en', type: BlockType.heading2, dir: TextDir.ltr, runs: const [TextRun('English section')]),
        DocBlock(
          id: 'en2',
          dir: TextDir.ltr,
          runs: const [
            TextRun('Left-to-right paragraph with an Arabic word: '),
            TextRun('مرحباً', RunStyle(bold: true)),
          ],
        ),
      ],
    );
    final bytes = await DocRenderService.render(doc);
    File(p.join(out.path, 'document.pdf')).writeAsBytesSync(bytes);
    final pdf = sf.PdfDocument(inputBytes: bytes);
    expect(pdf.pages.count, greaterThanOrEqualTo(3));
    expect(pdf.pages[0].size.width, closeTo(595, 1));
    expect(pdf.documentInformation.title, 'تقرير تجريبي');
    pdf.dispose();
    // Copy/search: the text layer gives the logical text of every line,
    // including list markers and mixed Arabic/English lines.
    final text = (await TextExport.extract(PdfInput(p.join(out.path, 'document.pdf')))).join('\n');
    debugPrint('QA doc extract (first 300): ${text.substring(0, text.length.clamp(0, 300))}');
    for (final w in [
      'تقرير الاختبار الشامل',
      'نص عريض',
      'ملوّن ومظلّل',
      'البند الأول',
      'English bullet item',
      'اقتباس: العلم نور والجهل ظلام.',
      'English section',
      'Left-to-right paragraph with an Arabic word',
      'مرحب',
      'إِنَّ مَعَ العُسْرِ يُسْرًا',
      '456',
    ]) {
      expect(text, contains(w));
    }
  });
}
