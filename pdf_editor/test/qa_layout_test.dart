// QA audit: every main screen and every tool screen must lay out without
// overflow or exceptions on phones and tablets, in portrait and landscape,
// in Arabic (RTL) and English, and with a larger system text size.
import 'dart:io';

import 'package:arabic_pdf_editor/app/app.dart';
import 'package:arabic_pdf_editor/app/modules.dart';
import 'package:arabic_pdf_editor/app/settings_controller.dart';
import 'package:arabic_pdf_editor/core/notebook/notebook_repository.dart';
import 'package:arabic_pdf_editor/core/cv/cv_repository.dart';
import 'package:arabic_pdf_editor/core/document/doc_repository.dart';
import 'package:arabic_pdf_editor/core/sheet/sheet_repository.dart';
import 'package:arabic_pdf_editor/core/slides/deck_repository.dart';
import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/hive_store.dart';
import 'package:arabic_pdf_editor/core/storage/library_repository.dart';
import 'package:arabic_pdf_editor/core/templates/user_templates.dart';
import 'package:arabic_pdf_editor/features/signatures/signature_repository.dart';
import 'package:arabic_pdf_editor/l10n/gen/app_localizations.dart';
import 'package:flutter/rendering.dart' show RenderParagraph, RenderSliverGrid;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

const _sizes = <String, Size>{
  'small phone portrait': Size(320, 568),
  'phone portrait': Size(360, 780),
  'phone landscape': Size(780, 360),
  'tablet portrait': Size(800, 1280),
  'tablet landscape': Size(1280, 800),
};

void _setSize(WidgetTester tester, Size logical) {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = logical * 2;
  addTearDown(tester.view.reset);
}

Widget _providers(Widget child) => MultiProvider(
  providers: [
    ChangeNotifierProvider(create: (_) => SettingsController()),
    ChangeNotifierProvider(create: (_) => LibraryRepository()),
    ChangeNotifierProvider(create: (_) => SignatureRepository()),
    ChangeNotifierProvider(create: (_) => DocRepository()),
    ChangeNotifierProvider(create: (_) => SheetRepository()),
    ChangeNotifierProvider(create: (_) => DeckRepository()),
    ChangeNotifierProvider(create: (_) => NotebookRepository()),
    ChangeNotifierProvider(create: (_) => CvRepository()),
    ChangeNotifierProvider(create: (_) => UserTemplateRepository()),
    ChangeNotifierProvider.value(value: FontManager.instance),
  ],
  child: child,
);

Widget _app(Widget home, Locale locale, double textScale) => _providers(
  MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: home,
  ),
);

/// Collects layout errors (overflow etc.) instead of failing on the first.
Future<List<String>> _pumpAndCollect(WidgetTester tester, Widget w) async {
  final errors = <String>[];
  final old = FlutterError.onError;
  FlutterError.onError = (d) => errors.add(_describe(d));
  try {
    await tester.pumpWidget(w);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  } finally {
    FlutterError.onError = old;
  }
  final e = tester.takeException();
  if (e != null) errors.add('$e'.split('\n').first);
  return errors;
}

