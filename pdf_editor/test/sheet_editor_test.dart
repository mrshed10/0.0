import 'dart:async';
import 'dart:io';

import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/sheet/sheet_engine.dart';
import 'package:arabic_pdf_editor/core/sheet/sheet_model.dart';
import 'package:arabic_pdf_editor/core/sheet/sheet_repository.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/hive_store.dart';
import 'package:arabic_pdf_editor/features/sheet/sheet_editor_screen.dart';
import 'package:arabic_pdf_editor/features/sheet/sheets_screen.dart';
import 'package:arabic_pdf_editor/l10n/gen/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

/// Grid geometry at 100 % zoom (see sheet_grid.dart).
const _k = 1.3, _rowHead = 44.0, _colHead = 26.0;

void main() {
  late SheetRepository repo;

  setUpAll(() async {
    final dir = Directory.systemTemp.createTempSync('sheet_editor_test');
    AppPaths.initForTesting(dir);
    Hive.init(dir.path);
    await Hive.openBox<Map>(HiveStore.workbooksBox);
    FontManager.instance.debugSetFonts([
      AppFont(
        id: FontManager.defaultFontId,
        displayName: 'Naskh',
        family: 'NotoNaskhArabic',
        path: File('assets/fonts/NotoNaskhArabic-Regular.ttf').absolute.path,
        builtin: true,
      ),
    ]);
    repo = SheetRepository();
  });

  Future<void> pump(WidgetTester tester, Widget home, {String locale = 'ar'}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: repo),
          ChangeNotifierProvider.value(value: FontManager.instance),
        ],
        child: MaterialApp(
          locale: Locale(locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Screen centre of cell [a1] on a sheet with default sizes.
  Offset cellAt(WidgetTester tester, String a1, {bool rtl = true, Set<int> hidden = const {}}) {
    final ref = CellRef.parse(a1)!;
    final box = tester.getRect(find.byKey(const ValueKey('sheet-grid')));
    final x = _rowHead + (ref.col + 0.5) * Sheet.defaultColWidth * _k;
    final above = ref.row - hidden.where((r) => r < ref.row).length;
    final y = _colHead + (above + 0.5) * Sheet.defaultRowHeight * _k;
    return Offset(rtl ? box.right - x : box.left + x, box.top + y);
  }

  Future<void> tapCell(WidgetTester tester, String a1, {bool rtl = true}) async {
    await tester.tapAt(cellAt(tester, a1, rtl: rtl));
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byKey(const ValueKey('formula-field')), text);
    await tester.pump();
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
  }

  /// Snack bars cover the ribbon; tests move on without waiting for them.
  Future<void> noSnack(WidgetTester tester) async {
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).removeCurrentSnackBar();
    await tester.pumpAndSettle();
  }

  Future<void> tab(WidgetTester tester, String name) async {
    await noSnack(tester);
    final f = find.byKey(ValueKey('sheet-tab-$name'));
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> tool(WidgetTester tester, Key key) async {
    await noSnack(tester);
    final f = find.byKey(key);
    if (f.evaluate().isEmpty) {
      // The ribbon builds its tools lazily: scroll to it.
      final list = find.descendant(
        of: find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key as ValueKey<String>).value.startsWith('sheet-ribbon-') &&
              w is ListView,
        ),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(f, 120, scrollable: list.first);
    }
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Workbook saved(String id) => repo.byId(id)!;

  testWidgets('typing values and formulas, references by tapping, formats, sort and undo', (tester) async {
    final b = repo.create(title: 'مصروفات', sheetName: 'ورقة1', rtl: true);
    await pump(tester, SheetEditorScreen(bookId: b.id));
    expect(tester.takeException(), isNull);
    expect(find.text('A1'), findsOneWidget); // name box

    // Tap once to select, again to type.
    await tapCell(tester, 'A1');
    await tapCell(tester, 'A1');
    await type(tester, 'المبلغ');
    await submit(tester); // goes down to A2, still typing
    expect(find.text('A2'), findsOneWidget);
    await type(tester, '١٢٫٥');
    await submit(tester);
    await type(tester, '30');
    await submit(tester);
    await type(tester, '7.5');
    await submit(tester);
    // A5: a formula with references put in by tapping cells.
    await type(tester, '=SUM(');
    await tapCell(tester, 'A2');
    expect(tester.widget<TextField>(find.byKey(const ValueKey('formula-field'))).controller!.text, '=SUM(A2');
    await tapCell(tester, 'A3'); // replaces the reference just added
    expect(tester.widget<TextField>(find.byKey(const ValueKey('formula-field'))).controller!.text, '=SUM(A3');
    await type(tester, '=SUM(A2:A4');
    await tester.tap(find.byKey(const ValueKey('commit-edit')));
    await tester.pump(const Duration(seconds: 1));
    var w = saved(b.id);
    expect(w.sheet.raw(0, 0), 'المبلغ');
    expect(w.sheet.raw(1, 0), '12.5');
    expect(w.sheet.raw(4, 0), '=SUM(A2:A4)'); // the missing ")" is added
    expect(Calc(w).display(0, 4, 0), '50');

    // Bold from the Home tab.
    await tapCell(tester, 'A1');
    await tool(tester, const ValueKey('sheet-bold'));
    await tester.pump(const Duration(seconds: 1));
    expect(saved(b.id).sheet.style(0, 0).bold, isTrue);

    // Currency format through the format sheet.
    await tapCell(tester, 'A5');
    await tool(tester, const ValueKey('sheet-format'));
    await tester.tap(find.byKey(const ValueKey('fmt-currency')));
    await tester.pumpAndSettle();
    expect(find.text('50.00 ر.س'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fmt-apply')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(Calc(saved(b.id)).display(0, 4, 0), '50.00 ر.س');

    // Sort the data rows (header row frozen), largest first.
    await tapCell(tester, 'A2');
    await tab(tester, 'data');
    // Sorting would move the total; delete it first and sort the numbers.
    await tapCell(tester, 'A5');
    await tab(tester, 'home');
    await tool(tester, const ValueKey('sheet-clear'));
    await tester.tap(find.text('مسح الكل'));
    await tester.pumpAndSettle();
    await tab(tester, 'data');
    await tapCell(tester, 'A2');
    await tester.tap(find.text('فرز تنازلي'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    w = saved(b.id);
    expect([for (var r = 0; r < 4; r++) w.sheet.raw(r, 0)], ['المبلغ', '30', '12.5', '7.5']);

    // Undo brings the order back.
    await tester.tap(find.byKey(const ValueKey('sheet-undo')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    w = saved(b.id);
    expect([for (var r = 0; r < 4; r++) w.sheet.raw(r, 0)], ['المبلغ', '12.5', '30', '7.5']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('drop-down lists, filters, merge, insert and page setup', (tester) async {
    final b = repo.create(title: 'طلبات', sheetName: 'ورقة1', rtl: true);
    final s = b.sheet;
    s.setRaw(0, 0, 'العميل');
    s.setRaw(0, 1, 'الحالة');
    for (var r = 1; r <= 6; r++) {
      s.setRaw(r, 0, 'عميل $r');
      s.setRaw(r, 1, r.isEven ? 'مدفوع' : 'آجل');
    }
    s.validations.add(DataValidation(CellRange(1, 1, 50, 1), ['مدفوع', 'آجل', 'ملغى']));
    unawaited(repo.save(b)); // Hive updates the box at once; the file write finishes later
    await pump(tester, SheetEditorScreen(bookId: b.id));

    // A list cell: the second tap shows its values instead of the keyboard.
    await tapCell(tester, 'B2');
    await tapCell(tester, 'B2');
    await tester.pumpAndSettle();
    expect(find.text('ملغى'), findsOneWidget);
    await tester.tap(find.text('ملغى'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(saved(b.id).sheet.raw(1, 1), 'ملغى');

    // Typing a value that is not in the list is refused.
    await tapCell(tester, 'B3');
    await tester.tap(find.byKey(const ValueKey('formula-field')));
    await tester.pump();
    await type(tester, 'غير معروف');
    await tester.tap(find.byKey(const ValueKey('commit-edit')));
    await tester.pump();
    expect(find.text('هذه الخلية تقبل قيمة من قائمتها فقط'), findsOneWidget);
    await tester.tap(find.byTooltip('إلغاء'));
    await tester.pumpAndSettle();

    // Filter: hide "آجل" rows.
    await tab(tester, 'data');
    await tool(tester, const ValueKey('sheet-filter'));
    expect(saved(b.id).sheet.filterOn, isTrue);
    // The filter button sits at the end of the header cell (its left side
    // in a right-to-left sheet).
    final head = cellAt(tester, 'B1');
    await tester.tapAt(head + Offset(-(Sheet.defaultColWidth * _k / 2) + 12, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckboxListTile, 'آجل'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('filter-apply')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    w() => saved(b.id);
    expect(w().sheet.filters[1], {'آجل'});
    expect(SheetOps.hiddenRows(w().sheet, Calc(w()), 0), {3, 5});

    // Merge & center over two cells chosen with a long-press drag.
    await tab(tester, 'home');
    final g = await tester.startGesture(cellAt(tester, 'A9', hidden: {3, 5}));
    await tester.pump(const Duration(milliseconds: 700));
    await g.moveTo(cellAt(tester, 'B9', hidden: {3, 5}));
    await tester.pump();
    await g.up();
    await tester.pump();
    expect(find.text('A9:B9'), findsOneWidget);
    await tool(tester, const ValueKey('sheet-merge'));
    await tester.pump(const Duration(seconds: 1));
    expect(w().sheet.merges.single, CellRange(8, 0, 8, 1));

    // Insert a row above row 2: data and the list move down.
    await tapCell(tester, 'A2');
    await tab(tester, 'insert');
    await tool(tester, const ValueKey('insert-row'));
    await tester.pump(const Duration(seconds: 1));
    expect(w().sheet.raw(1, 0), '');
    expect(w().sheet.raw(2, 0), 'عميل 1');
    expect(w().sheet.validations.single.range, CellRange(2, 1, 51, 1));
    expect(w().sheet.merges.single, CellRange(9, 0, 9, 1));

    // Page setup shows the page count and keeps fit-to-width and header repeat.
    await tab(tester, 'file');
    await tool(tester, const ValueKey('sheet-page-setup'));
    expect(find.byKey(const ValueKey('page-count')), findsOneWidget);
    expect(find.textContaining('1 صفحة'), findsOneWidget);
    await tester.tap(find.text('عرضي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تم'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    final pr = w().sheet.print;
    expect((pr.landscape, pr.fitWidth, pr.repeatHeader), (true, true, true));
    expect(tester.takeException(), isNull);
  });

  testWidgets('spreadsheets list: create, then a left-to-right sheet in English', (tester) async {
    await pump(tester, const SheetsScreen(), locale: 'en');
    await tester.tap(find.byKey(const ValueKey('new-sheet')));
    await tester.pumpAndSettle();
    expect(find.byType(SheetEditorScreen), findsOneWidget);
    final id = repo.all.first.id;
    expect(saved(id).sheet.rtl, isFalse);
    expect(saved(id).sheet.name, 'Sheet1');
    await tapCell(tester, 'B2', rtl: false);
    await tapCell(tester, 'B2', rtl: false);
    await type(tester, '2026-03-01');
    await tester.tap(find.byKey(const ValueKey('commit-edit')));
    await tester.pump(const Duration(seconds: 1));
    final w = saved(id);
    expect(w.sheet.style(1, 1).format.kind, NumKind.date);
    expect(Calc(w).display(0, 1, 1), '2026-03-01');
    // Add a second sheet.
    await tester.tap(find.byKey(const ValueKey('add-sheet')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    expect(saved(id).sheets.map((s) => s.name), ['Sheet1', 'Sheet2']);
    expect(tester.takeException(), isNull);
  });
}
