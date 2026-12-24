import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:arabic_pdf_editor/core/arabic/arabic_text_service.dart';
import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/office/xlsx_import.dart';
import 'package:arabic_pdf_editor/core/sheet/formula.dart';
import 'package:arabic_pdf_editor/core/sheet/sheet_engine.dart';
import 'package:arabic_pdf_editor/core/sheet/sheet_model.dart';
import 'package:arabic_pdf_editor/core/sheet/sheet_pdf.dart';
import 'package:arabic_pdf_editor/core/sheet/sheet_xlsx.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

AppFont _font(String id, String family, String file) =>
    AppFont(id: id, displayName: family, family: family, path: File('assets/fonts/$file').absolute.path, builtin: true);

/// A sales sheet: header, 60 rows, totals, formats, merge, list, filter.
Workbook sales({int rows = 60, int extraCols = 0}) {
  final s = Sheet(name: 'المبيعات', freezeRow: true);
  final head = [
    'التاريخ',
    'الصنف',
    'الكمية',
    'السعر',
    'الإجمالي',
    'الحالة',
    for (var i = 0; i < extraCols; i++) 'عمود ${i + 1}',
  ];
  for (final (c, h) in head.indexed) {
    s.setRaw(0, c, h);
    s.setStyle(0, c, const CellStyle(bold: true, fill: Color(0xFFE3F2FD), hAlign: HAlign.center, border: true));
  }
  final b = Workbook(id: 'w', title: 'تقرير', updated: DateTime(2026), sheets: [s]);
  for (var r = 1; r <= rows; r++) {
    SheetOps.setInput(b, 0, r, 0, '2026-01-${(r % 28 + 1).toString().padLeft(2, '0')}');
    s.setRaw(r, 1, r.isEven ? 'قلم رصاص' : 'Notebook A5');
    s.setRaw(r, 2, '${r % 7 + 1}');
    s.setRaw(r, 3, SheetOps.numText((r % 5) * 2.5 + 1));
    s.setRaw(r, 4, '=C${r + 1}*D${r + 1}');
    s.setStyle(
      r,
      4,
      const CellStyle(
        format: NumFormat(kind: NumKind.currency, symbol: 'ر.س'),
      ),
    );
    s.setRaw(r, 5, r % 3 == 0 ? 'آجل' : 'مدفوع');
  }
  s.setRaw(rows + 1, 3, 'المجموع');
  s.setRaw(rows + 1, 4, '=SUM(E2:E${rows + 1})');
  s.setRaw(rows + 2, 4, '=SUMIF(F2:F${rows + 1},"مدفوع",E2:E${rows + 1})');
  s.setRaw(rows + 3, 4, '=ROUND(AVERAGE(D2:D${rows + 1}),1)');
  s.setRaw(rows + 4, 1, 'نسبة');
  SheetOps.setInput(b, 0, rows + 4, 2, '12.5%');
  s.colWidths[1] = 110;
  s.rowHeights[rows + 1] = 30;
  s.merges.add(CellRange(rows + 5, 0, rows + 5, 3));
  s.setRaw(rows + 5, 0, 'ملاحظة: تقرير تجريبي لاختبار التصدير');
  s.setStyle(rows + 5, 0, const CellStyle(wrap: true, italic: true));
  s.validations.add(DataValidation(CellRange(1, 5, rows, 5), ['مدفوع', 'آجل']));
  s.filterOn = true;
  return b;
}

