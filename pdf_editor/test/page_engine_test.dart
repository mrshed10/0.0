import 'dart:io';
import 'dart:typed_data';

import 'package:arabic_pdf_editor/core/arabic/arabic_text_service.dart';
import 'package:arabic_pdf_editor/core/arabic/text_spec.dart';
import 'package:arabic_pdf_editor/core/document/doc_model.dart';
import 'package:arabic_pdf_editor/core/document/doc_render_service.dart';
import 'package:arabic_pdf_editor/core/document/page_decor.dart';
import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_input.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_render_service.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

AppFont _font(String id, String family, String file) =>
    AppFont(id: id, displayName: family, family: family, path: File('assets/fonts/$file').absolute.path, builtin: true);

RichDoc _doc(PageSetup setup, List<DocBlock> blocks) =>
    RichDoc(id: 'd', title: 'صفحات', updated: DateTime(2026), setup: setup, blocks: blocks);

String _text(Uint8List bytes, int page) {
  final pdf = sf.PdfDocument(inputBytes: bytes);
  try {
    return sf.PdfTextExtractor(pdf).extractText(startPageIndex: page, endPageIndex: page);
  } finally {
    pdf.dispose();
  }
}

int _pages(Uint8List bytes) {
  final pdf = sf.PdfDocument(inputBytes: bytes);
  try {
    return pdf.pages.count;
  } finally {
    pdf.dispose();
  }
}

