import 'dart:ui';

import '../arabic/text_spec.dart';

/// Rich-text document model for the A4 document creator.
///
/// A document is a list of blocks (paragraphs, headings, list items,
/// quotes, images, dividers, page breaks). Text blocks hold styled runs.
/// Everything serializes to plain maps for Hive.

enum BlockType { paragraph, heading1, heading2, heading3, bullet, numbered, quote, image, divider, pageBreak }

enum BlockAlign { start, center, end, justify }

/// How text flows around a picture: above and below it (none), or beside
/// it — on its right (picture on the left) or on its left (picture on the
/// right). Physical sides, so they read the same in Arabic and English.
enum ImageWrap { none, textRight, textLeft }

extension BlockTypeX on BlockType {
  bool get isText => switch (this) {
    BlockType.image || BlockType.divider || BlockType.pageBreak => false,
    _ => true,
  };
  bool get isList => this == BlockType.bullet || this == BlockType.numbered;
  bool get isHeading => this == BlockType.heading1 || this == BlockType.heading2 || this == BlockType.heading3;
}

/// Inline character style. Null fields inherit the block's style.
class RunStyle {
  const RunStyle({
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strike = false,
    this.color,
    this.highlight,
    this.fontId,
    this.size,
  });

  final bool bold;
  final bool italic;
  final bool underline;
  final bool strike;
  final Color? color;
  final Color? highlight;
  final String? fontId;

  /// Points; null = block size.
  final double? size;

  static const plain = RunStyle();

  RunStyle copyWith({
    bool? bold,
    bool? italic,
    bool? underline,
    bool? strike,
    Color? color,
    bool clearColor = false,
    Color? highlight,
    bool clearHighlight = false,
    String? fontId,
    double? size,
  }) => RunStyle(
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    underline: underline ?? this.underline,
    strike: strike ?? this.strike,
    color: clearColor ? null : (color ?? this.color),
    highlight: clearHighlight ? null : (highlight ?? this.highlight),
    fontId: fontId ?? this.fontId,
    size: size ?? this.size,
  );

  @override
  bool operator ==(Object other) =>
      other is RunStyle &&
      other.bold == bold &&
      other.italic == italic &&
      other.underline == underline &&
      other.strike == strike &&
      other.color?.toARGB32() == color?.toARGB32() &&
      other.highlight?.toARGB32() == highlight?.toARGB32() &&
      other.fontId == fontId &&
      other.size == size;

  @override
  int get hashCode =>
      Object.hash(bold, italic, underline, strike, color?.toARGB32(), highlight?.toARGB32(), fontId, size);

  Map<String, Object?> toMap() => {
    if (bold) 'b': true,
    if (italic) 'i': true,
    if (underline) 'u': true,
    if (strike) 's': true,
    if (color != null) 'c': color!.toARGB32(),
    if (highlight != null) 'h': highlight!.toARGB32(),
    if (fontId != null) 'f': fontId,
    if (size != null) 'z': size,
  };

  factory RunStyle.fromMap(Map m) => RunStyle(
    bold: m['b'] == true,
    italic: m['i'] == true,
    underline: m['u'] == true,
    strike: m['s'] == true,
    color: m['c'] == null ? null : Color(m['c'] as int),
    highlight: m['h'] == null ? null : Color(m['h'] as int),
    fontId: m['f'] as String?,
    size: (m['z'] as num?)?.toDouble(),
  );
}

class TextRun {
  const TextRun(this.text, [this.style = RunStyle.plain]);
  final String text;
  final RunStyle style;

  Map<String, Object?> toMap() => {'t': text, ...style.toMap()};
  factory TextRun.fromMap(Map m) => TextRun(m['t'] as String? ?? '', RunStyle.fromMap(m));
}

class DocBlock {
  DocBlock({
    required this.id,
    this.type = BlockType.paragraph,
    this.align = BlockAlign.start,
    this.dir = TextDir.auto,
    List<TextRun>? runs,
    this.imagePath,
    this.imageWidth = 0.6,
    this.wrap = ImageWrap.none,
  }) : runs = runs ?? [];

  final String id;
  BlockType type;
  BlockAlign align;
  TextDir dir;
  List<TextRun> runs;

  /// For image blocks.
  String? imagePath;

  /// Image width as a fraction of the content width.
  double imageWidth;

  /// Text wrapping around an image block.
  ImageWrap wrap;

  String get plainText => runs.map((r) => r.text).join();

  DocBlock copyWith({required String id}) => DocBlock(
    id: id,
    type: type,
    align: align,
    dir: dir,
    runs: List.of(runs),
    imagePath: imagePath,
    imageWidth: imageWidth,
    wrap: wrap,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'type': type.name,
    'align': align.name,
    'dir': dir.name,
    'runs': [for (final r in runs) r.toMap()],
    if (imagePath != null) 'image': imagePath,
    'imageWidth': imageWidth,
    if (wrap != ImageWrap.none) 'wrap': wrap.name,
  };

  factory DocBlock.fromMap(Map m) => DocBlock(
    id: m['id'] as String,
    type: BlockType.values.asNameMap()[m['type']] ?? BlockType.paragraph,
    align: BlockAlign.values.asNameMap()[m['align']] ?? BlockAlign.start,
    dir: TextDir.values.asNameMap()[m['dir']] ?? TextDir.auto,
    runs: [for (final r in (m['runs'] as List? ?? const [])) TextRun.fromMap(r as Map)],
    imagePath: m['image'] as String?,
    imageWidth: (m['imageWidth'] as num?)?.toDouble() ?? 0.6,
    wrap: ImageWrap.values.asNameMap()[m['wrap']] ?? ImageWrap.none,
  );
}

