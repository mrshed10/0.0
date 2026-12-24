import 'dart:math' as math;
import 'dart:ui';

import '../arabic/text_spec.dart';

/// Slide sizes, in points.
enum SlideRatio { wide, standard, custom }

/// A colour that is either a slot of the deck's theme or a fixed value.
/// Themed colours follow the theme when it changes.
class SlideColor {
  const SlideColor.slot(String this.slot) : value = null;
  const SlideColor.fixed(Color this.value) : slot = null;

  /// One of [ThemeSlots].
  final String? slot;
  final Color? value;

  Color resolve(DeckTheme t) => value ?? t.color(slot!);

  Object toJson() => slot ?? value!.toARGB32();

  static SlideColor? parse(Object? v) => switch (v) {
    final String s => SlideColor.slot(s),
    final int c => SlideColor.fixed(Color(c)),
    _ => null,
  };

  @override
  bool operator ==(Object other) => other is SlideColor && other.slot == slot && other.value == value;

  @override
  int get hashCode => Object.hash(slot, value);
}

abstract final class ThemeSlots {
  static const bg = 'bg';
  static const bg2 = 'bg2';
  static const text = 'text';
  static const text2 = 'text2';
  static const accent1 = 'accent1';
  static const accent2 = 'accent2';
  static const accent3 = 'accent3';
  static const accent4 = 'accent4';
  static const all = [bg, bg2, text, text2, accent1, accent2, accent3, accent4];
}

/// Colours and fonts shared by every slide of a deck.
class DeckTheme {
  DeckTheme({
    required this.id,
    required this.colors,
    required this.titleFont,
    required this.bodyFont,
    this.gradient = false,
  });

  final String id;

  /// Keyed by [ThemeSlots].
  final Map<String, Color> colors;
  String titleFont;
  String bodyFont;

  /// The theme's default background is a gradient from bg to bg2.
  bool gradient;

  Color color(String slot) => colors[slot] ?? const Color(0xFF000000);

  DeckTheme copy() =>
      DeckTheme(id: id, colors: Map.of(colors), titleFont: titleFont, bodyFont: bodyFont, gradient: gradient);

  Map<String, Object?> toMap() => {
    'id': id,
    'colors': {for (final e in colors.entries) e.key: e.value.toARGB32()},
    'titleFont': titleFont,
    'bodyFont': bodyFont,
    'gradient': gradient,
  };

  static DeckTheme fromMap(Map m) => DeckTheme(
    id: m['id'] as String? ?? 'custom',
    colors: {for (final e in (m['colors'] as Map? ?? const {}).entries) e.key as String: Color(e.value as int)},
    titleFont: m['titleFont'] as String? ?? 'cairo',
    bodyFont: m['bodyFont'] as String? ?? 'naskh',
    gradient: m['gradient'] as bool? ?? false,
  );

  static DeckTheme preset(String id) => (presets.firstWhere((t) => t.id == id, orElse: () => presets.first)).copy();

  static DeckTheme _p(String id, List<int> c, String title, String body, {bool gradient = false}) => DeckTheme(
    id: id,
    colors: {for (final (i, s) in ThemeSlots.all.indexed) s: Color(c[i])},
    titleFont: title,
    bodyFont: body,
    gradient: gradient,
  );

  /// Ready-made themes (bg, bg2, text, text2, accent1-4).
  static final presets = [
    _p(
      'office',
      [0xFFFFFFFF, 0xFFE7EEF6, 0xFF1F2937, 0xFF4B5563, 0xFF1565C0, 0xFFEF6C00, 0xFF2E7D32, 0xFF6A1B9A],
      'cairo',
      'naskh',
    ),
    _p(
      'desert',
      [0xFFFBF6EE, 0xFFF1E4CC, 0xFF3E2C1C, 0xFF6D5843, 0xFFB5651D, 0xFF8D6E63, 0xFF607D3B, 0xFFC0392B],
      'amiri',
      'naskh',
    ),
    _p(
      'ocean',
      [0xFF0B2545, 0xFF13315C, 0xFFFFFFFF, 0xFFB8C7DD, 0xFF4FC3F7, 0xFFFFC857, 0xFF8EE3C8, 0xFFF28482],
      'tajawal',
      'tajawal',
      gradient: true,
    ),
    _p(
      'forest',
      [0xFFF3F7F2, 0xFFDDEBD8, 0xFF1B3022, 0xFF41584A, 0xFF2D6A4F, 0xFF95A303, 0xFFB7791F, 0xFF1D4E89],
      'cairo',
      'sans_ar',
    ),
    _p(
      'night',
      [0xFF121212, 0xFF262A33, 0xFFF5F5F5, 0xFFBDBDBD, 0xFFFFB300, 0xFF29B6F6, 0xFFEF5350, 0xFF66BB6A],
      'cairo',
      'sans_ar',
      gradient: true,
    ),
    _p(
      'royal',
      [0xFFFFFFFF, 0xFFF3EEF9, 0xFF231942, 0xFF5E548E, 0xFF5E2B97, 0xFFC9A227, 0xFF9F86C0, 0xFFE07A5F],
      'amiri',
      'amiri',
    ),
    _p(
      'mint',
      [0xFFF7FFFD, 0xFFD8F3EC, 0xFF073B3A, 0xFF35605A, 0xFF0B6E4F, 0xFF08A045, 0xFFFF7F51, 0xFF2364AA],
      'tajawal',
      'naskh',
    ),
    _p(
      'coral',
      [0xFFFFF8F3, 0xFFFFE1D3, 0xFF3D1F1A, 0xFF6F4A42, 0xFFE4572E, 0xFF17BEBB, 0xFFFFC914, 0xFF76B041],
      'cairo',
      'tajawal',
    ),
  ];
}

