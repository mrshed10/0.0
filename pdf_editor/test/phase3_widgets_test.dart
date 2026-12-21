import 'dart:io';

import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/pdf/overlay_items.dart';
import 'package:arabic_pdf_editor/features/editor/editor_controller.dart';
import 'package:arabic_pdf_editor/features/editor/item_style_sheets.dart';
import 'package:arabic_pdf_editor/features/editor/layers_sheet.dart';
import 'package:arabic_pdf_editor/l10n/gen/app_localizations.dart';
import 'package:arabic_pdf_editor/shared/image_edit/image_edit_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

Widget _app(Widget home) => MaterialApp(
  locale: const Locale('ar'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: home,
);

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
}

void main() {
  setUpAll(() {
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

  testWidgets('layers panel: add, activate, hide, lock in Arabic', (tester) async {
    _phone(tester);
    final c = EditorController(defaultFontId: 'naskh', layerName: (n) => 'طبقة $n');
    c.add(
      InkItem(id: 'a', page: 1, points: const [Offset.zero, Offset(9, 9)], color: const Color(0xFF000000), width: 2),
    );
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: ListenableBuilder(
            listenable: c,
            builder: (_, _) => LayersPanel(c: c),
          ),
        ),
      ),
    );
    expect(find.text('الطبقات'), findsOneWidget);
    expect(find.text('طبقة 1'), findsWidgets);
    expect(find.text('عنصر واحد · 100%'), findsOneWidget);

    await tester.tap(find.text('إضافة طبقة'));
    await tester.pumpAndSettle();
    expect(c.layers, hasLength(2));
    expect(c.activeLayer.name, 'طبقة 2');
    // Top layer is listed first.
    final tiles = tester.widgetList<ListTile>(find.byType(ListTile)).toList();
    expect(((tiles.first.title as Text).data), 'طبقة 2');

    // Activate layer 1 by tapping it, then hide and lock it.
    await tester.tap(find.widgetWithText(ListTile, 'طبقة 1'));
    await tester.pump();
    expect(c.activeLayer.name, 'طبقة 1');
    final row = find.widgetWithText(ListTile, 'طبقة 1');
    await tester.tap(find.descendant(of: row, matching: find.byTooltip('إخفاء')));
    await tester.pump();
    expect(c.layers.first.visible, isFalse);
    await tester.tap(find.descendant(of: row, matching: find.byTooltip('قفل')));
    await tester.pump();
    expect(c.layers.first.locked, isTrue);
    expect(c.activeEditable, isFalse);
    expect(c.renderOrder, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('crop-only image editor returns the chosen rectangle', (tester) async {
    _phone(tester);
    final dir = Directory.systemTemp.createTempSync('crop_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/page.png')
      ..writeAsBytesSync(img.encodePng(img.Image(width: 400, height: 600)..clear(img.ColorRgb8(255, 255, 255))));

    Rect? result;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async => result = await pickCropRect(context, file.path),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    // Image decoding happens outside the fake clock.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400)); // route transition
    for (var i = 0; i < 40 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('قص'), findsOneWidget); // title in crop-only mode
    expect(find.text('المنظور'), findsNothing); // no perspective / filters

    // Drag the top-left corner handle towards the center.
    final paint = find.byWidgetPredicate((w) => w is CustomPaint && w.painter != null && w.size != Size.zero).last;
    final box = tester.getRect(paint);
    const pad = 28.0;
    final k = [(box.width - 2 * pad) / 400, (box.height - 2 * pad) / 600].reduce((a, b) => a < b ? a : b);
    final img0 = Rect.fromCenter(center: box.center, width: 400 * k, height: 600 * k);
    final gesture = await tester.startGesture(img0.topLeft + const Offset(2, 2));
    await gesture.moveBy(const Offset(10, 10));
    await gesture.moveBy(Offset(img0.width * 0.25 - 10, img0.height * 0.25 - 10));
    await gesture.up();
    await tester.pump();

    await tester.tap(find.text('تم'));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.left, closeTo(0.25, 0.03));
    expect(result!.top, closeTo(0.25, 0.03));
    expect(result!.right, closeTo(1, 0.001));
    expect(result!.bottom, closeTo(1, 0.001));
  });

  testWidgets('appearance and text style sheets change one item with undo', (tester) async {
    _phone(tester);
    final c = EditorController(defaultFontId: 'naskh', layerName: (n) => 'طبقة $n');
    final t = TextItem(id: 't', page: 1, position: const Offset(20, 20), width: 200, text: 'مرحبا', fontId: 'naskh');
    c.add(t);
    late BuildContext ctx;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: Builder(
            builder: (context) {
              ctx = context;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );

    showAppearanceSheet(ctx, c, t);
    await tester.pumpAndSettle();
    expect(find.text('المظهر'), findsOneWidget);
    // Blend mode.
    await tester.tap(find.text('عادي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ضرب').last);
    await tester.pumpAndSettle();
    expect(t.blend, LayerBlend.multiply);
    // Rotate 90° with the button, then undo it.
    await tester.tap(find.byTooltip('تدوير لليمين'));
    await tester.pump();
    expect(t.rotation, 90);
    c.undo();
    await tester.pump();
    final restored = c.items.single;
    expect(restored.rotation, 0);
    expect(restored.blend, LayerBlend.multiply);
    // The sheet follows the restored copy.
    await tester.tap(find.byTooltip('تدوير لليمين'));
    await tester.pump();
    expect(c.items.single.rotation, 90);
    expect(tester.takeException(), isNull);
    Navigator.pop(ctx);
    await tester.pumpAndSettle();

    final text = c.items.single as TextItem;
    showTextStyleSheet(ctx, c, text);
    await tester.pumpAndSettle();
    expect(find.text('تنسيق النص'), findsOneWidget);
    await tester.tap(find.text('الظل'));
    await tester.pumpAndSettle();
    expect(text.shadowColor, isNotNull);
    // Drag the letter-spacing slider to the end.
    final slider = find.byType(Slider).first;
    await tester.drag(slider, const Offset(-600, 0)); // RTL: end is on the left
    await tester.pumpAndSettle();
    expect(text.letterSpacing, greaterThan(0.3));
    expect(tester.takeException(), isNull);
  });
}
