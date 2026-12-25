import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/notebook/note_layout.dart';
import 'package:arabic_pdf_editor/core/notebook/notebook_model.dart';
import 'package:arabic_pdf_editor/core/notebook/notebook_repository.dart';
import 'package:arabic_pdf_editor/core/notebook/paper.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/hive_store.dart';
import 'package:arabic_pdf_editor/features/document/doc_preview_screen.dart';
import 'package:arabic_pdf_editor/features/notebook/note_page_screen.dart';
import 'package:arabic_pdf_editor/features/notebook/notebook_screen.dart';
import 'package:arabic_pdf_editor/features/notebook/notebooks_screen.dart';
import 'package:arabic_pdf_editor/l10n/gen/app_localizations.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'notebook_fixtures.dart';

void main() {
  late NotebookRepository repo;

  setUpAll(() async {
    final dir = Directory.systemTemp.createTempSync('notebook_screen_test');
    AppPaths.initForTesting(dir);
    Hive.init(dir.path);
    await loadNotebookFonts();
  });

  // A fresh in-memory store for each test.
  setUp(() async {
    await Hive.openBox<Map>(HiveStore.notebooksBox, bytes: Uint8List(0));
    await Hive.openBox<Map>(HiveStore.notePagesBox, bytes: Uint8List(0));
    repo = NotebookRepository();
  });

  tearDown(() async {
    await Hive.box<Map>(HiveStore.notebooksBox).close();
    await Hive.box<Map>(HiveStore.notePagesBox).close();
  });

  Future<void> pump(WidgetTester tester, Widget home, {String locale = 'ar'}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    // Close screens while this test's store is open: they save on the way out.
    addTearDown(() => tester.pumpWidget(const SizedBox()));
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

  /// A notebook whose one page holds [text].
  NotePage seed(String text, {bool rtl = true, PaperSpec? paper}) {
    final nb = repo.create(title: 'دفتر', sectionTitle: 'قسم', rtl: rtl, paper: paper);
    final page = repo.page(nb.sections.first.pages.first.id)!
      ..title = 'محاضرة'
      ..text = text;
    Hive.box<Map>(HiveStore.notePagesBox).put(page.id, page.toMap());
    return page;
  }

  RenderEditable body(WidgetTester tester) => tester
      .state<EditableTextState>(
        find.descendant(of: find.byKey(const ValueKey('note-body')), matching: find.byType(EditableText)),
      )
      .renderEditable;

  /// The editor breaks the text into exactly the lines the PDF prints.
  void expectSameLines(WidgetTester tester, NotePage page) {
    final r = NoteLayout.paginate(
      page,
      FontManager.instance.byId(page.fontId).family,
      locale: Locale(page.rtl ? 'ar' : 'en'),
    );
    final lines = r.lines.toList();
    final editor = body(tester);
    expect(editor.text!.toPlainText(), page.text);
    var checked = 0;
    for (final l in lines) {
      // An empty line (after a final line break) has no character to ask
      // about; the caret check below covers it.
      if (l.end == l.start) continue;
      final first = editor.getLineAtOffset(TextPosition(offset: l.start));
      final last = editor.getLineAtOffset(TextPosition(offset: l.end - 1));
      expect(first.start, l.start, reason: 'line "${l.printed}"');
      expect(last.start, l.start, reason: 'line "${l.printed}"');
      checked++;
    }
    expect(checked, greaterThanOrEqualTo(lines.length - 1));
    // The editor has as many lines, each exactly one paper spacing tall
    // (it shows at least the first sheet's worth).
    final shown = math.max(lines.length, NoteLayout.firstSheetLines(page.paper));
    final k = NoteLayout.layoutScale(page.paper);
    expect(editor.size.height / k, closeTo(shown * page.paper.spacingPt, 1e-6));
    // On screen, too: the field's box measures exactly that many spacings.
    final onScreen = tester.getRect(find.byKey(const ValueKey('note-body')));
    final scale = tester.getRect(find.byKey(const ValueKey('note-paper-sheet'))).width / page.paper.size.width;
    expect(onScreen.height / scale, closeTo(shown * page.paper.spacingPt, 1e-3));
  }

  /// The app bar's back arrow (the app's Material is not Flutter's own, so
  /// [WidgetTester.pageBack] does not find it).
  Future<void> back(WidgetTester tester) async {
    await tester.tap(
      find.byTooltip(MaterialLocalizations.of(tester.element(find.byType(Scaffold).last)).backButtonTooltip).last,
    );
  }

  testWidgets('notebooks, coloured sections, pages and subpages', (tester) async {
    await pump(tester, const NotebooksScreen());
    await tester.tap(find.byKey(const ValueKey('new-notebook')));
    await tester.pumpAndSettle();
    expect(find.byType(NotebookScreen), findsOneWidget);
    final nb = repo.all.single;
    expect(nb.sections.single.pages, hasLength(1));

    // A second section takes the next colour.
    await tester.tap(find.byKey(const ValueKey('new-section')));
    await tester.pumpAndSettle();
    final two = repo.byId(nb.id)!;
    expect(two.sections, hasLength(2));
    expect(two.sections[1].color, isNot(two.sections[0].color));
    expect(two.sections[1].pages, isEmpty);
    expect(find.text('لا توجد صفحات في هذا القسم.'), findsOneWidget);

    // A new page opens on paper; its title reaches the page list.
    await tester.tap(find.byKey(const ValueKey('new-page')));
    await tester.pumpAndSettle();
    expect(find.byType(NotePageScreen), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('note-title')), 'الواجب الأول');
    await tester.enterText(find.byKey(const ValueKey('note-body')), 'حل التمارين من ١ إلى ٥');
    await back(tester);
    await tester.pumpAndSettle();
    final section = repo.byId(nb.id)!.sections[1];
    expect(section.pages.single.title, 'الواجب الأول');
    expect(repo.page(section.pages.single.id)!.text, 'حل التمارين من ١ إلى ٥');
    expect(find.text('الواجب الأول'), findsOneWidget);

    // A subpage, indented under it.
    await tester.tap(find.byKey(const ValueKey('page-menu-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('page-sub')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('note-title')), 'ملاحظة فرعية');
    await back(tester);
    await tester.pumpAndSettle();
    final pages = repo.byId(nb.id)!.sections[1].pages;
    expect([for (final p in pages) (p.title, p.level)], [('الواجب الأول', 0), ('ملاحظة فرعية', 1)]);
    final parent = tester.getRect(find.byKey(ValueKey('page-${pages[0].id}')).first);
    final sub = tester.getRect(find.text('ملاحظة فرعية'));
    // Indented from the start side (the right, in Arabic).
    expect(sub.right, lessThan(parent.right - 40));
    // The paper follows the page it is added under.
    expect(repo.page(pages[1].id)!.rtl, isTrue);

    // The first section is still there, with its page (the strip scrolled
    // to the new section: scroll back to it).
    await tester.ensureVisible(find.byKey(ValueKey('section-${two.sections[0].id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('section-${two.sections[0].id}')));
    await tester.pumpAndSettle();
    expect(find.text('صفحة بلا عنوان'), findsOneWidget);

    // Deleting a page deletes its subpages and their content.
    await tester.ensureVisible(find.byKey(ValueKey('section-${two.sections[1].id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('section-${two.sections[1].id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('page-menu-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('page-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-ok')));
    await tester.pumpAndSettle();
    expect(repo.byId(nb.id)!.sections[1].pages, isEmpty);
    expect(repo.page(pages[0].id), isNull);
    expect(repo.page(pages[1].id), isNull);
  });

  testWidgets('long Arabic text: the editor breaks lines exactly as the PDF', (tester) async {
    final page = seed(longArabicText(paragraphs: 40));
    await pump(tester, NotePageScreen(pageId: page.id));
    expectSameLines(tester, page);
    final sheets = NoteLayout.paginate(page, notebookFamily, locale: const Locale('ar')).sheetCount;
    expect(sheets, greaterThan(2));
    final count = tester.widget<Text>(find.byKey(const ValueKey('note-sheet-count'))).data!;
    expect(count, contains('$sheets'));

    // Each line is one spacing of the paper tall, so text sits on the lines.
    // Line i is drawn in slot i of the paper, all the way down: the
    // middle of each slot on screen hits that line's text.
    final editor = body(tester);
    expect(NoteLayout.layoutScale(page.paper), greaterThan(1)); // 7.1 mm is no whole number of points
    final lines = NoteLayout.paginate(page, notebookFamily, locale: const Locale('ar')).lines.toList();
    final sheet = tester.getRect(find.byKey(const ValueKey('note-paper-sheet')));
    final scale = sheet.width / page.paper.size.width;
    for (final i in [0, 1, 10, 34, 60, lines.length - 2]) {
      final (s, slot) = NoteLayout.placeOf(page.paper, i);
      // On screen the text runs on continuously: slots count from the top.
      final y = NoteLayout.slotTop(page.paper, NoteLayout.headerLines + i) + page.paper.spacingPt / 2;
      expect(slot, s == 0 ? NoteLayout.headerLines + i : isA<int>());
      // Just inside the reading-start edge, where every line begins.
      final x = NoteLayout.contentRect(page.paper).right - 4;
      final hit = editor.getPositionForPoint(Offset(sheet.left + x * scale, sheet.top + y * scale));
      expect(editor.getLineAtOffset(hit).start, lines[i].start, reason: 'line $i');
    }
  });

  testWidgets('English and small paper break the same way too', (tester) async {
    final page = seed(
      List.filled(30, 'The quick brown fox jumps over the lazy dog, notes about PDF and spreadsheets.').join(' '),
      rtl: false,
      paper: PaperSpec.sized('a5')..spacingPt = PaperSpacing.narrow.points,
    );
    await pump(tester, NotePageScreen(pageId: page.id), locale: 'en');
    expectSameLines(tester, page);
  });

  testWidgets('typing re-spreads the text over sheets', (tester) async {
    final page = seed('سطر');
    await pump(tester, NotePageScreen(pageId: page.id));
    expect(tester.widget<Text>(find.byKey(const ValueKey('note-sheet-count'))).data, 'ورقة واحدة');
    final long = List.filled(60, 'فقرة').join('\n');
    await tester.enterText(find.byKey(const ValueKey('note-body')), long);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.widget<Text>(find.byKey(const ValueKey('note-sheet-count'))).data, 'ورقتان');
    await tester.pump(const Duration(seconds: 1));
    expect(repo.page(page.id)!.text, long);
  });

  testWidgets('paper settings: size, orientation, style, spacing, colour', (tester) async {
    final page = seed(longArabicText(paragraphs: 20));
    await pump(tester, NotePageScreen(pageId: page.id));
    await tester.tap(find.byKey(const ValueKey('note-paper')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('paper-size-letter')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('paper-landscape')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('paper-style-grid')));
    await tester.tap(find.byKey(const ValueKey('paper-style-grid')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('paper-spacing-5mm')));
    await tester.tap(find.byKey(const ValueKey('paper-spacing-5mm')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('paper-color-1')));
    await tester.tap(find.byKey(const ValueKey('paper-color-1')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('page-ltr')));
    await tester.tap(find.byKey(const ValueKey('page-ltr')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 40));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));

    final saved = repo.page(page.id)!;
    expect(saved.paper.size, const Size(792, 612));
    expect(saved.paper.style, PaperStyle.grid);
    expect(saved.paper.spacingPt, closeTo(14.173, 0.001));
    expect(saved.paper.pageColor, const Color(0xFFFFF8E1));
    expect(saved.rtl, isFalse);
    // The paper on screen is the new size, in points.
    final paper = tester.renderObject<RenderBox>(find.byKey(const ValueKey('note-paper-sheet')));
    expect(paper.size.width, 792);
    // And the editor follows it.
    expectSameLines(tester, saved);
  });

  testWidgets('custom paper size in centimetres', (tester) async {
    final page = seed('نص');
    await pump(tester, NotePageScreen(pageId: page.id));
    await tester.tap(find.byKey(const ValueKey('note-paper')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('paper-size-custom')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('paper-custom-unit')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('cm').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('paper-custom-w')), '15');
    await tester.enterText(find.byKey(const ValueKey('paper-custom-h')), '20');
    await tester.tap(find.byKey(const ValueKey('paper-custom-apply')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 40));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    final saved = repo.page(page.id)!.paper;
    expect(saved.sizeId, 'custom');
    expect(saved.size.width, closeTo(15 / 2.54 * 72, 0.01));
    expect(saved.size.height, closeTo(20 / 2.54 * 72, 0.01));
  });

  testWidgets('export to PDF opens the preview at the paper size', (tester) async {
    final page = seed(longArabicText(paragraphs: 10), paper: PaperSpec.sized('legal'));
    await pump(tester, NotePageScreen(pageId: page.id));
    await tester.tap(find.byKey(const ValueKey('note-pdf')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final preview = tester.widget<DocPreviewScreen>(find.byType(DocPreviewScreen));
    expect(preview.customPageSize, const Size(612, 1008));
    expect(preview.customTitle, 'محاضرة');
    final bytes = await tester.runAsync(() => preview.customRender!());
    expect(String.fromCharCodes(bytes!.take(5)), '%PDF-');
  });
}