enum BgKind { theme, solid, gradient, image }

/// A slide's background.
class SlideBackground {
  SlideBackground({
    this.kind = BgKind.theme,
    this.color = const SlideColor.slot(ThemeSlots.bg),
    this.color2 = const SlideColor.slot(ThemeSlots.bg2),
    this.angle = 90,
    this.imagePath,
    this.dim = 0,
  });

  BgKind kind;
  SlideColor color;
  SlideColor color2;

  /// Gradient direction in degrees, 0 = left to right, 90 = top to bottom.
  double angle;
  String? imagePath;

  /// 0..0.8: a dark veil over an image so text stays readable.
  double dim;

  SlideBackground copy() =>
      SlideBackground(kind: kind, color: color, color2: color2, angle: angle, imagePath: imagePath, dim: dim);

  Map<String, Object?> toMap() => {
    'kind': kind.name,
    'color': color.toJson(),
    'color2': color2.toJson(),
    'angle': angle,
    'image': ?imagePath,
    if (dim > 0) 'dim': dim,
  };

  static SlideBackground fromMap(Map? m) {
    if (m == null) return SlideBackground();
    return SlideBackground(
      kind: BgKind.values.asNameMap()[m['kind']] ?? BgKind.theme,
      color: SlideColor.parse(m['color']) ?? const SlideColor.slot(ThemeSlots.bg),
      color2: SlideColor.parse(m['color2']) ?? const SlideColor.slot(ThemeSlots.bg2),
      angle: (m['angle'] as num?)?.toDouble() ?? 90,
      imagePath: m['image'] as String?,
      dim: (m['dim'] as num?)?.toDouble() ?? 0,
    );
  }

  /// What is actually painted: the theme default resolved.
  ({BgKind kind, Color c1, Color c2, double angle, String? image, double dim}) resolve(DeckTheme t) => switch (kind) {
    BgKind.theme => (
      kind: t.gradient ? BgKind.gradient : BgKind.solid,
      c1: t.color(ThemeSlots.bg),
      c2: t.color(ThemeSlots.bg2),
      angle: 90,
      image: null,
      dim: 0,
    ),
    _ => (kind: kind, c1: color.resolve(t), c2: color2.resolve(t), angle: angle, image: imagePath, dim: dim),
  };
}

enum ElKind { text, shape, image }

enum ShapeType { rect, roundRect, ellipse, triangle, diamond, line, arrow }

enum VAlign { top, middle, bottom }

/// Placeholder roles from slide layouts. An empty placeholder shows a hint
/// in the editor and nothing when exported.
enum PhRole { title, subtitle, body, headA, bodyA, headB, bodyB }

/// One object on a slide. Text boxes, shapes and pictures share the box,
/// fill, border and (for text boxes and shapes) text properties.
class SlideEl {
  SlideEl({
    required this.id,
    required this.kind,
    required this.frame,
    this.shape = ShapeType.rect,
    this.rotation = 0,
    this.group,
    this.role,
    this.text = '',
    this.fontId,
    this.fontSize = 20,
    this.bold = false,
    this.color = const SlideColor.slot(ThemeSlots.text),
    this.align = TextAlignX.start,
    this.dir = TextDir.auto,
    this.vAlign = VAlign.top,
    this.lineHeight = 1.15,
    this.bullets = false,
    this.fill,
    this.stroke,
    this.strokeWidth = 0,
    this.opacity = 1,
    this.imagePath,
    this.flip = false,
  });

  final String id;
  ElKind kind;
  Rect frame;
  ShapeType shape;

