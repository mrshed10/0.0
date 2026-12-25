import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../core/notebook/note_ink.dart';
import '../../core/notebook/notebook_model.dart';

/// What a finger does on a notebook page.
enum NoteTool { type, pen, highlighter, eraser, lasso }

enum _Drag { draw, erase, lasso, move, scale, rotate }

/// The drawing tools of a notebook page. Every gesture works in the
/// coordinates of the surface it is on (points), and one gesture is one
/// step of undo. The text and its tags are never touched.
class InkEditor extends ChangeNotifier {
  InkEditor(this.page, {required this.onChanged});

  final NotePage page;

  /// Called after every change that should be saved.
  final VoidCallback onChanged;

  NoteDrawing get drawing => page.drawing;

  final history = InkHistory();

  NoteTool _tool = NoteTool.type;
  NoteTool get tool => _tool;
  set tool(NoteTool t) {
    if (t == _tool) return;
    cancel();
    _tool = t;
    clearSelection();
    notifyListeners();
  }

  Color penColor = const Color(0xFF1565C0);
  double penWidth = 1.6;
  Color highlighterColor = const Color(0xFFFFEB3B);
  double highlighterWidth = 12;
  bool partialEraser = false;

  /// Points of [surface] per logical pixel of the screen, as it is shown:
  /// what a finger can hit depends on the screen, not the paper.
  double Function(String surface) pointsPerPixel = (_) => 1;

  /// Eraser reach, screen pixels.
  static const eraserPixels = 12.0;

  /// Reach of a tap, screen pixels.
  static const tapPixels = 14.0;

  /// Reach of a handle, and how far the turn handle stands off, pixels.
  static const handlePixels = 24.0;
  static const handleGapPixels = 30.0;

  /// Size of a drawn handle, pixels.
  static const handleDotPixels = 9.0;

  double _px(String surface, double pixels) => pixels * pointsPerPixel(surface);

  /// Eraser reach on [surface], points.
  double eraserRadius(String surface) => _px(surface, eraserPixels);

  static const penWidths = [0.8, 1.6, 2.6, 4.0];
  static const highlighterWidths = [8.0, 12.0, 18.0];

  /// Ids of the selected strokes and boxes, all on [selectionSurface].
  Set<String> selected = {};
  String? selectionSurface;

  /// The lasso being drawn, on [lassoSurface].
  List<Offset>? lasso;
  String? lassoSurface;

  int _ids = 0;
  String newId() => '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-${_ids++}';

  _Drag? _drag;
  String? _surface;
  NoteDrawing? _before;
  bool _changed = false;
  NoteStroke? _live;
  Offset? _last;
  Offset? _pivot;

  /// Whether a gesture is under way.
  bool get busy => _drag != null;

  /// Where the selection's handles are: (bounds, rotate handle, scale
  /// handle), or null without a selection.
  (Rect, Offset, Offset)? handles() {
    final surface = selectionSurface;
    final b = selected.isEmpty || surface == null ? null : drawing.boundsOf(selected);
    if (b == null) return null;
    final box = b.inflate(_px(surface!, 6));
    return (box, box.topCenter - Offset(0, _px(surface, handleGapPixels)), box.bottomRight);
  }

  // ---- Gestures ---------------------------------------------------------

  void down(String surface, Offset p) {
    cancel();
    _surface = surface;
    _last = p;
    _changed = false;
    switch (_tool) {
      case NoteTool.type:
        return;
      case NoteTool.pen || NoteTool.highlighter:
        _begin(_Drag.draw);
        final hl = _tool == NoteTool.highlighter;
        _live = NoteStroke(
          id: newId(),
          surface: surface,
          points: [p],
          color: hl ? highlighterColor : penColor,
          width: hl ? highlighterWidth : penWidth,
          highlighter: hl,
        );
        drawing.strokes.add(_live!);
        _changed = true;
      case NoteTool.eraser:
        _begin(_Drag.erase);
        _eraseAt(p);
      case NoteTool.lasso:
        final h = selectionSurface == surface ? handles() : null;
        if (h != null) {
          final (box, rotate, scale) = h;
          final reach = _px(surface, handlePixels);
          if ((p - rotate).distance <= reach) {
            _begin(_Drag.rotate);
            _pivot = box.center;
          } else if ((p - scale).distance <= reach) {
            _begin(_Drag.scale);
            _pivot = box.center;
          } else if (box.contains(p)) {
            _begin(_Drag.move);
          }
          if (_drag != null) break;
        }
        _drag = _Drag.lasso;
        lasso = [p];
        lassoSurface = surface;
    }
    notifyListeners();
  }

  void move(String surface, Offset p) {
    if (_drag == null || surface != _surface) return;
    final last = _last!;
    switch (_drag!) {
      case _Drag.draw:
        if ((p - last).distance < 0.6) return;
        _live!.points.add(p);
      case _Drag.erase:
        // Every few points along the way, so a fast swipe misses nothing.
        final n = math.max(1, ((p - last).distance / (eraserRadius(surface) / 2)).ceil());
        for (var k = 1; k <= n; k++) {
          _eraseAt(Offset.lerp(last, p, k / n)!);
        }
      case _Drag.lasso:
        if ((p - last).distance < 1) return;
        lasso!.add(p);
      case _Drag.move:
        drawing.transform(selected, NoteTransform(offset: p - last));
        _changed = true;
      case _Drag.scale:
        final c = _pivot!;
        final from = (last - c).distance, to = (p - c).distance;
        if (from < 2 || to < 2) return;
        // Never down to nothing.
        final size = handles()!.$1;
        final f = math.max(to / from, 8 / math.max(1, math.min(size.width, size.height)));
        drawing.transform(selected, NoteTransform(center: c, scale: f));
        _changed = true;
      case _Drag.rotate:
        final c = _pivot!;
        final a = (last - c).direction, b = (p - c).direction;
        drawing.transform(selected, NoteTransform(center: c, degrees: (b - a) * 180 / math.pi));
        _changed = true;
    }
    _last = p;
    notifyListeners();
  }

