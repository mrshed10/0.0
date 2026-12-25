import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:arabic_pdf_editor/core/arabic/arabic_text_service.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/notebook/note_ink.dart';
import 'package:arabic_pdf_editor/core/notebook/note_layout.dart';
import 'package:arabic_pdf_editor/core/notebook/note_pdf.dart';
import 'package:arabic_pdf_editor/core/notebook/note_tags.dart';
import 'package:arabic_pdf_editor/core/notebook/notebook_files.dart';
import 'package:arabic_pdf_editor/core/notebook/notebook_repository.dart';
import 'package:arabic_pdf_editor/core/office/text_export.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_input.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_render_service.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/hive_store.dart';
import 'package:arabic_pdf_editor/features/notebook/note_export.dart';
import 'package:arabic_pdf_editor/features/notebook/note_page_screen.dart';
import 'package:arabic_pdf_editor/l10n/gen/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// The whole notebook flow on a device, through the real screen and real
/// touches: typing mixed Arabic and English on the lines, a tag, the pen,
/// the highlighter, the eraser and the lasso, a PDF inserted and written
/// on, then the PDF (native engine) and Word exports read back.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory out;

  setUpAll(() async {
    await AppPaths.init();
    await HiveStore.init();
    await FontManager.instance.init();
    out = Directory(p.join(AppPaths.instance.documents.path, 'selftest'))..createSync(recursive: true);
  });

  /// Slides to insert: two landscape pages with searchable text.
  File slides() {
    final d = sf.PdfDocument();
    d.pageSettings
      ..size = const Size(842, 595)
      ..orientation = sf.PdfPageOrientation.landscape
      ..margins.all = 0;
    for (var i = 0; i < 2; i++) {
      final g = d.pages.add().graphics;
      g.drawString(
        'Lecture 3 - Kinematics, slide ${i + 1}',
        sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 28),
        bounds: const Rect.fromLTWH(40, 40, 760, 40),
      );
      g.drawString(
        'v = d / t',
        sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 22),
        bounds: const Rect.fromLTWH(40, 160, 400, 40),
      );
    }
    final f = File(p.join(out.path, 'Lecture3.pdf'))..writeAsBytesSync(d.saveSync());
    d.dispose();
    return f;
  }

  testWidgets('notebook: text, tags, ink, inserted PDF, PDF and Word export', (tester) async {
    final hold = const bool.fromEnvironment('HOLD');
    final repo = NotebookRepository();
    final nb = repo.create(title: 'دفتر الجهاز', sectionTitle: 'فيزياء', rtl: true);
    final pg = repo.page(nb.sections.first.pages.first.id)!
      ..title = 'محاضرة الفيزياء — Physics'
      ..text = 'مراجعة ملف PDF في تطبيق OneNote قبل الامتحان\nشراء كتاب Physics 101 من المكتبة الجامعية';
    await repo.savePage(pg);
    final src = slides();
    NotePageScreen.pickPdf = () async => src.path;

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: repo),
          ChangeNotifierProvider.value(value: FontManager.instance),
        ],
        child: MaterialApp(
          locale: const Locale('ar'),
          debugShowCheckedModeBanner: false,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: NotePageScreen(pageId: pg.id),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> settle([int ms = 900]) async {
      await tester.pump(Duration(milliseconds: ms));
      await tester.pumpAndSettle();
    }

    // Typing: a third mixed line, on the paper's lines. Straight into the
    // editor: the emulator's own keyboard would push its stale copy back.
    final body = find.byKey(const ValueKey('note-body'));
    final typed = '${pg.text}\nحل التمرين 4 من chapter 3 قبل Friday';
    final field = tester.widget<EditableText>(find.descendant(of: body, matching: find.byType(EditableText)));
    field.controller.value = TextEditingValue(
      text: typed,
      selection: TextSelection.collapsed(offset: typed.length - 3),
    );
    await settle();
    // A to-do on the new line.
    await tester.tap(find.byKey(const ValueKey('tag-todo')));
    await settle();

    final p0 = repo.page(pg.id)!.paper;
    final top = NoteLayout.contentRect(p0).top, sp = p0.spacingPt;
    Offset at(String surface, Offset pt) =>
        tester.renderObject<RenderBox>(find.byKey(ValueKey('ink-input-$surface'))).localToGlobal(pt);
    Future<void> draw(List<Offset> pts, {String surface = NoteSurface.text}) async {
      final g = await tester.startGesture(at(surface, pts.first));
      for (final q in pts.skip(1)) {
        await g.moveTo(at(surface, q));
        await tester.pump(const Duration(milliseconds: 8));
      }
      await g.up();
      await settle();
    }

    List<Offset> line(Offset a, Offset b, [int n = 16]) => [for (var i = 0; i <= n; i++) Offset.lerp(a, b, i / n)!];
    Future<void> tool(String name) async {
      await tester.tap(find.byKey(ValueKey('ink-tool-$name')));
      await settle(300);
    }

    // Highlight the second line; underline the first; a circle; an extra stroke.
    final y2 = NoteLayout.slotTop(p0, NoteLayout.headerLines + 1) + sp / 2;
    await tool('highlighter');
    await draw(line(Offset(p0.size.width - 60, y2), Offset(230, y2)));
    await tool('pen');
    await draw([
      for (var x = 300.0; x <= p0.size.width - 60; x += 8) Offset(x, top + 3 * sp - 2 + (x % 16 < 8 ? 1.5 : -1.5)),
    ]);
    await draw([for (var i = 0; i <= 40; i++) Offset(140, top + 9 * sp) + Offset.fromDirection(i / 40 * 6.2832, 50)]);
    await draw(line(Offset(100, top + 14 * sp), Offset(400, top + 14 * sp)));
    expect(repo.page(pg.id)!.drawing.strokes, hasLength(4));
    // The eraser cuts the last stroke in two.
    await tool('eraser');
    await tester.tap(find.byKey(const ValueKey('eraser-partial')));
    await settle(200);
    await draw(line(Offset(250, top + 13 * sp), Offset(250, top + 15 * sp), 6));
    expect(repo.page(pg.id)!.drawing.strokes, hasLength(5));
    // The lasso takes both pieces; they move, then go.
    await tool('lasso');
    await draw([
      Offset(80, top + 12.5 * sp),
      Offset(430, top + 12.5 * sp),
      Offset(430, top + 15.5 * sp),
      Offset(80, top + 15.5 * sp),
      Offset(80, top + 12.6 * sp),
    ]);
    expect(find.byKey(const ValueKey('sel-count')), findsOneWidget);
    await draw(line(Offset(150, top + 14 * sp), Offset(150, top + 16 * sp), 6));
    await tester.tap(find.byKey(const ValueKey('sel-delete')));
    await settle();
    expect(repo.page(pg.id)!.drawing.strokes, hasLength(3));
    await tool('type');
    if (hold) await Future<void>.delayed(const Duration(seconds: 25)); // screenshot: text page

    // Insert the slides and write on the first.
    await tester.tap(find.byKey(const ValueKey('note-insert')));
    await settle(300);
    await tester.tap(find.byKey(const ValueKey('insert-pdf')));
    for (var i = 0; i < 100 && repo.page(pg.id)!.drawing.attachments.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await settle(1500);
    final att = repo.page(pg.id)!.drawing.attachments.single;
    expect(att.pages, const [Size(842, 595), Size(842, 595)]);
    final first = find.byKey(ValueKey('note-pdf-page-${att.id}-0'));
    await tester.ensureVisible(first);
    await settle(2000);
    final surface = NoteSurface.pdf(att.id, 0);
    await tool('highlighter');
    await draw(line(const Offset(40, 180), const Offset(200, 180)), surface: surface);
    await tool('pen');
    await draw([
      for (var i = 0; i <= 40; i++) const Offset(600, 300) + Offset.fromDirection(i / 40 * 6.2832, 80),
    ], surface: surface);
    await draw(line(const Offset(520, 420), const Offset(700, 420)), surface: surface);
    if (hold) await Future<void>.delayed(const Duration(seconds: 25)); // screenshot: inserted page
    await tool('type');

    final saved = repo.page(pg.id)!;
    expect(saved.text, typed);
    expect(NoteTags.at(saved.tags, 2)?.todo, isTrue);
    expect(saved.drawing.strokesOn(surface), hasLength(3));

    // PDF, with the native engine.
    final engine = await ArabicTextService.instance.engine();
    debugPrint('QA ink engine ${engine.runtimeType}');
    final bytes = await NotePdf.render(
      saved,
      locale: const Locale('ar'),
      pdfs: (f) => NotebookFiles.file(f).readAsBytesSync(),
      images: (f) => NotebookFiles.file(f).readAsBytesSync(),
    );
    final pdfPath = p.join(out.path, 'notebook_ink.pdf');
    File(pdfPath).writeAsBytesSync(bytes);
    final pages = await TextExport.extract(PdfInput(pdfPath));
    for (final (k, t) in pages.indexed) {
      debugPrint('QA ink page ${k + 1}: ${t.replaceAll('\n', ' | ')}');
    }
    debugPrint('QA ink pdf bytes=${bytes.length} pages=${pages.length} path=$pdfPath');
    expect(pages, hasLength(3));
    for (final phrase in ['محاضرة الفيزياء', 'OneNote', 'Physics 101', 'chapter 3', 'Friday', 'حل التمرين 4']) {
      expect(pages[0], contains(phrase), reason: phrase);
    }
    expect(pages[1], contains('Lecture 3 - Kinematics, slide 1'));
    expect(pages[2], contains('slide 2'));
    expect(bytes.length, lessThan(1024 * 1024));
    final pngs = await PdfRenderService.exportImages(
      PdfInput(pdfPath),
      pages: [1, 2],
      format: ExportImageFormat.png,
      dpi: 100,
    );
    debugPrint('QA ink png ${pngs.map((f) => f.path).join(',')}');

    // Word.
    final context = tester.element(find.byType(NotePageScreen));
    final docx = NoteExport.pageDocx(saved, AppLocalizations.of(context), locale: const Locale('ar'));
    final docxPath = p.join(out.path, 'notebook.docx');
    File(docxPath).writeAsBytesSync(docx);
    final xml = utf8.decode(ZipDecoder().decodeBytes(docx).findFile('word/document.xml')!.content as List<int>);
    expect(xml, contains('Physics 101'));
    expect(xml, contains('☐'));
    expect(xml, contains('Lecture3.pdf'));
    debugPrint('QA ink docx bytes=${docx.length} path=$docxPath');
    if (hold) await Future<void>.delayed(const Duration(seconds: 120));
  }, timeout: const Timeout(Duration(minutes: 20)));
}