  /// Degrees clockwise around the frame's centre.
  double rotation;

  /// Elements with the same group id move and resize together.
  String? group;
  PhRole? role;

  String text;

  /// Null: the theme's title font for titles, body font otherwise.
  String? fontId;
  double fontSize;
  bool bold;
  SlideColor color;
  TextAlignX align;
  TextDir dir;
  VAlign vAlign;
  double lineHeight;
  bool bullets;

  SlideColor? fill;
  SlideColor? stroke;
  double strokeWidth;
  double opacity;
  String? imagePath;

  /// A line drawn from the bottom-left corner to the top-right one.
  bool flip;

  bool get isLinear => kind == ElKind.shape && (shape == ShapeType.line || shape == ShapeType.arrow);
  bool get hasText => kind == ElKind.text || (kind == ElKind.shape && !isLinear);
  bool get isTitle => role == PhRole.title;
  bool get isPlaceholder => role != null;

  /// Text inset in points.
  static const inset = 6.0;

  String fontFor(DeckTheme t) => fontId ?? (role == PhRole.title || role == PhRole.subtitle ? t.titleFont : t.bodyFont);

  /// The text as printed: bullet marks added to each non-empty line.
  String get printedText => bullets ? text.split('\n').map((l) => l.trim().isEmpty ? l : '•  $l').join('\n') : text;

  SlideEl copy({String? id}) => SlideEl.fromMap(toMap(), id: id);

  Map<String, Object?> toMap() => {
    'id': id,
    'kind': kind.name,
    'x': frame.left,
    'y': frame.top,
    'w': frame.width,
    'h': frame.height,
    if (kind == ElKind.shape) 'shape': shape.name,
    if (rotation != 0) 'rot': rotation,
    'group': ?group,
    'role': ?role?.name,
    if (text.isNotEmpty) 'text': text,
    'font': ?fontId,
    'size': fontSize,
    if (bold) 'bold': true,
    'color': color.toJson(),
    'align': align.name,
    'dir': dir.name,
    'vAlign': vAlign.name,
    'lh': lineHeight,
    if (bullets) 'bullets': true,
    'fill': ?fill?.toJson(),
    'stroke': ?stroke?.toJson(),
    if (strokeWidth > 0) 'sw': strokeWidth,
    if (opacity < 1) 'op': opacity,
    'image': ?imagePath,
    if (flip) 'flip': true,
  };

  static SlideEl fromMap(Map m, {String? id}) {
    double d(String k, double def) => (m[k] as num?)?.toDouble() ?? def;
    return SlideEl(
      id: id ?? m['id'] as String,
      kind: ElKind.values.asNameMap()[m['kind']] ?? ElKind.text,
      frame: Rect.fromLTWH(d('x', 0), d('y', 0), d('w', 100), d('h', 40)),
      shape: ShapeType.values.asNameMap()[m['shape']] ?? ShapeType.rect,
      rotation: d('rot', 0),
      group: m['group'] as String?,
      role: PhRole.values.asNameMap()[m['role']],
      text: m['text'] as String? ?? '',
      fontId: m['font'] as String?,
      fontSize: d('size', 20),
      bold: m['bold'] as bool? ?? false,
      color: SlideColor.parse(m['color']) ?? const SlideColor.slot(ThemeSlots.text),
      align: TextAlignX.values.asNameMap()[m['align']] ?? TextAlignX.start,
      dir: TextDir.values.asNameMap()[m['dir']] ?? TextDir.auto,
      vAlign: VAlign.values.asNameMap()[m['vAlign']] ?? VAlign.top,
      lineHeight: d('lh', 1.15),
      bullets: m['bullets'] as bool? ?? false,
      fill: SlideColor.parse(m['fill']),
      stroke: SlideColor.parse(m['stroke']),
      strokeWidth: d('sw', 0),
      opacity: d('op', 1),
      imagePath: m['image'] as String?,
      flip: m['flip'] as bool? ?? false,
    );
  }

  /// The four corners of the rotated frame.
  List<Offset> get corners {
    final c = frame.center;
    return [
      for (final p in [frame.topLeft, frame.topRight, frame.bottomRight, frame.bottomLeft])
        rotateAround(p, c, rotation),
    ];
  }

  /// Bounding box of the rotated frame.
  Rect get visualBounds {
    if (rotation == 0) return frame;
    final cs = corners;
    return Rect.fromLTRB(
      cs.map((p) => p.dx).reduce(math.min),
      cs.map((p) => p.dy).reduce(math.min),
      cs.map((p) => p.dx).reduce(math.max),
      cs.map((p) => p.dy).reduce(math.max),
    );
  }

