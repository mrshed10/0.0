import 'dart:io';

import 'package:arabic_pdf_editor/core/document/doc_model.dart';
import 'package:arabic_pdf_editor/core/document/doc_repository.dart';
import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/hive_store.dart';
import 'package:arabic_pdf_editor/features/document/doc_editor_screen.dart';
import 'package:arabic_pdf_editor/features/document/page_setup_sheet.dart';
import 'package:arabic_pdf_editor/l10n/gen/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  late DocRepository repo;

  setUpAll(() async {
    final dir = Directory.systemTemp.createTempSync('doc_editor_test');
    AppPaths.initForTesting(dir);
    Hive.init(dir.path);
    await Hive.openBox<Map>(HiveStore.documentsBox);
    FontManager.instance.debugSetFonts([
      AppFont(
        id: FontManager.defaultFontId,
        displayName: 'Naskh',
        family: 'NotoNaskhArabic',
        path: File('assets/fonts/NotoNaskhArabic-Regular.ttf').absolute.path,
        builtin: true,
      ),
    ]);
    repo = DocRepository();
  });

  Future<void> pumpEditor(WidgetTester tester, String id) async {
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
          locale: const Locale('ar'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: DocEditorScreen(docId: id),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('new document shows its blocks and edits Arabic text', (tester) async {
    final doc = repo.create(title: 'مستند', rtl: true, fontId: FontManager.defaultFontId);
    await pumpEditor(tester, doc.id);
    expect(tester.takeException(), isNull);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('العنوان'), findsOneWidget);

    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, '\u200Bتقرير');
    await tester.pump();
    expect(find.text('العنوان'), findsNothing); // hint hides once there is text
    // Toolbar reflects the heading block.
    expect(find.text('عنوان 1'), findsOneWidget);

    // Enter splits the heading into a new paragraph.
    await tester.enterText(find.byType(TextField).first, '\u200Bتقرير\nالفقرة');
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNWidgets(3));
    await tester.pump(const Duration(seconds: 1));
    final saved = repo.byId(doc.id)!;
    expect(saved.blocks.first.plainText, 'تقرير');
    expect(saved.blocks[1].plainText, 'الفقرة');
    expect(saved.blocks[1].type, BlockType.paragraph);
  });

  testWidgets('page setup sheet: tabs, paper sizes, custom size and design', (tester) async {
    final doc = repo.create(title: 'مقاسات', rtl: true, fontId: FontManager.defaultFontId);
    await pumpEditor(tester, doc.id);
    await tester.tap(find.byIcon(Icons.tune));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final tab in ['الورق', 'الهوامش', 'النص', 'التصميم', 'الرأس والتذييل']) {
      expect(find.text(tab), findsOneWidget, reason: tab);
    }
    // Paper sizes from every family are offered.
    final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;
    for (final label in ['A0', 'B5', 'DL', 'Letter', '4R', 'Business Card', 'ARCH E']) {
      await tester.scrollUntilVisible(find.text(label), 150, scrollable: list);
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await tester.scrollUntilVisible(find.text('A5'), -150, scrollable: list);
    await tester.tap(find.text('A5'));
    await tester.pumpAndSettle();
    expect(repo.byId(doc.id)!.setup.sizeId, 'a5');
    expect(find.textContaining('A5 ·'), findsWidgets);

    // Custom size in centimetres.
    await tester.scrollUntilVisible(find.text('cm'), 200, scrollable: list);
    await tester.tap(find.text('cm'));
    await tester.pumpAndSettle();
    final fields = find.descendant(of: find.byType(PageSetupPanel), matching: find.byType(TextField));
    await tester.enterText(fields.at(0), '12');
    await tester.enterText(fields.at(1), '18');
    await tester.tap(find.text('تطبيق'));
    await tester.pumpAndSettle();
    final s = repo.byId(doc.id)!.setup;
    expect(s.isCustomSize, isTrue);
    expect(s.customWidthMm, closeTo(120, 0.01));
    expect(s.customHeightMm, closeTo(180, 0.01));

    // Design and header/footer tabs build without overflow.
    await tester.tap(find.text('التصميم'));
    await tester.pumpAndSettle();
    expect(find.text('حدود الصفحة'), findsOneWidget);
    await tester.tap(find.text('مزدوج'));
    await tester.pumpAndSettle();
    expect(repo.byId(doc.id)!.setup.borderStyle, PageBorderStyle.double);
    await tester.tap(find.text('الرأس والتذييل'));
    await tester.pumpAndSettle();
    expect(find.text('+ رقم الصفحة'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('word mode ribbon: tabs, table, find bar and read mode', (tester) async {
    final doc = repo.create(title: 'وورد', rtl: true, fontId: FontManager.defaultFontId);
    await pumpEditor(tester, doc.id);
    for (final t in ['ملف', 'الشريط الرئيسي', 'إدراج', 'تصميم', 'تخطيط', 'مراجع', 'عرض']) {
      await tester.dragUntilVisible(find.text(t), find.byKey(const ValueKey('ribbon-tabs')), const Offset(-80, 0));
      expect(find.text(t), findsOneWidget);
    }
    // Type in the first paragraph.
    await tester.enterText(find.byType(TextField).at(1), '\u200Bمرحبا بالعالم');
    await tester.pump();

    // Insert a 2×2 table.
    Future<void> openTab(String label) async {
      // The tab strip is lazy and centres the chosen tab: scroll to the one
      // wanted, either way.
      final pos = tester
          .state<ScrollableState>(
            find.descendant(of: find.byKey(const ValueKey('ribbon-tabs')), matching: find.byType(Scrollable)),
          )
          .position;
      if (find.text(label).evaluate().isEmpty) {
        pos.jumpTo(0);
        await tester.pump();
        while (find.text(label).evaluate().isEmpty && pos.pixels < pos.maxScrollExtent) {
          pos.jumpTo((pos.pixels + 60).clamp(0, pos.maxScrollExtent));
          await tester.pump();
        }
      }
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await openTab('إدراج');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tool-table')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'إدراج'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 1));
    final saved = repo.byId(doc.id)!;
    final table = saved.blocks.firstWhere((b) => b.type == BlockType.table);
    expect(table.table!.rows.length, greaterThanOrEqualTo(2));
    expect(find.byType(Table), findsOneWidget);

    // Find bar from the app bar.
    await tester.tap(find.byIcon(Icons.manage_search));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('find-field')), 'بالعالم');
    await tester.pumpAndSettle();
    expect(find.text('١ من ١'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('find-field')), findsNothing);

    // View → read mode hides the editing tabs.
    await openTab('عرض');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('view-read')));
    await tester.pumpAndSettle();
    expect(find.text('إدراج'), findsNothing);
    expect(find.text('عرض'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('view-grid')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
