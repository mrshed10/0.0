import 'dart:ui';

import '../arabic/text_spec.dart';

/// Items the user places on top of PDF pages in the editor.
///
/// Coordinates are PDF points in the page's *displayed* orientation
/// (origin at the top-left of the page as the user sees it).
sealed class OverlayItem {
  OverlayItem({required this.id, required this.page});
  final String id;

  /// 1-based page number.
  final int page;

  Rect get bounds;
  OverlayItem copy();
  void translate(Offset delta);
}

class TextItem extends OverlayItem {
  TextItem({
    required super.id,
    required super.page,
    required this.position,
    required this.width,
    required this.text,
    required this.fontId,
    this.fontSize = 16,
    this.color = const Color(0xFF000000),
    this.align = TextAlignX.start,
    this.direction = TextDir.auto,
    this.bold = false,
    this.measuredHeight = 24,
  });

  Offset position;
  double width;
  String text;
  String fontId;
  double fontSize;
  Color color;
  TextAlignX align;
  TextDir direction;
  bool bold;

  /// Height measured on screen (points), used for hit testing.
  double measuredHeight;

  @override
  Rect get bounds => Rect.fromLTWH(position.dx, position.dy, width, measuredHeight);

  @override
  TextItem copy() => TextItem(
    id: id,
    page: page,
    position: position,
    width: width,
    text: text,
    fontId: fontId,
    fontSize: fontSize,
    color: color,
    align: align,
    direction: direction,
    bold: bold,
    measuredHeight: measuredHeight,
  );

  @override
  void translate(Offset delta) => position += delta;
}

enum MarkupKind { highlight, underline, strike }

class MarkupItem extends OverlayItem {
  MarkupItem({required super.id, required super.page, required this.kind, required this.rect, required this.color});

  final MarkupKind kind;
  Rect rect;
  Color color;

  @override
  Rect get bounds => rect;

  @override
  MarkupItem copy() => MarkupItem(id: id, page: page, kind: kind, rect: rect, color: color);

  @override
  void translate(Offset delta) => rect = rect.shift(delta);
}

class InkItem extends OverlayItem {
  InkItem({required super.id, required super.page, required this.points, required this.color, required this.width});

  List<Offset> points;
  Color color;
  double width;

  @override
  Rect get bounds {
    if (points.isEmpty) return Rect.zero;
    var l = points.first.dx, t = points.first.dy, r = l, b = t;
    for (final p in points) {
      if (p.dx < l) l = p.dx;
      if (p.dx > r) r = p.dx;
      if (p.dy < t) t = p.dy;
      if (p.dy > b) b = p.dy;
    }
    return Rect.fromLTRB(l, t, r, b).inflate(width / 2 + 2);
  }

  @override
  InkItem copy() => InkItem(id: id, page: page, points: List.of(points), color: color, width: width);

  @override
  void translate(Offset delta) => points = [for (final p in points) p + delta];
}

class ImageItem extends OverlayItem {
  ImageItem({
    required super.id,
    required super.page,
    required this.rect,
    required this.imagePath,
    this.isSignature = false,
  });

  Rect rect;
  final String imagePath;
  final bool isSignature;

  @override
  Rect get bounds => rect;

  @override
  ImageItem copy() => ImageItem(id: id, page: page, rect: rect, imagePath: imagePath, isSignature: isSignature);

  @override
  void translate(Offset delta) => rect = rect.shift(delta);
}

class NoteItem extends OverlayItem {
  NoteItem({
    required super.id,
    required super.page,
    required this.position,
    required this.text,
    this.color = const Color(0xFFFFC107),
  });

  static const iconSize = 22.0;
  Offset position;
  String text;
  Color color;

  @override
  Rect get bounds => Rect.fromLTWH(position.dx, position.dy, iconSize, iconSize);

  @override
  NoteItem copy() => NoteItem(id: id, page: page, position: position, text: text, color: color);

  @override
  void translate(Offset delta) => position += delta;
}
