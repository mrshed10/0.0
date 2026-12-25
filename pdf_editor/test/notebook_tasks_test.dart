import 'dart:io';
import 'dart:typed_data';

import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/notebook/note_layout.dart';
import 'package:arabic_pdf_editor/core/notebook/note_tags.dart';
import 'package:arabic_pdf_editor/core/notebook/notebook_model.dart';
import 'package:arabic_pdf_editor/core/notebook/notebook_repository.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/hive_store.dart';
import 'package:arabic_pdf_editor/features/notebook/note_page_screen.dart';
import 'package:arabic_pdf_editor/features/notebook/notebooks_screen.dart';
import 'package:arabic_pdf_editor/features/notebook/paper_painter.dart';
import 'package:arabic_pdf_editor/features/notebook/tasks_screen.dart';
import 'package:arabic_pdf_editor/l10n/gen/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'notebook_fixtures.dart';

void main() {
  late NotebookRepository repo;

  setUpAll(() async {
    final dir = Directory.systemTemp.createTempSync('notebook_tasks_test');
    AppPaths.initForTesting(dir);
    Hive.init(dir.path);
    await loadNotebookFonts();
  });

  setUp(() async {
    await Hive.openBox<Map>(HiveStore.notebooksBox, bytes: Uint8List(0));
    await Hive.openBox<Map>(HiveStore.notePagesBox, bytes: Uint8List(0));
    repo = NotebookRepository();
  });

  tearDown(() async {
    await Hive.box<Map>(HiveStore.notebooksBox).close();
    await Hive.box<Map>(HiveStore.notePagesBox).close();
  });

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    addTearDown(() => tester.pumpWidget(const SizedBox()));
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
          home: home,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// A notebook (with one section, one page) holding [text] and [tags].
  NotePage seed(String text, {List<NoteTag> tags = const [], String title = 'دفتر', String pageTitle = 'محاضرة'}) {
    final nb = repo.create(title: title, sectionTitle: 'قسم', rtl: true);
    final page = repo.page(nb.sections.first.pages.first.id)!
      ..title = pageTitle
      ..text = text
      ..tags = [for (final t in tags) t.copy()];
    Hive.box<Map>(HiveStore.notePagesBox).put(page.id, page.toMap());
    // The page list shows its title.
    nb.sections.first.pages.first.title = pageTitle;
    Hive.box<Map>(HiveStore.notebooksBox).put(nb.id, nb.toMap());
    return page;
  }

  EditableTextState body(WidgetTester tester) => tester.state<EditableTextState>(
    find.descendant(of: find.byKey(const ValueKey('note-body')), matching: find.byType(EditableText)),
  );

  /// Puts the caret (or a selection) in the body.
  Future<void> select(WidgetTester tester, int start, [int? end]) async {
    final s = body(tester);
    s.userUpdateTextEditingValue(
      s.textEditingValue.copyWith(
        selection: TextSelection(baseOffset: start, extentOffset: end ?? start),
      ),
      SelectionChangedCause.tap,
    );
    await tester.pump();
  }

  /// Lets the debounced save run.
  Future<void> settleSave(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  List<(NoteTag, List<(Rect, bool)>)> marks(WidgetTester tester) {
    final paint = tester.widget<CustomPaint>(
      find.descendant(
        of: find.byKey(const ValueKey('note-paper-sheet')),
        matching: find.byWidgetPredicate((w) => w is CustomPaint && w.foregroundPainter is TagMarksPainter),
      ),
    );
    return (paint.foregroundPainter! as TagMarksPainter).marks;
  }

  testWidgets('the tag bar tags the caret\'s paragraph, or every paragraph selected', (tester) async {
    const text = 'شراء الكتب\nمراجعة الفصل الثالث\nهل الامتحان يوم الأحد؟\nملاحظة عادية';
    final page = seed(text);
    await pump(tester, NotePageScreen(pageId: page.id));

    await select(tester, text.indexOf('مراجعة') + 2);
    await tester.tap(find.byKey(const ValueKey('tag-todo')));
    await tester.pump();
    await select(tester, text.indexOf('هل'));
    await tester.tap(find.byKey(const ValueKey('tag-question')));
    await tester.pump();
    // The bar shows what the caret's paragraph has.
    expect(tester.widget<IconButton>(find.byKey(const ValueKey('tag-question'))).isSelected, isTrue);
    expect(tester.widget<IconButton>(find.byKey(const ValueKey('tag-todo'))).isSelected, isFalse);

    // A selection over two paragraphs: both get a checkbox.
    await select(tester, 2, text.indexOf('مراجعة') + 3);
    await tester.tap(find.byKey(const ValueKey('tag-todo')));
    await tester.pump();
    await select(tester, 0);
    await tester.tap(find.byKey(const ValueKey('tag-important')));
    await settleSave(tester);

    final saved = repo.page(page.id)!.tags;
    expect(
      [for (final t in saved) (t.paragraph, t.todo, t.flag)],
      [(0, true, NoteFlag.important), (1, true, null), (2, false, NoteFlag.question)],
    );
    // Icons on the paper beside each, in the margin past the text.
    final m = marks(tester);
    expect(m.map((e) => (e.$1.paragraph, e.$2.length)), [(0, 2), (1, 1), (2, 1)]);
    final content = NoteLayout.contentRect(page.paper);
    for (final (_, boxes) in m) {
      for (final (b, _) in boxes) {
        expect(b.left, greaterThan(content.right));
      }
    }
    // Paragraph 1's icon is one line below paragraph 0's.
    expect(m[1].$2.first.$1.top - m[0].$2.first.$1.top, closeTo(page.paper.spacingPt, 1e-9));

    // Removing.
    await select(tester, text.indexOf('هل'));
    await tester.tap(find.byKey(const ValueKey('tag-clear')));
    await settleSave(tester);
    expect(repo.page(page.id)!.tags.map((t) => t.paragraph), [0, 1]);
  });

  testWidgets('tags stay with their paragraphs while typing', (tester) async {
    const text = 'أولًا\nمهمة\nأخيرًا';
    final page = seed(text, tags: [NoteTag(paragraph: 1, todo: true)]);
    await pump(tester, NotePageScreen(pageId: page.id));
    // A new paragraph typed above it.
    await tester.enterText(find.byKey(const ValueKey('note-body')), 'جديد\n$text');
    await settleSave(tester);
    expect(repo.page(page.id)!.tags.single.paragraph, 2);
    expect(marks(tester).single.$1.paragraph, 2);
    expect(NoteTags.paragraphText(repo.page(page.id)!.text, 2), 'مهمة');
  });

  testWidgets('tapping the checkbox in the margin ticks it; done text is struck, lines unchanged', (tester) async {
    final long = longArabicText(paragraphs: 12).replaceFirst('\n', ' OneNote PDF\n');
    final page = seed(long, tags: [NoteTag(paragraph: 1, todo: true), NoteTag(paragraph: 3, todo: true)]);
    await pump(tester, NotePageScreen(pageId: page.id));
    final box = marks(tester).first.$2.first.$1;
    final sheet = tester.getRect(find.byKey(const ValueKey('note-paper-sheet')));
    final scale = sheet.width / page.paper.size.width;
    await tester.tapAt(sheet.topLeft + box.center * scale);
    await settleSave(tester);
    expect(repo.page(page.id)!.tags.map((t) => (t.paragraph, t.done)), [(1, true), (3, false)]);
    expect(marks(tester).first.$1.done, isTrue);

    // Struck through and grey, paragraph 1 only.
    final span = body(tester).renderEditable.text! as TextSpan;
    final parts = span.children!.cast<TextSpan>();
    expect(parts[1].style!.decoration, TextDecoration.lineThrough);
    expect(parts[1].style!.color, TagGlyphs.doneText);
    expect(parts[0].style, isNull);
    expect(parts[3].style, isNull);

    // Lines still break exactly as the PDF's: styling changes no layout.
    final editor = body(tester).renderEditable;
    final lines = NoteLayout.paginate(repo.page(page.id)!, notebookFamily, locale: const Locale('ar')).lines;
    for (final l in lines) {
      if (l.end == l.start) continue;
      expect(editor.getLineAtOffset(TextPosition(offset: l.start)).start, l.start);
      expect(editor.getLineAtOffset(TextPosition(offset: l.end - 1)).start, l.start);
    }

    // A tap on the margin beside the other one, away from the icon itself.
    final second = marks(tester)[1].$2.first.$1;
    await tester.tapAt(sheet.topLeft + Offset(page.paper.size.width - 3, second.center.dy) * scale);
    await settleSave(tester);
    expect(repo.page(page.id)!.tags.map((t) => t.done), [true, true]);
    // The done button unticks the caret's paragraph.
    await select(tester, repo.page(page.id)!.text.indexOf('\n') + 1);
    await tester.tap(find.byKey(const ValueKey('tag-done')));
    await settleSave(tester);
    expect(repo.page(page.id)!.tags.map((t) => t.done), [false, true]);
  });

  testWidgets('the tasks screen: every notebook\'s tags, filtered, ticked off, opened at the paragraph', (
    tester,
  ) async {
    final long = longArabicText(paragraphs: 80);
    final far = long.split('\n').length - 3;
    final a = seed(
      long,
      title: 'الفصل الأول',
      pageTitle: 'فيزياء',
      tags: [
        NoteTag(paragraph: 0, todo: true),
        NoteTag(paragraph: 2, todo: true, done: true),
        NoteTag(paragraph: far, flag: NoteFlag.question),
      ],
    );
    seed(
      'اشتر الحليب\nاتصل بالمكتبة\nفكرة للمشروع',
      title: 'شخصي',
      pageTitle: 'يومي',
      tags: [
        NoteTag(paragraph: 0, todo: true),
        NoteTag(paragraph: 1, todo: true, flag: NoteFlag.important),
        NoteTag(paragraph: 2, flag: NoteFlag.later),
      ],
    );
    await pump(tester, const NotebooksScreen());
    await tester.tap(find.byKey(const ValueKey('open-tasks')));
    await tester.pumpAndSettle();
    expect(find.byType(TasksScreen), findsOneWidget);

    String summary() => tester.widget<Text>(find.byKey(const ValueKey('tasks-summary'))).data!;
    int rows() => find
        .byWidgetPredicate((w) => w.key is ValueKey && '${(w.key! as ValueKey).value}'.startsWith('task-check-'))
        .evaluate()
        .length;

    // Open ones by default: 5 of 6.
    expect(summary(), '5 مفتوحة · 1 مكتملة');
    expect(rows(), 5);
    await tester.tap(find.byKey(const ValueKey('tasks-done')));
    await tester.pumpAndSettle();
    expect(rows(), 1);
    await tester.tap(find.byKey(const ValueKey('tasks-all')));
    await tester.pumpAndSettle();
    expect(rows(), 6);

    // By tag.
    await tester.tap(find.byKey(const ValueKey('filter-todo')));
    await tester.pumpAndSettle();
    expect(rows(), 4);
    await tester.tap(find.byKey(const ValueKey('filter-important')));
    await tester.pumpAndSettle();
    expect(rows(), 1);
    expect(find.text('اتصل بالمكتبة'), findsOneWidget);
    expect(find.text('شخصي › قسم › يومي'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('filter-any')));
    await tester.pumpAndSettle();

    // By notebook.
    await tester.tap(find.byKey(const ValueKey('filter-notebook')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('شخصي').last);
    await tester.pumpAndSettle();
    expect(rows(), 3);
    expect(summary(), '3 مفتوحة · 0 مكتملة');
    // And section.
    await tester.tap(find.byKey(const ValueKey('filter-section')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('قسم').last);
    await tester.pumpAndSettle();
    expect(rows(), 3);

    // Ticked here, done on the page.
    await tester.tap(find.byKey(const ValueKey('filter-notebook')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('كل الدفاتر').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tasks-open')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('task-check-${a.id}-0')));
    await tester.pumpAndSettle();
    expect(NoteTags.at(repo.page(a.id)!.tags, 0)!.done, isTrue);
    expect(find.byKey(ValueKey('task-check-${a.id}-0')), findsNothing); // no longer open
    expect(summary(), '4 مفتوحة · 2 مكتملة');

    // Opening a task goes to its page, at its paragraph.
    await tester.scrollUntilVisible(find.byKey(ValueKey('task-${a.id}-$far')), 200);
    await tester.tap(find.byKey(ValueKey('task-${a.id}-$far')));
    await tester.pumpAndSettle();
    expect(find.byType(NotePageScreen), findsOneWidget);
    final start = long.split('\n').take(far).join('\n').length + 1;
    expect(body(tester).textEditingValue.selection, TextSelection.collapsed(offset: start));
    final scroll = tester.state<ScrollableState>(
      find.descendant(of: find.byKey(const ValueKey('note-scroll')), matching: find.byType(Scrollable)).first,
    );
    expect(scroll.position.pixels, greaterThan(400));
    // The paragraph's line is on screen.
    final m = marks(tester).firstWhere((e) => e.$1.paragraph == far).$2.first.$1;
    final sheet = tester.getRect(find.byKey(const ValueKey('note-paper-sheet')));
    final y = sheet.top + m.center.dy * sheet.width / a.paper.size.width;
    expect(y, inInclusiveRange(0, tester.view.physicalSize.height / tester.view.devicePixelRatio));
  });
}
