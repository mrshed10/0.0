import 'dart:math' as math;
import 'dart:ui';

import '../pdf/overlay_items.dart' show segmentDistance;

/// Where a drawing lives on a notebook page.
///
/// * [text]: the page's writing area, in the editor's continuous
///   coordinates (points; the title's line at the top, the text's lines
///   following without the gaps between sheets). The PDF splits it into
///   sheets exactly as it does the text.
/// * an inserted PDF's page: that page's own coordinates (points, top-left
///   origin), so growing text never moves a note made on a page of slides.
class NoteSurface {
  NoteSurface._();

  static const text = 'text';

  static String pdf(String attachment, int page) => 'pdf:$attachment:$page';

  /// (attachment id, 0-based page) of a PDF surface, or null for the text.
  static (String, int)? parsePdf(String surface) {
    if (!surface.startsWith('pdf:')) return null;
    final i = surface.lastIndexOf(':');
    final page = int.tryParse(surface.substring(i + 1));
    if (page == null || i <= 4) return null;
    return (surface.substring(4, i), page);
  }
}

/// Move, scale and rotate about [center], then shift by [offset]: what the
/// lasso's handles do to a selection.
class NoteTransform {
  const NoteTransform({this.center = Offset.zero, this.offset = Offset.zero, this.scale = 1, this.degrees = 0});

  final Offset center;
  final Offset offset;
  final double scale;
  final double degrees;

  static const identity = NoteTransform();

  bool get isIdentity => offset == Offset.zero && scale == 1 && degrees == 0;

  Offset apply(Offset p) {
    final r = degrees * math.pi / 180;
    final d = (p - center) * scale;
    final c = math.cos(r), s = math.sin(r);
    return center + Offset(d.dx * c - d.dy * s, d.dx * s + d.dy * c) + offset;
  }
}

/// A pen or highlighter stroke.
class NoteStroke {
  NoteStroke({
    required this.id,
    required this.surface,
    required this.points,
    required this.color,
    required this.width,
    this.highlighter = false,
  });

  final String id;
  String surface;
  List<Offset> points;
  Color color;
  double width;

  /// Drawn translucent and under the text, so it never hides what it marks.
  bool highlighter;

  /// Highlighter strokes are this opaque at most, whatever colour is picked.
  static const highlighterAlpha = 0.38;

  /// The colour a stroke is painted with.
  Color get paint => highlighter ? color.withValues(alpha: math.min(color.a, highlighterAlpha)) : color;

  Rect get bounds {
    if (points.isEmpty) return Rect.zero;
    var l = points.first.dx, t = points.first.dy, r = l, b = t;
    for (final p in points) {
      l = math.min(l, p.dx);
      r = math.max(r, p.dx);
      t = math.min(t, p.dy);
      b = math.max(b, p.dy);
    }
    return Rect.fromLTRB(l, t, r, b).inflate(width / 2);
  }

  /// Distance from [p] to the stroke's centre line.
  double distanceTo(Offset p) {
    if (points.isEmpty) return double.infinity;
    if (points.length == 1) return (points.first - p).distance;
    var best = double.infinity;
    for (var i = 1; i < points.length; i++) {
      best = math.min(best, segmentDistance(p, points[i - 1], points[i]));
    }
    return best;
  }

  /// Whether an eraser of [radius] at [p] touches the stroke.
  bool touches(Offset p, double radius) => distanceTo(p) <= radius + width / 2;

  /// What is left of the stroke after an eraser of [radius] passes at
  /// [center]: null if it is not touched, else the remaining pieces (none
  /// if it is all gone).
  List<List<Offset>>? eraseAround(Offset center, double radius) {
    if (!bounds.inflate(radius).contains(center) || !touches(center, radius)) return null;
    // Long straight segments are resampled, so a cut can land in their middle.
    final dense = <Offset>[];
    final step = math.max(0.5, radius / 2);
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
    final reach = radius + width / 2;
    final pieces = <List<Offset>>[];
    var current = <Offset>[];
    for (final p in dense) {
      if ((p - center).distance <= reach) {
        if (current.length > 1) pieces.add(current);
        current = <Offset>[];
      } else {
        current.add(p);
      }
    }
    if (current.length > 1) pieces.add(current);
    return pieces;
  }

