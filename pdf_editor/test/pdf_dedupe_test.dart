import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:arabic_pdf_editor/core/pdf/pdf_dedupe.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

void main() {
  setUpAll(rx.pdfrxInitialize);

  Future<(String, Uint8List)> look(Uint8List pdf) async {
    final doc = await rx.PdfDocument.openData(pdf);
    try {
      final text = StringBuffer();
      final pixels = BytesBuilder();
      for (final page in doc.pages) {
        text.writeln((await page.loadText())?.fullText ?? '');
        final img = await page.render(fullWidth: page.width, fullHeight: page.height);
        pixels.add(img!.pixels);
        img.dispose();
      }
      return (text.toString(), pixels.toBytes());
    } finally {
      await doc.dispose();
    }
  }

  /// The same font file at several sizes: Syncfusion embeds it once per
  /// size, which gives identical font programs to merge.
  Uint8List sample() {
    final bytes = File('assets/fonts/Amiri-Regular.ttf').readAsBytesSync();
    final doc = sf.PdfDocument();
    for (var p = 0; p < 2; p++) {
      final g = doc.pages.add().graphics;
      for (var i = 0; i < 6; i++) {
        g.drawString(
          'Same words on every line',
          sf.PdfTrueTypeFont(bytes, 10.0 + i),
          bounds: Rect.fromLTWH(20, 20.0 + i * 40, 400, 30),
        );
      }
      g.drawRectangle(brush: sf.PdfSolidBrush(sf.PdfColor(200, 30, 30)), bounds: const Rect.fromLTWH(30, 400, 80, 40));
    }
    final out = Uint8List.fromList(doc.saveSync());
    doc.dispose();
    return out;
  }

  test('merges identical objects; text and look are unchanged', () async {
    final pdf = sample();
    final small = PdfDedupe.run(pdf);
    expect(small.length, lessThan(pdf.length * 0.5));
    final before = await look(pdf);
    final after = await look(small);
    expect(after.$1, before.$1);
    expect(RegExp('Same words on every line').allMatches(after.$1).length, 12);
    expect(after.$2, before.$2);
    // Still a well-formed file for a strict reader.
    final reloaded = sf.PdfDocument(inputBytes: small);
    expect(reloaded.pages.count, 2);
    reloaded.dispose();
    // Running it again finds nothing more.
    expect(PdfDedupe.run(small), same(small));
  });

  test('anything it does not understand comes back unchanged', () {
    final junk = Uint8List.fromList(List.generate(500, (i) => i % 251));
    expect(PdfDedupe.run(junk), same(junk));
    final pdf = sample();
    // An incrementally updated file (a second xref section) is left alone.
    final updated = Uint8List.fromList([
      ...pdf,
      ...latin1.encode('\nxref\n0 1\n0000000000 65535 f\ntrailer\n<< /Prev 9 >>\nstartxref\n1\n%%EOF\n'),
    ]);
    expect(PdfDedupe.run(updated), same(updated));
  });
}
