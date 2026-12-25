import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../core/notebook/note_ink.dart';
import '../../core/notebook/note_layout.dart';
import '../../core/notebook/note_pdf.dart';
import '../../core/notebook/paper.dart';
import 'ink_editor.dart';

/// The strokes of one surface: its highlighters (drawn under the text) or
/// its pens (over everything).
class InkStrokesLayer extends StatelessWidget {
  const InkStrokesLayer({
    super.key,
    required this.editor,
    required this.surface,
    required this.highlighters,
    this.multiply = false,
  });

  final InkEditor editor;
  final String surface;
  final bool highlighters;

  /// Highlighters multiply with what is under them (inserted PDF pages).
  final bool multiply;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(painter: _StrokesPainter(editor, surface, highlighters, multiply), size: Size.infinite),
  );
}

class _StrokesPainter extends CustomPainter {
  _StrokesPainter(this.editor, this.surface, this.highlighters, this.multiply) : super(repaint: editor);

  final InkEditor editor;
  final String surface;
  final bool highlighters;
  final bool multiply;

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in editor.drawing.strokesOn(surface)) {
      if (s.highlighter != highlighters) continue;
      paintStroke(canvas, editor, s, multiply: multiply);
    }
  }

  @override
  bool shouldRepaint(_StrokesPainter old) =>
      old.editor != editor || old.surface != surface || old.highlighters != highlighters || old.multiply != multiply;
}

/// Paints [s] as the PDF does: the same smoothed curve, round ends.
void paintStroke(Canvas canvas, InkEditor editor, NoteStroke s, {bool multiply = false}) {
  final paint = Paint()
    ..color = s.paint
    ..isAntiAlias = true
    ..blendMode = multiply && s.highlighter ? BlendMode.multiply : BlendMode.srcOver;
  if (s.points.length < 2) {
    if (s.points.isEmpty) return;
    canvas.drawCircle(s.points.first, s.width / 2, paint);
    return;
  }
  paint
    ..style = PaintingStyle.stroke
    ..strokeWidth = s.width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  canvas.drawPath(editor.pathOf(s), paint);
}

/// Pictures and tables on one surface.
class InkBoxesLayer extends StatelessWidget {
  const InkBoxesLayer({
    super.key,
    required this.editor,
    required this.surface,
    required this.paper,
    required this.family,
    required this.rtl,
    required this.file,
  });

  final InkEditor editor;
  final String surface;
  final PaperSpec paper;
  final String family;
  final bool rtl;

  /// The file of a picture, or null where there is none (tests).
  final File? Function(String name) file;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ListenableBuilder(
      listenable: editor,
      builder: (context, _) => Stack(
        clipBehavior: Clip.none,
        children: [
          for (final b in editor.drawing.boxesOn(surface))
            Positioned.fromRect(
              key: ValueKey('note-box-${b.id}'),
              rect: b.rect,
              child: Transform.rotate(
                angle: b.rotation * 3.141592653589793 / 180,
                child: switch (b) {
                  NoteImage() => _picture(b),
                  NoteTable() => NoteTableView(table: b, paper: paper, family: family, rtl: rtl),
                },
              ),
            ),
        ],
      ),
    ),
  );

  Widget _picture(NoteImage b) {
    final f = file(b.file);
    Widget missing() => const ColoredBox(
      color: Color(0x14000000),
      child: Center(child: Icon(Icons.broken_image_outlined, color: Colors.black38)),
    );
    if (f == null) return missing();
    return Image.file(
      f,
      fit: BoxFit.fill,
      gaplessPlayback: true,
      // Enough pixels for a close look, without holding a camera's worth.
      cacheWidth: (b.rect.width * 3).round().clamp(64, 2400),
      errorBuilder: (_, _, _) => missing(),
    );
  }
}

/// A quick table as the PDF draws it.
class NoteTableView extends StatelessWidget {
  const NoteTableView({super.key, required this.table, required this.paper, required this.family, required this.rtl});

  final NoteTable table;
  final PaperSpec paper;
  final String family;
  final bool rtl;

