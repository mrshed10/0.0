import 'dart:io';
import 'dart:ui';

import 'package:arabic_pdf_editor/core/arabic/arabic_text_service.dart';
import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/pdf/overlay_items.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_input.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_stamp_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// Exercises the Syncfusion side of every stamping tool with the portable
/// (compat) Arabic engine. Set `PDF_TEST_OUT=<dir>` to keep the PDFs.
void main() {
  late Directory tmp;
  late String source;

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
    tmp = Directory.systemTemp.createTempSync('stamp_test');
    final doc = sf.PdfDocument();
    for (var i = 0; i < 3; i++) {
      doc.pages.add().graphics.drawString(
            'Page ${i + 1}',
            sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 20),
            bounds: const Rect.fromLTWH(40, 40, 300, 40),
          );
    }
    source = '${tmp.path}/source.pdf';
    File(source).writeAsBytesSync(doc.saveSync());
    doc.dispose();
  });

  tearDownAll(() => tmp.deleteSync(recursive: true));

  void keep(String name, List<int> bytes) {
    final dir = Platform.environment['PDF_TEST_OUT'];
    if (dir != null) File('$dir/$name').writeAsBytesSync(bytes);
  }

  int pageCount(List<int> bytes) {
    final d = sf.PdfDocument(inputBytes: bytes);
    final n = d.pages.count;
    d.dispose();
    return n;
  }

  bool embedsFont(List<int> bytes) => String.fromCharCodes(bytes).contains('FontFile2');

  test('page numbers with Arabic pattern embed the font', () async {
    final out = await PdfStampService.addPageNumbers(
      PdfInput(source),
      const PageNumberOptions(pattern: 'صفحة {n} من {total}', arabicDigits: true),
    );
    keep('page_numbers.pdf', out);
    expect(pageCount(out), 3);
    expect(embedsFont(out), isTrue);
  });

  test('text watermark, tiled and rotated', () async {
    final out = await PdfStampService.addWatermark(
      PdfInput(source),
      const WatermarkOptions(text: 'سري للغاية', position: StampPosition.tiled, fontSize: 28),
    );
    keep('watermark.pdf', out);
    expect(pageCount(out), 3);
    expect(embedsFont(out), isTrue);
  });

  test('editor overlays are flattened', () async {
    final out = await PdfStampService.applyOverlays(PdfInput(source), [
      TextItem(
        id: 't',
        page: 1,
        position: const Offset(60, 120),
        width: 300,
        text: 'نصٌّ عربيٌّ مع English و 123',
        fontId: FontManager.defaultFontId,
        fontSize: 18,
        bold: true,
      ),
      MarkupItem(
        id: 'h',
        page: 1,
        kind: MarkupKind.highlight,
        rect: const Rect.fromLTWH(38, 40, 120, 26),
        color: const Color(0x66FFEB3B),
      ),
      MarkupItem(
        id: 'u',
        page: 2,
        kind: MarkupKind.underline,
        rect: const Rect.fromLTWH(38, 40, 120, 26),
        color: const Color(0xFFD32F2F),
      ),
      InkItem(
        id: 'i',
        page: 2,
        points: const [Offset(50, 200), Offset(120, 260), Offset(200, 210)],
        color: const Color(0xFF1565C0),
        width: 3,
      ),
      NoteItem(id: 'n', page: 3, position: const Offset(100, 100), text: 'ملاحظة مهمة'),
    ]);
    keep('overlays.pdf', out);
    final d = sf.PdfDocument(inputBytes: out);
    expect(d.pages.count, 3);
    expect(d.pages[2].annotations.count, 1);
    d.dispose();
    expect(embedsFont(out), isTrue);
  });

  test('protect, compress and images to PDF', () async {
    final protectedBytes = PdfStampService.protect(PdfInput(source), 'secret');
    final p = '${tmp.path}/protected.pdf';
    File(p).writeAsBytesSync(protectedBytes);
    expect(() => sf.PdfDocument(inputBytes: protectedBytes), throwsA(anything));
    final reopened = sf.PdfDocument(inputBytes: protectedBytes, password: 'secret');
    expect(reopened.pages.count, 3);
    reopened.dispose();

    final compressed = PdfStampService.compressLossless(PdfInput(source));
    expect(pageCount(compressed), 3);

    final png = File('test/assets/sample.png');
    if (png.existsSync()) {
      final pdf = await PdfStampService.imagesToPdf([png.readAsBytesSync()]);
      expect(pageCount(pdf), 1);
    }
  });
}
