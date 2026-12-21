import 'dart:ui';

/// Paragraph direction requested for a block of text.
enum TextDir { auto, rtl, ltr }

/// Horizontal alignment relative to the paragraph direction
/// (start = right for Arabic, left for English).
enum TextAlignX { start, center, end }

/// Everything the PDF text engines need to lay out and embed one text block.
class TextSpec {
  const TextSpec({
    required this.text,
    required this.fontPath,
    required this.fontSize,
    this.color = const Color(0xFF000000),
    this.align = TextAlignX.start,
    this.direction = TextDir.auto,
    this.bold = false,
    this.lineHeight = 1.0,
    this.letterSpacing = 0,
    this.width,
  });

  final String text;

  /// Absolute path of the TTF/OTF file to embed.
  final String fontPath;

  /// Font size in PDF points.
  final double fontSize;
  final Color color;
  final TextAlignX align;
  final TextDir direction;
  final bool bold;
  final double lineHeight;

  /// Extra letter spacing in em (0 = the font's own spacing).
  final double letterSpacing;

  /// Layout width in points. When null the block is as wide as its longest line.
  final double? width;

  TextSpec copyWith({String? text, double? width, Color? color, double? fontSize}) => TextSpec(
    text: text ?? this.text,
    fontPath: fontPath,
    fontSize: fontSize ?? this.fontSize,
    color: color ?? this.color,
    align: align,
    direction: direction,
    bold: bold,
    lineHeight: lineHeight,
    letterSpacing: letterSpacing,
    width: width ?? this.width,
  );
}
