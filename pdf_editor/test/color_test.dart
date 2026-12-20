import 'dart:ui' as ui;

import 'package:arabic_pdf_editor/core/utils/color_utils.dart';
import 'package:arabic_pdf_editor/l10n/gen/app_localizations.dart';
import 'package:arabic_pdf_editor/shared/color/color_editor.dart';
import 'package:arabic_pdf_editor/shared/color/color_store.dart';
import 'package:arabic_pdf_editor/shared/color/eyedropper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child, {Locale locale = const Locale('ar')}) => MaterialApp(
  locale: locale,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: child,
);

void main() {
  test('hex parsing and formatting', () {
    expect(colorToHex(const Color(0xFF1565C0)), '#1565C0');
    expect(colorToHex(const Color(0x801565C0), withAlpha: true), '#1565C080');
    expect(parseHexColor('#1565c0'), const Color(0xFF1565C0));
    expect(parseHexColor('f00'), const Color(0xFFFF0000));
    expect(parseHexColor('#1565C080'), const Color(0x801565C0));
    expect(parseHexColor('#12345'), isNull);
    expect(parseHexColor('zzzzzz'), isNull);
  });

  test('color store keeps unique recents and saved colors', () {
    final s = ColorStore(MemoryColorStorage());
    for (var i = 0; i < 20; i++) {
      s.addRecent(Color(0xFF000000 + i));
    }
    s.addRecent(const Color(0xFF000005));
    expect(s.recent.length, ColorStore.maxRecent);
    expect(s.recent.first, const Color(0xFF000005));
    expect(s.recent.where((c) => c == const Color(0xFF000005)).length, 1);
    s.save(const Color(0xFFFF0000));
    s.save(const Color(0xFFFF0000));
    expect(s.saved, [const Color(0xFFFF0000)]);
    s.unsave(const Color(0xFFFF0000));
    expect(s.saved, isEmpty);
  });

  testWidgets('color editor: hex input, opacity and done (RTL)', (tester) async {
    ColorStore.instance = ColorStore(MemoryColorStorage());
    Color? result;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async => result = await showColorEditor(context, initial: const Color(0xFF000000)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(ColorEditor), findsOneWidget);
    await tester.enterText(find.byType(TextField), '#2E7D32');
    await tester.pump();
    // Switch tabs to make sure every mode builds.
    await tester.tap(find.text('RGB'));
    await tester.pumpAndSettle();
    expect(find.text('46'), findsOneWidget); // R of #2E7D32
    await tester.tap(find.text('العيّنات'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('حفظ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ'));
    await tester.pump();
    expect(ColorStore.instance.saved, [const Color(0xFF2E7D32)]);
    await tester.ensureVisible(find.text('تم'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تم'));
    await tester.pumpAndSettle();
    expect(result, const Color(0xFF2E7D32));
    expect(ColorStore.instance.recent.first, const Color(0xFF2E7D32));
  });

  testWidgets('eyedropper returns the color under the touch', (tester) async {
    // 2x1 image: left red, right blue.
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 1, 1), Paint()..color = const Color(0xFFFF0000));
    canvas.drawRect(const Rect.fromLTWH(1, 0, 1, 1), Paint()..color = const Color(0xFF0000FF));
    final image = await tester.runAsync(() => recorder.endRecording().toImage(2, 1));
    final data = await tester.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.rawStraightRgba));
    Color? picked;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => picked = await Navigator.of(context).push<Color>(
                MaterialPageRoute(
                  builder: (_) => EyedropperScreen(image: image!, pixels: data!),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
        locale: const Locale('en'),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final paint = find.descendant(of: find.byType(GestureDetector).first, matching: find.byType(CustomPaint)).first;
    final box = tester.getRect(paint);
    await tester.tapAt(Offset(box.center.dx + box.width * 0.2, box.center.dy));
    await tester.pump();
    expect(find.text('#0000FF'), findsOneWidget);
    await tester.tapAt(Offset(box.center.dx - box.width * 0.2, box.center.dy));
    await tester.pump();
    await tester.tap(find.text('Use color'));
    await tester.pumpAndSettle();
    expect(picked, const Color(0xFFFF0000));
  });
}
