import 'dart:convert';

import 'package:arabic_pdf_editor/core/sheet/formula.dart';
import 'package:arabic_pdf_editor/core/sheet/sheet_engine.dart';
import 'package:arabic_pdf_editor/core/sheet/sheet_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Workbook book(List<List<String>> rows, {String name = 'بيانات'}) {
  final s = Sheet(name: name);
  for (final (r, row) in rows.indexed) {
    for (final (c, v) in row.indexed) {
      if (v.isNotEmpty) s.setRaw(r, c, v);
    }
  }
  return Workbook(id: 'b', title: 't', updated: DateTime(2026), sheets: [s]);
}

void main() {
  group('formulas', () {
    final b = book([
      ['الصنف', 'الكمية', 'السعر', 'الحالة'],
      ['قلم', '3', '2.5', 'مدفوع'],
      ['دفتر', '5', '4', 'آجل'],
      ['ممحاة', '', '1.25', 'مدفوع'],
      ['حقيبة', '1', 'نص', 'مدفوع'],
    ]);
    final calc = Calc(b);
    Object? f(String formula) => Formula.evaluate(formula, calc, 0);

    test('the eight required functions', () {
      expect(f('SUM(B2:B5)'), 9.0);
      expect(f('AVERAGE(B2:B5)'), 3.0); // empty and text are skipped
      expect(f('COUNT(B2:C5)'), 6.0);
      expect(f('MIN(C2:C5)'), 1.25);
      expect(f('MAX(C2:C5)'), 4.0);
      expect(f('IF(B2>2,"كثير","قليل")'), 'كثير');
      expect(f('IF(B4>2,"كثير","قليل")'), 'قليل');
      expect(f('ROUND(2.675,2)'), 2.68);
      expect(f('ROUND(-1234.5,-2)'), -1200.0);
      expect(f('ROUND(2.5,0)'), 3.0);
      expect(f('SUMIF(D2:D5,"مدفوع",B2:B5)'), 4.0);
      expect(f('SUMIF(B2:B5,">2")'), 8.0);
      expect(f('SUMIF(A2:A5,"د*",C2:C5)'), 4.0);
      expect(f('SUMIF(D2:D5,"<>مدفوع",C2:C5)'), 4.0);
    });

    test('operators, precedence, text, errors', () {
      expect(f('1+2*3^2'), 19.0);
      expect(f('-2^2'), 4.0);
      expect(f('(1+2)*3'), 9.0);
      expect(f('50%*B3'), 2.5);
      expect(f('A2&" × "&B2'), 'قلم × 3');
      expect(f('B2=3'), true);
      expect(f('A2<>"قلم"'), false);
      expect(f('"abc"<"ABD"'), true);
      expect(f('1/0'), FormulaError.div0);
      expect(f('C5*2'), FormulaError.value);
      expect(f('NOPE(1)'), FormulaError.name);
      expect(f('SUM(1,'), FormulaError.parse);
      expect(f('IFERROR(1/0,"—")'), '—');
      expect(f('B2<=-1'), false);
      expect(f('SUM(B:B)'), 9.0);
      // Arabic separators and digits.
      expect(f('SUM(B2:B3؛1)'), 9.0);
      expect(f('SUM(B2:B3،١)'), 9.0);
      expect(f('SUM(B2:B3;1)'), 9.0);
      expect(f('COUNTIF(D2:D5,"مدفوع")'), 3.0);
      expect(f('AVERAGEIF(D2:D5,"مدفوع",C2:C5)'), closeTo(1.875, 1e-9));
      expect(f('AND(B2>1,B3>1)'), true);
      expect(f('OR(B2>10,B3>10)'), false);
    });

    test('cells evaluate through each other; circular references are caught', () {
      final w = book([
        ['1', '=A1*2', '=B1+A1'],
        ['=A2', '=C2', '=B2'],
      ]);
      final c = Calc(w);
      expect(c.valueAt(0, 0, 2), 3.0);
      expect(c.valueAt(0, 1, 0), FormulaError.circ);
      expect(c.valueAt(0, 1, 1), FormulaError.circ);
      w.sheets[0].setRaw(0, 0, '10');
      c.invalidate();
      expect(c.valueAt(0, 0, 2), 30.0);
    });

    test('references to other sheets', () {
      final w = book([
        ['5'],
      ]);
      w.sheets.add(Sheet(name: 'ملخص')..setRaw(0, 0, '=بيانات!A1*2'));
      w.sheets.add(Sheet(name: 'My Sheet')..setRaw(0, 0, "='My Sheet'!B1+1"));
      w.sheets[2].setRaw(0, 1, '4');
      final c = Calc(w);
      expect(c.valueAt(1, 0, 0), 10.0);
      expect(c.valueAt(2, 0, 0), 5.0);
      expect(Formula.evaluate('Missing!A1', c, 0), FormulaError.ref);
      SheetOps.renameSheet(w, 0, 'Data 2026');
      expect(w.sheets[1].raw(0, 0), "='Data 2026'!A1*2");
      c.invalidate();
      expect(c.valueAt(1, 0, 0), 10.0);
    });
  });

  group('references follow edits', () {
    test('copying shifts relative references only', () {
      expect(Formula.shift(r'SUM(A1:B2)*$C$1+C$3+$D4', 2, 1), r'SUM(B3:C4)*$C$1+D$3+$D6');
      expect(Formula.shift('A1+"A1"', 1, 0), 'A2+"A1"');
      expect(Formula.shift('A1', -1, 0), '#REF!');
      expect(Formula.shift('SUM(B:B)', 5, 1), 'SUM(C:C)');
    });

    test('inserting and deleting rows and columns', () {
      final b = book([
        ['1', '2'],
        ['3', '4'],
        ['=SUM(A1:A2)', '=B2*A1'],
      ]);
      SheetOps.insertRows(b, 0, 1, 2);
      final s = b.sheets[0];
      expect(s.raw(4, 0), '=SUM(A1:A4)');
      expect(s.raw(4, 1), '=B4*A1');
      expect(s.raw(3, 0), '3');
      SheetOps.deleteRows(b, 0, 0, 1);
      expect(s.raw(3, 0), '=SUM(A1:A3)');
      expect(s.raw(3, 1), '=B3*#REF!');
      SheetOps.insertCols(b, 0, 0, 1);
      expect(s.raw(3, 1), '=SUM(B1:B3)');
      SheetOps.deleteCols(b, 0, 1, 1);
      expect(s.raw(3, 0), '');
      expect(s.raw(3, 1), '=B3*#REF!');
    });

    test('merges, sizes and lists move with the rows', () {
      final b = book([
        ['a'],
      ]);
      final s = b.sheets[0];
      s.rowHeights[3] = 40;
      s.merges.add(CellRange(2, 0, 3, 1));
      s.validations.add(DataValidation(CellRange(2, 2, 6, 2), ['x', 'y']));
      SheetOps.insertRows(b, 0, 1, 1);
      expect(s.rowHeights, {4: 40.0});
      expect(s.merges.single, CellRange(3, 0, 4, 1));
      expect(s.validations.single.range, CellRange(3, 2, 7, 2));
      SheetOps.deleteRows(b, 0, 3, 1);
      expect(s.merges.single, CellRange(3, 0, 3, 1));
      expect(s.validations.single.range, CellRange(3, 2, 6, 2));
    });
  });

  group('values and formats', () {
    test('typed input becomes numbers, percentages, currency, dates and times', () {
      final b = book([]);
      final s = b.sheets[0];
      void type(String v) => SheetOps.setInput(b, 0, 0, 0, v);
      type('1,234.5');
      expect(s.raw(0, 0), '1234.5');
      type('١٥٪');
      expect(s.raw(0, 0), '0.15');
      s.setStyle(0, 0, CellStyle.plain);
      type('15%');
      expect(s.raw(0, 0), '0.15');
      expect(s.style(0, 0).format.kind, NumKind.percent);
      expect(SheetOps.editText(s, 0, 0), '15%');
      s.setStyle(0, 0, CellStyle.plain);
      type('250 ر.س');
      expect(s.style(0, 0).format.kind, NumKind.currency);
      expect(Calc(b).display(0, 0, 0), '250.00 ر.س');
      s.setStyle(0, 0, CellStyle.plain);
      type('2026-03-15');
      expect(s.style(0, 0).format.kind, NumKind.date);
      expect(Calc(b).display(0, 0, 0), '2026-03-15');
      expect(SheetOps.editText(s, 0, 0), '2026-03-15');
      s.setStyle(0, 0, CellStyle.plain);
      type('15/3/2026');
      expect(Calc(b).display(0, 0, 0), '2026-03-15');
      s.setStyle(0, 0, CellStyle.plain);
      type('2:30 PM');
      expect(s.style(0, 0).format.kind, NumKind.time);
      expect(Calc(b).display(0, 0, 0), '2:30 PM');
      type("'00123");
      expect(Calc(b).value(0, 0), '00123');
    });

    test('number formats', () {
      String fmt(Object v, NumFormat f) => SheetValues.format(v, f);
      expect(fmt(1234.5678, const NumFormat(kind: NumKind.number)), '1,234.57');
      expect(fmt(1234.5678, const NumFormat(kind: NumKind.number, decimals: 0, grouping: false)), '1235');
      expect(fmt(-5.0, const NumFormat(kind: NumKind.currency, symbol: r'$')), r'-$5.00');
      expect(fmt(5.0, const NumFormat(kind: NumKind.currency, symbol: 'ر.س')), '5.00 ر.س');
      expect(fmt(0.256, const NumFormat(kind: NumKind.percent, decimals: 1)), '25.6%');
      final d = SheetValues.dateToSerial(DateTime.utc(2026, 1, 5, 9, 7));
      expect(fmt(d, const NumFormat(kind: NumKind.date, pattern: 'dd/mm/yyyy')), '05/01/2026');
      expect(fmt(d, const NumFormat(kind: NumKind.dateTime)), '2026-01-05 09:07');
      expect(
        SheetValues.format(d, const NumFormat(kind: NumKind.date, pattern: 'd mmmm yyyy'), arabicNames: true),
        '5 يناير 2026',
      );
      expect(fmt(d, const NumFormat(kind: NumKind.time, pattern: 'h:mm AM/PM')), '9:07 AM');
      expect(SheetValues.dateToSerial(DateTime.utc(2026, 1, 1)), 46023.0);
      expect(fmt(0.1 + 0.2, NumFormat.general), '0.3');
      expect(fmt(1 / 3, NumFormat.general), '0.33333333333');
    });

    test('model survives a save and load', () {
      final b = book([
        ['a', '=1+1'],
      ]);
      final s = b.sheets[0]
        ..setStyle(0, 0, const CellStyle(bold: true, fill: Color(0xFFFFF59D), hAlign: HAlign.center, wrap: true))
        ..colWidths[1] = 120
        ..freezeRow = true
        ..filterOn = true
        ..filters[0] = {'x'};
      s.merges.add(CellRange(2, 0, 2, 3));
      s.validations.add(DataValidation(CellRange(1, 1, 9, 1), ['نعم', 'لا']));
      s.print.landscape = true;
      final back = Workbook.fromMap(jsonDecode(jsonEncode(b.toMap())) as Map);
      final t = back.sheets.single;
      expect(t.style(0, 0), s.style(0, 0));
      expect(t.raw(0, 1), '=1+1');
      expect(t.colWidths, {1: 120.0});
      expect(t.merges.single, CellRange(2, 0, 2, 3));
      expect(t.validations.single.options, ['نعم', 'لا']);
      expect((t.freezeRow, t.filterOn, t.print.landscape), (true, true, true));
      expect(t.filters[0], {'x'});
    });
  });

  group('data tools', () {
    Workbook data() => book([
      ['الاسم', 'الدرجة', 'المدينة'],
      ['سارة', '90', 'جدة'],
      ['أحمد', '75', 'الرياض'],
      ['ليلى', '', 'جدة'],
      ['باسم', '88', 'الرياض'],
      ['أحمد', '75', 'الرياض'],
      ['', '', ''],
    ]);

    test('sort keeps the header and puts empty cells last; formulas move with their row', () {
      final b = data();
      final s = b.sheets[0];
      for (var r = 1; r <= 5; r++) {
        s.setRaw(r, 3, '=B${r + 1}*2');
      }
      final calc = Calc(b);
      expect(SheetOps.sort(b, 0, calc, 1, ascending: false), isTrue);
      expect([for (var r = 0; r <= 5; r++) s.raw(r, 0)], ['الاسم', 'سارة', 'باسم', 'أحمد', 'أحمد', 'ليلى']);
      expect(calc.valueAt(0, 1, 3), 180.0);
      expect(calc.valueAt(0, 2, 3), 176.0);
      SheetOps.sort(b, 0, calc, 0);
      expect([for (var r = 1; r <= 5; r++) s.raw(r, 0)], ['أحمد', 'أحمد', 'باسم', 'سارة', 'ليلى']);
    });

    test('filter hides rows by value; remove duplicates', () {
      final b = data();
      final s = b.sheets[0];
      final calc = Calc(b);
      expect(SheetOps.columnValues(s, calc, 0, 2), {'الرياض': 3, 'جدة': 2});
      s
        ..filterOn = true
        ..filters[2] = {'جدة'};
      expect(SheetOps.hiddenRows(s, calc, 0), {1, 3});
      expect(SheetOps.removeDuplicates(b, 0, calc, {0, 1, 2}), 1);
      expect(s.lastRow, 4);
      expect([for (var r = 1; r <= 4; r++) s.raw(r, 0)], ['سارة', 'أحمد', 'ليلى', 'باسم']);
      expect(SheetOps.removeDuplicates(b, 0, calc, {2}), 2);
      expect([for (var r = 1; r <= 2; r++) s.raw(r, 0)], ['سارة', 'أحمد']);
    });

    test('drop-down lists only allow their values', () {
      final b = data();
      final s = b.sheets[0];
      SheetOps.setValidation(s, CellRange(1, 2, 10, 2), ['جدة', 'الرياض', 'الدمام']);
      expect(SheetOps.setInput(b, 0, 1, 2, 'مكة'), isFalse);
      expect(s.raw(1, 2), 'جدة');
      expect(SheetOps.setInput(b, 0, 1, 2, 'الدمام'), isTrue);
      expect(s.raw(1, 2), 'الدمام');
    });

    test('merge, copy/paste with formulas, AutoSum', () {
      final b = data();
      final s = b.sheets[0];
      final calc = Calc(b);
      SheetOps.mergeCenter(s, CellRange(0, 0, 0, 2));
      expect(s.raw(0, 1), '');
      expect(s.style(0, 0).hAlign, HAlign.center);
      expect(SheetOps.expand(s, CellRange(0, 1, 1, 1)), CellRange(0, 0, 1, 2));
      s.setRaw(1, 3, '=B2+1');
      final clip = SheetOps.copy(s, CellRange(1, 3, 1, 3));
      SheetOps.paste(s, const CellRef(4, 3), clip);
      expect(s.raw(4, 3), '=B5+1');
      expect(SheetOps.autoSum(s, calc, 0, const CellRef(6, 1)), '=SUM(B5:B6)');
      expect(SheetOps.copyText(calc, 0, CellRange(1, 0, 2, 1)), 'سارة\t90\nأحمد\t75');
      final area = SheetOps.pasteText(b, 0, const CellRef(10, 0), 'a\t1\nb\t2\n');
      expect(area, CellRange(10, 0, 11, 1));
      expect(s.raw(11, 1), '2');
    });
  });
}
