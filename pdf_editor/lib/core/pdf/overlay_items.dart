import 'dart:math' as math;
import 'dart:ui';

import '../arabic/text_spec.dart';

/// Blend modes offered for layers and items (a subset that both Flutter
/// and PDF support identically).
enum LayerBlend {
  normal,
  multiply,
  screen,
  overlay,
  darken,
  lighten,
  colorDodge,
  colorBurn,
  hardLight,
  softLight,
  difference,
  exclusion;

  BlendMode get flutter => switch (this) {
    LayerBlend.normal => BlendMode.srcOver,
    LayerBlend.multiply => BlendMode.multiply,
    LayerBlend.screen => BlendMode.screen,
    LayerBlend.overlay => BlendMode.overlay,
    LayerBlend.darken => BlendMode.darken,
    LayerBlend.lighten => BlendMode.lighten,
    LayerBlend.colorDodge => BlendMode.colorDodge,
    LayerBlend.colorBurn => BlendMode.colorBurn,
    LayerBlend.hardLight => BlendMode.hardLight,
    LayerBlend.softLight => BlendMode.softLight,
    LayerBlend.difference => BlendMode.difference,
    LayerBlend.exclusion => BlendMode.exclusion,
  };

  static LayerBlend parse(Object? v) => v is String ? (LayerBlend.values.asNameMap()[v] ?? normal) : normal;
}

/// A non-destructive editing layer. Items belong to exactly one layer;
/// layers are composited bottom-to-top in list order.
class EditorLayer {
  EditorLayer({
    required this.id,
    required this.name,
    this.visible = true,
    this.locked = false,
    this.opacity = 1,
    this.blend = LayerBlend.normal,
  });

  final String id;
  String name;
  bool visible;
  bool locked;

  /// 0..1, applied to every item of the layer.
  double opacity;

  /// How the layer's content combines with what is below it.
  LayerBlend blend;

  EditorLayer copy() =>
      EditorLayer(id: id, name: name, visible: visible, locked: locked, opacity: opacity, blend: blend);

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'visible': visible,
    'locked': locked,
    'opacity': opacity,
    if (blend != LayerBlend.normal) 'blend': blend.name,
  };

  static EditorLayer fromMap(Map m) => EditorLayer(
    id: m['id'] as String,
    name: (m['name'] as String?) ?? '',
    visible: m['visible'] as bool? ?? true,
    locked: m['locked'] as bool? ?? false,
    opacity: (m['opacity'] as num?)?.toDouble() ?? 1,
    blend: LayerBlend.parse(m['blend']),
  );
}

/// Rotates [p] by [degrees] (clockwise on screen, y down) around [c].
Offset rotatePoint(Offset p, Offset c, double degrees) {
  if (degrees == 0) return p;
  final a = degrees * math.pi / 180;
  final d = p - c;
  final cs = math.cos(a), sn = math.sin(a);
  return c + Offset(d.dx * cs - d.dy * sn, d.dx * sn + d.dy * cs);
}

Map<String, double> _off(Offset o) => {'x': o.dx, 'y': o.dy};
Offset _toOff(Object? m) {
  final map = m as Map;
  return Offset((map['x'] as num).toDouble(), (map['y'] as num).toDouble());
}

List<double> _rect(Rect r) => [r.left, r.top, r.width, r.height];
Rect _toRect(Object? l) {
  final v = (l as List).map((e) => (e as num).toDouble()).toList();
  return Rect.fromLTWH(v[0], v[1], v[2], v[3]);
}

int _col(Color c) => c.toARGB32();
Color _toCol(Object? v, Color fallback) => v is int ? Color(v) : fallback;

/// Items the user places on top of PDF pages in the editor.
///
/// Coordinates are PDF points in the page's *displayed* orientation
/// (origin at the top-left of the page as the user sees it).
sealed class OverlayItem {
  OverlayItem({required this.id, required this.page, this.layerId = ''});
  final String id;

  /// 1-based page number.
  final int page;

  /// Owning [EditorLayer.id].
  String layerId;

