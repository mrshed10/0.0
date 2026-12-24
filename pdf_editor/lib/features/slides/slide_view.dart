import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/arabic/bidi.dart';
import '../../core/arabic/text_spec.dart';
import '../../core/fonts/font_manager.dart';
import '../../core/slides/slide_model.dart';
import '../../core/slides/slide_pdf.dart';

/// Draws one slide at its own size in points (wrap it in a FittedBox or
/// give it a [scale] to fit). Shared by the editor, thumbnails and the
/// slide show, so they all look like the exported PDF.
class SlideView extends StatelessWidget {
  const SlideView({super.key, required this.deck, required this.slide, this.hints, this.editor, this.editingId});

  final Deck deck;
  final Slide slide;

  /// Hint text for empty placeholders (null: show nothing, as in exports).
  final String Function(PhRole role)? hints;

  /// Builds the text field for the element being edited.
  final Widget Function(SlideEl e, TextStyle style, TextAlign align, TextDirection dir)? editor;
  final String? editingId;

  static TextDirection directionOf(SlideEl e, Deck d, [String? text]) => switch (e.dir) {
    TextDir.rtl => TextDirection.rtl,
    TextDir.ltr => TextDirection.ltr,
    TextDir.auto =>
      (Bidi.firstStrong(text ?? e.text) ?? (d.rtl ? TextDir.rtl : TextDir.ltr)) == TextDir.rtl
          ? TextDirection.rtl
          : TextDirection.ltr,
  };

  static TextStyle textStyle(SlideEl e, DeckTheme t) => TextStyle(
    fontFamily: FontManager.instance.byId(e.fontFor(t)).family,
    fontSize: e.fontSize,
    height: e.lineHeight,
    fontWeight: e.bold ? FontWeight.bold : FontWeight.normal,
    color: e.color.resolve(t),
  );

  static TextAlign textAlign(SlideEl e) => switch (e.align) {
    TextAlignX.start => TextAlign.start,
    TextAlignX.center => TextAlign.center,
    TextAlignX.end => TextAlign.end,
  };

  /// Height the text of [e] needs at its width, in points.
  static double textHeight(SlideEl e, Deck d) {
    final tp = TextPainter(
      text: TextSpan(text: e.printedText.isEmpty ? ' ' : e.printedText, style: textStyle(e, d.theme)),
      textDirection: directionOf(e, d),
      textAlign: textAlign(e),
    )..layout(maxWidth: math.max(4, e.frame.width - 2 * SlideEl.inset));
    final h = tp.height + 2 * SlideEl.inset;
    tp.dispose();
    return h;
  }