  void transform(NoteTransform t) {
    points = [for (final p in points) t.apply(p)];
    width *= t.scale;
  }

  NoteStroke copy({String? id, List<Offset>? points}) => NoteStroke(
    id: id ?? this.id,
    surface: surface,
    points: points ?? List.of(this.points),
    color: color,
    width: width,
    highlighter: highlighter,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    's': surface,
    'p': [
      for (final p in points) ...[_r(p.dx), _r(p.dy)],
    ],
    'c': color.toARGB32(),
    'w': _r(width),
    if (highlighter) 'h': true,
  };

  static NoteStroke fromMap(Map m) {
    final raw = (m['p'] as List? ?? const []).cast<num>();
    return NoteStroke(
      id: m['id'] as String,
      surface: m['s'] as String? ?? NoteSurface.text,
      points: [for (var i = 0; i + 1 < raw.length; i += 2) Offset(raw[i].toDouble(), raw[i + 1].toDouble())],
      color: Color((m['c'] as num?)?.toInt() ?? 0xFF000000),
      width: (m['w'] as num?)?.toDouble() ?? 1.5,
      highlighter: m['h'] == true,
    );
  }
}

double _r(double v) => (v * 100).roundToDouble() / 100;

/// A picture or a table placed on a surface: a box that can turn.
sealed class NoteBox {
  NoteBox({required this.id, required this.surface, required this.rect, this.rotation = 0});

  final String id;
  String surface;

  /// The box before rotation, in surface points.
  Rect rect;

  /// Clockwise, in degrees, about the box's centre.
  double rotation;

  /// The rotated box's corners.
  List<Offset> get corners {
    final t = NoteTransform(center: rect.center, degrees: rotation);
    return [
      for (final c in [rect.topLeft, rect.topRight, rect.bottomRight, rect.bottomLeft]) t.apply(c),
    ];
  }

  /// The upright box around the rotated one.
  Rect get bounds {
    final cs = corners;
    return Rect.fromLTRB(
      cs.map((c) => c.dx).reduce(math.min),
      cs.map((c) => c.dy).reduce(math.min),
      cs.map((c) => c.dx).reduce(math.max),
      cs.map((c) => c.dy).reduce(math.max),
    );
  }

  /// Whether [p] is inside the rotated box.
  bool contains(Offset p) => rect.contains(NoteTransform(center: rect.center, degrees: -rotation).apply(p));

  void transform(NoteTransform t) {
    final c = t.apply(rect.center);
    rect = Rect.fromCenter(center: c, width: rect.width * t.scale, height: rect.height * t.scale);
    rotation = (rotation + t.degrees) % 360;
  }

  NoteBox copy({String? id});

  Map<String, Object?> toMap();

  Map<String, Object?> _base(String type) => {
    'type': type,
    'id': id,
    's': surface,
    'r': [_r(rect.left), _r(rect.top), _r(rect.width), _r(rect.height)],
    if (rotation != 0) 'rot': _r(rotation),
  };

  static NoteBox? fromMap(Map m) {
    final r = (m['r'] as List? ?? const [0, 0, 10, 10]).cast<num>();
    final id = m['id'] as String;
    final surface = m['s'] as String? ?? NoteSurface.text;
    final rect = Rect.fromLTWH(r[0].toDouble(), r[1].toDouble(), r[2].toDouble(), r[3].toDouble());
    final rotation = (m['rot'] as num?)?.toDouble() ?? 0;
    return switch (m['type']) {
      'image' => NoteImage(id: id, surface: surface, rect: rect, rotation: rotation, file: m['f'] as String? ?? ''),
      'table' => NoteTable(
        id: id,
        surface: surface,
        rect: rect,
        rotation: rotation,
        cells: [
          for (final row in (m['cells'] as List? ?? const [])) [for (final c in (row as List)) '$c'],
        ],
        header: m['head'] != false,
      ),
      _ => null,
    };
  }
}