  /// Rotation in degrees, clockwise, around [bounds]' center. Only items
  /// with [rotatable] keep it; others bake rotation into their geometry.
  double rotation = 0;

  /// 0..1, multiplied with the item's own colors and its layer's opacity.
  double opacity = 1;

  /// How the item combines with the content below it.
  LayerBlend blend = LayerBlend.normal;

  /// Unrotated bounding box.
  Rect get bounds;
  OverlayItem copy();

  /// Text, images and rectangles/ellipses rotate as a box; ink and lines
  /// are rotated by moving their points.
  bool get rotatable => false;

  /// Rotates the item by [degrees] around its center.
  void rotateBy(double degrees) {
    if (rotatable) {
      rotation = (rotation + degrees) % 360;
    } else {
      rotateGeometry(bounds.center, degrees);
    }
  }

  /// Moves the item's points (non-rotatable items).
  void rotateGeometry(Offset center, double degrees) {}

  /// Axis-aligned box around the rotated item.
  Rect get visualBounds {
    final b = bounds;
    if (rotation == 0) return b;
    final c = b.center;
    final pts = [b.topLeft, b.topRight, b.bottomRight, b.bottomLeft].map((p) => rotatePoint(p, c, rotation));
    var l = double.infinity, t = double.infinity, r = -double.infinity, bo = -double.infinity;
    for (final p in pts) {
      l = math.min(l, p.dx);
      t = math.min(t, p.dy);
      r = math.max(r, p.dx);
      bo = math.max(bo, p.dy);
    }
    return Rect.fromLTRB(l, t, r, bo);
  }

  /// [p] mapped into the item's unrotated frame.
  Offset unrotate(Offset p) => rotation == 0 ? p : rotatePoint(p, bounds.center, -rotation);

  /// Copies the shared appearance fields onto [c] (used by [copy]).
  T copyBase<T extends OverlayItem>(T c) {
    c.rotation = rotation;
    c.opacity = opacity;
    c.blend = blend;
    return c;
  }

  /// Copy with a new id (and optionally moved), for duplication.
  OverlayItem cloneAs(String newId, {Offset offset = Offset.zero}) {
    final m = toMap()..['id'] = newId;
    final c = OverlayItem.fromMap(m)!;
    c.translate(offset);
    return c;
  }

  void translate(Offset delta);

  String get typeKey;
  Map<String, dynamic> fields();

  Map<String, dynamic> toMap() => {
    'kind': typeKey,
    'id': id,
    'page': page,
    'layer': layerId,
    if (rotation != 0) 'rot': rotation,
    if (opacity != 1) 'op': opacity,
    if (blend != LayerBlend.normal) 'blend': blend.name,
    ...fields(),
  };

  /// Returns null for unknown kinds (data written by a newer version).
  static OverlayItem? fromMap(Map m) {
    final item = _fromMap(m);
    if (item == null) return null;
    item.rotation = (m['rot'] as num?)?.toDouble() ?? 0;
    item.opacity = ((m['op'] as num?)?.toDouble() ?? 1).clamp(0.0, 1.0);
    item.blend = LayerBlend.parse(m['blend']);
    return item;
  }

