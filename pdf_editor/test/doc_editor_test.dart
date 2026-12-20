import 'dart:io';

import 'package:arabic_pdf_editor/core/document/doc_model.dart';
import 'package:arabic_pdf_editor/core/document/doc_repository.dart';
import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/hive_store.dart';
import 'package:arabic_pdf_editor/features/document/doc_editor_screen.dart';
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
}
