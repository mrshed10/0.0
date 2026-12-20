import 'dart:ui' show TextDirection;

import 'text_spec.dart';

/// Minimal Unicode BiDi helpers used to resolve paragraph direction.
///
/// Full bidirectional reordering and Arabic shaping are done by the text
/// engines (HarfBuzz/ICU on Android, Flutter's SkParagraph on screen); this
/// file only decides the *base* direction of a paragraph, as UAX #9 rules P2/P3
/// do: the first strong character wins.
class Bidi {
  /// Strong right-to-left characters (UAX #9 classes R and AL). Arabic-Indic
  /// digits (AN) and combining marks (NSM) are weak and excluded.
  static bool isRtlChar(int c) =>
      (c >= 0x0590 && c <= 0x08FF && !_isWeakArabic(c)) || // Hebrew, Arabic, Syriac, Thaana, NKo, Arabic Ext
      (c >= 0xFB1D && c <= 0xFDFF) || // Hebrew & Arabic presentation forms A
      (c >= 0xFE70 && c <= 0xFEFF) || // Arabic presentation forms B
      (c >= 0x10800 && c <= 0x10FFF) ||
      (c >= 0x1E800 && c <= 0x1EFFF);

  static bool _isWeakArabic(int c) =>
      (c >= 0x0660 && c <= 0x0669) || // Arabic-Indic digits
      (c >= 0x06F0 && c <= 0x06F9) || // Extended Arabic-Indic digits
      (c >= 0x064B && c <= 0x065F) || // Harakat
      c == 0x0670 ||
      c == 0x060C; // Arabic comma

  static bool isLtrStrongChar(int c) =>
      (c >= 0x41 && c <= 0x5A) ||
      (c >= 0x61 && c <= 0x7A) ||
      (c >= 0xC0 && c <= 0x24F) ||
      (c >= 0x370 && c <= 0x58F) ||
      (c >= 0x0900 && c <= 0x1FFF) ||
      (c >= 0x3040 && c <= 0x9FFF);

  /// Direction of the first strong character, or null if there is none.
  static TextDir? firstStrong(String text) {
    for (final r in text.runes) {
      if (isRtlChar(r)) return TextDir.rtl;
      if (isLtrStrongChar(r)) return TextDir.ltr;
    }
    return null;
  }

  static bool containsArabic(String text) => text.runes.any(isRtlChar);

  /// Resolves [dir] (which may be auto) for [text]; falls back to [fallback].
  static TextDir resolve(TextDir dir, String text, {TextDir fallback = TextDir.rtl}) {
    if (dir != TextDir.auto) return dir;
    return firstStrong(text) ?? fallback;
  }

  static TextDirection toFlutter(TextDir dir, String text) =>
      resolve(dir, text) == TextDir.rtl ? TextDirection.rtl : TextDirection.ltr;
}
