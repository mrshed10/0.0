import 'dart:io';
import 'dart:typed_data';

import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/notebook/note_ink.dart';
import 'package:arabic_pdf_editor/core/notebook/note_layout.dart';
import 'package:arabic_pdf_editor/core/notebook/note_pdf.dart';
import 'package:arabic_pdf_editor/core/notebook/note_tags.dart';
import 'package:arabic_pdf_editor/core/notebook/notebook_files.dart';
import 'package:arabic_pdf_editor/core/notebook/notebook_model.dart';
import 'package:arabic_pdf_editor/core/notebook/notebook_repository.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/hive_store.dart';
import 'package:arabic_pdf_editor/features/notebook/note_ink_layer.dart';
import 'package:arabic_pdf_editor/features/notebook/note_page_screen.dart';
import 'package:arabic_pdf_editor/l10n/gen/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:provider/provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'notebook_fixtures.dart';

void main() {
  late NotebookRepository repo;
  late Directory root;

  setUpAll(() async {
    root = Directory.systemTemp.createTempSync('notebook_ink_screen');
    AppPaths.initForTesting(root);
    Hive.init(root.path);
    await loadNotebookFonts();
    await rx.pdfrxInitialize();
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

  NotePage seed(String text, {List<NoteTag> tags = const []}) {
    final nb = repo.create(title: 'دفتر', sectionTitle: 'قسم', rtl: true);
    final page = repo.page(nb.sections.first.pages.first.id)!
      ..title = 'محاضرة'
      ..text = text
      ..tags = [for (final t in tags) t.copy()];
    Hive.box<Map>(HiveStore.notePagesBox).put(page.id, page.toMap());
    return page;
  }

  const text = 'السطر الأول من الملاحظات\nالسطر الثاني Physics 101\nالسطر الثالث';

  Future<void> tool(WidgetTester tester, String name) async {
    expect(tester.getRect(find.byKey(ValueKey('ink-tool-$name'))).right, lessThanOrEqualTo(392), reason: 'on screen');
    await tester.tap(find.byKey(ValueKey('ink-tool-$name')));
    await tester.pumpAndSettle();
  }

  /// Where point [p] of [surface] is on the screen.
  Offset at(WidgetTester tester, String surface, Offset p) =>
      tester.renderObject<RenderBox>(find.byKey(ValueKey('ink-input-$surface'))).localToGlobal(p);

  Future<void> draw(WidgetTester tester, List<Offset> pts, {String surface = NoteSurface.text}) async {
    final g = await tester.startGesture(at(tester, surface, pts.first));
    for (final p in pts.skip(1)) {
      await g.moveTo(at(tester, surface, p));
    }
    await g.up();
    // Lets the debounced save run, so the repository has it.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  List<Offset> line(Offset a, Offset b, [int n = 12]) => [for (var i = 0; i <= n; i++) Offset.lerp(a, b, i / n)!];

  Future<void> settleSave(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  NoteDrawing saved(NotePage page) => repo.page(page.id)!.drawing;

  testWidgets('the pen draws where the finger goes, in page points; text and tags stay', (tester) async {
    final tags = [NoteTag(paragraph: 1, todo: true)];
    final page = seed(text, tags: tags);
    await pump(tester, NotePageScreen(pageId: page.id));
    expect(find.byKey(const ValueKey('ink-input-text')), findsNothing, reason: 'typing mode: the text takes the taps');

    await tool(tester, 'pen');
    await tester.tap(find.byKey(const ValueKey('ink-color-2')));
    await tester.ensureVisible(find.byKey(const ValueKey('ink-width-3')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ink-width-3')));
    await tester.pump();
    final pts = line(const Offset(120, 200), const Offset(400, 260));
    await draw(tester, pts);
    await settleSave(tester);

    final d = saved(page);
    expect(d.strokes, hasLength(1));
    final s = d.strokes.single;
    expect(s.surface, NoteSurface.text);
    expect(s.highlighter, isFalse);
    expect(s.width, 4.0);
    expect(s.color, const Color(0xFFD32F2F));
    expect((s.points.first - pts.first).distance, lessThan(0.5));
    expect((s.points.last - pts.last).distance, lessThan(0.5));
    final back = repo.page(page.id)!;
    expect(back.text, text);
    expect(back.tags.single.todo, isTrue);

    // Undo and redo the drawing only.
    await tester.tap(find.byKey(const ValueKey('ink-undo')));
    await settleSave(tester);
    expect(saved(page).strokes, isEmpty);
    expect(repo.page(page.id)!.text, text);
    await tester.tap(find.byKey(const ValueKey('ink-redo')));
    await settleSave(tester);
    expect(saved(page).strokes, hasLength(1));

    // Back to typing: no layer takes the fingers any more.
    await tool(tester, 'type');
    expect(find.byKey(const ValueKey('ink-input-text')), findsNothing);
    expect(find.byKey(const ValueKey('tag-todo')), findsOneWidget);
  });

  testWidgets('the highlighter is see-through and drawn under the text', (tester) async {
    final page = seed(text);
    await pump(tester, NotePageScreen(pageId: page.id));
    await tool(tester, 'highlighter');
    await tester.tap(find.byKey(const ValueKey('ink-color-1')));
    await tester.pump();
    final y = NoteLayout.slotTop(page.paper, NoteLayout.headerLines) + page.paper.spacingPt / 2;
    await draw(tester, line(Offset(80, y), Offset(500, y)));
    await settleSave(tester);
    final s = saved(page).strokes.single;
    expect(s.highlighter, isTrue);
    expect(s.width, 12);
    expect(s.paint.a, lessThan(0.5));

    // The highlighter layer sits inside the paper, under the text fields;
    // the pen layer over them.
    final sheet = find.byKey(const ValueKey('note-paper-sheet'));
    final under = find.descendant(
      of: sheet,
      matching: find.byWidgetPredicate((w) => w is InkStrokesLayer && w.highlighters),
    );
    expect(under, findsOneWidget);
    expect(
      find.descendant(of: sheet, matching: find.byWidgetPredicate((w) => w is InkStrokesLayer && !w.highlighters)),
      findsNothing,
    );
    final layers = tester.widgetList(find.byType(Stack)).toList();
    expect(layers, isNotEmpty);
  });

  testWidgets('the eraser takes whole strokes or just the part it passes', (tester) async {
    final page = seed(text);
    await pump(tester, NotePageScreen(pageId: page.id));
    await tool(tester, 'pen');
    await draw(tester, line(const Offset(100, 300), const Offset(400, 300)));
    await draw(tester, line(const Offset(100, 360), const Offset(400, 360)));
    await tool(tester, 'eraser');
    // Whole: a touch anywhere on the first takes all of it.
    await draw(tester, [const Offset(250, 300), const Offset(252, 301)]);
    expect(saved(page).strokes, hasLength(1));
    // Part: a cut through the middle leaves two pieces.
    await tester.tap(find.byKey(const ValueKey('eraser-partial')));
    await tester.pump();
    await draw(tester, line(const Offset(250, 340), const Offset(250, 380), 6));
    await settleSave(tester);
    final left = saved(page).strokes;
    expect(left, hasLength(2));
    expect(left.every((s) => s.points.every((p) => (p.dx - 250).abs() > 4)), isTrue);
    // Each eraser swipe is one undo step.
    await tester.tap(find.byKey(const ValueKey('ink-undo')));
    await settleSave(tester);
    expect(saved(page).strokes, hasLength(1));
    expect(saved(page).strokes.single.points.length, greaterThan(10));
  });

  testWidgets('lasso: select, move, resize, turn, copy and delete', (tester) async {
    final page = seed(text);
    await pump(tester, NotePageScreen(pageId: page.id));
    await tool(tester, 'pen');
    await draw(tester, line(const Offset(150, 300), const Offset(250, 340)));
    await draw(tester, line(const Offset(400, 500), const Offset(480, 520)));
    await tool(tester, 'lasso');
    expect(find.text('ارسم حول ما تريد تحديده، أو انقر عليه.'), findsOneWidget);
    // Around the first stroke only.
    await draw(tester, [
      const Offset(120, 270),
      const Offset(290, 270),
      const Offset(290, 370),
      const Offset(120, 370),
      const Offset(120, 272),
    ]);
    expect(find.byKey(const ValueKey('sel-count')), findsOneWidget);
    expect(find.text('عنصر واحد محدّد'), findsOneWidget);
    final id = saved(page).strokes.first.id;

    // Drag from inside the selection: it moves with the finger.
    final before = saved(page).strokes.first.points.first;
    await draw(tester, line(const Offset(200, 320), const Offset(230, 380), 4));
    final moved = repo.page(page.id)!.drawing.strokes.firstWhere((s) => s.id == id).points.first;
    expect((moved - before - const Offset(30, 60)).distance, lessThan(0.5));
    expect(saved(page).strokes.last.points.first, const Offset(400, 500), reason: 'the other stroke stays');

    // The corner handle scales about the centre: the line and its
    // thickness double.
    final box = saved(page).boundsOf({id})!.inflate(4);
    final c = box.center;
    await draw(tester, line(box.bottomRight, c + (box.bottomRight - c) * 2, 6));
    final grown = saved(page).boundsOf({id})!;
    expect(grown.width, closeTo((box.width - 8) * 2, 0.5));
    expect(grown.center.dx, closeTo(c.dx, 0.5));
    expect(saved(page).strokes.firstWhere((s) => s.id == id).width, closeTo(1.6 * 2, 0.05));

    // A quarter turn; then a copy; then delete the copy.
    await tester.tap(find.byKey(const ValueKey('sel-rotate')));
    await tester.pump(const Duration(seconds: 1));
    final turned = saved(page).boundsOf({id})!;
    expect(turned.width, closeTo(grown.height, 0.5));
    expect(turned.center.dx, closeTo(grown.center.dx, 0.5));
    await tester.tap(find.byKey(const ValueKey('sel-duplicate')));
    await tester.pump(const Duration(seconds: 1));
    expect(saved(page).strokes, hasLength(3));
    await tester.tap(find.byKey(const ValueKey('sel-delete')));
    await settleSave(tester);
    expect(saved(page).strokes, hasLength(2));
    expect(find.byKey(const ValueKey('sel-count')), findsNothing);

    // A tap selects what is under it.
    await draw(tester, [const Offset(440, 510)]);
    expect(find.text('عنصر واحد محدّد'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sel-clear')));
    await tester.pump();
    expect(find.byKey(const ValueKey('sel-count')), findsNothing);

    // Undo walks back delete, copy, turn, scale and move, one by one.
    for (var i = 0; i < 5; i++) {
      await tester.tap(find.byKey(const ValueKey('ink-undo')));
      await tester.pump();
    }
    await settleSave(tester);
    expect(saved(page).strokes, hasLength(2));
    expect(saved(page).strokes.first.points.first, before);
    expect(repo.page(page.id)!.text, text);
  });

  testWidgets('two fingers scroll the page and draw nothing', (tester) async {
    final page = seed(longArabicText(paragraphs: 60));
    await pump(tester, NotePageScreen(pageId: page.id));
    await tool(tester, 'pen');
    final scroll = tester.state<ScrollableState>(
      find.descendant(of: find.byKey(const ValueKey('note-scroll')), matching: find.byType(Scrollable)).first,
    );
    expect(scroll.position.pixels, 0);
    final a = at(tester, NoteSurface.text, const Offset(200, 400));
    final b = at(tester, NoteSurface.text, const Offset(350, 420));
    final g1 = await tester.startGesture(a, pointer: 1);
    await g1.moveBy(const Offset(0, -20));
    final g2 = await tester.startGesture(b, pointer: 2);
    for (var i = 0; i < 10; i++) {
      await g1.moveBy(const Offset(0, -30));
      await g2.moveBy(const Offset(0, -30));
    }
    await g1.up();
    await g2.up();
    await tester.pump(const Duration(seconds: 1));
    expect(scroll.position.pixels, closeTo(300, 1));
    expect(repo.page(page.id)!.drawing.strokes, isEmpty, reason: 'the first finger\'s line is dropped');
    // One finger, in drawing mode, never scrolls.
    await draw(tester, line(const Offset(100, 700), const Offset(100, 500)));
    expect(scroll.position.pixels, closeTo(300, 1));
    expect(repo.page(page.id)!.drawing.strokes, hasLength(1));
  });

  testWidgets('a quick table: insert, fill in, resize, edit again; its text is searchable in the PDF', (tester) async {
    final page = seed(text);
    await pump(tester, NotePageScreen(pageId: page.id));
    await tester.tap(find.byKey(const ValueKey('note-insert')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('insert-table')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('cell-2-2')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('table-columns-less')));
    await tester.pump();
    expect(find.byKey(const ValueKey('cell-0-2')), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('cell-0-0')), 'المادة');
    await tester.enterText(find.byKey(const ValueKey('cell-0-1')), 'Grade');
    await tester.enterText(find.byKey(const ValueKey('cell-1-0')), 'الفيزياء');
    await tester.enterText(find.byKey(const ValueKey('cell-1-1')), 'Physics 101');
    await tester.tap(find.byKey(const ValueKey('table-done')));
    await settleSave(tester);

    final t = saved(page).boxes.single as NoteTable;
    expect(t.rows, 3);
    expect(t.columns, 2);
    expect(t.cells[1], ['الفيزياء', 'Physics 101']);
    expect(t.header, isTrue);
    expect(find.text('Physics 101'), findsOneWidget, reason: 'drawn on the page');
    // Inserting selects it, with the lasso: it can be edited again.
    expect(find.byKey(const ValueKey('sel-edit-table')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sel-edit-table')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('table-rows-less')));
    await tester.tap(find.byKey(const ValueKey('table-header')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('table-done')));
    await settleSave(tester);
    final t2 = saved(page).boxes.single as NoteTable;
    expect(t2.rows, 2);
    expect(t2.header, isFalse);
    expect(t2.rect.height, closeTo(t.rect.height * 2 / 3, 0.01), reason: 'rows keep their height');
    expect(repo.page(page.id)!.text, text);

    final pdf = await tester.runAsync(() => NotePdf.render(repo.page(page.id)!));
    final doc = sf.PdfDocument(inputBytes: pdf!);
    final found = sf.PdfTextExtractor(doc).extractText();
    doc.dispose();
    expect(found, contains('Physics 101'));
    expect(found, contains('Grade'));
  });

  testWidgets('a picture: copied in, placed, saved, and gone from disk once unused', (tester) async {
    final page = seed(text);
    final src = File('${root.path}/photo.png');
    final pic = img.Image(width: 200, height: 100);
    img.fill(pic, color: img.ColorRgb8(30, 140, 60));
    src.writeAsBytesSync(img.encodePng(pic));
    final original = NotePageScreen.pickImage;
    NotePageScreen.pickImage = () async => src.path;
    addTearDown(() => NotePageScreen.pickImage = original);

    await pump(tester, NotePageScreen(pageId: page.id));
    await tester.tap(find.byKey(const ValueKey('note-insert')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('insert-image')));
      for (var i = 0; i < 20 && find.byType(Image).evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await settleSave(tester);
    final im = saved(page).boxes.single as NoteImage;
    expect(im.rect.width / im.rect.height, closeTo(2, 0.01));
    expect(im.surface, NoteSurface.text);
    final kept = NotebookFiles.file(im.file);
    expect(kept.existsSync(), isTrue);
    expect(kept.path, isNot(src.path));
    expect(find.byKey(ValueKey('note-box-${im.id}')), findsOneWidget);

    // Delete it; leaving the page lets the file go.
    await tester.tap(find.byKey(const ValueKey('sel-delete')));
    await settleSave(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    expect(kept.existsSync(), isFalse);
    expect(src.existsSync(), isTrue, reason: 'the original is never touched');
  });

  testWidgets('an inserted PDF: its pages follow the text, take ink, export, and can be removed', (tester) async {
    final page = seed(text);
    final src = File('${root.path}/slides.pdf');
    final doc = sf.PdfDocument();
    doc.pageSettings
      ..size = const Size(400, 300)
      ..orientation = sf.PdfPageOrientation.landscape
      ..margins.all = 0;
    for (var i = 0; i < 2; i++) {
      doc.pages.add().graphics.drawString(
        'Slide ${i + 1} vectors',
        sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 18),
        bounds: const Rect.fromLTWH(20, 20, 300, 30),
      );
    }
    src.writeAsBytesSync(doc.saveSync());
    doc.dispose();
    final original = NotePageScreen.pickPdf;
    NotePageScreen.pickPdf = () async => src.path;
    addTearDown(() => NotePageScreen.pickPdf = original);

    await pump(tester, NotePageScreen(pageId: page.id));
    await tester.tap(find.byKey(const ValueKey('note-insert')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('insert-pdf')));
      for (var i = 0; i < 40 && find.byType(PdfPageImage).evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await settleSave(tester);
    final a = repo.page(page.id)!.drawing.attachments.single;
    expect(a.pages, const [Size(400, 300), Size(400, 300)]);
    expect(a.name, 'slides.pdf');
    expect(find.text('محاضرة'), findsWidgets);
    expect(find.byKey(ValueKey('note-pdf-page-${a.id}-0')), findsOneWidget);
    // The sheet count includes its pages.
    expect(find.text('3 أوراق'), findsOneWidget);

    // Write on its first page.
    final surface = NoteSurface.pdf(a.id, 0);
    await tool(tester, 'pen');
    await tester.ensureVisible(find.byKey(ValueKey('note-pdf-page-${a.id}-0')));
    await tester.pumpAndSettle();
    await draw(tester, line(const Offset(40, 150), const Offset(300, 160)), surface: surface);
    await tool(tester, 'highlighter');
    await draw(tester, line(const Offset(20, 35), const Offset(250, 35)), surface: surface);
    await settleSave(tester);
    final d = saved(page);
    expect(d.strokes.map((s) => (s.surface, s.highlighter)), [(surface, false), (surface, true)]);
    expect((d.strokes.first.points.first - const Offset(40, 150)).distance, lessThan(0.5));

    // Export: text sheet, then the two slides with their own text.
    final pdf = await tester.runAsync(
      () => NotePdf.render(repo.page(page.id)!, pdfs: (f) => NotebookFiles.file(f).readAsBytesSync()),
    );
    final out = await tester.runAsync(() async {
      final r = await rx.PdfDocument.openData(pdf!);
      final texts = [for (final p in r.pages) (await p.loadText())?.fullText ?? ''];
      await r.dispose();
      return texts;
    });
    expect(out, hasLength(3));
    // (Word order of mixed lines in PDFium is checked on the device, with
    // the native engine; here the fallback engine draws the text.)
    expect(out![0], allOf(contains('السطر الثاني'), contains('Physics'), contains('101')));
    expect(out[1], contains('Slide 1 vectors'));
    expect(out[2], contains('Slide 2 vectors'));

    // Remove it, with what was written on it; undo brings it all back.
    await tester.tap(find.byKey(ValueKey('note-pdf-remove-${a.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('note-pdf-remove-ok')));
    await settleSave(tester);
    expect(saved(page).attachments, isEmpty);
    expect(saved(page).strokes, isEmpty);
    expect(find.byKey(ValueKey('note-pdf-page-${a.id}-0')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('ink-undo')));
    await settleSave(tester);
    expect(saved(page).attachments, hasLength(1));
    expect(saved(page).strokes, hasLength(2));
    expect(NotebookFiles.file(a.file).existsSync(), isTrue);
  });

  testWidgets('a password-protected PDF is refused with a message', (tester) async {
    final page = seed(text);
    final src = File('${root.path}/locked.pdf');
    final doc = sf.PdfDocument();
    doc.pages.add();
    doc.security.userPassword = 'secret';
    src.writeAsBytesSync(doc.saveSync());
    doc.dispose();
    final original = NotePageScreen.pickPdf;
    NotePageScreen.pickPdf = () async => src.path;
    addTearDown(() => NotePageScreen.pickPdf = original);
    final before = NotebookFiles.dir.existsSync() ? NotebookFiles.dir.listSync().length : 0;

    await pump(tester, NotePageScreen(pageId: page.id));
    await tester.tap(find.byKey(const ValueKey('note-insert')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('insert-pdf')));
      for (var i = 0; i < 40 && find.byType(SnackBar).evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    expect(find.textContaining('كلمة مرور'), findsOneWidget);
    expect(repo.page(page.id)!.drawing.attachments, isEmpty);
    final after = NotebookFiles.dir.existsSync() ? NotebookFiles.dir.listSync().length : 0;
    expect(after, before, reason: 'nothing is copied in');
  });

  testWidgets('drawing below the text adds sheets; English UI too', (tester) async {
    final page = seed(text);
    final p = page.paper;
    final top = NoteLayout.contentRect(p).top, sp = p.spacingPt, per = NoteLayout.linesPerSheet(p);
    // Saved ink far down: the editor makes room for it.
    page.drawing.strokes.add(
      NoteStroke(
        id: 'far',
        surface: NoteSurface.text,
        points: line(Offset(100, top + (per + 5) * sp), Offset(300, top + (per + 5) * sp)),
        color: const Color(0xFF000000),
        width: 2,
      ),
    );
    Hive.box<Map>(HiveStore.notePagesBox).put(page.id, page.toMap());
    await pump(tester, NotePageScreen(pageId: page.id));
    expect(find.text('ورقتان'), findsOneWidget);
    final sheet = tester.getSize(find.byKey(const ValueKey('note-paper-sheet')));
    expect(sheet.height, greaterThan(top + (per + 5) * sp));
  });
}
