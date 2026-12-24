import 'dart:ui';

/// Paper families shown as groups in the page-size picker.
enum PaperGroup { isoA, isoB, isoC, ansi, photo, arch, custom }

/// Units for the custom page size.
enum PageUnit {
  mm(1, 'mm'),
  cm(10, 'cm'),
  inch(25.4, 'in');

  const PageUnit(this.mmPer, this.symbol);

  /// Millimetres in one unit.
  final double mmPer;
  final String symbol;

  double fromMm(double mm) => mm / mmPer;
  double toMm(double v) => v * mmPer;

  /// A value in this unit, without trailing zeros: 210, 21, 8.27.
  String format(double mm) {
    final v = fromMm(mm);
    final digits = switch (this) {
      PageUnit.mm => 0,
      PageUnit.cm => 1,
      PageUnit.inch => 2,
    };
    var s = v.toStringAsFixed(digits);
    if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
    return s;
  }
}

/// One standard paper size, in portrait millimetres (width ≤ height).
class PageSizePreset {
  const PageSizePreset(this.id, this.label, this.group, this.widthMm, this.heightMm, {this.wide = false, this.inches});

  final String id;

  /// Standard name; the same in every language (A4, Letter, 4R, ARCH C…).
  final String label;
  final PaperGroup group;
  final double widthMm;
  final double heightMm;

  /// Normally used in landscape (business cards): picking it turns the page.
  final bool wide;

  /// Defined in inches (ANSI, photo, ARCH): shown in inches by default.
  final String? inches;

  static const _in = 25.4;
  static const ptPerMm = 72 / 25.4;

  /// Portrait size in PDF points.
  Size get points => Size(widthMm * ptPerMm, heightMm * ptPerMm);

  /// "210 × 297 mm" or "8.5 × 11 in".
  String get dimensions => inches ?? '${PageUnit.mm.format(widthMm)} × ${PageUnit.mm.format(heightMm)} mm';

  static const a4 = PageSizePreset('a4', 'A4', PaperGroup.isoA, 210, 297);

  static const all = <PageSizePreset>[
    // ISO 216 A series.
    PageSizePreset('a0', 'A0', PaperGroup.isoA, 841, 1189),
    PageSizePreset('a1', 'A1', PaperGroup.isoA, 594, 841),
    PageSizePreset('a2', 'A2', PaperGroup.isoA, 420, 594),
    PageSizePreset('a3', 'A3', PaperGroup.isoA, 297, 420),
    a4,
    PageSizePreset('a5', 'A5', PaperGroup.isoA, 148, 210),
    PageSizePreset('a6', 'A6', PaperGroup.isoA, 105, 148),
    // ISO 216 B series.
    PageSizePreset('b0', 'B0', PaperGroup.isoB, 1000, 1414),
    PageSizePreset('b1', 'B1', PaperGroup.isoB, 707, 1000),
    PageSizePreset('b2', 'B2', PaperGroup.isoB, 500, 707),
    PageSizePreset('b3', 'B3', PaperGroup.isoB, 353, 500),
    PageSizePreset('b4', 'B4', PaperGroup.isoB, 250, 353),
    PageSizePreset('b5', 'B5', PaperGroup.isoB, 176, 250),
    PageSizePreset('b6', 'B6', PaperGroup.isoB, 125, 176),
    // ISO 269 envelopes.
    PageSizePreset('c3', 'C3', PaperGroup.isoC, 324, 458),
    PageSizePreset('c4', 'C4', PaperGroup.isoC, 229, 324),
    PageSizePreset('c5', 'C5', PaperGroup.isoC, 162, 229),
    PageSizePreset('c6', 'C6', PaperGroup.isoC, 114, 162),
    PageSizePreset('dl', 'DL', PaperGroup.isoC, 110, 220),
    // North American (ANSI) sizes.
    PageSizePreset('letter', 'Letter', PaperGroup.ansi, 8.5 * _in, 11 * _in, inches: '8.5 × 11 in'),
    PageSizePreset('legal', 'Legal', PaperGroup.ansi, 8.5 * _in, 14 * _in, inches: '8.5 × 14 in'),
    PageSizePreset(
      'statement',
      'Statement / Half Letter',
      PaperGroup.ansi,
      5.5 * _in,
      8.5 * _in,
      inches: '5.5 × 8.5 in',
    ),
    PageSizePreset('executive', 'Executive', PaperGroup.ansi, 7.25 * _in, 10.5 * _in, inches: '7.25 × 10.5 in'),
    PageSizePreset('tabloid', 'Tabloid / Ledger', PaperGroup.ansi, 11 * _in, 17 * _in, inches: '11 × 17 in'),
    // Photo prints and cards.
    PageSizePreset('3r', '3R', PaperGroup.photo, 3.5 * _in, 5 * _in, inches: '3.5 × 5 in'),
    PageSizePreset('4r', '4R', PaperGroup.photo, 4 * _in, 6 * _in, inches: '4 × 6 in'),
    PageSizePreset('5r', '5R', PaperGroup.photo, 5 * _in, 7 * _in, inches: '5 × 7 in'),
    PageSizePreset('8r', '8R', PaperGroup.photo, 8 * _in, 10 * _in, inches: '8 × 10 in'),
    PageSizePreset('card', 'Business Card', PaperGroup.photo, 55, 85, wide: true),
    // ANSI/ASME architectural sizes.
    PageSizePreset('arch_a', 'ARCH A', PaperGroup.arch, 9 * _in, 12 * _in, inches: '9 × 12 in'),
    PageSizePreset('arch_b', 'ARCH B', PaperGroup.arch, 12 * _in, 18 * _in, inches: '12 × 18 in'),
    PageSizePreset('arch_c', 'ARCH C', PaperGroup.arch, 18 * _in, 24 * _in, inches: '18 × 24 in'),
    PageSizePreset('arch_d', 'ARCH D', PaperGroup.arch, 24 * _in, 36 * _in, inches: '24 × 36 in'),
    PageSizePreset('arch_e', 'ARCH E', PaperGroup.arch, 36 * _in, 48 * _in, inches: '36 × 48 in'),
  ];

  static final _byId = {for (final p in all) p.id: p};

  static PageSizePreset? byId(String id) => _byId[id];

  static List<PageSizePreset> inGroup(PaperGroup g) => [
    for (final p in all)
      if (p.group == g) p,
  ];

  /// Id used for a user-defined size.
  static const customId = 'custom';

  /// Custom sizes are limited to what printers and the PDF format handle
  /// comfortably (PDF pages may not exceed 200 in = 5080 mm).
  static const customMinMm = 25.0;
  static const customMaxMm = 2000.0;
}
