import 'dart:io';

import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/office/text_export.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_input.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_render_service.dart';
import 'package:arabic_pdf_editor/core/sheet/sheet_engine.dart';
import 'package:arabic_pdf_editor/core/sheet/sheet_model.dart';
import 'package:arabic_pdf_editor/core/sheet/sheet_pdf.dart';
import 'package:arabic_pdf_editor/core/sheet/sheet_xlsx.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/hive_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// On-device check of V4 phase 3 with the native renderer: a wide Arabic
/// sheet scaled to the page width, its header row on every page as real
/// (copyable) text, formulas and formats, and the XLSX round trip.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory out;

  setUpAll(() async {
    await AppPaths.init();
    await HiveStore.init();
    await FontManager.instance.init();
    out = Directory(p.join(AppPaths.instance.documents.path, 'selftest'))..createSync(recursive: true);
  });

  Workbook book() {
    final s = Sheet(name: 'المبيعات', freezeRow: true);
    const head = ['التاريخ', 'الصنف', 'الكمية', 'السعر', 'الإجمالي', 'الحالة', 'المندوب', 'المدينة', 'Notes', 'الخصم'];
    for (final (c, h) in head.indexed) {
      s.setRaw(0, c, h);
      s.setStyle(0, c, const CellStyle(bold: true, fill: Color(0xFFE3F2FD), hAlign: HAlign.center, border: true));
      s.colWidths[c] = 90;
    }
    final b = Workbook(id: 'dev', title: 'تقرير المبيعات', updated: DateTime(2026), sheets: [s]);
    for (var r = 1; r <= 90; r++) {
      SheetOps.setInput(b, 0, r, 0, '2026-02-${(r % 28 + 1).toString().padLeft(2, '0')}');
      s.setRaw(r, 1, r.isEven ? 'دفتر ملاحظات' : 'Pen Blue');
      s.setRaw(r, 2, '${r % 9 + 1}');
      s.setRaw(r, 3, SheetOps.numText((r % 4) * 3.25 + 2));
      s.setRaw(r, 4, '=C${r + 1}*D${r + 1}');
      s.setStyle(
        r,
        4,
        const CellStyle(
          format: NumFormat(kind: NumKind.currency, symbol: 'ر.س'),
        ),
      );
      s.setRaw(r, 5, r % 3 == 0 ? 'آجل' : 'مدفوع');
      s.setRaw(r, 6, 'مندوب ${r % 5 + 1}');
      s.setRaw(r, 7, r.isOdd ? 'صنعاء' : 'عدن');
      s.setRaw(r, 8, r % 10 == 0 ? 'Long note that wraps inside its cell for the device check' : '');
      if (r % 10 == 0) s.setStyle(r, 8, const CellStyle(wrap: true));
      SheetOps.setInput(b, 0, r, 9, '${r % 4 * 5}%');
    }
    s.setRaw(91, 3, 'المجموع');
    s.setRaw(91, 4, '=SUM(E2:E91)');
    s.setRaw(92, 3, 'المدفوع');
    s.setRaw(92, 4, '=SUMIF(F2:F91,"مدفوع",E2:E91)');
    s.setRaw(93, 3, 'المتوسط');
    s.setRaw(93, 4, '=ROUND(AVERAGE(E2:E91),2)');
    s.merges.add(CellRange(94, 0, 94, 4));
    s.setRaw(94, 0, 'تقرير تجريبي للتحقق من التصدير على الجهاز');
    return b;
  }

  testWidgets('native sheet PDF: scale to fit and the header on every page', (tester) async {
    final b = book();
    final calc = Calc(b);
    final lay = SheetPdf.layout(b, 0, calc);
    debugPrint('QA sheet layout pages=${lay.pages.length} scale=${lay.scale.toStringAsFixed(3)}');
    expect(lay.scale, lessThan(1));
    expect(lay.pages.length, greaterThanOrEqualTo(2));

    final bytes = await SheetPdf.render(b, calc: calc, arabicNames: true);
    final path = p.join(out.path, 'sheet_mode.pdf');
    File(path).writeAsBytesSync(bytes);
    final pdf = sf.PdfDocument(inputBytes: bytes);
    try {
      expect(pdf.pages.count, lay.pages.length);
      // Every column fits across the page.
      expect(pdf.pages[0].size.width, closeTo(595.3, 1));
    } finally {
      pdf.dispose();
    }
    // The text layer reads as logical Arabic, header row on each page.
    final pages = await TextExport.extract(PdfInput(path));
    expect(pages.length, lay.pages.length);
    for (final (i, t) in pages.indexed) {
      debugPrint('QA sheet page ${i + 1}: ${t.replaceAll('\n', ' | ').substring(0, t.length.clamp(0, 160))}');
      expect(t, contains('الإجمالي'), reason: 'header on page ${i + 1}');
      expect(t, contains('المدينة'), reason: 'last header column on page ${i + 1}');
    }
    final all = pages.join('\n');
    final total = calc.display(0, 91, 4);
    debugPrint('QA sheet total $total');
    expect(all, contains('ر.س'));
    expect(all, contains('صنعاء'));
    expect(all, contains('Pen Blue'));

    // XLSX round trip keeps formulas and their values.
    final again = SheetXlsx.read(
      SheetXlsx.export(b, calc: calc),
      id: 'x',
      title: 'x',
    );
    expect(again.sheets.single.raw(91, 4), '=SUM(E2:E91)');
    expect(Calc(again).display(0, 91, 4), total);

    final pngs = await PdfRenderService.exportImages(
      PdfInput(path),
      pages: [1, 2],
      format: ExportImageFormat.png,
      dpi: 110,
    );
    debugPrint('QA sheet pngs ${pngs.map((f) => f.path).join(',')}');
    if (const bool.fromEnvironment('HOLD')) await Future<void>.delayed(const Duration(seconds: 90));
  });
}
