import 'dart:math' as math;
import 'dart:ui';

import '../arabic/text_spec.dart';
import 'page_size.dart';

export 'page_size.dart';

/// Rich-text document model for the A4 document creator.
///
/// A document is a list of blocks (paragraphs, headings, list items,
/// quotes, images, dividers, page breaks). Text blocks hold styled runs.
/// Everything serializes to plain maps for Hive.

enum BlockType {
  paragraph,
  heading1,
  heading2,
  heading3,
  bullet,
  numbered,
  quote,
  image,
  divider,
  pageBreak,
  title,
  table,
  shape,
  textBox,
  toc,
}

/// Raised (superscript) or lowered (subscript) characters.
enum TextScript { normal, sup, sub }

enum DocShapeKind { rectangle, rounded, ellipse, triangle, diamond, line, arrow, star }

enum BlockAlign { start, center, end, justify }

/// How text flows around a picture: above and below it (none), or beside
/// it — on its right (picture on the left) or on its left (picture on the
/// right). Physical sides, so they read the same in Arabic and English.
enum ImageWrap { none, textRight, textLeft }

extension BlockTypeX on BlockType {
  bool get isText => switch (this) {
    BlockType.image ||
    BlockType.divider ||
    BlockType.pageBreak ||
    BlockType.table ||
    BlockType.shape ||
    BlockType.toc => false,
    _ => true,
  };

  /// Blocks laid out as a picture-like box (size, position, text wrap).
  bool get isBox => this == BlockType.image || this == BlockType.shape || this == BlockType.textBox;
  bool get isList => this == BlockType.bullet || this == BlockType.numbered;
  bool get isHeading =>
      this == BlockType.heading1 || this == BlockType.heading2 || this == BlockType.heading3 || this == BlockType.title;

  /// Outline level for the table of contents and the navigation pane
  /// (1–3), or 0 for other blocks.
  int get outlineLevel => switch (this) {
    BlockType.heading1 => 1,
    BlockType.heading2 => 2,
    BlockType.heading3 => 3,
    _ => 0,
  };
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
    this.script = TextScript.normal,
    this.link,
    this.note,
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

  final TextScript script;

  /// Hyperlink target (web address, e-mail or phone).
  final String? link;

  /// Footnote id (see [RichDoc.notes]): the characters are its number.
  final String? note;

  static const plain = RunStyle();

  /// Typing after a footnote number does not continue the footnote.
  RunStyle get forTyping => note == null ? this : copyWith(clearNote: true, script: TextScript.normal);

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
    TextScript? script,
    String? link,
    bool clearLink = false,
    String? note,
    bool clearNote = false,
  }) => RunStyle(
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    underline: underline ?? this.underline,
    strike: strike ?? this.strike,
    color: clearColor ? null : (color ?? this.color),
    highlight: clearHighlight ? null : (highlight ?? this.highlight),
    fontId: fontId ?? this.fontId,
    size: size ?? this.size,
    script: script ?? this.script,
    link: clearLink ? null : (link ?? this.link),
    note: clearNote ? null : (note ?? this.note),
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
      other.size == size &&
      other.script == script &&
      other.link == link &&
      other.note == note;

  @override
  int get hashCode => Object.hash(
    bold,
    italic,
    underline,
    strike,
    color?.toARGB32(),
    highlight?.toARGB32(),
    fontId,
    size,
    script,
    link,
    note,
  );

  Map<String, Object?> toMap() => {
    if (bold) 'b': true,
    if (italic) 'i': true,
    if (underline) 'u': true,
    if (strike) 's': true,
    if (color != null) 'c': color!.toARGB32(),
    if (highlight != null) 'h': highlight!.toARGB32(),
    if (fontId != null) 'f': fontId,
    if (size != null) 'z': size,
    if (script != TextScript.normal) 'sc': script.name,
    if (link != null) 'ln': link,
    if (note != null) 'fn': note,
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
    script: TextScript.values.asNameMap()[m['sc']] ?? TextScript.normal,
    link: m['ln'] as String?,
    note: m['fn'] as String?,
  );
}

/// Cells of a table block (plain text, the block's font).
class TableData {
  TableData({
    required this.rows,
    this.header = true,
    this.borderColor = const Color(0xFF90A4AE),
    this.headerShade = const Color(0xFFE3EAF0),
  });

  factory TableData.empty(int rows, int cols) =>
      TableData(rows: [for (var r = 0; r < rows; r++) List.filled(cols, '', growable: true)]);

  List<List<String>> rows;