/// A picture, stored as [file] in the notebook's files folder.
class NoteImage extends NoteBox {
  NoteImage({required super.id, required super.surface, required super.rect, super.rotation, required this.file});

  final String file;

  @override
  NoteImage copy({String? id}) =>
      NoteImage(id: id ?? this.id, surface: surface, rect: rect, rotation: rotation, file: file);

  @override
  Map<String, Object?> toMap() => {..._base('image'), 'f': file};
}

/// A quick table: rows of cells, all rows as wide as the first.
class NoteTable extends NoteBox {
  NoteTable({
    required super.id,
    required super.surface,
    required super.rect,
    super.rotation,
    required List<List<String>> cells,
    this.header = true,
  }) : cells = cells.isEmpty
           ? [
               <String>[''],
             ]
           : cells;

  List<List<String>> cells;

  /// The first row is shaded and bold.
  bool header;

  int get rows => cells.length;
  int get columns => cells.isEmpty ? 0 : cells.first.length;

  /// A [rows] × [columns] table of empty cells.
  static List<List<String>> blank(int rows, int columns) => [
    for (var r = 0; r < rows; r++) [for (var c = 0; c < columns; c++) ''],
  ];

  /// The cell at [row], [column] in the box (before rotation).
  Rect cellRect(int row, int column, {required bool rtl}) {
    final w = rect.width / columns, h = rect.height / rows;
    final x = rtl ? rect.right - (column + 1) * w : rect.left + column * w;
    return Rect.fromLTWH(x, rect.top + row * h, w, h);
  }

  @override
  NoteTable copy({String? id}) => NoteTable(
    id: id ?? this.id,
    surface: surface,
    rect: rect,
    rotation: rotation,
    cells: [for (final r in cells) List.of(r)],
    header: header,
  );

  @override
  Map<String, Object?> toMap() => {..._base('table'), 'cells': cells, if (!header) 'head': false};
}

/// A PDF inserted into a page: its pages follow the text, each at its own
/// size, to write on.
class NoteAttachment {
  NoteAttachment({required this.id, required this.file, required this.name, required this.pages});

  final String id;

  /// Name in the notebook's files folder.
  final String file;

  /// The original file name, for the user.
  final String name;

  /// Size of each page, in points.
  final List<Size> pages;

  NoteAttachment copy() => NoteAttachment(id: id, file: file, name: name, pages: List.of(pages));

  Map<String, Object?> toMap() => {
    'id': id,
    'f': file,
    'n': name,
    'p': [
      for (final s in pages) ...[_r(s.width), _r(s.height)],
    ],
  };

  static NoteAttachment fromMap(Map m) {
    final raw = (m['p'] as List? ?? const []).cast<num>();
    return NoteAttachment(
      id: m['id'] as String,
      file: m['f'] as String? ?? '',
      name: m['n'] as String? ?? '',
      pages: [for (var i = 0; i + 1 < raw.length; i += 2) Size(raw[i].toDouble(), raw[i + 1].toDouble())],
    );
  }
}

/// Everything drawn or placed on a page, apart from its text and tags.
class NoteDrawing {
  NoteDrawing({List<NoteStroke>? strokes, List<NoteBox>? boxes, List<NoteAttachment>? attachments})
    : strokes = strokes ?? [],
      boxes = boxes ?? [],
      attachments = attachments ?? [];

  /// In drawing order.
  final List<NoteStroke> strokes;

  /// Pictures and tables, bottom first.
  final List<NoteBox> boxes;
  final List<NoteAttachment> attachments;

  bool get isEmpty => strokes.isEmpty && boxes.isEmpty && attachments.isEmpty;

  NoteDrawing copy() => NoteDrawing(
    strokes: [for (final s in strokes) s.copy()],
    boxes: [for (final b in boxes) b.copy()],
    attachments: [for (final a in attachments) a.copy()],
  );