  static OverlayItem? _fromMap(Map m) {
    final id = m['id'] as String;
    final page = (m['page'] as num).toInt();
    final layer = (m['layer'] as String?) ?? '';
    switch (m['kind']) {
      case 'text':
        return TextItem(
          id: id,
          page: page,
          layerId: layer,
          position: _toOff(m['pos']),
          width: (m['w'] as num).toDouble(),
          text: m['text'] as String? ?? '',
          fontId: m['font'] as String? ?? '',
          fontSize: (m['size'] as num?)?.toDouble() ?? 16,
          color: _toCol(m['color'], const Color(0xFF000000)),
          align: TextAlignX.values[(m['align'] as int?) ?? 0],
          direction: TextDir.values[(m['dir'] as int?) ?? 0],
          bold: m['bold'] as bool? ?? false,
          measuredHeight: (m['h'] as num?)?.toDouble() ?? 24,
          letterSpacing: (m['ls'] as num?)?.toDouble() ?? 0,
          lineHeight: (m['lh'] as num?)?.toDouble() ?? 1,
          shadowColor: m['sc'] is int ? Color(m['sc'] as int) : null,
          shadowOffset: m['so'] == null ? const Offset(1.5, 1.5) : _toOff(m['so']),
        );
      case 'markup':
        return MarkupItem(
          id: id,
          page: page,
          layerId: layer,
          kind: MarkupKind.values[(m['type'] as int?) ?? 0],
          rect: _toRect(m['rect']),
          color: _toCol(m['color'], const Color(0x66FFEB3B)),
        );
      case 'ink':
        final pts = (m['pts'] as List).map((e) => (e as num).toDouble()).toList();
        return InkItem(
          id: id,
          page: page,
          layerId: layer,
          points: [for (var i = 0; i + 1 < pts.length; i += 2) Offset(pts[i], pts[i + 1])],
          color: _toCol(m['color'], const Color(0xFF000000)),
          width: (m['w'] as num?)?.toDouble() ?? 2,
          marker: m['marker'] as bool? ?? false,
          pressures: (m['pr'] as List?)?.map((e) => (e as num).toDouble()).toList(),
        );
      case 'image':
        return ImageItem(
          id: id,
          page: page,
          layerId: layer,
          rect: _toRect(m['rect']),
          imagePath: m['path'] as String,
          isSignature: m['sig'] as bool? ?? false,
          isStamp: m['stamp'] as bool? ?? false,
        );
      case 'note':
        return NoteItem(
          id: id,
          page: page,
          layerId: layer,
          position: _toOff(m['pos']),
          text: m['text'] as String? ?? '',
          color: _toCol(m['color'], const Color(0xFFFFC107)),
        );
      case 'redact':
        return RedactItem(
          id: id,
          page: page,
          layerId: layer,
          start: _toOff(m['a']),
          end: _toOff(m['b']),
          color: _toCol(m['color'], const Color(0xFF000000)),
        );
      case 'shape':
        final fill = m['fill'];
        return ShapeItem(
          id: id,
          page: page,
          layerId: layer,
          shape: ShapeKind.values[(m['shape'] as int?) ?? 0],
          start: _toOff(m['a']),
          end: _toOff(m['b']),
          strokeColor: _toCol(m['stroke'], const Color(0xFF000000)),
          fillColor: fill is int ? Color(fill) : null,
          strokeWidth: (m['w'] as num?)?.toDouble() ?? 2,
          dashed: m['dash'] as bool? ?? false,
        );
    }
    return null;
  }
}