  /// First row is a bold, shaded header repeated on every page.
  bool header;
  Color borderColor;
  Color headerShade;

  int get columns => rows.fold(0, (m, r) => math.max(m, r.length));

  /// Pads short rows so every row has [columns] cells.
  void normalize() {
    final n = math.max(1, columns);
    if (rows.isEmpty) rows.add(List.filled(n, '', growable: true));
    for (final r in rows) {
      while (r.length < n) {
        r.add('');
      }
    }
  }

  void insertRow(int at) {
    normalize();
    rows.insert(at.clamp(0, rows.length), List.filled(columns, '', growable: true));
  }

  void removeRow(int at) {
    if (rows.length > 1 && at >= 0 && at < rows.length) rows.removeAt(at);
  }

  void insertColumn(int at) {
    normalize();
    for (final r in rows) {
      r.insert(at.clamp(0, r.length), '');
    }
  }

  void removeColumn(int at) {
    normalize();
    if (columns <= 1) return;
    for (final r in rows) {
      if (at >= 0 && at < r.length) r.removeAt(at);
    }
  }

  TableData copy() => TableData.fromMap(toMap());

  Map<String, Object?> toMap() => {
    'rows': [for (final r in rows) List.of(r)],
    'hdr': header,
    'bc': borderColor.toARGB32(),
    'hs': headerShade.toARGB32(),
  };

  factory TableData.fromMap(Map m) => TableData(
    rows: [
      for (final r in (m['rows'] as List? ?? const [])) [for (final c in (r as List)) c?.toString() ?? ''],
    ],
    header: m['hdr'] as bool? ?? true,
    borderColor: Color(m['bc'] as int? ?? 0xFF90A4AE),
    headerShade: Color(m['hs'] as int? ?? 0xFFE3EAF0),
  )..normalize();
}

/// A drawn shape; its width is the block's [DocBlock.imageWidth].
class ShapeData {
  ShapeData({
    this.kind = DocShapeKind.rectangle,
    this.height = 80,
    this.fill = const Color(0xFFBBDEFB),
    this.stroke = const Color(0xFF1565C0),
    this.strokeWidth = 1.5,
  });

  DocShapeKind kind;

  /// Points.
  double height;

  /// Null = no fill.
  Color? fill;
  Color stroke;
  double strokeWidth;

  bool get isLine => kind == DocShapeKind.line || kind == DocShapeKind.arrow;

  ShapeData copy() => ShapeData.fromMap(toMap());

  Map<String, Object?> toMap() => {
    'kind': kind.name,
    'h': height,
    if (fill != null) 'fill': fill!.toARGB32(),
    'stroke': stroke.toARGB32(),
    'sw': strokeWidth,
  };