  /// Files of pictures and PDFs this drawing uses.
  Set<String> get files => {
    for (final b in boxes)
      if (b is NoteImage) b.file,
    for (final a in attachments) a.file,
  };

  /// Every PDF surface, in order: each attachment's pages.
  List<(String surface, NoteAttachment attachment, int page)> get pdfSurfaces => [
    for (final a in attachments)
      for (var i = 0; i < a.pages.length; i++) (NoteSurface.pdf(a.id, i), a, i),
  ];

  Iterable<NoteStroke> strokesOn(String surface) => strokes.where((s) => s.surface == surface);
  Iterable<NoteBox> boxesOn(String surface) => boxes.where((b) => b.surface == surface);

  /// Lowest point anything reaches on [surface].
  double bottomOf(String surface) {
    var b = 0.0;
    for (final s in strokesOn(surface)) {
      b = math.max(b, s.bounds.bottom);
    }
    for (final x in boxesOn(surface)) {
      b = math.max(b, x.bounds.bottom);
    }
    return b;
  }

  // ---- Erasing --------------------------------------------------------

  /// Removes every stroke on [surface] an eraser of [radius] at [p] touches.
  /// Returns whether anything went.
  bool eraseStrokes(String surface, Offset p, double radius) {
    final before = strokes.length;
    strokes.removeWhere((s) => s.surface == surface && s.touches(p, radius));
    return strokes.length != before;
  }

  /// Cuts away the parts of strokes on [surface] within [radius] of [p];
  /// [newId] names the pieces a stroke breaks into.
  bool erasePartial(String surface, Offset p, double radius, String Function() newId) {
    var changed = false;
    for (var i = strokes.length - 1; i >= 0; i--) {
      final s = strokes[i];
      if (s.surface != surface) continue;
      final pieces = s.eraseAround(p, radius);
      if (pieces == null) continue;
      changed = true;
      strokes.removeAt(i);
      // The pieces keep the stroke's place in the drawing order.
      strokes.insertAll(i, [for (final (k, pts) in pieces.indexed) s.copy(id: k == 0 ? s.id : newId(), points: pts)]);
    }
    return changed;
  }

  // ---- Selection ------------------------------------------------------

  /// Ids of what a lasso [polygon] on [surface] takes: strokes with most of
  /// their points inside it, boxes whose centre is inside it.
  Set<String> lasso(String surface, List<Offset> polygon) {
    if (polygon.length < 3) return {};
    final out = <String>{};
    for (final s in strokesOn(surface)) {
      if (s.points.isEmpty) continue;
      final inside = s.points.where((p) => pointInPolygon(p, polygon)).length;
      if (inside * 2 >= s.points.length) out.add(s.id);
    }
    for (final b in boxesOn(surface)) {
      if (pointInPolygon(b.rect.center, polygon)) out.add(b.id);
    }
    return out;
  }

  /// Bounds of the selected [ids], or null if none is here.
  Rect? boundsOf(Set<String> ids) {
    Rect? r;
    for (final s in strokes) {
      if (ids.contains(s.id)) r = r == null ? s.bounds : r.expandToInclude(s.bounds);
    }
    for (final b in boxes) {
      if (ids.contains(b.id)) r = r == null ? b.bounds : r.expandToInclude(b.bounds);
    }
    return r;
  }

  void transform(Set<String> ids, NoteTransform t) {
    for (final s in strokes) {
      if (ids.contains(s.id)) s.transform(t);
    }
    for (final b in boxes) {
      if (ids.contains(b.id)) b.transform(t);
    }
  }

  /// Removes [ids]; returns whether anything went.
  bool remove(Set<String> ids) {
    final before = strokes.length + boxes.length;
    strokes.removeWhere((s) => ids.contains(s.id));
    boxes.removeWhere((b) => ids.contains(b.id));
    return strokes.length + boxes.length != before;
  }