  @override
  Widget build(BuildContext context) {
    final t = table;
    final size = NotePdf.tableFontSize(paper, t);
    final ink = NoteLayout.textColor(paper);
    return CustomPaint(
      painter: _GridPainter(t.rows, t.columns, t.header),
      child: Directionality(
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        child: Column(
          children: [
            for (var r = 0; r < t.rows; r++)
              Expanded(
                child: Row(
                  children: [
                    for (var c = 0; c < t.columns; c++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: NotePdf.tableCellPad),
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              t.cells[r][c],
                              style: TextStyle(
                                fontFamily: family,
                                fontSize: size,
                                height: 1.2,
                                color: ink,
                                fontWeight: t.header && r == 0 ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.rows, this.columns, this.header);
  final int rows, columns;
  final bool header;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height / rows;
    if (header) canvas.drawRect(Rect.fromLTWH(0, 0, size.width, h), Paint()..color = TableStyle.headerFill);
    final pen = Paint()
      ..color = TableStyle.border
      ..strokeWidth = 0.8;
    for (var r = 0; r <= rows; r++) {
      canvas.drawLine(Offset(0, r * h), Offset(size.width, r * h), pen);
    }
    for (var c = 0; c <= columns; c++) {
      final x = size.width * c / columns;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), pen);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.rows != rows || old.columns != columns || old.header != header;
}

/// The lasso as it is drawn, and the selection with its handles.
class InkSelectionLayer extends StatelessWidget {
  const InkSelectionLayer({super.key, required this.editor, required this.surface, required this.color});

  final InkEditor editor;
  final String surface;
  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(painter: _SelectionPainter(editor, surface, color), size: Size.infinite),
  );
}

class _SelectionPainter extends CustomPainter {
  _SelectionPainter(this.editor, this.surface, this.color) : super(repaint: editor);
  final InkEditor editor;
  final String surface;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    // Sizes in screen pixels, whatever the paper's scale.
    final px = editor.pointsPerPixel(surface);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2 * px;
    final lasso = editor.lasso;
    if (lasso != null && editor.lassoSurface == surface && lasso.length > 1) {
      canvas.drawPath(_dashed(Path()..addPolygon(lasso, false), 5 * px, 4 * px), line);
    }
    if (editor.selectionSurface != surface) return;
    final h = editor.handles();
    if (h == null) return;
    final (box, rotate, scale) = h;
    canvas.drawRect(box, Paint()..color = color.withValues(alpha: 0.06));
    canvas.drawPath(_dashed(Path()..addRect(box), 6 * px, 4 * px), line);
    canvas.drawLine(box.topCenter, rotate, line);
    final fill = Paint()..color = Colors.white;
    final r = InkEditor.handleDotPixels * px;
    for (final c in [rotate, scale]) {
      canvas.drawCircle(c, r, fill);
      canvas.drawCircle(c, r, line..strokeWidth = 1.6 * px);
    }
    // A turn arrow in the rotate handle, a diagonal in the scale handle.
    canvas.drawArc(Rect.fromCircle(center: rotate, radius: r * 0.5), -2.5, 4.2, false, line..strokeWidth = 1.2 * px);
    canvas.drawLine(scale - Offset(r, r) * 0.4, scale + Offset(r, r) * 0.4, line);
  }

  static Path _dashed(Path source, double on, double off) {
    final out = Path();
    for (final m in source.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += on + off) {
        out.addPath(m.extractPath(d, d + on), Offset.zero);
      }
    }
    return out;
  }

  @override
  bool shouldRepaint(_SelectionPainter old) => true;
}

/// Takes the fingers on a surface while a drawing tool is on: one finger
/// draws, two scroll the page (via [onScroll], screen pixels).
class InkInputLayer extends StatefulWidget {
  const InkInputLayer({super.key, required this.editor, required this.surface, required this.onScroll});

  final InkEditor editor;
  final String surface;
  final ValueChanged<double> onScroll;

  @override
  State<InkInputLayer> createState() => _InkInputLayerState();
}

class _InkInputLayerState extends State<InkInputLayer> {
  final _down = <int>{};

  /// More than one finger came down during this touch: nothing is drawn
  /// until they are all up again.
  bool _scrolling = false;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (e) {
      _down.add(e.pointer);
      if (_down.length > 1) {
        _scrolling = true;
        widget.editor.cancel();
        return;
      }
      if (!_scrolling) widget.editor.down(widget.surface, e.localPosition);
    },
    onPointerMove: (e) {
      if (_scrolling) {
        // Each finger moves the page by half its own move: two fingers
        // together move it as far as they go.
        if (_down.length > 1) widget.onScroll(-e.delta.dy / _down.length);
        return;
      }
      widget.editor.move(widget.surface, e.localPosition);
    },
    onPointerUp: (e) => _lift(e.pointer, cancel: false),
    onPointerCancel: (e) => _lift(e.pointer, cancel: true),
    child: const SizedBox.expand(),
  );

  void _lift(int pointer, {required bool cancel}) {
    _down.remove(pointer);
    if (_scrolling) {
      if (_down.isEmpty) _scrolling = false;
      return;
    }
    if (cancel) {
      widget.editor.cancel();
    } else {
      widget.editor.up();
    }
  }
}

/// A rendered page of an inserted PDF, as an image the size of the page in
/// points (rendered sharper than that).
class PdfPageImage extends StatefulWidget {
  const PdfPageImage({super.key, required this.render, required this.size, required this.label});

  /// Renders the page, or gives null when it cannot be.
  final Future<ui.Image?> Function() render;
  final Size size;
  final String label;

  @override
  State<PdfPageImage> createState() => _PdfPageImageState();
}

class _PdfPageImageState extends State<PdfPageImage> {
  ui.Image? _image;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    ui.Image? img;
    try {
      img = await widget.render();
    } catch (_) {
      img = null;
    }
    if (!mounted) {
      img?.dispose();
      return;
    }
    setState(() {
      _image = img;
      _failed = img == null;
    });
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final img = _image;
    if (img != null) {
      return RawImage(image: img, width: widget.size.width, height: widget.size.height, fit: BoxFit.fill);
    }
    // A still placeholder: nothing animates while the page renders.
    return ColoredBox(
      color: Colors.white,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _failed ? Icons.broken_image_outlined : Icons.picture_as_pdf_outlined,
              size: 40,
              color: Colors.black26,
            ),
            const SizedBox(height: 6),
            Text(widget.label, style: const TextStyle(fontSize: 11, color: Colors.black38)),
          ],
        ),
      ),
    );
  }
}