void main() {
  late Directory tmp;

  setUpAll(() async {
    tmp = Directory.systemTemp.createTempSync('qa_layout');
    AppPaths.initForTesting(tmp);
    Hive.init('${tmp.path}/hive');
    await Future.wait([
      Hive.openBox<Map>(HiveStore.recentBox),
      Hive.openBox<Map>(HiveStore.fontsBox),
      Hive.openBox<Map>(HiveStore.signaturesBox),
      Hive.openBox(HiveStore.settingsBox),
      Hive.openBox<Map>(HiveStore.documentsBox),
      Hive.openBox<Map>(HiveStore.editProjectsBox),
      Hive.openBox<Map>(HiveStore.cvBox),
      Hive.openBox<Map>(HiveStore.workbooksBox),
      Hive.openBox<Map>(HiveStore.decksBox),
      Hive.openBox<Map>(HiveStore.notebooksBox),
      Hive.openBox<Map>(HiveStore.notePagesBox),
    ]);
    await HiveStore.settings.put('consentVersion', 999);
    FontManager.instance.debugSetFonts([
      AppFont(
        id: FontManager.defaultFontId,
        displayName: 'Naskh',
        family: 'NotoNaskhArabic',
        path: File('assets/fonts/NotoNaskhArabic-Regular.ttf').absolute.path,
        builtin: true,
      ),
    ]);
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final ch in ['arabic_pdf/intent', 'arabic_pdf/text_engine', 'arabic_pdf/image', 'arabic_pdf/ocr']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel(ch),
        (_) async => null,
      );
    }
  });

  tearDownAll(() async {
    await Hive.close();
    tmp.deleteSync(recursive: true);
  });

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    for (final (locale, scale) in [(const Locale('ar'), 1.0), (const Locale('en'), 1.0), (const Locale('ar'), 1.3)]) {
      testWidgets('home tabs lay out: $name, ${locale.languageCode}, text ×$scale', (tester) async {
        _setSize(tester, size);
        final errors = await _pumpAndCollect(tester, _app(const HomeShell(), locale, scale));
        final tablet = size.shortestSide >= 600 || size.width >= 600;
        // Adaptive navigation: bottom bar on narrow screens, rail on wide ones.
        expect(find.byType(NavigationBar), tablet ? findsNothing : findsOneWidget);
        expect(find.byType(NavigationRail), tablet ? findsOneWidget : findsNothing);
        // Visit every tab.
        for (var i = 0; i < 5; i++) {
          final targets = tablet ? find.byType(NavigationRailDestination) : find.byType(NavigationDestination);
          if (tablet) {
            final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
            rail.onDestinationSelected!(i);
          } else {
            await tester.tap(targets.at(i));
          }
          errors.addAll(await _pumpFrames(tester));
        }
        expect(errors, isEmpty, reason: errors.join('\n'));
      });
    }
  }

  for (final (locale, scale) in [(const Locale('ar'), 1.0), (const Locale('en'), 1.0), (const Locale('ar'), 1.3)]) {
    testWidgets('library title fits beside its actions: ${locale.languageCode}, text ×$scale', (tester) async {
      _setSize(tester, _sizes['small phone portrait']!);
      await _pumpAndCollect(tester, _app(const HomeShell(), locale, scale));
      final l = lookupAppLocalizations(locale);
      final title = find.descendant(of: find.byType(AppBar), matching: find.text(l.appTitle));
      expect(title, findsOneWidget);
      final p = tester.renderObject<RenderParagraph>(title);
      expect(p.didExceedMaxLines, isFalse, reason: 'the title is cut off');
      expect(p.size.width, greaterThanOrEqualTo(p.getMaxIntrinsicWidth(double.infinity) - 0.5));

      // Everything the app creates is in one menu.
      await tester.tap(find.byKey(const ValueKey('library-create')));
      await tester.pumpAndSettle();
      for (final k in ['document', 'sheets', 'decks', 'notebook', 'canvas']) {
        expect(find.byKey(ValueKey('create-$k')), findsOneWidget);
      }
    });
  }

  testWidgets('tools grid: one column on phones, two+ in landscape/tablet', (tester) async {
    for (final (size, cols) in [(const Size(360, 780), 1), (const Size(780, 360), 2), (const Size(1280, 800), 3)]) {
      _setSize(tester, size);
      await _pumpAndCollect(tester, _app(const HomeShell(), const Locale('ar'), 1.0));
      final rail = find.byType(NavigationRail);
      if (rail.evaluate().isNotEmpty) {
        tester.widget<NavigationRail>(rail).onDestinationSelected!(1);
      } else {
        await tester.tap(find.byType(NavigationDestination).at(1));
      }
      await _pumpFrames(tester);
      final grid = tester.renderObject<RenderSliverGrid>(find.byType(SliverGrid).first);
      final cross = grid.constraints.crossAxisExtent;
      final delegate =
          (tester.widget<SliverGrid>(find.byType(SliverGrid).first).gridDelegate
              as SliverGridDelegateWithMaxCrossAxisExtent);
      final n = (cross / (delegate.maxCrossAxisExtent + delegate.crossAxisSpacing)).ceil();
      expect(n, cols, reason: '$size');
    }
  });

  for (final MapEntry(key: name, value: size) in {
    'small phone portrait': _sizes['small phone portrait']!,
    'phone landscape': _sizes['phone landscape']!,
    'tablet landscape': _sizes['tablet landscape']!,
  }.entries) {
    testWidgets('every tool screen lays out: $name', (tester) async {
      _setSize(tester, size);
      final problems = <String>[];
      for (final t in moduleRegistry.tools.where((t) => t.available)) {
        final errors = await _pumpAndCollect(tester, _app(Builder(builder: t.builder!), const Locale('ar'), 1.0));
        if (errors.isNotEmpty) problems.add('${t.id}: ${errors.toSet().join(' | ')}');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  }
}

Future<List<String>> _pumpFrames(WidgetTester tester) async {
  final errors = <String>[];
  final old = FlutterError.onError;
  FlutterError.onError = (d) => errors.add(_describe(d));
  try {
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  } finally {
    FlutterError.onError = old;
  }
  final e = tester.takeException();
  if (e != null) errors.add('$e'.split('\n').first);
  return errors;
}

String _describe(FlutterErrorDetails d) {
  final first = d.exceptionAsString().split('\n').first;
  final where = RegExp(r'file:///\S*?/(lib/\S+)').firstMatch(d.toString())?.group(1);
  return where == null ? first : '$first @ $where';
}
