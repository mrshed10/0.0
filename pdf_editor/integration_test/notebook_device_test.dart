import 'dart:io';

import 'package:arabic_pdf_editor/core/arabic/arabic_text_service.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/notebook/note_layout.dart';
import 'package:arabic_pdf_editor/core/notebook/note_pdf.dart';
import 'package:arabic_pdf_editor/core/notebook/note_tags.dart';
import 'package:arabic_pdf_editor/core/notebook/notebook_model.dart';
import 'package:arabic_pdf_editor/core/notebook/notebook_repository.dart';
import 'package:arabic_pdf_editor/core/office/text_export.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_input.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_render_service.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/hive_store.dart';
import 'package:arabic_pdf_editor/features/notebook/note_page_screen.dart';
import 'package:arabic_pdf_editor/l10n/gen/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

/// On-device check of notebook mode with the native text engine: mixed
/// Arabic and English text on the paper's lines, in the editor and in the
/// PDF, with tags, and the PDF's text layer read back.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory out;

  setUpAll(() async {
    await AppPaths.init();
    await HiveStore.init();
    await FontManager.instance.init();
    out = Directory(p.join(AppPaths.instance.documents.path, 'selftest'))..createSync(recursive: true);
  });

  const paragraphs = [
    'مراجعة ملف PDF في تطبيق OneNote قبل الامتحان',
    'شراء كتاب Physics 101 من المكتبة الجامعية',
    'هل موعد التسليم يوم 15 مارس 2026؟',
    'ملاحظات المحاضرة: السرعة تساوي المسافة على الزمن، والتسارع هو معدل تغيّر السرعة مع الزمن. '
        'Velocity = distance / time. نستخدم النظام الدولي للوحدات SI في كل الحسابات.',
  ];

  NotePage page() {
    // Enough text for two sheets.
    final text = [...paragraphs, for (var i = 0; i < 40; i++) 'الفقرة ${i + 1}: ${paragraphs[i % 4]}'].join('\n');
    return NotePage(
      id: 'device',
      created: DateTime(2026, 12, 25, 9, 30),
      updated: DateTime(2026, 12, 25),
      title: 'محاضرة الفيزياء — Physics',
      text: text,
      tags: [
        NoteTag(paragraph: 0, todo: true, done: true),
        NoteTag(paragraph: 1, todo: true, flag: NoteFlag.important),
        NoteTag(paragraph: 2, flag: NoteFlag.question),
        NoteTag(paragraph: 3, flag: NoteFlag.later),
      ],
    );
  }

  test('pdf: mixed text on its lines, tags as shapes, text layer intact', () async {
    final engine = await ArabicTextService.instance.engine();
    debugPrint('QA notebook engine ${engine.runtimeType}');
    final tagged = page();
    final plain = page()..tags = [];
    final family = FontManager.instance.byId(tagged.fontId).family;
    final r = NoteLayout.paginate(tagged, family, locale: const Locale('ar'));
    final drawn = <(int, String, Rect, double)>[];
    final bytes = await NotePdf.render(
      tagged,
      locale: const Locale('ar'),
      onDraw: (s, t, b, y) => drawn.add((s, t, b, y)),
    );
    final path = p.join(out.path, 'notebook.pdf');
    File(path).writeAsBytesSync(bytes);
    final plainPath = p.join(out.path, 'notebook_plain.pdf');
    File(plainPath).writeAsBytesSync(await NotePdf.render(plain, locale: const Locale('ar')));
    debugPrint('QA notebook sheets=${r.sheetCount} lines=${r.lines.length} bytes=${bytes.length} pdf=$path');
    // All lines are rendered in one native batch, so each font is embedded
    // once, not once per line (that made two pages weigh 14 MB), and identical copies are merged.
    expect(bytes.length, lessThan(1024 * 1024));

    // Every body line drawn on its slot, at the paper's spacing.
    final body = drawn.sublist(2);
    var i = 0;
    for (final (s, lines) in r.sheets.indexed) {
      for (final (k, l) in lines.indexed) {
        if (l.printed.trim().isEmpty) continue;
        final slot = (s == 0 ? NoteLayout.headerLines : 0) + k;
        expect(body[i].$1, s);
        expect(body[i].$2, l.printed);
        expect(body[i].$4, closeTo(NoteLayout.slotTop(tagged.paper, slot) + r.baseline, 1e-6));
        // Inside the writing area, right-aligned.
        final c = NoteLayout.contentRect(tagged.paper);
        expect(body[i].$3.right, closeTo(c.right, 0.01));
        expect(body[i].$3.left, greaterThanOrEqualTo(c.left - 1.5), reason: l.printed);
        i++;
      }
    }

    final pages = await TextExport.extract(PdfInput(path));
    final plainPages = await TextExport.extract(PdfInput(plainPath));
    for (final (k, t) in pages.indexed) {
      debugPrint('QA notebook page ${k + 1}: ${t.replaceAll('\n', ' | ')}');
    }
    expect(pages.length, r.sheetCount);
    // Tags add nothing to the text layer.
    expect(pages, plainPages);
    final all = pages.join('\n');
    for (final phrase in [
      'محاضرة الفيزياء',
      'Physics',
      'مراجعة ملف',
      'OneNote',
      'PDF',
      'قبل الامتحان',
      'Physics 101',
      'المكتبة الجامعية',
      '2026',
      'Velocity',
      'النظام الدولي للوحدات',
    ]) {
      expect(all, contains(phrase), reason: phrase);
    }
    final pngs = await PdfRenderService.exportImages(
      PdfInput(path),
      pages: [1],
      format: ExportImageFormat.png,
      dpi: 110,
    );
    debugPrint('QA notebook png ${pngs.map((f) => f.path).join(',')}');
    // The native engine is slow on an emulator without acceleration.
  }, timeout: const Timeout(Duration(minutes: 15)));

  testWidgets('editor: mixed text breaks exactly as the PDF, on the lines', (tester) async {
    final repo = NotebookRepository();
    final nb = repo.create(title: 'دفتر الجهاز', sectionTitle: 'فيزياء', rtl: true);
    final pg = repo.page(nb.sections.first.pages.first.id)!;
    final src = page();
    pg
      ..title = src.title
      ..text = src.text
      ..tags = src.tags;
    await repo.savePage(pg);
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
    final family = FontManager.instance.byId(pg.fontId).family;
    final lines = NoteLayout.paginate(repo.page(pg.id)!, family, locale: const Locale('ar')).lines.toList();
    final editor = tester
        .state<EditableTextState>(
          find.descendant(of: find.byKey(const ValueKey('note-body')), matching: find.byType(EditableText)),
        )
        .renderEditable;
    var checked = 0;
    for (final l in lines) {
      if (l.end == l.start) continue;
      expect(editor.getLineAtOffset(TextPosition(offset: l.start)).start, l.start, reason: l.printed);
      expect(editor.getLineAtOffset(TextPosition(offset: l.end - 1)).start, l.start, reason: l.printed);
      checked++;
    }
    final k = NoteLayout.layoutScale(pg.paper);
    final shown = lines.length > NoteLayout.firstSheetLines(pg.paper)
        ? lines.length
        : NoteLayout.firstSheetLines(pg.paper);
    expect(editor.size.height / k, closeTo(shown * pg.paper.spacingPt, 1e-6));
    debugPrint('QA notebook editor lines checked=$checked of ${lines.length}, scale=$k');
    if (const bool.fromEnvironment('HOLD')) await Future<void>.delayed(const Duration(seconds: 90));
  });
}
