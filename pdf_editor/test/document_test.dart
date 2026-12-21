import 'dart:convert';
import 'dart:io';

import 'package:arabic_pdf_editor/core/arabic/arabic_text_service.dart';
import 'package:arabic_pdf_editor/core/arabic/text_spec.dart';
import 'package:arabic_pdf_editor/core/document/doc_model.dart';
import 'package:arabic_pdf_editor/core/document/doc_render_service.dart';
import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/features/document/rich_text_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

const _bold = RunStyle(bold: true);

void main() {
  setUpAll(() {
    FontManager.instance.debugSetFonts([
      AppFont(
        id: FontManager.defaultFontId,
        displayName: 'Naskh',
        family: 'NotoNaskhArabic',
        path: File('assets/fonts/NotoNaskhArabic-Regular.ttf').absolute.path,
        boldPath: File('assets/fonts/NotoNaskhArabic-Bold.ttf').absolute.path,
        builtin: true,
      ),
      AppFont(
        id: 'amiri',
        displayName: 'Amiri',
        family: 'Amiri',
        path: File('assets/fonts/Amiri-Regular.ttf').absolute.path,
        builtin: true,
      ),
    ]);
    ArabicTextService.instance.preferred = 'compat';
    AppPaths.initForTesting(Directory.systemTemp.createTempSync('doc_test'));
  });

  group('RichTextController', () {
    RichTextController make([List<TextRun> runs = const []]) => RichTextController(
      runs: runs,
      styleOf: (s) => TextStyle(fontWeight: s.bold ? FontWeight.bold : null),
    );

    void type(RichTextController c, String s) {
      final sel = c.selection;
      final t = c.text.replaceRange(sel.start, sel.end, s);
      c.value = TextEditingValue(
        text: t,
        selection: TextSelection.collapsed(offset: sel.start + s.length),
      );
    }

    testWidgets('keeps a style per character while typing Arabic', (tester) async {
      final c = make();
      type(c, 'مرحبا ');
      c.apply((s) => s.copyWith(bold: true));
      type(c, 'بالعالم');
      expect(c.plainText, 'مرحبا بالعالم');
      expect(c.runs.length, 2);
      expect(c.runs[1].text, 'بالعالم');
      expect(c.runs[1].style, _bold);
      // Repeated letters: typing "ا" after "ا" keeps the right style.
      c.selection = TextSelection.collapsed(offset: c.text.length);
      c.typingStyle = RunStyle.plain;
      type(c, 'ا');
      expect(c.runs.last.text, 'ا');
      expect(c.runs.last.style, RunStyle.plain);
    });

    testWidgets('styles the selection and reports it', (tester) async {
      final c = make(const [TextRun('Hello world')]);
      c.selection = const TextSelection(baseOffset: 7, extentOffset: 12); // "world"
      expect(c.all((s) => s.bold), isFalse);
      c.apply((s) => s.copyWith(bold: true));
      expect(c.all((s) => s.bold), isTrue);
      expect(c.runs.map((r) => r.text).toList(), ['Hello ', 'world']);
      await tester.pumpWidget(const SizedBox());
      final span = c.buildTextSpan(context: tester.element(find.byType(SizedBox)), withComposing: false);
      expect(span.children!.length, 2); // sentinel+"Hello ", "world"
      expect((span.children![1] as TextSpan).style!.fontWeight, FontWeight.bold);
    });

    testWidgets('sentinel cannot be passed and backspace at start asks to merge', (tester) async {
      await tester.pumpWidget(const SizedBox());
      final c = make(const [TextRun('abc')]);
      var merged = false;
      c.onMergeBackward = () => merged = true;
      c.selection = const TextSelection.collapsed(offset: 0);
      expect(c.selection.baseOffset, 1);
      // Delete the sentinel.
      c.value = const TextEditingValue(text: 'abc', selection: TextSelection.collapsed(offset: 0));
      await tester.pump();
      expect(merged, isTrue);
      expect(c.plainText, 'abc');
    });

    testWidgets('newline is reported with its offset', (tester) async {
      await tester.pumpWidget(const SizedBox());
      final c = make(const [TextRun('abcdef')]);
      int? at;
      c.onNewline = (o) => at = o;
      c.selection = const TextSelection.collapsed(offset: 4);
      type(c, '\n');
      await tester.pump();
      expect(at, 4);
      expect(c.runsIn(1, 4).single.text, 'abc');
      expect(c.runsIn(5, c.text.length).single.text, 'def');
    });

    testWidgets('typing before the sentinel is moved after it', (tester) async {
      final c = make(const [TextRun('b')]);
      c.value = TextEditingValue(
        text: 'a${RichTextController.sentinel}b',
        selection: const TextSelection.collapsed(offset: 1),
      );
      expect(c.text, '${RichTextController.sentinel}ab');
      expect(c.plainText, 'ab');
    });
  });

  test('document model round-trips through maps', () {
    final doc = RichDoc(
      id: 'd',
      title: 'تقرير',
      updated: DateTime(2026),
      setup: PageSetup(pageNumbers: true, rtl: false, numberPosition: NumberPosition.bottomEnd),
      blocks: [
        DocBlock(
          id: 'a',
          type: BlockType.heading1,
          runs: const [TextRun('عنوان', RunStyle(color: Color(0xFF1565C0)))],
        ),
        DocBlock(
          id: 'b',
          type: BlockType.numbered,
          align: BlockAlign.justify,
          dir: TextDir.rtl,
          runs: const [TextRun('x', RunStyle(italic: true, highlight: Color(0x80FFEB3B), size: 14, fontId: 'amiri'))],
        ),
        DocBlock(id: 'c', type: BlockType.image, imagePath: '/x.png', imageWidth: 0.4),
      ],
    );
    final back = RichDoc.fromMap(doc.toMap());
    expect(back.title, 'تقرير');
    expect(back.setup.pageNumbers, isTrue);
    expect(back.setup.rtl, isFalse);
    expect(back.setup.numberPosition, NumberPosition.bottomEnd);
    expect(back.blocks.map((b) => b.type), [BlockType.heading1, BlockType.numbered, BlockType.image]);
    expect(back.blocks[1].runs.single.style, doc.blocks[1].runs.single.style);
    expect(back.blocks[1].align, BlockAlign.justify);
    expect(back.blocks[2].imageWidth, 0.4);
  });

  test('list prefixes number consecutive items with Arabic digits in RTL', () {
    final doc = RichDoc(
      id: 'd',
      title: 't',
      updated: DateTime(2026),
      blocks: [
        DocBlock(id: '1', type: BlockType.numbered, runs: const [TextRun('أول')]),
        DocBlock(id: '2', type: BlockType.numbered, runs: const [TextRun('ثان')]),
        DocBlock(id: '3', runs: const [TextRun('فقرة')]),
        DocBlock(id: '4', type: BlockType.numbered, runs: const [TextRun('first')]),
        DocBlock(id: '5', type: BlockType.bullet, runs: const [TextRun('•')]),
      ],
    );
    expect(DocRenderService.prefixes(doc), ['١.', '٢.', null, '1.', '•']);
  });

  test('renders an A4 PDF with pagination, images and page numbers (fallback)', () async {
    final para = 'هذا نص عربي طويل لاختبار تقسيم الصفحات تلقائياً في منشئ المستندات. ' * 12;
    final png = File('test/assets/sample.png').absolute.path;
    final doc = RichDoc(
      id: 'd',
      title: 'اختبار',
      updated: DateTime(2026),
      setup: PageSetup(pageNumbers: true),
      blocks: [
        DocBlock(id: 'h', type: BlockType.heading1, runs: const [TextRun('تقرير الاختبار')]),
        for (var i = 0; i < 6; i++) DocBlock(id: 'p$i', align: BlockAlign.justify, runs: [TextRun(para)]),
        DocBlock(id: 'img', type: BlockType.image, imagePath: png, imageWidth: 0.5),
        DocBlock(id: 'br', type: BlockType.pageBreak),
        DocBlock(id: 'en', dir: TextDir.ltr, runs: const [TextRun('English paragraph after a page break.')]),
      ],
    );
    DocRenderService.forceFallback = true;
    final bytes = await DocRenderService.render(doc);
    final out = Platform.environment['PDF_TEST_OUT'];
    if (out != null) File('$out/document.pdf').writeAsBytesSync(bytes);
    final pdf = sf.PdfDocument(inputBytes: bytes);
    expect(pdf.pages.count, greaterThanOrEqualTo(3));
    final size = pdf.pages[0].size;
    expect(size.width, closeTo(595.28, 1));
    expect(size.height, closeTo(841.89, 1));
    expect(pdf.documentInformation.title, 'اختبار');
    pdf.dispose();
  });

  test('A4 constants: 595×842 pt, 2480×3508 px at 300 DPI, landscape swaps', () {
    final px = PageSetup.pixelSize(PageSetup.a4);
    expect((px.width, px.height), (2480, 3508));
    expect(PageSetup.a4.width / PageSetup.mm, closeTo(210, 0.01));
    expect(PageSetup.a4.height / PageSetup.mm, closeTo(297, 0.01));
    final s = PageSetup();
    expect(s.marginSide / PageSetup.mm, inInclusiveRange(15, 20));
    s.landscape = true;
    expect(s.pageSize.width, closeTo(841.89, 0.01));
    expect(s.contentWidth, closeTo(841.89 - 2 * s.marginSide, 0.01));
    final back = PageSetup.fromMap(s.toMap());
    expect(back.landscape, isTrue);
    expect(PageSetup.fromMap(PageSetup().toMap()).landscape, isFalse);
  });

  test('landscape document renders landscape pages and keeps signature transparency', () async {
    final dir = Directory.systemTemp.createTempSync('sig');
    // A transparent "signature": opaque stroke on a clear background.
    final sig = img.Image(width: 120, height: 40, numChannels: 4)..clear(img.ColorRgba8(0, 0, 0, 0));
    img.drawLine(sig, x1: 5, y1: 30, x2: 115, y2: 8, color: img.ColorRgba8(10, 30, 120, 255), thickness: 3);
    final sigPath = '${dir.path}/sig.png';
    File(sigPath).writeAsBytesSync(img.encodePng(sig));
    final doc = RichDoc(
      id: 'l',
      title: 'عرضي',
      updated: DateTime(2026),
      setup: PageSetup(landscape: true),
      blocks: [
        DocBlock(id: 'p', runs: const [TextRun('مستند بالعرض مع توقيع')]),
        DocBlock(id: 's', type: BlockType.image, imagePath: sigPath, imageWidth: 0.35, align: BlockAlign.end),
      ],
    );
    DocRenderService.forceFallback = true;
    final bytes = await DocRenderService.render(doc);
    final pdf = sf.PdfDocument(inputBytes: bytes);
    final size = pdf.pages[0].size;
    expect(size.width, closeTo(841.89, 1));
    expect(size.height, closeTo(595.28, 1));
    pdf.dispose();
    // The signature is embedded with an alpha mask (PNG → SMask), not
    // flattened onto a white box.
    expect(latin1.decode(bytes, allowInvalid: true), contains('/SMask'));
  });
}