enum NumberPosition { bottomCenter, bottomStart, bottomEnd }

/// Page and default text settings. A4 portrait in points.
class PageSetup {
  PageSetup({
    this.marginTop = defaultMargin,
    this.marginBottom = defaultMargin,
    this.marginSide = defaultMargin,
    this.fontId = 'naskh',
    this.fontSize = 12,
    this.lineHeight = 1.4,
    this.rtl = true,
    this.pageNumbers = false,
    this.arabicDigits = true,
    this.numberPosition = NumberPosition.bottomCenter,
    this.landscape = false,
  });

  /// ISO A4: 210 × 297 mm = 595.28 × 841.89 pt.
  static const a4 = Size(595.28, 841.89);
  static const mm = 72 / 25.4;

  /// Safe default margin for home and office printers: 20 mm.
  static const defaultMargin = 20 * mm;

  /// Pixel size of one A4 page exported as an image at [exportDpi]
  /// (2480 × 3508 px at 300 DPI, portrait).
  static const exportDpi = 300.0;
  static ({int width, int height}) pixelSize(Size page, [double dpi = exportDpi]) =>
      (width: (page.width * dpi / 72).round(), height: (page.height * dpi / 72).round());

  /// Margin presets in millimetres (the default is 20 mm).
  static const marginPresetsMm = [15.0, 20.0, 25.0];

  double marginTop;
  double marginBottom;

  /// Left and right margin.
  double marginSide;
  String fontId;
  double fontSize;
  double lineHeight;

  /// Default direction for paragraphs without strong characters.
  bool rtl;
  bool pageNumbers;
  bool arabicDigits;
  NumberPosition numberPosition;
  bool landscape;

  /// The page in points, in the chosen orientation.
  Size get pageSize => landscape ? a4.flipped : a4;

  double get contentWidth => pageSize.width - 2 * marginSide;

  Map<String, Object?> toMap() => {
    'mt': marginTop,
    'mb': marginBottom,
    'ms': marginSide,
    'font': fontId,
    'size': fontSize,
    'lh': lineHeight,
    'rtl': rtl,
    'pn': pageNumbers,
    'ad': arabicDigits,
    'np': numberPosition.name,
    if (landscape) 'land': true,
  };

  factory PageSetup.fromMap(Map m) => PageSetup(
    marginTop: (m['mt'] as num?)?.toDouble() ?? defaultMargin,
    marginBottom: (m['mb'] as num?)?.toDouble() ?? defaultMargin,
    marginSide: (m['ms'] as num?)?.toDouble() ?? defaultMargin,
    fontId: m['font'] as String? ?? 'naskh',
    fontSize: (m['size'] as num?)?.toDouble() ?? 12,
    lineHeight: (m['lh'] as num?)?.toDouble() ?? 1.4,
    rtl: m['rtl'] as bool? ?? true,
    pageNumbers: m['pn'] as bool? ?? false,
    arabicDigits: m['ad'] as bool? ?? true,
    numberPosition: NumberPosition.values.asNameMap()[m['np']] ?? NumberPosition.bottomCenter,
    landscape: m['land'] as bool? ?? false,
  );
}

/// Visual defaults of a block type.
class BlockStyle {
  const BlockStyle({
    required this.size,
    this.bold = false,
    this.italic = false,
    this.color = const Color(0xFF000000),
    this.spaceBefore = 0,
    this.spaceAfter = 6,
    this.indent = 0,
  });

  final double size;
  final bool bold;
  final bool italic;
  final Color color;
  final double spaceBefore;
  final double spaceAfter;

  /// Start-side indent in points (lists, quotes).
  final double indent;

  static BlockStyle of(BlockType t, PageSetup s) {
    final b = s.fontSize;
    return switch (t) {
      BlockType.heading1 => BlockStyle(size: b * 2, bold: true, spaceBefore: b * 0.8, spaceAfter: b * 0.6),
      BlockType.heading2 => BlockStyle(size: b * 1.6, bold: true, spaceBefore: b * 0.7, spaceAfter: b * 0.5),
      BlockType.heading3 => BlockStyle(size: b * 1.3, bold: true, spaceBefore: b * 0.6, spaceAfter: b * 0.4),
      BlockType.bullet || BlockType.numbered => BlockStyle(size: b, spaceAfter: b * 0.25, indent: b * 1.8),
      BlockType.quote => BlockStyle(
        size: b,
        italic: true,
        color: const Color(0xFF455A64),
        spaceBefore: b * 0.3,
        spaceAfter: b * 0.6,
        indent: b * 1.5,
      ),
      _ => BlockStyle(size: b, spaceAfter: b * 0.5),
    };
  }
}

class RichDoc {
  RichDoc({required this.id, required this.title, required this.updated, PageSetup? setup, List<DocBlock>? blocks})
    : setup = setup ?? PageSetup(),
      blocks = blocks ?? [];

  final String id;
  String title;
  DateTime updated;
  PageSetup setup;
  List<DocBlock> blocks;

  String get previewText {
    for (final b in blocks) {
      final t = b.plainText.trim();
      if (t.isNotEmpty) return t;
    }
    return '';
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'title': title,
    'updated': updated.millisecondsSinceEpoch,
    'setup': setup.toMap(),
    'blocks': [for (final b in blocks) b.toMap()],
  };

  factory RichDoc.fromMap(Map m) => RichDoc(
    id: m['id'] as String,
    title: m['title'] as String? ?? '',
    updated: DateTime.fromMillisecondsSinceEpoch(m['updated'] as int? ?? 0),
    setup: PageSetup.fromMap(m['setup'] as Map? ?? const {}),
    blocks: [for (final b in (m['blocks'] as List? ?? const [])) DocBlock.fromMap(b as Map)],
  );
}