  void up() {
    final drag = _drag;
    if (drag == null) return;
    if (drag == _Drag.lasso) {
      _finishLasso();
    }
    _drag = null;
    _live = null;
    _pivot = null;
    _commit();
    notifyListeners();
  }

  /// Drops the gesture under way, as if it never began (a second finger
  /// came down to scroll).
  void cancel() {
    if (_drag == null) return;
    if (_changed && _before != null) {
      page.drawing = _before!;
    }
    _drag = null;
    _live = null;
    _pivot = null;
    _before = null;
    _changed = false;
    lasso = null;
    notifyListeners();
  }

  void _begin(_Drag d) {
    _drag = d;
    _before = drawing.copy();
  }

  void _eraseAt(Offset p) {
    final s = _surface!;
    final r = eraserRadius(s);
    final hit = partialEraser ? drawing.erasePartial(s, p, r, newId) : drawing.eraseStrokes(s, p, r);
    _changed = _changed || hit;
  }

  void _finishLasso() {
    final poly = lasso ?? const [];
    final surface = lassoSurface!;
    lasso = null;
    var length = 0.0;
    for (var i = 1; i < poly.length; i++) {
      length += (poly[i] - poly[i - 1]).distance;
    }
    Set<String> ids;
    if (length < _px(surface, tapPixels)) {
      // A tap: what is under the finger, topmost first.
      ids = _hit(surface, poly.isEmpty ? _last! : poly.first);
    } else {
      ids = drawing.lasso(surface, poly);
    }
    selected = ids;
    selectionSurface = ids.isEmpty ? null : surface;
  }

  Set<String> _hit(String surface, Offset p) {
    final slop = _px(surface, tapPixels);
    final strokes = drawing.strokesOn(surface).toList().reversed;
    for (final s in strokes) {
      if (s.distanceTo(p) <= slop + s.width / 2) return {s.id};
    }
    for (final b in drawing.boxesOn(surface).toList().reversed) {
      if (b.contains(p)) return {b.id};
    }
    return {};
  }

  void _commit() {
    if (_changed && _before != null) {
      history.push(_before!);
      onChanged();
    }
    _before = null;
    _changed = false;
  }

  // ---- Commands -----------------------------------------------------------

  /// Runs [fn] as one undoable change.
  void edit(void Function(NoteDrawing d) fn) {
    cancel();
    final before = drawing.copy();
    fn(drawing);
    history.push(before);
    onChanged();
    notifyListeners();
  }

  void clearSelection() {
    if (selected.isEmpty && selectionSurface == null) return;
    selected = {};
    selectionSurface = null;
    notifyListeners();
  }

  void deleteSelection() {
    if (selected.isEmpty) return;
    final ids = selected;
    edit((d) => d.remove(ids));
    clearSelection();
  }

  void duplicateSelection() {
    if (selected.isEmpty) return;
    late Set<String> copies;
    final ids = selected;
    edit((d) => copies = d.duplicate(ids, const Offset(12, 12), newId));
    selected = copies;
    notifyListeners();
  }

  /// Turns the selection a quarter turn clockwise about its centre.
  void rotateSelection() {
    final h = handles();
    if (h == null) return;
    final ids = selected;
    edit((d) => d.transform(ids, NoteTransform(center: h.$1.center, degrees: 90)));
  }

  /// The one selected table, if that is what is selected.
  NoteTable? get selectedTable {
    if (selected.length != 1) return null;
    for (final b in drawing.boxes) {
      if (b is NoteTable && b.id == selected.first) return b;
    }
    return null;
  }

  /// Adds [box] and selects it (switching to the lasso).
  void addBox(NoteBox box) {
    edit((d) => d.boxes.add(box));
    _tool = NoteTool.lasso;
    selected = {box.id};
    selectionSurface = box.surface;
    notifyListeners();
  }

  void addAttachment(NoteAttachment a) => edit((d) => d.attachments.add(a));

  void removeAttachment(String id) {
    if (selectionSurface != null && NoteSurface.parsePdf(selectionSurface!)?.$1 == id) clearSelection();
    edit((d) => d.removeAttachment(id));
  }

  void undo() => _restore(history.undo(drawing));
  void redo() => _restore(history.redo(drawing));

  void _restore(NoteDrawing? d) {
    if (d == null) return;
    cancel();
    page.drawing = d;
    selected = {};
    selectionSurface = null;
    onChanged();
    notifyListeners();
  }

  // ---- Drawing on screen ------------------------------------------------

  final _paths = Expando<(List<Offset>, int, Path)>();

  /// The stroke's smoothed outline as a path (cached while it is unchanged).
  Path pathOf(NoteStroke s) {
    final cached = _paths[s];
    if (cached != null && identical(cached.$1, s.points) && cached.$2 == s.points.length) return cached.$3;
    final path = Path();
    final curve = strokeCurve(s.points);
    if (curve.isNotEmpty) {
      path.moveTo(curve.first.$1.dx, curve.first.$1.dy);
      for (final (_, q, b) in curve) {
        path.quadraticBezierTo(q.dx, q.dy, b.dx, b.dy);
      }
    }
    _paths[s] = (s.points, s.points.length, path);
    return path;
  }
}
