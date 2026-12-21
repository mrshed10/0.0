import 'dart:math' as math;
import 'dart:ui';

import '../../core/pdf/overlay_items.dart';
import '../../shared/ink_path.dart';

/// Splits [source] into dashes of [dash] length separated by [gap].
Path dashPath(Path source, double dash, double gap) {
  final out = Path();
  for (final m in source.computeMetrics()) {
    var d = 0.0;
    while (d < m.length) {
      final next = math.min(d + dash, m.length);
      out.addPath(m.extractPath(d, next), Offset.zero);
      d = next + gap;
    }
  }
  return out;
}

void paintMarkup(Canvas canvas, MarkupKind kind, Rect r, Color color, {bool plain = false}) {
  switch (kind) {
    case MarkupKind.highlight:
      canvas.drawRect(
        r,
        Paint()
          ..color = color
          ..blendMode = plain ? BlendMode.srcOver : BlendMode.multiply,
      );
    case MarkupKind.underline:
      canvas.drawLine(r.bottomLeft, r.bottomRight, strokePaint(color, math.max(1.0, r.height * 0.08)));
    case MarkupKind.strike:
      canvas.drawLine(
        Offset(r.left, r.center.dy),
        Offset(r.right, r.center.dy),
        strokePaint(color, math.max(1.0, r.height * 0.08)),
      );
  }
}

void paintInk(Canvas canvas, InkItem i, {bool plain = false}) {
  if (i.pressures != null && i.points.length > 1) {
    // Variable width: one filled outline (no overlaps when translucent).
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.nonZero
        ..addPolygon(i.pressureOutline(), true),
      Paint()
        ..color = i.color
        ..isAntiAlias = true,
    );
    return;
  }
  final paint = strokePaint(i.color, i.width);
  if (i.marker) {
    paint.strokeCap = StrokeCap.butt;
    if (!plain) paint.blendMode = BlendMode.multiply;
  }
  canvas.drawPath(smoothPath(i.points), paint);
}

void paintShape(Canvas canvas, ShapeItem s) {
  final r = s.rect;
  if (s.fillColor != null && !s.isLinear) {
    final fill = Paint()..color = s.fillColor!;
    if (s.shape == ShapeKind.ellipse) {
      canvas.drawOval(r, fill);
    } else {
      canvas.drawRect(r, fill);
    }
  }
  if (s.strokeWidth <= 0) return;
  final pen = strokePaint(s.strokeColor, s.strokeWidth);
  Path path;
  switch (s.shape) {
    case ShapeKind.rectangle:
      pen.strokeJoin = StrokeJoin.miter;
      path = Path()..addRect(r);
    case ShapeKind.ellipse:
      path = Path()..addOval(r);
    case ShapeKind.line:
      path = Path()
        ..moveTo(s.start.dx, s.start.dy)
        ..lineTo(s.end.dx, s.end.dy);
    case ShapeKind.arrow:
      final d = s.end - s.start;
      final len = d.distance;
      final shaftEnd = len == 0 ? s.end : s.end - d / len * math.min(s.arrowHeadSize * 0.5, len * 0.3);
      path = Path()
        ..moveTo(s.start.dx, s.start.dy)
        ..lineTo(shaftEnd.dx, shaftEnd.dy);
      final (a, b) = s.arrowHead();
      canvas.drawPath(Path()..addPolygon([s.end, a, b], true), Paint()..color = s.strokeColor);
  }
  if (s.dashed) {
    pen.strokeCap = StrokeCap.butt;
    path = dashPath(path, s.strokeWidth * 3, s.strokeWidth * 2.5);
  }
  canvas.drawPath(path, pen);
}

/// Paints a vector item (markup, ink, shape) in page points. With [plain]
/// the highlighter's built-in multiply is left to the caller's layer.
void paintVectorItem(Canvas canvas, OverlayItem i, {bool plain = false}) {
  switch (i) {
    case MarkupItem m:
      paintMarkup(canvas, m.kind, m.rect, m.color, plain: plain);
    case InkItem k:
      paintInk(canvas, k, plain: plain);
    case ShapeItem s:
      paintShape(canvas, s);
    default:
      break;
  }
}

/// Highlighters multiply over the page unless the item has its own mode.
BlendMode itemBlendMode(OverlayItem i) {
  if (i.blend != LayerBlend.normal) return i.blend.flutter;
  final highlighter = (i is InkItem && i.marker) || (i is MarkupItem && i.kind == MarkupKind.highlight);
  return highlighter ? BlendMode.multiply : BlendMode.srcOver;
}

/// Paints a vector item with its rotation, opacity and blend mode.
void paintVectorItemStyled(Canvas canvas, OverlayItem i) {
  canvas.save();
  if (i.rotation != 0) {
    final c = i.bounds.center;
    canvas
      ..translate(c.dx, c.dy)
      ..rotate(i.rotation * math.pi / 180)
      ..translate(-c.dx, -c.dy);
  }
  final mode = itemBlendMode(i);
  if (i.opacity < 1 || mode != BlendMode.srcOver) {
    // Group the item so its own overlaps don't add up, then composite it.
    canvas.saveLayer(
      null,
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, i.opacity.clamp(0.0, 1.0))
        ..blendMode = mode,
    );
    paintVectorItem(canvas, i, plain: true);
    canvas.restore();
  } else {
    paintVectorItem(canvas, i);
  }
  canvas.restore();
}

bool isVectorItem(OverlayItem i) => i is MarkupItem || i is InkItem || i is ShapeItem;
