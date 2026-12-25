import 'dart:io';
import 'dart:typed_data';

import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/slides/deck_repository.dart';
import 'package:arabic_pdf_editor/core/slides/slide_model.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/hive_store.dart';
import 'package:arabic_pdf_editor/features/slides/decks_screen.dart';
import 'package:arabic_pdf_editor/l10n/gen/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  late DeckRepository repo;

  setUpAll(() async {
    final dir = Directory.systemTemp.createTempSync('deck_editor_test');
    AppPaths.initForTesting(dir);
    Hive.init(dir.path);
    FontManager.instance.debugSetFonts([
      AppFont(
        id: FontManager.defaultFontId,
        displayName: 'Naskh',
        family: 'NotoNaskhArabic',
        path: File('assets/fonts/NotoNaskhArabic-Regular.ttf').absolute.path,
        builtin: true,
      ),
    ]);
  });

  // Each test gets its own empty in-memory store, so no test sees another's
  // presentations, and no file write is left waiting on the fake clock.
  setUp(() async {
    await Hive.openBox<Map>(HiveStore.decksBox, bytes: Uint8List(0));
    repo = DeckRepository();
  });

  tearDown(() async {
    await Hive.box<Map>(HiveStore.decksBox).close();
  });

  Future<void> pump(WidgetTester tester, {String locale = 'ar'}) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    // Close the editor while this test's store is still open: it saves on
    // the way out, and would otherwise write into the next test's store.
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
          home: const DecksScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> noSnack(WidgetTester tester) async {
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).removeCurrentSnackBar();
    await tester.pumpAndSettle();
  }

  Future<void> tab(WidgetTester tester, String name) async {
    await noSnack(tester);
    final f = find.byKey(ValueKey('deck-tab-$name'));
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  Future<void> tool(WidgetTester tester, Key key) async {
    await noSnack(tester);
    final f = find.byKey(key);
    if (f.evaluate().isEmpty) {
      // The ribbon builds its tools lazily: scroll through it from the start.
      final list = find.descendant(
        of: find.byWidgetPredicate(
          (w) =>
              w is ListView &&
              w.key is ValueKey<String> &&
              (w.key as ValueKey<String>).value.startsWith('deck-ribbon-'),
        ),
        matching: find.byType(Scrollable),
      );
      final pos = tester.state<ScrollableState>(list.first).position;
      pos.jumpTo(0);
      await tester.pump();
      while (f.evaluate().isEmpty && pos.pixels < pos.maxScrollExtent) {
        pos.jumpTo((pos.pixels + 100).clamp(0, pos.maxScrollExtent));
        await tester.pump();
      }
    }
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  /// The deck as saved (after the autosave delay).
  Future<Deck> saved(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    return repo.all.single;
  }

  /// Screen position of slide point [p].
  Offset at(WidgetTester tester, Deck d, Offset p) {
    final box = tester.getRect(find.byKey(const ValueKey('deck-canvas')));
    const pad = 14.0;
    final k = [(box.width - 2 * pad) / d.width, (box.height - 2 * pad) / d.height].reduce((a, b) => a < b ? a : b);
    final o = Offset(box.left + (box.width - d.width * k) / 2, box.top + (box.height - d.height * k) / 2);
    return o + p * k;
  }

  testWidgets('new deck: type in placeholders, insert shapes, arrange, group, undo', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('new-deck')));
    await tester.pumpAndSettle();
    expect(find.text('انقر مرتين لإضافة عنوان'), findsOneWidget);
    var d = await saved(tester);
    expect(d.slides.single.layout, SlideLayout.title);
    final title = d.slides.single.elements.first;

    // First tap selects, the second types.
    await tester.tapAt(at(tester, d, title.frame.center));
    await tester.pumpAndSettle();
    await tester.tapAt(at(tester, d, title.frame.center));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('deck-text-field')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('deck-text-field')), 'التقرير السنوي');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('deck-done')));
    await tester.pumpAndSettle();
    d = await saved(tester);
    expect(d.slides.single.elements.first.text, 'التقرير السنوي');
    expect(find.text('التقرير السنوي'), findsWidgets);

    // Insert two shapes; the second is on top and selected.
    await tab(tester, 'insert');
    await tool(tester, const ValueKey('insert-rect'));
    await tool(tester, const ValueKey('insert-ellipse'));
    d = await saved(tester);
    var els = d.slides.single.elements;
    expect(els.map((e) => e.shape).toList().sublist(2), [ShapeType.rect, ShapeType.ellipse]);
    final ellipse = els.last.id;

    // Send the ellipse to the back.
    await tab(tester, 'arrange');
    await tool(tester, const ValueKey('z-back'));
    d = await saved(tester);
    expect(d.slides.single.elements.first.id, ellipse);

    // Select everything, group, then align the group to the slide's left.
    await tool(tester, const ValueKey('select-all'));
    await tool(tester, const ValueKey('group'));
    d = await saved(tester);
    expect(d.slides.single.elements.map((e) => e.group).toSet().length, 1);
    expect(d.slides.single.elements.first.group, isNotNull);
    await tool(tester, const ValueKey('align-left'));
    d = await saved(tester);
    final left = d.slides.single.elements.map((e) => e.frame.left).reduce((a, b) => a < b ? a : b);
    expect(left, closeTo(0, 0.01));

    // Undo the alignment and the group.
    await tester.tap(find.byKey(const ValueKey('deck-undo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('deck-undo')));
    await tester.pumpAndSettle();
    d = await saved(tester);
    expect(d.slides.single.elements.every((e) => e.group == null), isTrue);
  });

  testWidgets('drag moves with snapping to the centre; handles resize', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('new-deck')));
    await tester.pumpAndSettle();
    await tab(tester, 'insert');
    await tool(tester, const ValueKey('insert-rect'));
    var d = await saved(tester);
    var rect = d.slides.single.elements.last;
    final f0 = rect.frame;
    expect(f0.center.dx, closeTo(480, 0.01));

    // Drag right by 150 points, then back near the centre: it snaps.
    final k = (at(tester, d, const Offset(100, 0)) - at(tester, d, Offset.zero)).dx / 100;
    await tester.dragFrom(at(tester, d, f0.center), Offset(150 * k, 0));
    await tester.pumpAndSettle();
    d = await saved(tester);
    rect = d.slides.single.elements.last;
    expect(rect.frame.left, closeTo(f0.left + 150, 1));
    await tester.dragFrom(at(tester, d, rect.frame.center), Offset(-147 * k, 0));
    await tester.pumpAndSettle();
    d = await saved(tester);
    rect = d.slides.single.elements.last;
    expect(rect.frame.center.dx, closeTo(480, 0.01));

    // Bottom-right handle: 50 points wider and taller; the top-left stays.
    final before = rect.frame;
    final gesture = await tester.startGesture(at(tester, d, before.bottomRight));
    await gesture.moveBy(Offset(10 * k, 10 * k));
    await gesture.moveBy(Offset(40 * k, 40 * k));
    await gesture.up();
    await tester.pumpAndSettle();
    d = await saved(tester);
    rect = d.slides.single.elements.last;
    expect(rect.frame.topLeft.dx, closeTo(before.left, 1));
    expect(rect.frame.width, closeTo(before.width + 50, 2));
    expect(rect.frame.height, closeTo(before.height + 50, 2));
  });

  testWidgets('slides, layouts, theme, background and size', (tester) async {
    await pump(tester, locale: 'en');
    await tester.tap(find.byKey(const ValueKey('new-deck')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('add-slide')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('layout-comparison')));
    await tester.pumpAndSettle();
    var d = await saved(tester);
    expect(d.slides.length, 2);
    expect(d.slides[1].layout, SlideLayout.comparison);
    expect(d.slides[1].elements.length, 5);
    // English decks read left to right: the first column is on the left.
    final a = d.slides[1].elements.firstWhere((e) => e.role == PhRole.headA);
    final b = d.slides[1].elements.firstWhere((e) => e.role == PhRole.headB);
    expect(a.frame.left, lessThan(b.frame.left));

    // Duplicate, then delete the copy.
    await tool(tester, const ValueKey('dup-slide'));
    d = await saved(tester);
    expect(d.slides.length, 3);
    await tool(tester, const ValueKey('del-slide'));
    d = await saved(tester);
    expect(d.slides.length, 2);

    // Theme.
    await tab(tester, 'design');
    await tool(tester, const ValueKey('theme'));
    await tester.tap(find.byKey(const ValueKey('theme-ocean')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    d = await saved(tester);
    expect(d.theme.id, 'ocean');

    // Background: a gradient on every slide.
    await tool(tester, const ValueKey('background'));
    await tester.tap(find.text('Gradient'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bg-apply-all')));
    await tester.pumpAndSettle();
    d = await saved(tester);
    expect(d.slides.every((s) => s.background.kind == BgKind.gradient), isTrue);

    // 4:3.
    await tab(tester, 'file');
    await tool(tester, const ValueKey('slide-size'));
    await tester.tap(find.byKey(const ValueKey('ratio-standard')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('size-apply')));
    await tester.pumpAndSettle();
    d = await saved(tester);
    expect(d.size, Deck.standardSize);
    expect(d.slides[1].elements.every((e) => e.frame.right <= 720.01), isTrue);
  });

  testWidgets('the chosen ribbon tab scrolls fully into view', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('new-deck')));
    await tester.pumpAndSettle();
    final strip = tester.getRect(find.byKey(const ValueKey('deck-ribbon-tabs')));
    final design = find.byKey(const ValueKey('deck-tab-design'));
    // Scroll the strip so that only the edge of the last tab shows (the
    // strip reads right to left, so scrolling on moves it right).
    final hidden = tester.getRect(design);
    final pos = tester
        .state<ScrollableState>(
          find.descendant(of: find.byKey(const ValueKey('deck-ribbon-tabs')), matching: find.byType(Scrollable)),
        )
        .position;
    pos.jumpTo(pos.pixels + (strip.left - 20 - hidden.left));
    await tester.pumpAndSettle();
    final shown = tester.getRect(design).intersect(strip);
    expect(shown.width, inExclusiveRange(1, tester.getRect(design).width));
    // Tap the part of the chip that shows, as a person would.
    await tester.tapAt(shown.center);
    await tester.pumpAndSettle();
    final r = tester.getRect(design);
    expect(r.left, greaterThanOrEqualTo(strip.left - 0.5));
    expect(r.right, lessThanOrEqualTo(strip.right + 0.5));

    // The Ocean card shows the theme's real gradient.
    await tool(tester, const ValueKey('theme'));
    final card = find.byKey(const ValueKey('theme-preview-ocean'));
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    final box = tester.widget<DecoratedBox>(find.descendant(of: card, matching: find.byType(DecoratedBox)).first);
    final g = (box.decoration as BoxDecoration).gradient! as LinearGradient;
    final ocean = DeckTheme.preset('ocean');
    expect(g.colors, [ocean.color(ThemeSlots.bg), ocean.color(ThemeSlots.bg2)]);
    expect(g.colors.first, isNot(g.colors.last));
  });

  testWidgets('text formatting and fill from the theme', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('new-deck')));
    await tester.pumpAndSettle();
    await tab(tester, 'insert');
    await tool(tester, const ValueKey('insert-roundRect'));
    await tab(tester, 'home');
    await tool(tester, const ValueKey('bold'));
    await tool(tester, const ValueKey('size-up'));
    await tool(tester, const ValueKey('bullets'));
    var d = await saved(tester);
    var e = d.slides.single.elements.last;
    expect(e.bold, isTrue);
    expect(e.fontSize, 22);
    expect(e.bullets, isTrue);

    await tab(tester, 'format');
    await tool(tester, const ValueKey('fill'));
    await tester.tap(find.byKey(const ValueKey('swatch-accent3')));
    await tester.pumpAndSettle();
    await tool(tester, const ValueKey('border-width'));
    await tester.tap(find.byKey(const ValueKey('bw-3.0')));
    await tester.pumpAndSettle();
    d = await saved(tester);
    e = d.slides.single.elements.last;
    expect(e.fill, const SlideColor.slot(ThemeSlots.accent3));
    expect(e.strokeWidth, 3);
    expect(e.stroke, isNotNull);

    // Fill: none.
    await tool(tester, const ValueKey('fill'));
    await tester.tap(find.byKey(const ValueKey('color-none')));
    await tester.pumpAndSettle();
    d = await saved(tester);
    expect(d.slides.single.elements.last.fill, isNull);
  });
}