class TextItem extends OverlayItem {
  TextItem({
    required super.id,
    required super.page,
    super.layerId,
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
    this.letterSpacing = 0,
    this.lineHeight = 1,
    this.shadowColor,
    this.shadowOffset = const Offset(1.5, 1.5),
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

  /// Extra space between letters, in em (0 = normal).
  double letterSpacing;

  /// Line spacing multiplier of the font's natural line height.
  double lineHeight;

  /// Hard drop shadow (no blur, so it prints identically); null = none.
  Color? shadowColor;

  /// Shadow offset in points.
  Offset shadowOffset;

  @override
  Rect get bounds => Rect.fromLTWH(position.dx, position.dy, width, measuredHeight);

  @override
  bool get rotatable => true;

  @override
  TextItem copy() => TextItem(
    id: id,
    page: page,
    layerId: layerId,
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
    letterSpacing: letterSpacing,
    lineHeight: lineHeight,
    shadowColor: shadowColor,
    shadowOffset: shadowOffset,
  ).let(copyBase);

  @override
  void translate(Offset delta) => position += delta;

  @override
  String get typeKey => 'text';

  @override
  Map<String, dynamic> fields() => {
    'pos': _off(position),
    'w': width,
    'text': text,
    'font': fontId,
    'size': fontSize,
    'color': _col(color),
    'align': align.index,
    'dir': direction.index,
    'bold': bold,
    'h': measuredHeight,
    if (letterSpacing != 0) 'ls': letterSpacing,
    if (lineHeight != 1) 'lh': lineHeight,
    if (shadowColor != null) 'sc': _col(shadowColor!),
    if (shadowColor != null) 'so': _off(shadowOffset),
  };
}

enum MarkupKind { highlight, underline, strike }

class MarkupItem extends OverlayItem {
  MarkupItem({
    required super.id,
    required super.page,
    super.layerId,
    required this.kind,
    required this.rect,
    required this.color,
  });

  final MarkupKind kind;
  Rect rect;
  Color color;

  @override
  Rect get bounds => rect;

  @override
  MarkupItem copy() => copyBase(MarkupItem(id: id, page: page, layerId: layerId, kind: kind, rect: rect, color: color));

  @override
  void translate(Offset delta) => rect = rect.shift(delta);

  @override
  String get typeKey => 'markup';

  @override
  Map<String, dynamic> fields() => {'type': kind.index, 'rect': _rect(rect), 'color': _col(color)};
}

class InkItem extends OverlayItem {
  InkItem({
    required super.id,
    required super.page,
    super.layerId,
    required this.points,
    required this.color,
    required this.width,
    this.marker = false,
    this.pressures,
  });

  List<Offset> points;

  /// Per-point pressure 0..1 (stylus or speed-simulated brush); null =
  /// constant width.
  List<double>? pressures;

  /// Stroke width at point [i].
  double widthAt(int i) {
    final p = pressures;
    if (p == null || p.isEmpty) return width;
    return width * (0.25 + 0.75 * p[i.clamp(0, p.length - 1)].clamp(0.0, 1.0));
  }

  /// Closed outline of a pressure stroke (left side, round end cap, right
  /// side back, round start cap), filled as one shape so a translucent
  /// stroke has no darker overlaps.
  List<Offset> pressureOutline() {
    final n = points.length;
    if (n == 0) return const [];
    final left = <Offset>[], right = <Offset>[];
    final normals = <Offset>[];
    for (var i = 0; i < n; i++) {
      var t = points[math.min(i + 1, n - 1)] - points[math.max(i - 1, 0)];
      if (t.distance == 0) t = const Offset(1, 0);
      t = t / t.distance;
      final nrm = Offset(-t.dy, t.dx);
      normals.add(nrm);
      final h = widthAt(i) / 2;
      left.add(points[i] + nrm * h);
      right.add(points[i] - nrm * h);
    }
    List<Offset> cap(Offset c, Offset from, double h) {
      const steps = 8;
      final a0 = math.atan2(from.dy, from.dx);
      return [
        for (var k = 1; k < steps; k++)
          c + Offset(math.cos(a0 - k * math.pi / steps), math.sin(a0 - k * math.pi / steps)) * h,
      ];
    }

    return [
      ...left,
      ...cap(points.last, normals.last, widthAt(n - 1) / 2),
      ...right.reversed,
      ...cap(points.first, -normals.first, widthAt(0) / 2),
    ];
  }

  Color color;
  double width;

  /// Highlighter pen: flat ends, multiplied over the page.
  bool marker;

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
  InkItem copy() => InkItem(
    id: id,
    page: page,
    layerId: layerId,
    points: List.of(points),
    color: color,
    width: width,
    marker: marker,
    pressures: pressures == null ? null : List.of(pressures!),
  ).let(copyBase);

  @override
  void translate(Offset delta) => points = [for (final p in points) p + delta];

  @override
  void rotateGeometry(Offset center, double degrees) =>
      points = [for (final p in points) rotatePoint(p, center, degrees)];

  @override
  String get typeKey => 'ink';

  @override
  Map<String, dynamic> fields() => {
    'pts': [
      for (final p in points) ...[p.dx, p.dy],
    ],
    'color': _col(color),
    'w': width,
    'marker': marker,
    if (pressures != null) 'pr': [for (final v in pressures!) double.parse(v.toStringAsFixed(3))],
  };

  /// Distance from [p] to the polyline.
  double distanceTo(Offset p) {
    if (points.isEmpty) return double.infinity;
    if (points.length == 1) return (points.first - p).distance;
    var best = double.infinity;
    for (var i = 1; i < points.length; i++) {
      best = math.min(best, segmentDistance(p, points[i - 1], points[i]));
    }
    return best;
  }

  /// Splits the stroke where it passes within [radius] of [center].
  /// Returns the remaining pieces (empty if all erased, or `[this-points]`
  /// unchanged when nothing was hit — callers compare lengths).
  List<List<Offset>> eraseAround(Offset center, double radius) {
    // Resample long segments so erasing works in the middle of straight lines.
    final dense = <Offset>[];
    final step = math.max(1.0, radius / 2);
    for (var i = 0; i < points.length; i++) {
      if (i > 0) {
        final a = points[i - 1], b = points[i];
        final n = ((b - a).distance / step).floor();
        for (var k = 1; k < n; k++) {
          dense.add(Offset.lerp(a, b, k / n)!);
        }
      }
      dense.add(points[i]);
    }
    final pieces = <List<Offset>>[];
    var current = <Offset>[];
    var hit = false;
    for (final p in dense) {
      if ((p - center).distance <= radius + width / 2) {
        hit = true;
        if (current.length > 1) pieces.add(current);
        current = <Offset>[];
      } else {
        current.add(p);
      }
    }
    if (current.length > 1) pieces.add(current);
    if (!hit) return [points];
    return pieces;
  }
}

double segmentDistance(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
  if (len2 == 0) return (p - a).distance;
  final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2).clamp(0.0, 1.0);
  return (p - (a + ab * t)).distance;
}

class ImageItem extends OverlayItem {
  ImageItem({
    required super.id,
    required super.page,
    super.layerId,
    required this.rect,
    required this.imagePath,
    this.isSignature = false,
    this.isStamp = false,
  });

