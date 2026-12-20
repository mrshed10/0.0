import 'dart:io';

import 'package:arabic_pdf_editor/core/arabic/bidi.dart';
import 'package:arabic_pdf_editor/core/arabic/text_spec.dart';
import 'package:arabic_pdf_editor/core/fonts/font_name_reader.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('first strong character decides paragraph direction', () {
    expect(Bidi.firstStrong('مرحبا Hello'), TextDir.rtl);
    expect(Bidi.firstStrong('123 Hello مرحبا'), TextDir.ltr);
    expect(Bidi.firstStrong('123 – ٤٥'), isNull);
    expect(Bidi.resolve(TextDir.auto, '2026 سنة'), TextDir.rtl);
    expect(Bidi.resolve(TextDir.ltr, 'مرحبا'), TextDir.ltr);
    expect(Bidi.containsArabic('PDF عربي'), isTrue);
  });

  test('reads font kind and name from the name table', () {
    final amiri = File('assets/fonts/Amiri-Regular.ttf').readAsBytesSync();
    expect(FontNameReader.kind(amiri), FontFileKind.trueType);
    expect(FontNameReader.readName(amiri), 'Amiri');
    final naskh = File('assets/fonts/NotoNaskhArabic-Regular.ttf').readAsBytesSync();
    expect(FontNameReader.readName(naskh), contains('Noto Naskh Arabic'));
    expect(FontNameReader.kind(File('pubspec.yaml').readAsBytesSync()), FontFileKind.invalid);
  });

  test('cmap coverage tells Arabic-only fonts from Arabic+Latin fonts', () {
    final naskh = FontNameReader.coverage(File('assets/fonts/NotoNaskhArabic-Regular.ttf').readAsBytesSync());
    final amiri = FontNameReader.coverage(File('assets/fonts/Amiri-Regular.ttf').readAsBytesSync());
    expect(naskh.contains(0x0628), isTrue); // ب
    expect(naskh.contains(0x0045), isFalse); // E
    expect(amiri.contains(0x0628), isTrue);
    expect(amiri.contains(0x0045), isTrue);
  });
}
