import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:arabic_pdf_editor/core/arabic/text_engine.dart';
import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/pdf/text_layer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// `native_skia_naskh.pdf` is real output of the native engine on Android
/// (Skia's PDF backend) for two lines in the bundled Noto Naskh font:
const line1 = 'تقرير المبيعات PDF لعام 2026 — Report';
const line2 = 'لا إله إلا الله، السلام عليكم';

void main() {
  setUpAll(() {
    rx.pdfrxInitialize();
    FontManager.instance.debugSetFonts([
      AppFont(
        id: 'amiri',
        displayName: 'Amiri',
        family: 'Amiri',
        path: File('assets/fonts/Amiri-Regular.ttf').absolute.path,
        builtin: true,
      ),
    ]);
  });

  final skia = File('test/assets/native_skia_naskh.pdf').readAsBytesSync();

  Future<String> textOf(Uint8List pdf) async {
    final doc = await rx.PdfDocument.openData(pdf);
    try {
      return (await doc.pages[0].loadText())?.fullText ?? '';
    } finally {
      await doc.dispose();
    }
  }

  Future<Uint8List> pixels(Uint8List pdf) async {
    final doc = await rx.PdfDocument.openData(pdf);
    try {
      final page = doc.pages[0];
      final img = await page.render(fullWidth: page.width * 2, fullHeight: page.height * 2);
      final out = Uint8List.fromList(img!.pixels);
      img.dispose();
      return out;
    } finally {
      await doc.dispose();
    }
  }

  test('Skia output alone extracts as garbage (the bug)', () async {
    final t = await textOf(skia);
    expect(t, isNot(contains('تقرير')));
    expect(t, isNot(contains('السلام')));
  });

  test('suppress hides the broken glyph text and changes no pixel', () async {
    final hidden = TextLayer.suppress(skia);
    expect(hidden.length, isNot(skia.length));
    expect((await textOf(hidden)).trim(), isEmpty);
    expect(await pixels(hidden), await pixels(skia));
  });

  test('stamped block: logical text is extractable, the look is unchanged', () async {
    final hidden = TextLayer.suppress(skia);
    final probe = sf.PdfDocument(inputBytes: hidden);
    final size = probe.pages[0].size;
    probe.dispose();
    final h = size.height / 2;
    final lines = [
      NativeLine(line1, Rect.fromLTWH(size.width - 400, 0, 400, h), true),
      NativeLine(line2, Rect.fromLTWH(size.width - 300, h, 300, h), true),
    ];

    Uint8List stamp({required bool layer}) {
      // A template belongs to one output document: load it per output.
      final src = sf.PdfDocument(inputBytes: hidden);
      final template = src.pages[0].createTemplate();
      final out = sf.PdfDocument();
      out.pageSettings
        ..size = Size(size.width + 80, size.height + 80)
        ..margins.all = 0;
      final g = out.pages.add().graphics;
      g.drawPdfTemplate(template, const Offset(40, 40), size);
      final session = StampSession();
      if (layer) TextLayer.draw(g, lines, const Offset(40, 40), session);
      final bytes = Uint8List.fromList(out.saveSync());
      out.dispose();
      src.dispose();
      session.dispose();
      return bytes;
    }

    final plain = stamp(layer: false);
    final withLayer = stamp(layer: true);
    final text = await textOf(withLayer);
    expect(text, contains(line1));
    expect(text, contains(line2));
    // The text layer is fully transparent.
    expect(await pixels(withLayer), await pixels(plain));
  });

  test('Arabic lines round-trip exactly: harakat, quotes, digits, embedded English', () async {
    const samples = [
      'إِنَّ مَعَ العُسْرِ يُسْرًا',
      'هذه فقرة عربية مُشكَّلة لاختبار المحرّك: «إِنَّ مَعَ العُسْرِ يُسْرًا». تحتوي على أرقام ١٢٣ و 456',
      'وكلمات English داخل السطر نفسه، ويجب أن تظهر',
      'قال مرحباً بكم',
      'السعر 25.50 ريال (شامل الضريبة)',
      line1,
    ];
    for (final t in samples) {
      final out = sf.PdfDocument();
      TextLayer.draw(
        out.pages.add().graphics,
        [NativeLine(t, const Rect.fromLTWH(20, 20, 500, 20), true)],
        Offset.zero,
        StampSession(),
      );
      final bytes = Uint8List.fromList(out.saveSync());
      out.dispose();
      expect((await textOf(bytes)).trim(), t);
    }
  });

  test('anything that is not a simple Skia PDF is returned unchanged', () {
    final junk = Uint8List.fromList(List.generate(400, (i) => i % 251));
    expect(TextLayer.suppress(junk), same(junk));
    expect(NativeLine.pagesFrom(null), isEmpty);
    expect(
      NativeLine.listFrom([
        {'t': 'سطر', 'x': 1, 'y': 2, 'w': 3, 'h': 4, 'rtl': true},
      ]).single.rect,
      const Rect.fromLTWH(1, 2, 3, 4),
    );
  });
}