  factory ShapeData.fromMap(Map m) => ShapeData(
    kind: DocShapeKind.values.asNameMap()[m['kind']] ?? DocShapeKind.rectangle,
    height: (m['h'] as num?)?.toDouble() ?? 80,
    fill: m['fill'] == null ? null : Color(m['fill'] as int),
    stroke: Color(m['stroke'] as int? ?? 0xFF1565C0),
    strokeWidth: (m['sw'] as num?)?.toDouble() ?? 1.5,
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
    this.lineHeight,
    this.spaceBefore,
    this.spaceAfter,
    this.shade,
    this.boxBorder,
    this.table,
    this.shape,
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

  /// Paragraph line spacing (multiple of the font size); null = document.
  double? lineHeight;

  /// Space above and below the paragraph in points; null = style default.
  double? spaceBefore;
  double? spaceAfter;

  /// Paragraph background.
  Color? shade;

  /// Paragraph frame color (also a text box's outline).
  Color? boxBorder;

  TableData? table;
  ShapeData? shape;

  String get plainText => runs.map((r) => r.text).join();

  /// Text a search or word count sees: the runs, or a table's cells.
  String get searchText => table == null ? plainText : [for (final r in table!.rows) r.join(' ')].join('\n');

  bool get boxed => shade != null || boxBorder != null;

  DocBlock copyWith({required String id}) => DocBlock(
    id: id,
    type: type,
    align: align,
    dir: dir,
    runs: List.of(runs),
    imagePath: imagePath,
    imageWidth: imageWidth,
    wrap: wrap,
    lineHeight: lineHeight,
    spaceBefore: spaceBefore,
    spaceAfter: spaceAfter,
    shade: shade,
    boxBorder: boxBorder,
    table: table?.copy(),
    shape: shape?.copy(),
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
    if (lineHeight != null) 'lh': lineHeight,
    if (spaceBefore != null) 'sb': spaceBefore,
    if (spaceAfter != null) 'sa': spaceAfter,
    if (shade != null) 'shd': shade!.toARGB32(),
    if (boxBorder != null) 'bdr': boxBorder!.toARGB32(),
    if (table != null) 'table': table!.toMap(),
    if (shape != null) 'shape': shape!.toMap(),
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
    lineHeight: (m['lh'] as num?)?.toDouble(),
    spaceBefore: (m['sb'] as num?)?.toDouble(),
    spaceAfter: (m['sa'] as num?)?.toDouble(),
    shade: m['shd'] == null ? null : Color(m['shd'] as int),
    boxBorder: m['bdr'] == null ? null : Color(m['bdr'] as int),
    table: m['table'] == null ? null : TableData.fromMap(m['table'] as Map),
    shape: m['shape'] == null ? null : ShapeData.fromMap(m['shape'] as Map),
  );
}

enum NumberPosition { bottomCenter, bottomStart, bottomEnd, topCenter, topStart, topEnd }

extension NumberPositionX on NumberPosition {
  bool get top => index >= NumberPosition.topCenter.index;
  BlockAlign get align => switch (this) {
    NumberPosition.bottomStart || NumberPosition.topStart => BlockAlign.start,
    NumberPosition.bottomEnd || NumberPosition.topEnd => BlockAlign.end,
    _ => BlockAlign.center,
  };
}

/// How the page number reads: "3", "3 / 10" or "Page 3 of 10".
enum PageNumberFormat { plain, slashTotal, pageOfTotal }

enum PageBorderStyle { none, single, double, dashed }

/// Page, decoration and default text settings, in PDF points.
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
    this.numberFormat = PageNumberFormat.plain,
    this.landscape = false,
    this.sizeId = 'a4',
    this.customWidthMm = 210,
    this.customHeightMm = 297,
    this.unit = PageUnit.mm,
    this.pageColor,
    this.borderStyle = PageBorderStyle.none,
    this.borderColor = const Color(0xFF37474F),
    this.borderWidth = 1,
    this.borderInsetMm = 10,
    this.watermark = '',
    this.watermarkColor = const Color(0xFF9E9E9E),
    this.watermarkOpacity = 0.18,
    this.watermarkSize = 64,
    this.watermarkAngle = -45,
    this.header = '',
    this.headerAlign = BlockAlign.center,
    this.footer = '',
    this.footerAlign = BlockAlign.start,
    this.decorColor = const Color(0xFF616161),
    this.skipFirstPage = false,
    this.headingColor,
  });

  /// ISO A4: 210 × 297 mm = 595.28 × 841.89 pt.
  static const a4 = Size(595.28, 841.89);
  static const mm = 72 / 25.4;

  /// Safe default margin for home and office printers: 20 mm.
  static const defaultMargin = 20 * mm;

  /// Pixel size of one page exported as an image at [exportDpi]
  /// (2480 × 3508 px for A4 portrait at 300 DPI).
  static const exportDpi = 300.0;
  static ({int width, int height}) pixelSize(Size page, [double dpi = exportDpi]) =>
      (width: (page.width * dpi / 72).round(), height: (page.height * dpi / 72).round());

  /// The DPI for exporting [page] as images: 300, lowered for big posters so
  /// the longest side stays within [maxPixels] (memory on phones).
  static double exportDpiFor(Size page, {int maxPixels = 7016}) {
    final longest = math.max(page.width, page.height);
    return math.min(exportDpi, maxPixels * 72 / longest);
  }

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
  PageNumberFormat numberFormat;
  bool landscape;

  /// A [PageSizePreset] id, or [PageSizePreset.customId].
  String sizeId;

  /// The user-defined size (portrait or not, as entered), in millimetres.
  double customWidthMm;
  double customHeightMm;

  /// Unit the sizes and margins are shown in.
  PageUnit unit;

  /// Paper color; null = white.
  Color? pageColor;
  PageBorderStyle borderStyle;
  Color borderColor;

  /// Line width in points.
  double borderWidth;

  /// Distance of the border from the paper edge.
  double borderInsetMm;

  /// Diagonal text behind the content; empty = none.
  String watermark;
  Color watermarkColor;
  double watermarkOpacity;
  double watermarkSize;

  /// Degrees; negative rises to the right.
  double watermarkAngle;

  /// Running header and footer. `{page}` and `{pages}` are replaced by the
  /// page number and the page count.
  String header;
  BlockAlign headerAlign;
  String footer;
  BlockAlign footerAlign;

  /// Header, footer and page number color.
  Color decorColor;

  /// No header, footer or number on the first page (a cover).
  bool skipFirstPage;

  /// Color of the title and headings (Design); null = black.
  Color? headingColor;

  bool get isCustomSize => sizeId == PageSizePreset.customId;

  PageSizePreset? get preset => isCustomSize ? null : (PageSizePreset.byId(sizeId) ?? PageSizePreset.a4);

  /// The paper as entered (millimetres), before the orientation is applied.
  Size get paperMm {
    final p = preset;
    if (p != null) return Size(p.widthMm, p.heightMm);
    double clamp(double v) => v.clamp(PageSizePreset.customMinMm, PageSizePreset.customMaxMm).toDouble();
    return Size(clamp(customWidthMm), clamp(customHeightMm));
  }

  /// The page in points, in the chosen orientation.
  Size get pageSize {
    final mmSize = paperMm;
    final pt = Size(mmSize.width * mm, mmSize.height * mm);
    final isWide = pt.width > pt.height;
    return landscape != isWide ? pt.flipped : pt;
  }

  /// "A4", "Letter", "ARCH C" or "Custom" (null).
  String? get sizeLabel => preset?.label;

  double get contentWidth => pageSize.width - 2 * marginSide;

  bool get hasBorder => borderStyle != PageBorderStyle.none;
  bool get hasWatermark => watermark.trim().isNotEmpty;

  /// Largest sensible margin for the current page: a quarter of its side.
  double maxMarginFor(bool vertical) => (vertical ? pageSize.height : pageSize.width) * 0.25;

  /// Shrinks margins that leave too little room on a small page (cards,
  /// photos). Returns true when something changed.
  bool fitMargins() {
    final v = maxMarginFor(true), h = maxMarginFor(false);
    final before = (marginTop, marginBottom, marginSide);
    marginTop = math.min(marginTop, v);
    marginBottom = math.min(marginBottom, v);
    marginSide = math.min(marginSide, h);
    return before != (marginTop, marginBottom, marginSide);
  }

  /// Picks a paper size and, for sizes used sideways (cards), the
  /// orientation; margins are fitted to the new page.
  void selectSize(String id) {
    sizeId = id;
    final p = preset;
    if (p != null) {
      landscape = p.wide;
      if (p.inches != null && unit == PageUnit.mm) unit = PageUnit.inch;
      if (p.inches == null && unit == PageUnit.inch) unit = PageUnit.mm;
    }
    fitMargins();
  }

  PageSetup copy() => PageSetup.fromMap(toMap());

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
    if (numberFormat != PageNumberFormat.plain) 'nf': numberFormat.name,
    if (landscape) 'land': true,
    if (sizeId != 'a4') 'paper': sizeId,
    if (isCustomSize) 'cw': customWidthMm,
    if (isCustomSize) 'ch': customHeightMm,
    if (unit != PageUnit.mm) 'unit': unit.name,
    if (pageColor != null) 'bg': pageColor!.toARGB32(),
    if (hasBorder)
      'border': {'style': borderStyle.name, 'color': borderColor.toARGB32(), 'w': borderWidth, 'inset': borderInsetMm},
    if (hasWatermark)
      'wm': {
        'text': watermark,
        'color': watermarkColor.toARGB32(),
        'op': watermarkOpacity,
        'size': watermarkSize,
        'angle': watermarkAngle,
      },
    if (header.isNotEmpty) 'hd': header,
    if (header.isNotEmpty) 'ha': headerAlign.name,
    if (footer.isNotEmpty) 'ft': footer,
    if (footer.isNotEmpty) 'fa': footerAlign.name,
    'dc': decorColor.toARGB32(),
    if (skipFirstPage) 'skip1': true,
    if (headingColor != null) 'hc': headingColor!.toARGB32(),
  };

  factory PageSetup.fromMap(Map m) {
    final border = m['border'] as Map? ?? const {};
    final wm = m['wm'] as Map? ?? const {};
    double d(Object? v, double or) => (v as num?)?.toDouble() ?? or;
    return PageSetup(
      marginTop: d(m['mt'], defaultMargin),
      marginBottom: d(m['mb'], defaultMargin),
      marginSide: d(m['ms'], defaultMargin),
      fontId: m['font'] as String? ?? 'naskh',
      fontSize: d(m['size'], 12),
      lineHeight: d(m['lh'], 1.4),
      rtl: m['rtl'] as bool? ?? true,
      pageNumbers: m['pn'] as bool? ?? false,
      arabicDigits: m['ad'] as bool? ?? true,
      numberPosition: NumberPosition.values.asNameMap()[m['np']] ?? NumberPosition.bottomCenter,
      numberFormat: PageNumberFormat.values.asNameMap()[m['nf']] ?? PageNumberFormat.plain,
      landscape: m['land'] as bool? ?? false,
      sizeId: m['paper'] as String? ?? 'a4',
      customWidthMm: d(m['cw'], 210),
      customHeightMm: d(m['ch'], 297),
      unit: PageUnit.values.asNameMap()[m['unit']] ?? PageUnit.mm,
      pageColor: m['bg'] == null ? null : Color(m['bg'] as int),
      borderStyle: PageBorderStyle.values.asNameMap()[border['style']] ?? PageBorderStyle.none,
      borderColor: Color(border['color'] as int? ?? 0xFF37474F),
      borderWidth: d(border['w'], 1),
      borderInsetMm: d(border['inset'], 10),
      watermark: wm['text'] as String? ?? '',
      watermarkColor: Color(wm['color'] as int? ?? 0xFF9E9E9E),
      watermarkOpacity: d(wm['op'], 0.18),
      watermarkSize: d(wm['size'], 64),
      watermarkAngle: d(wm['angle'], -45),
      header: m['hd'] as String? ?? '',
      headerAlign: BlockAlign.values.asNameMap()[m['ha']] ?? BlockAlign.center,
      footer: m['ft'] as String? ?? '',
      footerAlign: BlockAlign.values.asNameMap()[m['fa']] ?? BlockAlign.start,
      decorColor: Color(m['dc'] as int? ?? 0xFF616161),
      skipFirstPage: m['skip1'] as bool? ?? false,
      headingColor: m['hc'] == null ? null : Color(m['hc'] as int),
    );
  }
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

  BlockStyle copyWith({double? spaceBefore, double? spaceAfter}) => BlockStyle(
    size: size,
    bold: bold,
    italic: italic,
    color: color,
    spaceBefore: spaceBefore ?? this.spaceBefore,
    spaceAfter: spaceAfter ?? this.spaceAfter,
    indent: indent,
  );

  /// The type's style with the paragraph's own spacing.
  static BlockStyle forBlock(DocBlock b, PageSetup s) =>
      of(b.type, s).copyWith(spaceBefore: b.spaceBefore, spaceAfter: b.spaceAfter);

  static BlockStyle of(BlockType t, PageSetup s) {
    final b = s.fontSize;
    final hc = s.headingColor ?? const Color(0xFF000000);
    return switch (t) {
      BlockType.title => BlockStyle(size: b * 2.6, bold: true, color: hc, spaceBefore: 0, spaceAfter: b * 0.9),
      BlockType.heading1 => BlockStyle(size: b * 2, bold: true, color: hc, spaceBefore: b * 0.8, spaceAfter: b * 0.6),
      BlockType.heading2 => BlockStyle(size: b * 1.6, bold: true, color: hc, spaceBefore: b * 0.7, spaceAfter: b * 0.5),
      BlockType.heading3 => BlockStyle(size: b * 1.3, bold: true, color: hc, spaceBefore: b * 0.6, spaceAfter: b * 0.4),
      BlockType.textBox ||
      BlockType.table ||
      BlockType.shape => BlockStyle(size: b, spaceBefore: b * 0.3, spaceAfter: b * 0.6),
      BlockType.toc => BlockStyle(size: b, spaceAfter: b * 0.8),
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
  RichDoc({
    required this.id,
    required this.title,
    required this.updated,
    PageSetup? setup,
    List<DocBlock>? blocks,
    Map<String, String>? notes,
  }) : setup = setup ?? PageSetup(),
       blocks = blocks ?? [],
       notes = notes ?? {};

  final String id;
  String title;
  DateTime updated;
  PageSetup setup;
  List<DocBlock> blocks;

  /// Footnote texts by id; the references are runs with [RunStyle.note].
  Map<String, String> notes;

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
    if (notes.isNotEmpty) 'notes': Map.of(notes),
  };

  factory RichDoc.fromMap(Map m) => RichDoc(
    id: m['id'] as String,
    title: m['title'] as String? ?? '',
    updated: DateTime.fromMillisecondsSinceEpoch(m['updated'] as int? ?? 0),
    setup: PageSetup.fromMap(m['setup'] as Map? ?? const {}),
    blocks: [for (final b in (m['blocks'] as List? ?? const [])) DocBlock.fromMap(b as Map)],
    notes: {for (final e in ((m['notes'] as Map?) ?? const {}).entries) e.key.toString(): e.value?.toString() ?? ''},
  );
}