  /// Whether slide point [p] falls on this element ([slop] in points).
  bool hits(Offset p, {double slop = 6}) {
    final local = rotateAround(p, frame.center, -rotation);
    if (isLinear) {
      // Lines run corner to corner of the frame.
      final (a, b) = lineEnds;
      return _distToSegment(local, a, b) <= math.max(slop, strokeWidth / 2 + 2);
    }
    return frame.inflate(slop).contains(local);
  }

  /// End points of a line or arrow (unrotated): from the top-left corner to
  /// the bottom-right one, or bottom-left to top-right when [flip].
  (Offset, Offset) get lineEnds => flip ? (frame.bottomLeft, frame.topRight) : (frame.topLeft, frame.bottomRight);
}

Offset rotateAround(Offset p, Offset c, double degrees) {
  if (degrees == 0) return p;
  final a = degrees * math.pi / 180;
  final d = p - c;
  final cs = math.cos(a), sn = math.sin(a);
  return Offset(c.dx + d.dx * cs - d.dy * sn, c.dy + d.dx * sn + d.dy * cs);
}

double _distToSegment(Offset p, Offset a, Offset b) {
  final ab = b - a;
  final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
  if (len2 == 0) return (p - a).distance;
  final t = (((p - a).dx * ab.dx + (p - a).dy * ab.dy) / len2).clamp(0.0, 1.0);
  return (p - (a + ab * t)).distance;
}

enum SlideLayout { title, titleContent, comparison, blank }

class Slide {
  Slide({
    required this.id,
    this.layout = SlideLayout.blank,
    SlideBackground? background,
    List<SlideEl>? elements,
    this.notes = '',
  }) : background = background ?? SlideBackground(),
       elements = elements ?? [];

  final String id;
  SlideLayout layout;
  SlideBackground background;

  /// Back to front.
  final List<SlideEl> elements;
  String notes;

  SlideEl? byId(String id) {
    for (final e in elements) {
      if (e.id == id) return e;
    }
    return null;
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'layout': layout.name,
    'bg': background.toMap(),
    'els': [for (final e in elements) e.toMap()],
    if (notes.isNotEmpty) 'notes': notes,
  };

  static Slide fromMap(Map m, {String? id}) => Slide(
    id: id ?? m['id'] as String,
    layout: SlideLayout.values.asNameMap()[m['layout']] ?? SlideLayout.blank,
    background: SlideBackground.fromMap(m['bg'] as Map?),
    elements: [for (final e in (m['els'] as List? ?? const [])) SlideEl.fromMap(e as Map)],
    notes: m['notes'] as String? ?? '',
  );
}

/// A presentation.
class Deck {
  Deck({
    required this.id,
    required this.title,
    required this.updated,
    this.width = 960,
    this.height = 540,
    DeckTheme? theme,
    List<Slide>? slides,
    this.rtl = true,
    this.source,
  }) : theme = theme ?? DeckTheme.preset('office'),
       slides = slides ?? [];

  final String id;
  String title;
  DateTime updated;

  /// Slide size in points.
  double width;
  double height;
  DeckTheme theme;
  final List<Slide> slides;

  /// Layouts place text for right-to-left reading.
  bool rtl;

  /// Library file this deck was read from.
  String? source;

  Size get size => Size(width, height);

  static const wideSize = Size(960, 540);
  static const standardSize = Size(720, 540);

  SlideRatio get ratio {
    if ((width - wideSize.width).abs() < 0.5 && (height - wideSize.height).abs() < 0.5) return SlideRatio.wide;
    if ((width - standardSize.width).abs() < 0.5 && (height - standardSize.height).abs() < 0.5) {
      return SlideRatio.standard;
    }
    return SlideRatio.custom;
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'title': title,
    'updated': updated.millisecondsSinceEpoch,
    'w': width,
    'h': height,
    'theme': theme.toMap(),
    'slides': [for (final s in slides) s.toMap()],
    'rtl': rtl,
    'source': ?source,
  };

  static Deck fromMap(Map m) => Deck(
    id: m['id'] as String,
    title: m['title'] as String? ?? '',
    updated: DateTime.fromMillisecondsSinceEpoch(m['updated'] as int? ?? 0),
    width: (m['w'] as num?)?.toDouble() ?? 960,
    height: (m['h'] as num?)?.toDouble() ?? 540,
    theme: m['theme'] is Map ? DeckTheme.fromMap(m['theme'] as Map) : null,
    slides: [for (final s in (m['slides'] as List? ?? const [])) Slide.fromMap(s as Map)],
    rtl: m['rtl'] as bool? ?? true,
    source: m['source'] as String?,
  );
}