  @override
  Widget build(BuildContext context) {
    final t = deck.theme;
    return SizedBox(
      width: deck.width,
      height: deck.height,
      child: ClipRect(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: SlideBackgroundView(deck: deck, background: slide.background),
            ),
            for (final e in slide.elements)
              Positioned.fromRect(
                rect: e.frame,
                child: Transform.rotate(
                  angle: e.rotation * math.pi / 180,
                  child: Opacity(opacity: e.opacity.clamp(0.0, 1.0), child: _element(context, e, t)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _element(BuildContext context, SlideEl e, DeckTheme t) {
    switch (e.kind) {
      case ElKind.image:
        final f = e.imagePath == null ? null : File(e.imagePath!);
        return CustomPaint(
          foregroundPainter: _ShapePainter(e, t),
          child: f != null && f.existsSync()
              ? Image.file(f, fit: BoxFit.fill, gaplessPlayback: true)
              : const ColoredBox(
                  color: Color(0x22000000),
                  child: Center(child: Icon(Icons.broken_image_outlined)),
                ),
        );
      case ElKind.shape when e.isLinear:
        return CustomPaint(painter: _ShapePainter(e, t));
      case ElKind.shape || ElKind.text:
        final editing = e.id == editingId && editor != null;
        final style = textStyle(e, t);
        final empty = e.text.isEmpty && !editing;
        final hint = empty && e.isPlaceholder && hints != null ? hints!(e.role!) : null;
        Widget? text;
        if (editing) {
          text = editor!(e, style, textAlign(e), directionOf(e, deck));
        } else if (!empty || hint != null) {
          final shown = hint ?? e.printedText;
          text = Text(
            shown,
            style: hint == null ? style : style.copyWith(color: style.color?.withValues(alpha: 0.45)),
            textAlign: textAlign(e),
            textDirection: directionOf(e, deck, shown),
          );
        }
        return CustomPaint(
          painter: _ShapePainter(e, t, dashedHint: hint != null),
          child: SizedBox.expand(
            child: text == null
                ? null
                : Padding(
                    padding: const EdgeInsets.all(SlideEl.inset),
                    child: OverflowBox(
                      maxHeight: double.infinity,
                      alignment: switch (e.vAlign) {
                        VAlign.top => Alignment.topCenter,
                        VAlign.middle => Alignment.center,
                        VAlign.bottom => Alignment.bottomCenter,
                      },
                      child: SizedBox(width: math.max(4, e.frame.width - 2 * SlideEl.inset), child: text),
                    ),
                  ),
          ),
        );
    }
  }
}

/// A slide's background: colour, gradient or picture.
class SlideBackgroundView extends StatelessWidget {
  const SlideBackgroundView({super.key, required this.deck, required this.background});
  final Deck deck;
  final SlideBackground background;

  @override
  Widget build(BuildContext context) {
    final bg = background.resolve(deck.theme);
    switch (bg.kind) {
      case BgKind.gradient:
        // Same geometry as the PDF: the gradient runs along the angle over
        // the slide's whole extent in that direction.
        final rad = bg.angle * math.pi / 180;
        final w = deck.width, h = deck.height;
        final span = (w * math.cos(rad)).abs() + (h * math.sin(rad)).abs();
        final dx = math.cos(rad) * span / 2, dy = math.sin(rad) * span / 2;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(-dx / (w / 2), -dy / (h / 2)),
              end: Alignment(dx / (w / 2), dy / (h / 2)),
              colors: [bg.c1, bg.c2],
            ),
          ),
        );
      case BgKind.image:
        final f = bg.image == null ? null : File(bg.image!);
        return Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: bg.c1),
            if (f != null && f.existsSync()) Image.file(f, fit: BoxFit.cover, gaplessPlayback: true),
            if (bg.dim > 0) ColoredBox(color: Colors.black.withValues(alpha: bg.dim.clamp(0.0, 0.9))),
          ],
        );
      case BgKind.solid || BgKind.theme:
        return ColoredBox(color: bg.c1);
    }
  }
}

class _ShapePainter extends CustomPainter {
  _ShapePainter(this.e, this.t, {this.dashedHint = false});
  final SlideEl e;
  final DeckTheme t;
  final bool dashedHint;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final fill = e.fill?.resolve(t);
    final stroke = e.stroke?.resolve(t);
    if (e.isLinear) {
      final col = stroke ?? e.color.resolve(t);
      final w = math.max(0.5, e.strokeWidth == 0 ? 2.0 : e.strokeWidth);
      final p = Paint()
        ..color = col
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      final a = e.flip ? r.bottomLeft : r.topLeft;
      final b = e.flip ? r.topRight : r.bottomRight;
      if (e.shape == ShapeType.arrow) {
        final (h1, h2, base) = SlidePdf.arrowHead(a, b, w);
        canvas.drawLine(a, base, p);
        canvas.drawPath(Path()..addPolygon([b, h1, h2], true), Paint()..color = col);
      } else {
        canvas.drawLine(a, b, p);
      }
      return;
    }
    final shape = e.kind == ElKind.shape ? e.shape : ShapeType.rect;
    final path = Path();
    switch (shape) {
      case ShapeType.ellipse:
        path.addOval(r);
      case ShapeType.roundRect:
        path.addRRect(RRect.fromRectAndRadius(r, Radius.circular(SlidePdf.cornerRadius(r))));
      default:
        path.addPolygon(SlidePdf.polygon(shape, r), true);
    }
    if (fill != null && e.kind != ElKind.image) canvas.drawPath(path, Paint()..color = fill);
    if (stroke != null && e.strokeWidth > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..color = stroke
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = e.strokeWidth,
      );
    }
    if (dashedHint) {
      final p = Paint()
        ..color = const Color(0x66808080)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;
      for (final m in path.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 10) {
          canvas.drawPath(m.extractPath(d, math.min(d + 5, m.length)), p);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_ShapePainter old) => true;
}

/// A slide drawn into a box of any size.
class SlideThumb extends StatelessWidget {
  const SlideThumb({super.key, required this.deck, required this.slide, this.hints});
  final Deck deck;
  final Slide slide;
  final String Function(PhRole role)? hints;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: deck.width / deck.height,
    child: FittedBox(
      fit: BoxFit.contain,
      child: SlideView(deck: deck, slide: slide, hints: hints),
    ),
  );
}