  /// Copies of [ids], shifted by [by]; returns the copies' ids.
  Set<String> duplicate(Set<String> ids, Offset by, String Function() newId) {
    final out = <String>{};
    for (final s in strokes.where((s) => ids.contains(s.id)).toList()) {
      final c = s.copy(id: newId())..transform(NoteTransform(offset: by));
      strokes.add(c);
      out.add(c.id);
    }
    for (final b in boxes.where((b) => ids.contains(b.id)).toList()) {
      final c = b.copy(id: newId())..transform(NoteTransform(offset: by));
      boxes.add(c);
      out.add(c.id);
    }
    return out;
  }

  /// Removes an inserted PDF with everything written on its pages.
  void removeAttachment(String id) {
    attachments.removeWhere((a) => a.id == id);
    bool on(String surface) => NoteSurface.parsePdf(surface)?.$1 == id;
    strokes.removeWhere((s) => on(s.surface));
    boxes.removeWhere((b) => on(b.surface));
  }

  // ---- Storage ----------------------------------------------------------

  Map<String, Object?> toMap() => {
    if (strokes.isNotEmpty) 'strokes': [for (final s in strokes) s.toMap()],
    if (boxes.isNotEmpty) 'boxes': [for (final b in boxes) b.toMap()],
    if (attachments.isNotEmpty) 'pdfs': [for (final a in attachments) a.toMap()],
  };

  static NoteDrawing fromMap(Map? m) {
    if (m == null) return NoteDrawing();
    return NoteDrawing(
      strokes: [
        for (final s in (m['strokes'] as List?) ?? const [])
          if (s is Map) NoteStroke.fromMap(s),
      ],
      boxes: [
        for (final b in (m['boxes'] as List?) ?? const [])
          if (b is Map) ?NoteBox.fromMap(b),
      ],
      attachments: [
        for (final a in (m['pdfs'] as List?) ?? const [])
          if (a is Map) NoteAttachment.fromMap(a),
      ],
    );
  }
}

/// Even-odd test: whether [p] is inside [polygon].
bool pointInPolygon(Offset p, List<Offset> polygon) {
  var inside = false;
  for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
    final a = polygon[i], b = polygon[j];
    if ((a.dy > p.dy) != (b.dy > p.dy) && p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx) {
      inside = !inside;
    }
  }
  return inside;
}

/// Undo and redo for a page's drawing: whole snapshots, so the text and its
/// tags, which have their own undo, are never touched.
class InkHistory {
  InkHistory({this.limit = 60});

  final int limit;
  final _undo = <NoteDrawing>[];
  final _redo = <NoteDrawing>[];

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  /// Records [before], the drawing as it was before a change.
  void push(NoteDrawing before) {
    _undo.add(before.copy());
    if (_undo.length > limit) _undo.removeAt(0);
    _redo.clear();
  }

  /// The drawing to go back to from [current], or null.
  NoteDrawing? undo(NoteDrawing current) {
    if (_undo.isEmpty) return null;
    _redo.add(current.copy());
    return _undo.removeLast();
  }

  NoteDrawing? redo(NoteDrawing current) {
    if (_redo.isEmpty) return null;
    _undo.add(current.copy());
    return _redo.removeLast();
  }
}

/// A stroke as the curve both the editor and the PDF draw: quadratic
/// pieces through the midpoints between samples, which smooths a finger's
/// jitter without leaving the samples' path. Each piece is (start, control,
/// end); a lone sample gives none (it is drawn as a dot).
List<(Offset, Offset, Offset)> strokeCurve(List<Offset> pts) {
  if (pts.length < 2) return const [];
  if (pts.length == 2) return [(pts[0], Offset.lerp(pts[0], pts[1], 0.5)!, pts[1])];
  final out = <(Offset, Offset, Offset)>[];
  var start = pts[0];
  for (var i = 1; i < pts.length - 1; i++) {
    final end = i == pts.length - 2 ? pts[i + 1] : Offset.lerp(pts[i], pts[i + 1], 0.5)!;
    out.add((start, pts[i], end));
    start = end;
  }
  return out;
}

/// Colours of quick tables, shared by the editor and the PDF.
class TableStyle {
  TableStyle._();
  static const border = Color(0xFF90A4AE);
  static const headerFill = Color(0xFFE3EAF0);
}