void main() {
  setUpAll(() {
    FontManager.instance.debugSetFonts([
      _font(FontManager.defaultFontId, 'NotoNaskhArabic', 'NotoNaskhArabic-Regular.ttf'),
      _font('amiri', 'Amiri', 'Amiri-Regular.ttf'),
    ]);
    ArabicTextService.instance.preferred = 'compat';
    AppPaths.initForTesting(Directory.systemTemp.createTempSync('page_engine'));
    DocRenderService.forceFallback = true;
  });

  group('paper sizes', () {
    test('registry covers every family with unique ids and standard sizes', () {
      final ids = PageSizePreset.all.map((p) => p.id).toList();
      expect(ids.toSet().length, ids.length);
      for (final id in [
        ...['a0', 'a1', 'a2', 'a3', 'a4', 'a5', 'a6'],
        ...['b0', 'b1', 'b2', 'b3', 'b4', 'b5', 'b6'],
        ...['c3', 'c4', 'c5', 'c6', 'dl'],
        ...['letter', 'legal', 'statement', 'executive', 'tabloid'],
        ...['3r', '4r', '5r', '8r', 'card'],
        ...['arch_a', 'arch_b', 'arch_c', 'arch_d', 'arch_e'],
      ]) {
        expect(PageSizePreset.byId(id), isNotNull, reason: id);
      }
      Size pt(String id) => PageSizePreset.byId(id)!.points;
      expect(pt('a4').width, closeTo(595.28, 0.01));
      expect(pt('a4').height, closeTo(841.89, 0.01));
      expect(pt('letter'), const Size(612, 792));
      expect(pt('legal'), const Size(612, 1008));
      expect(pt('tabloid'), const Size(792, 1224));
      expect(pt('4r'), const Size(288, 432));
      expect(pt('arch_e'), const Size(2592, 3456));
      expect(pt('b5').width, closeTo(498.9, 0.1));
      expect(pt('dl').height, closeTo(623.6, 0.1));
      for (final p in PageSizePreset.all) {
        expect(p.widthMm, lessThanOrEqualTo(p.heightMm), reason: '${p.id} is stored portrait');
      }
    });

    test('orientation, business cards and custom sizes', () {
      final s = PageSetup();
      expect(s.pageSize.width, closeTo(595.28, 0.01));
      s.landscape = true;
      expect(s.pageSize.width, closeTo(841.89, 0.01));

      s.selectSize('card');
      expect(s.landscape, isTrue);
      expect(s.pageSize.width, closeTo(85 * PageSetup.mm, 0.01));
      expect(s.pageSize.height, closeTo(55 * PageSetup.mm, 0.01));
      // 20 mm margins do not fit a 55 mm card: they shrink to a quarter.
      expect(s.marginTop, lessThanOrEqualTo(55 * PageSetup.mm * 0.25 + 0.01));
      expect(s.contentWidth, greaterThan(0));

      s.selectSize('letter');
      expect(s.landscape, isFalse);
      expect(s.unit, PageUnit.inch);

      s
        ..sizeId = PageSizePreset.customId
        ..customWidthMm = 100
        ..customHeightMm = 5000
        ..landscape = false;
      expect(s.pageSize.height, closeTo(PageSizePreset.customMaxMm * PageSetup.mm, 0.01));
      s.customHeightMm = 150;
      expect(s.pageSize, Size(100 * PageSetup.mm, 150 * PageSetup.mm));
      s.landscape = true;
      expect(s.pageSize, Size(150 * PageSetup.mm, 100 * PageSetup.mm));
    });

    test('units convert and format', () {
      expect(PageUnit.mm.format(210), '210');
      expect(PageUnit.cm.format(210), '21');
      expect(PageUnit.cm.format(215.9), '21.6');
      expect(PageUnit.inch.format(215.9), '8.5');
      expect(PageUnit.inch.toMm(11), closeTo(279.4, 1e-9));
      expect(PageUnit.cm.toMm(2.5), 25);
    });

    test('all page settings round-trip; old documents stay A4', () {
      final s = PageSetup(
        sizeId: PageSizePreset.customId,
        customWidthMm: 120,
        customHeightMm: 180,
        unit: PageUnit.cm,
        pageColor: const Color(0xFFFFF8E1),
        borderStyle: PageBorderStyle.double,
        borderColor: const Color(0xFF1565C0),
        borderWidth: 2,
        borderInsetMm: 8,
        watermark: 'سري',
        watermarkOpacity: 0.3,
        watermarkAngle: -30,
        header: 'تقرير {page}',
        headerAlign: BlockAlign.end,
        footer: 'Footer',
        footerAlign: BlockAlign.center,
        pageNumbers: true,
        numberFormat: PageNumberFormat.pageOfTotal,
        numberPosition: NumberPosition.topStart,
        skipFirstPage: true,
      );
      final back = PageSetup.fromMap(s.toMap());
      expect(back.toMap(), s.toMap());
      expect(back.pageSize, s.pageSize);
      expect(back.pageColor, const Color(0xFFFFF8E1));
      expect(back.borderStyle, PageBorderStyle.double);
      expect(back.watermark, 'سري');
      expect(back.numberPosition, NumberPosition.topStart);

      final legacy = PageSetup.fromMap({'mt': 40.0, 'mb': 40.0, 'ms': 40.0, 'land': true});
      expect(legacy.sizeId, 'a4');
      expect(legacy.pageSize.width, closeTo(841.89, 0.01));
      expect(legacy.hasBorder || legacy.hasWatermark || legacy.pageColor != null, isFalse);
    });

    test('big posters export with a DPI that fits phone memory', () {
      expect(PageSetup.exportDpiFor(PageSizePreset.a4.points), 300);
      final dpi = PageSetup.exportDpiFor(PageSizePreset.byId('a0')!.points);
      final px = PageSetup.pixelSize(PageSizePreset.byId('a0')!.points, dpi);
      expect(dpi, lessThan(300));
      expect(px.height, lessThanOrEqualTo(7016));
    });
  });

  group('header, footer and numbers', () {
    test('slots follow the document direction and merge with the number', () {
      final s = PageSetup(header: 'التقرير السنوي', headerAlign: BlockAlign.start, footer: 'سري', pageNumbers: true);
      var slots = PageDecor.slots(s);
      expect(slots.length, 3);
      expect(slots[0].top, isTrue);
      expect(slots[0].side, SlotSide.right); // start = right in Arabic
      expect(slots[1].side, SlotSide.right);
      expect(slots[2].text, '{page}');
      expect(slots[2].side, SlotSide.center);

      s.footerAlign = BlockAlign.center;
      slots = PageDecor.slots(s);
      expect(slots.length, 2);
      expect(slots[1].text, 'سري  ·  {page}');

      s
        ..rtl = false
        ..numberFormat = PageNumberFormat.pageOfTotal
        ..footer = '';
      final number = PageDecor.slots(s).last;
      expect(number.forPage(3, 10), 'Page 3 of 10');
      expect(number.needsTotal, isTrue);
      s.rtl = true;
      expect(PageDecor.slots(s).last.forPage(3, 10, arabicDigits: true), 'صفحة ٣ من ١٠');
    });

    test('header and footer stay clear of a page border', () {
      final s = PageSetup();
      expect(PageDecor.bandCenter(s, true), closeTo(s.marginTop / 2, 0.01));
      s
        ..borderStyle = PageBorderStyle.double
        ..borderInsetMm = 10
        ..borderWidth = 1;
      final inner = 10 * PageSetup.mm + 0.5 + 2.5;
      final top = PageDecor.bandCenter(s, true);
      expect(top, closeTo((inner + s.marginTop) / 2, 0.01));
      expect(top - PageDecor.size(s) * 0.6, greaterThan(inner));
      expect(s.pageSize.height - PageDecor.bandCenter(s, false), closeTo(top, 0.01));
      // A border inside the text area does not move them.
      s.borderInsetMm = 30;
      expect(PageDecor.bandCenter(s, true), closeTo(s.marginTop / 2, 0.01));
    });

    test('rendered pages carry header, footer and "page of pages"', () async {
      final para = 'Automatic pagination keeps flowing text onto the next page when the safe area is full. ' * 14;
      final doc = _doc(
        PageSetup(
          rtl: false,
          header: 'Annual report',
          footer: 'Page {page} / {pages}',
          footerAlign: BlockAlign.center,
          skipFirstPage: true,
        ),
        [
          for (var i = 0; i < 6; i++) DocBlock(id: 'p$i', dir: TextDir.ltr, runs: [TextRun(para)]),
        ],
      );
      final bytes = await DocRenderService.render(doc);
      final n = _pages(bytes);
      expect(n, greaterThanOrEqualTo(2));
      expect(_text(bytes, 0), isNot(contains('Annual report')));
      for (var i = 1; i < n; i++) {
        final t = _text(bytes, i);
        expect(t, contains('Annual report'));
        expect(t, contains('Page ${i + 1} / $n'));
      }
    });
  });

  group('auto-pagination', () {
    test('long text flows onto more pages with bigger type, more spacing or smaller paper', () async {
      final para = 'هذا نص عربي طويل يتدفق تلقائياً على صفحات متتالية عند امتلاء المساحة الآمنة. ' * 10;
      List<DocBlock> blocks() => [
        for (var i = 0; i < 8; i++) DocBlock(id: 'p$i', runs: [TextRun(para)]),
      ];
      final base = await DocRenderService.pageCount(_doc(PageSetup(), blocks()));
      final bigger = await DocRenderService.pageCount(_doc(PageSetup(fontSize: 18), blocks()));
      final spaced = await DocRenderService.pageCount(_doc(PageSetup(lineHeight: 2.2), blocks()));
      final a5 = await DocRenderService.pageCount(_doc(PageSetup(sizeId: 'a5'), blocks()));
      final a3 = await DocRenderService.pageCount(_doc(PageSetup(sizeId: 'a3'), blocks()));
      expect(base, greaterThanOrEqualTo(2));
      expect(bigger, greaterThan(base));
      // The host fallback (Syncfusion) ignores line spacing while paginating;
      // the Android renderer honours it (see integration_test/page_engine_device_test.dart).
      expect(spaced, greaterThanOrEqualTo(base));
      expect(a5, greaterThan(base));
      expect(a3, lessThanOrEqualTo(base));
      // The live count matches the exported PDF.
      expect(_pages(await DocRenderService.render(_doc(PageSetup(), blocks()))), base);
    });

    test('manual page breaks start new pages; leading breaks add none', () async {
      final doc = _doc(PageSetup(), [
        DocBlock(id: 'b0', type: BlockType.pageBreak),
        DocBlock(id: 'a', runs: const [TextRun('الصفحة الأولى')]),
        DocBlock(id: 'b1', type: BlockType.pageBreak),
        DocBlock(id: 'b', runs: const [TextRun('الصفحة الثانية')]),
        DocBlock(id: 'b2', type: BlockType.pageBreak),
        DocBlock(id: 'b3', type: BlockType.pageBreak),
        DocBlock(id: 'c', runs: const [TextRun('الصفحة الثالثة')]),
      ]);
      expect(await DocRenderService.pageCount(doc), 3);
    });

    test('every paper size renders at its exact size', () async {
      for (final id in ['a6', 'b4', 'c5', 'dl', 'legal', 'statement', 'executive', '5r', 'card', 'arch_b']) {
        final s = PageSetup()..selectSize(id);
        final bytes = await DocRenderService.render(
          _doc(s, [
            DocBlock(id: 'p', runs: const [TextRun('مقاس الورق')]),
          ]),
        );
        final pdf = sf.PdfDocument(inputBytes: bytes);
        final size = pdf.pages[0].size;
        pdf.dispose();
        expect(size.width, closeTo(s.pageSize.width, 1), reason: id);
        expect(size.height, closeTo(s.pageSize.height, 1), reason: id);
      }
    });
  });

  test('paper color, border and watermark sit under the text', () async {
    final doc = _doc(
      PageSetup(
        sizeId: 'a6',
        pageColor: const Color(0xFFFFF59D),
        borderStyle: PageBorderStyle.single,
        borderColor: const Color(0xFFD32F2F),
        borderWidth: 3,
        borderInsetMm: 5,
        watermark: 'سري للغاية',
      ),
      [
        DocBlock(id: 'p', runs: const [TextRun('نص فوق الخلفية')]),
      ],
    );
    final bytes = await DocRenderService.render(doc);
    expect(_pages(bytes), 1);
    final path = '${AppPaths.instance.work.path}/decor.pdf';
    File(path).writeAsBytesSync(bytes);
    final files = await PdfRenderService.exportImages(
      PdfInput(path),
      pages: const [1],
      format: ExportImageFormat.png,
      exactPixels: PageSetup.pixelSize(doc.setup.pageSize, 72),
    );
    final png = img.decodePng(files.single.readAsBytesSync())!;
    // Paper color near a corner, inside the border.
    final paper = png.getPixel(png.width - 30, png.height ~/ 2 + 40);
    expect(paper.r, closeTo(0xFF, 6));
    expect(paper.g, closeTo(0xF5, 6));
    expect(paper.b, closeTo(0x9D, 8));
    // The border line, 5 mm from the left edge.
    final inset = (5 * 72 / 25.4).round();
    final line = png.getPixel(inset, png.height ~/ 2);
    expect(line.r, greaterThan(150));
    expect(line.g, lessThan(120));
    // Outside the border it is still the paper color.
    final edge = png.getPixel(2, png.height ~/ 2);
    expect(edge.b, closeTo(0x9D, 10));
  });
}