void main() {
  setUpAll(() {
    FontManager.instance.debugSetFonts([
      _font(FontManager.defaultFontId, 'NotoNaskhArabic', 'NotoNaskhArabic-Regular.ttf'),
      _font('amiri', 'Amiri', 'Amiri-Regular.ttf'),
    ]);
    ArabicTextService.instance.preferred = 'compat';
    AppPaths.initForTesting(Directory.systemTemp.createTempSync('sheet_files'));
  });

  Map<String, String> unzip(List<int> bytes) => {
    for (final f in ZipDecoder().decodeBytes(bytes))
      if (f.isFile) f.name: utf8.decode(f.content as List<int>, allowMalformed: true),
  };

  group('xlsx', () {
    test('writes formulas with values, styles, formats, merges, panes, lists and print setup', () {
      final b = sales();
      final files = unzip(SheetXlsx.export(b));
      final sheet = files['xl/worksheets/sheet1.xml']!;
      expect(sheet, contains('<f>C2*D2</f><v>'));
      expect(sheet, contains('<f>SUMIF(F2:F61,&quot;مدفوع&quot;,E2:E61)</f>'));
      expect(sheet, contains('rightToLeft="1"'));
      expect(sheet, contains('<pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/>'));
      expect(sheet, contains('<mergeCell ref="A66:D66"/>'));
      expect(sheet, contains('<dataValidation type="list"'));
      expect(sheet, contains('<formula1>"مدفوع,آجل"</formula1>'));
      expect(sheet, contains('<autoFilter ref="A1:F66"/>'));
      expect(sheet, contains('fitToWidth="1" fitToHeight="0"'));
      expect(sheet, contains('<pageSetUpPr fitToPage="1"/>'));
      expect(sheet, contains('customHeight="1"'));
      expect(files['xl/workbook.xml'], contains(r'_xlnm.Print_Titles'));
      expect(files['xl/workbook.xml'], contains(r'المبيعات!$1:$1'));
      final styles = files['xl/styles.xml']!;
      expect(styles, contains('formatCode="#,##0.00 &quot;ر.س&quot;"'));
      expect(styles, contains('formatCode="yyyy-mm-dd"'));
      expect(styles, contains('formatCode="0.0%"'));
      expect(styles, contains('<fgColor rgb="FFE3F2FD"/>'));
      expect(files['xl/sharedStrings.xml'], contains('قلم رصاص'));
    });

    test('reads back everything it writes', () {
      final b = sales();
      final back = SheetXlsx.read(SheetXlsx.export(b), id: 'x', title: 't');
      final s = back.sheets.single, o = b.sheets.single;
      expect(s.name, 'المبيعات');
      expect((s.rtl, s.freezeRow, s.filterOn, s.print.fitWidth, s.print.repeatHeader), (true, true, true, true, true));
      for (var r = 0; r <= o.lastRow; r++) {
        for (var c = 0; c <= o.lastCol; c++) {
          expect(s.raw(r, c), o.raw(r, c), reason: CellRef(r, c).a1);
          expect(s.style(r, c), o.style(r, c), reason: 'style ${CellRef(r, c).a1}');
        }
      }
      expect(s.colWidths[1], closeTo(110, 0.6));
      expect(s.rowHeights[61], 30);
      expect(s.merges.single, CellRange(65, 0, 65, 3));
      expect(s.validations.single.options, ['مدفوع', 'آجل']);
      final calc = Calc(back);
      expect(calc.display(0, 61, 4), Calc(b).display(0, 61, 4));
      expect(calc.display(0, 1, 0), '2026-01-02');
    });

    test('the existing studio importer reads our files too', () {
      final sheets = XlsxImporter().parse(SheetXlsx.export(sales(rows: 3)));
      expect(sheets.single.rows.first.take(3), ['التاريخ', 'الصنف', 'الكمية']);
      expect(sheets.single.rows[1][0], '2026-01-02');
      expect(sheets.single.rtl, isTrue);
    });

    test('shared formulas, list ranges and number formats from other apps', () {
      expect(SheetXlsx.parseFormat('#,##0.00'), const NumFormat(kind: NumKind.number));
      expect(SheetXlsx.parseFormat('0%'), const NumFormat(kind: NumKind.percent, decimals: 0));
      expect(SheetXlsx.parseFormat(r'[$€-x-euro2] #,##0.00'), const NumFormat(kind: NumKind.currency, symbol: '€'));
      expect(SheetXlsx.parseFormat(r'"$"#,##0'), const NumFormat(kind: NumKind.currency, symbol: r'$', decimals: 0));
      expect(SheetXlsx.parseFormat('dd/mm/yyyy').kind, NumKind.date);
      expect(SheetXlsx.parseFormat('h:mm AM/PM'), const NumFormat(kind: NumKind.time, pattern: 'h:mm AM/PM'));
      expect(SheetXlsx.parseFormat('yyyy-mm-dd'), const NumFormat(kind: NumKind.date));
      expect(SheetXlsx.parseFormat('yyyy-mm-dd hh:mm').kind, NumKind.dateTime);
      expect(SheetXlsx.parseFormat('@').kind, NumKind.text);
      // A hand-made file: shared formula and a list from a range.
      const ws =
          '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>'
          '<row r="1"><c r="A1"><v>1</v></c><c r="B1"><f t="shared" ref="B1:B3" si="0">A1*10</f><v>10</v></c><c r="D1" t="inlineStr"><is><t>نعم</t></is></c></row>'
          '<row r="2"><c r="A2"><v>2</v></c><c r="B2"><f t="shared" si="0"/><v>20</v></c><c r="D2" t="inlineStr"><is><t>لا</t></is></c></row>'
          '<row r="3"><c r="A3"><v>3</v></c><c r="B3"><f t="shared" si="0"/><v>30</v></c><c r="C3" t="inlineStr"><is><t>0012</t></is></c></row>'
          '</sheetData><dataValidations count="1"><dataValidation type="list" sqref="C1:C3"><formula1>\$D\$1:\$D\$2</formula1></dataValidation></dataValidations></worksheet>';
      final a = Archive()
        ..add(
          ArchiveFile.bytes(
            'xl/workbook.xml',
            utf8.encode(
              '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="S" sheetId="1" r:id="rId1"/></sheets></workbook>',
            ),
          ),
        )
        ..add(
          ArchiveFile.bytes(
            'xl/_rels/workbook.xml.rels',
            utf8.encode(
              '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="x" Target="worksheets/sheet1.xml"/></Relationships>',
            ),
          ),
        )
        ..add(ArchiveFile.bytes('xl/worksheets/sheet1.xml', utf8.encode(ws)));
      final b = SheetXlsx.read(Uint8List.fromList(ZipEncoder().encode(a)), id: 'h', title: 'h');
      final s = b.sheets.single;
      expect([s.raw(0, 1), s.raw(1, 1), s.raw(2, 1)], ['=A1*10', '=A2*10', '=A3*10']);
      expect(Calc(b).valueAt(0, 2, 1), 30.0);
      expect(s.raw(2, 2), "'0012");
      expect(Calc(b).display(0, 2, 2), '0012');
      expect(s.validations.single.options, ['نعم', 'لا']);
      expect(s.rtl, isFalse);
    });

    test('formulas typed with Arabic separators are saved the way Excel reads them', () {
      expect(Formula.toExcel('SUM(A1:A3؛٥)+IF(B1>1،"أ؛ب"،0)'), 'SUM(A1:A3,5)+IF(B1>1,"أ؛ب",0)');
    });
  });

  group('pdf', () {
    test('fits wide sheets to the page width and repeats the header row', () async {
      final b = sales(rows: 80, extraCols: 6);
      final calc = Calc(b);
      final lay = SheetPdf.layout(b, 0, calc);
      expect(lay.scale, lessThan(1));
      expect(lay.pages.length, greaterThan(1));
      expect(lay.pages.every((p) => p.header && p.cols.length == 12), isTrue);
      // Without fitting, the columns are split into bands.
      b.sheets[0].print.fitWidth = false;
      final bands = SheetPdf.layout(b, 0, calc);
      expect(bands.scale, 1);
      expect(bands.pages.map((p) => p.cols.first).toSet().length, greaterThan(1));
      b.sheets[0].print
        ..fitWidth = true
        ..landscape = true;
      final wide = SheetPdf.layout(b, 0, calc);
      expect(wide.size.width, greaterThan(wide.size.height));
      expect(wide.scale, greaterThan(lay.scale));

      b.sheets[0].print.landscape = false;
      final bytes = await SheetPdf.render(b, calc: calc);
      final pdf = sf.PdfDocument(inputBytes: bytes);
      try {
        expect(pdf.pages.count, lay.pages.length);
        final ex = sf.PdfTextExtractor(pdf);
        for (var i = 0; i < pdf.pages.count; i++) {
          final t = ex.extractText(startPageIndex: i, endPageIndex: i);
          expect(t, contains('Notebook A5'), reason: 'page ${i + 1}');
          // The compat engine used here keeps right-to-left lines in visual
          // order, so "1 / 2" can read "2 / 1".
          final n = pdf.pages.count;
          expect(t.contains('${i + 1} / $n') || t.contains('$n / ${i + 1}'), isTrue, reason: 'page number ${i + 1}');
        }
        // The first page's size is A4 portrait.
        expect(pdf.pages[0].size.width, closeTo(595.3, 1));
      } finally {
        pdf.dispose();
      }
    });

    test('filtered rows are left out of the PDF', () async {
      final b = sales(rows: 12);
      final s = b.sheets[0]..filters[5] = {'آجل'};
      final calc = Calc(b);
      final lay = SheetPdf.layout(b, 0, calc);
      final printed = lay.pages.expand((p) => p.rows).toSet();
      expect(printed.contains(3), isFalse); // row 3 is "آجل"
      expect(printed.contains(1), isTrue);
      expect(SheetOps.hiddenRows(s, calc, 0), {3, 6, 9, 12});
      final bytes = await SheetPdf.render(b, calc: calc);
      expect(sf.PdfDocument(inputBytes: bytes).pages.count, 1);
    });
  });
}
