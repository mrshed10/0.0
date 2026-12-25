import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/notebook/note_layout.dart';
import '../../core/notebook/note_tags.dart';
import '../../core/notebook/paper.dart';

/// The editor's paper, in points: the page colour, the lines, squares or
/// dots of the PDF, running on continuously, and a labelled break where each
/// new sheet starts. The geometry is [NoteLayout]'s, so text typed on a line
/// is printed on that line.
class NotePaperPainter extends CustomPainter {
  NotePaperPainter({
    required this.paper,
    required this.rtl,
    required this.baseline,
    required this.breaks,
    required this.labels,
    required this.labelStyle,
  });

  final PaperSpec paper;
  final bool rtl;
  final double baseline;

  /// Slot indexes (from the title's) where a new sheet starts.
  final List<int> breaks;

  /// The label shown at each break ("Sheet 2"…).
  final List<String> labels;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = paper.pageColor);
    final content = NoteLayout.contentRect(paper);
    final sp = paper.spacingPt;
    final line = Paint()
      ..color = paper.lineColor
      ..strokeWidth = 0.6;
    final slots = ((size.height - content.top) / sp).floor();
    switch (paper.style) {
      case PaperStyle.blank:
        break;
      case PaperStyle.ruled:
        final off = NoteLayout.ruleOffset(paper, baseline);
        for (var k = 0; k < slots; k++) {
          final y = NoteLayout.slotTop(paper, k) + off;
          canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
        }
      case PaperStyle.grid:
        for (final y in _steps(content.top, sp, size.height)) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
        }
        for (final x in _steps(rtl ? content.right : content.left, sp, size.width)) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
        }
      case PaperStyle.dots:
        final dot = Paint()..color = paper.lineColor;
        for (final y in _steps(content.top, sp, size.height)) {
          for (final x in _steps(rtl ? content.right : content.left, sp, size.width)) {
            canvas.drawCircle(Offset(x, y), 0.9, dot);
          }
        }
    }
    if (paper.style == PaperStyle.ruled && paper.marginLine) {
      final x = rtl ? content.right + 6 : content.left - 6;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = PaperSpec.marginLineColor
          ..strokeWidth = 0.8,
      );
    }
    // Sheet breaks: a dashed rule across the page and the new sheet's name.
    final dash = Paint()
      ..color = labelStyle.color ?? Colors.grey
      ..strokeWidth = 0.8;
    for (final (i, slot) in breaks.indexed) {
      final y = NoteLayout.slotTop(paper, slot);
      for (var x = 0.0; x < size.width; x += 8) {
        canvas.drawLine(Offset(x, y), Offset(math.min(size.width, x + 4), y), dash);
      }
      final tp = TextPainter(
        text: TextSpan(text: labels[i], style: labelStyle),
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      )..layout();
      final x = rtl ? size.width - tp.width - 4 : 4.0;
      canvas.drawRect(
        Rect.fromLTWH(x - 2, y - tp.height / 2, tp.width + 4, tp.height),
        Paint()..color = paper.pageColor,
      );
      tp.paint(canvas, Offset(x, y - tp.height / 2));
      tp.dispose();
    }
  }

  static List<double> _steps(double origin, double step, double extent) {
    final first = origin - (origin / step).floor() * step;
    return [for (var v = first; v <= extent + 0.001; v += step) v];
  }

  @override
  bool shouldRepaint(NotePaperPainter old) =>
      old.paper.toMap().toString() != paper.toMap().toString() ||
      old.rtl != rtl ||
      old.baseline != baseline ||
      old.breaks.join(',') != breaks.join(',') ||
      old.labelStyle != labelStyle;
}

/// Tag icons in the margin, drawn from the same shapes as the PDF's.
class TagMarksPainter extends CustomPainter {
  TagMarksPainter(this.marks);

  final List<(NoteTag, List<(Rect, bool)>)> marks;

  static void paintShapes(Canvas canvas, List<TagShape> shapes) {
    for (final sh in shapes) {
      final path = Path()..addPolygon(sh.points, sh.closed);
      canvas.drawPath(
        path,
        Paint()
          ..color = sh.color
          ..style = sh.fill ? PaintingStyle.fill : PaintingStyle.stroke
          ..strokeWidth = sh.width
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final (t, boxes) in marks) {
      for (final (box, todo) in boxes) {
        paintShapes(canvas, TagGlyphs.shapes(t, todo, box));
      }
    }
  }

  String _sig(List<(NoteTag, List<(Rect, bool)>)> m) =>
      [for (final (t, b) in m) '${t.toMap()}${b.map((e) => e.$1).join()}'].join('|');

  @override
  bool shouldRepaint(TagMarksPainter old) => _sig(old.marks) != _sig(marks);
}
