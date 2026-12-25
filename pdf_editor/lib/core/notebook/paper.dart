import 'dart:ui';

import '../document/page_size.dart';

/// What is printed on a notebook sheet.
enum PaperStyle { blank, ruled, grid, dots }

/// A ready-made distance between lines, grid lines or dots.
class PaperSpacing {
  const PaperSpacing(this.id, this.points);
  final String id;
  final double points;

  /// Wide ruled (8.7 mm), college ruled (7.1 mm), narrow ruled (¼ in).
  static final wide = PaperSpacing('wide', Paper.mmToPt(8.7));
  static final college = PaperSpacing('college', Paper.mmToPt(7.1));
  static final narrow = PaperSpacing('narrow', Paper.inToPt(0.25));

  /// 5 mm squares or dots, and ¼ in squares.
  static final metric5 = PaperSpacing('5mm', Paper.mmToPt(5));
  static final quarterInch = PaperSpacing('quarter_in', Paper.inToPt(0.25));

  static List<PaperSpacing> forStyle(PaperStyle s) => switch (s) {
    PaperStyle.ruled || PaperStyle.blank => [wide, college, narrow],
    PaperStyle.grid => [metric5, quarterInch, college],
    PaperStyle.dots => [metric5, quarterInch],
  };

  static PaperSpacing? byPoints(double pt) {
    for (final s in [wide, college, narrow, metric5, quarterInch]) {
      if ((s.points - pt).abs() < 0.01) return s;
    }
    return null;
  }
}

/// Unit conversions. PDF and the notebook measure in points:
/// 72 pt = 1 in = 25.4 mm.
class Paper {
  static const ptPerInch = 72.0;
  static const mmPerInch = 25.4;

  static double mmToPt(double mm) => mm * ptPerInch / mmPerInch;
  static double cmToPt(double cm) => mmToPt(cm * 10);
  static double inToPt(double inches) => inches * ptPerInch;
  static double ptToMm(double pt) => pt * mmPerInch / ptPerInch;

  /// Paper sizes offered for notebooks (ids of [PageSizePreset]).
  static const sizeIds = ['a4', 'a5', 'b5', 'letter', 'legal'];
}

/// The sheet a notebook page is written on.
class PaperSpec {
  PaperSpec({
    this.sizeId = 'a4',
    double? widthPt,
    double? heightPt,
    this.landscape = false,
    this.style = PaperStyle.ruled,
    double? spacingPt,
    this.pageColor = const Color(0xFFFFFFFF),
    this.lineColor = const Color(0xFFB3CDE0),
    this.marginLine = true,
  }) : widthPt = widthPt ?? PageSizePreset.byId(sizeId)?.points.width ?? PageSizePreset.a4.points.width,
       heightPt = heightPt ?? PageSizePreset.byId(sizeId)?.points.height ?? PageSizePreset.a4.points.height,
       spacingPt = spacingPt ?? PaperSpacing.college.points;

  /// A [PageSizePreset] id, or [PageSizePreset.customId].
  String sizeId;

  /// Portrait size in points (width ≤ height for the presets).
  double widthPt;
  double heightPt;
  bool landscape;
  PaperStyle style;

  /// Distance between lines in points; also the height of one line of text.
  double spacingPt;
  Color pageColor;
  Color lineColor;

  /// The red line at the reading-start edge of ruled paper.
  bool marginLine;

  static const marginLineColor = Color(0xFFE57373);

  /// The sheet in points, as printed.
  Size get size => landscape ? Size(heightPt, widthPt) : Size(widthPt, heightPt);

  /// A preset size, portrait.
  static PaperSpec sized(String id) {
    final p = PageSizePreset.byId(id)!.points;
    return PaperSpec(sizeId: id, widthPt: p.width, heightPt: p.height);
  }

  void setPreset(String id) {
    final p = PageSizePreset.byId(id)!.points;
    sizeId = id;
    widthPt = p.width;
    heightPt = p.height;
  }

  /// A custom size given in [unit], kept portrait.
  void setCustom(double width, double height, PageUnit unit) {
    final w = Paper.mmToPt(unit.toMm(width)), h = Paper.mmToPt(unit.toMm(height));
    sizeId = PageSizePreset.customId;
    widthPt = w < h ? w : h;
    heightPt = w < h ? h : w;
    landscape = w > h;
  }

  PaperSpec copy() => PaperSpec.fromMap(toMap());

  Map<String, Object?> toMap() => {
    'size': sizeId,
    'w': widthPt,
    'h': heightPt,
    'land': landscape,
    'style': style.name,
    'sp': spacingPt,
    'color': pageColor.toARGB32(),
    'line': lineColor.toARGB32(),
    'margin': marginLine,
  };

  static PaperSpec fromMap(Map m) => PaperSpec(
    sizeId: m['size'] as String? ?? 'a4',
    widthPt: (m['w'] as num?)?.toDouble(),
    heightPt: (m['h'] as num?)?.toDouble(),
    landscape: m['land'] as bool? ?? false,
    style: PaperStyle.values.asNameMap()[m['style']] ?? PaperStyle.ruled,
    spacingPt: (m['sp'] as num?)?.toDouble(),
    pageColor: Color((m['color'] as num?)?.toInt() ?? 0xFFFFFFFF),
    lineColor: Color((m['line'] as num?)?.toInt() ?? 0xFFB3CDE0),
    marginLine: m['margin'] as bool? ?? true,
  );
}