  Rect rect;
  String imagePath;
  final bool isSignature;
  final bool isStamp;

  @override
  Rect get bounds => rect;

  @override
  bool get rotatable => true;

  @override
  ImageItem copy() => copyBase(
    ImageItem(
      id: id,
      page: page,
      layerId: layerId,
      rect: rect,
      imagePath: imagePath,
      isSignature: isSignature,
      isStamp: isStamp,
    ),
  );

  @override
  void translate(Offset delta) => rect = rect.shift(delta);

  @override
  String get typeKey => 'image';

  @override
  Map<String, dynamic> fields() => {
    'rect': _rect(rect),
    'path': imagePath,
    'sig': isSignature,
    if (isStamp) 'stamp': true,
  };
}

class NoteItem extends OverlayItem {
  NoteItem({
    required super.id,
    required super.page,
    super.layerId,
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
  NoteItem copy() =>
      copyBase(NoteItem(id: id, page: page, layerId: layerId, position: position, text: text, color: color));

  @override
  void translate(Offset delta) => position += delta;

  @override
  String get typeKey => 'note';

  @override
  Map<String, dynamic> fields() => {'pos': _off(position), 'text': text, 'color': _col(color)};
}

enum ShapeKind { rectangle, ellipse, line, arrow }

/// Vector shape defined by the drag from [start] to [end].
class ShapeItem extends OverlayItem {
  ShapeItem({
    required super.id,
    required super.page,
    super.layerId,
    required this.shape,
    required this.start,
    required this.end,
    this.strokeColor = const Color(0xFFD32F2F),
    this.fillColor,
    this.strokeWidth = 2,
    this.dashed = false,
  });

  final ShapeKind shape;
  Offset start;
  Offset end;
  Color strokeColor;
  Color? fillColor;
  double strokeWidth;
  bool dashed;

  bool get isLinear => shape == ShapeKind.line || shape == ShapeKind.arrow;

  @override
  bool get rotatable => !isLinear;

  @override
  void rotateGeometry(Offset center, double degrees) {
    start = rotatePoint(start, center, degrees);
    end = rotatePoint(end, center, degrees);
  }

  Rect get rect => Rect.fromPoints(start, end);

  @override
  Rect get bounds => rect.inflate(strokeWidth / 2 + (shape == ShapeKind.arrow ? arrowHeadSize : 0) + 2);

  double get arrowHeadSize => math.max(8.0, strokeWidth * 4);

  /// The two back corners of the arrow head at [end].
  (Offset, Offset) arrowHead() {
    final d = end - start;
    final len = d.distance;
    if (len == 0) return (end, end);
    final u = d / len;
    final n = Offset(-u.dy, u.dx);
    final h = math.min(arrowHeadSize, len * 0.6);
    final base = end - u * h;
    return (base + n * (h * 0.5), base - n * (h * 0.5));
  }

  bool hit(Offset point, double tolerance) {
    final p = unrotate(point);
    final t = tolerance + strokeWidth / 2;
    switch (shape) {
      case ShapeKind.line:
      case ShapeKind.arrow:
        return segmentDistance(p, start, end) <= t;
      case ShapeKind.rectangle:
        final r = rect;
        if (fillColor != null && r.contains(p)) return true;
        return r.inflate(t).contains(p) && !r.deflate(t).contains(p);
      case ShapeKind.ellipse:
        final r = rect;
        if (r.width < 1 || r.height < 1) return r.inflate(t).contains(p);
        final c = r.center;
        final nx = (p.dx - c.dx) / (r.width / 2), ny = (p.dy - c.dy) / (r.height / 2);
        final d = math.sqrt(nx * nx + ny * ny);
        if (fillColor != null && d <= 1) return true;
        final scale = math.min(r.width, r.height) / 2;
        return (d - 1).abs() * scale <= t;
    }
  }

  @override
  ShapeItem copy() => ShapeItem(
    id: id,
    page: page,
    layerId: layerId,
    shape: shape,
    start: start,
    end: end,
    strokeColor: strokeColor,
    fillColor: fillColor,
    strokeWidth: strokeWidth,
    dashed: dashed,
  ).let(copyBase);

  @override
  void translate(Offset delta) {
    start += delta;
    end += delta;
  }

  @override
  String get typeKey => 'shape';

  @override
  Map<String, dynamic> fields() => {
    'shape': shape.index,
    'a': _off(start),
    'b': _off(end),
    'stroke': _col(strokeColor),
    'fill': fillColor == null ? null : _col(fillColor!),
    'w': strokeWidth,
    'dash': dashed,
  };
}

/// Manual redaction box: an opaque rectangle (black, white or any color).
/// When the document is exported, every page that has one is rasterized,
/// so the covered text can no longer be selected, searched or copied.
class RedactItem extends ShapeItem {
  RedactItem({
    required super.id,
    required super.page,
    super.layerId,
    required super.start,
    required super.end,
    Color color = const Color(0xFF000000),
  }) : super(shape: ShapeKind.rectangle, strokeColor: color, fillColor: color, strokeWidth: 0.5);

  Color get color => fillColor ?? strokeColor;
  set color(Color c) {
    final solid = c.withValues(alpha: 1);
    fillColor = solid;
    strokeColor = solid;
  }

  // Always fully opaque and normal: a see-through redaction hides nothing.
  @override
  double get opacity => 1;
  @override
  set opacity(double v) {}
  @override
  LayerBlend get blend => LayerBlend.normal;
  @override
  set blend(LayerBlend v) {}

  @override
  bool get rotatable => false;

  @override
  bool hit(Offset point, double tolerance) => rect.inflate(tolerance).contains(point);

  @override
  RedactItem copy() => RedactItem(id: id, page: page, layerId: layerId, start: start, end: end, color: color);

  @override
  String get typeKey => 'redact';

  @override
  Map<String, dynamic> fields() => {'a': _off(start), 'b': _off(end), 'color': _col(color)};
}

extension _Let<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
