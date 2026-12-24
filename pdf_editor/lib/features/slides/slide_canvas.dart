part of 'deck_editor_screen.dart';

enum _Drag { none, move, resize, rotate, lineEnd, marquee }

/// A handle: which edge it moves on x and y (-1, 0, 1), or a line end.
class _Handle {
  const _Handle(this.at, {this.hx = 0, this.hy = 0, this.rotate = false, this.end = -1});
  final Offset at;
  final int hx, hy;
  final bool rotate;
  final int end;
}

/// The current slide with selection handles. Tap selects, tap a selected
/// text again to type, drag moves (snapping to the slide and other
/// objects), handles resize and rotate, long-press starts multi-select and
/// a drag on empty space selects with a box.
class _SlideCanvas extends StatefulWidget {
  const _SlideCanvas({required this.state});
  final _DeckEditorScreenState state;

  @override
  State<_SlideCanvas> createState() => _SlideCanvasState();
}

class _SlideCanvasState extends State<_SlideCanvas> {
  _DeckEditorScreenState get s => widget.state;
  Deck get d => s._deck;

  double _k = 1;
  Offset _o = Offset.zero;

  _Drag _drag = _Drag.none;
  Offset _start = Offset.zero;
  bool _moved = false;
  final _orig = <String, Rect>{};
  final _origRot = <String, double>{};
  _Handle? _handle;
  Rect? _box0;
  Rect? _marquee;
  final _guides = <(bool, double)>[]; // (vertical, position in points)

  Offset _toSlide(Offset p) => (p - _o) / _k;
  Offset _toScreen(Offset p) => _o + p * _k;

  /// Handles for the selection, in screen space.
  List<_Handle> _handles() {
    if (s._editId != null || s._sel.isEmpty) return const [];
    final els = s._selEls;
    if (els.length == 1) {
      final e = els.single;
      if (e.isLinear) {
        final (a, b) = e.lineEnds;
        final c = e.frame.center;
        return [
          _Handle(_toScreen(rotateAround(a, c, e.rotation)), end: 0),
          _Handle(_toScreen(rotateAround(b, c, e.rotation)), end: 1),
        ];
      }
      final f = e.frame;
      final c = f.center;
      Offset at(int hx, int hy) =>
          _toScreen(rotateAround(Offset(c.dx + hx * f.width / 2, c.dy + hy * f.height / 2), c, e.rotation));
      final up = rotateAround(Offset(c.dx, f.top), c, e.rotation);
      final dir = up - c;
      final len = dir.distance;
      final rot = len == 0 ? up : up + dir / len * (26 / _k);
      return [
        for (final hx in [-1, 0, 1])
          for (final hy in [-1, 0, 1])
            if (hx != 0 || hy != 0) _Handle(at(hx, hy), hx: hx, hy: hy),
        _Handle(_toScreen(rot), rotate: true),
      ];
    }
    final b = SlideOps.bounds(els)!;
    return [
      for (final hx in [-1, 1])
        for (final hy in [-1, 1])
          _Handle(_toScreen(Offset(hx < 0 ? b.left : b.right, hy < 0 ? b.top : b.bottom)), hx: hx, hy: hy),
    ];
  }

  _Handle? _handleAt(Offset p) {
    _Handle? best;
    var bestD = 24.0;
    for (final h in _handles()) {
      final dd = (h.at - p).distance;
      if (dd < bestD) {
        bestD = dd;
        best = h;
      }
    }
    return best;
  }

  bool _onEditing(Offset sp) {
    final e = s._editId == null ? null : s._s.byId(s._editId!);
    return e != null && e.hits(sp, slop: 4);
  }

  void _tapUp(TapUpDetails dt) {
    final sp = _toSlide(dt.localPosition);
    if (s._editId != null) {
      if (_onEditing(sp)) return;
      s._commitEdit();
    }
    if (_handleAt(dt.localPosition) != null) return;
    final e = SlideOps.hit(s._s, sp, slop: 8 / _k);
    if (e == null) {
      if (!s._multi) s._select({});
      return;
    }
    final unit = SlideOps.withGroups(s._s, {e.id});
    if (s._multi) {
      final next = Set.of(s._sel);
      if (next.containsAll(unit)) {
        next.removeAll(unit);
      } else {
        next.addAll(unit);
      }
      s._select(next);
      return;
    }
    // A second tap on a selected text (alone, not in a group) types in it.
    if (e.hasText && s._sel.length == 1 && s._sel.contains(e.id)) {
      s._beginEdit(e);
      return;
    }
    s._select(unit);
  }

  void _longPress(LongPressStartDetails dt) {
    final e = SlideOps.hit(s._s, _toSlide(dt.localPosition), slop: 8 / _k);
    if (e == null) return;
    HapticFeedback.selectionClick();
    s._commitEdit();
    s._set(() {
      s._multi = true;
      s._sel = {
        ...s._sel,
        ...SlideOps.withGroups(s._s, {e.id}),
      };
    });
  }

  void _panStart(DragStartDetails dt) {
    final p = dt.localPosition;
    final sp = _toSlide(p);
    _start = p;
    _moved = false;
    _guides.clear();
    if (s._editId != null) {
      if (_onEditing(sp)) {
        _drag = _Drag.none;
        return;
      }
      s._commitEdit();
    }
    var h = _handleAt(p);
    // On a small object the handles crowd its body: inside it, only a
    // press right on a handle resizes.
    if (h != null && !h.rotate && (h.at - p).distance > 10 && s._selEls.any((e) => e.hits(sp, slop: 0))) h = null;
    if (h != null) {
      _handle = h;
      _drag = h.rotate ? _Drag.rotate : (h.end >= 0 ? _Drag.lineEnd : _Drag.resize);
    } else {
      final e = SlideOps.hit(s._s, sp, slop: 8 / _k);
      if (e == null) {
        _drag = _Drag.marquee;
        _marquee = Rect.fromPoints(sp, sp);
        if (!s._multi) s._select({});
        return;
      }
      if (!s._sel.contains(e.id)) {
        final unit = SlideOps.withGroups(s._s, {e.id});
        s._select(s._multi ? {...s._sel, ...unit} : unit);
      }
      _drag = _Drag.move;
    }
    _orig
      ..clear()
      ..addAll({for (final e in s._selEls) e.id: e.frame});
    _origRot
      ..clear()
      ..addAll({for (final e in s._selEls) e.id: e.rotation});
    _box0 = SlideOps.bounds(s._selEls);
  }

  void _panUpdate(DragUpdateDetails dt) {
    if (_drag == _Drag.none) return;
    final p = dt.localPosition;
    if (!_moved) {
      if ((p - _start).distance < 3) return;
      _moved = true;
      if (_drag != _Drag.marquee) s._snapshot();
    }
    final sp = _toSlide(p);
    switch (_drag) {
      case _Drag.move:
        _move((p - _start) / _k);
      case _Drag.resize:
        _resize(sp);
      case _Drag.rotate:
        final e = s._selEls.single;
        final c = e.frame.center;
        var deg = math.atan2(sp.dy - c.dy, sp.dx - c.dx) * 180 / math.pi + 90;
        deg = (deg % 360 + 360) % 360;
        final snap = (deg / 15).round() * 15.0;
        if ((deg - snap).abs() < 4) deg = snap % 360;
        e.rotation = deg;
      case _Drag.lineEnd:
        final e = s._selEls.single;
        final c = e.frame.center;
        final (a0, b0) = e.lineEnds;
        var a = rotateAround(a0, c, e.rotation), b = rotateAround(b0, c, e.rotation);
        if (_handle!.end == 0) {
          a = _snapAngle(b, sp);
        } else {
          b = _snapAngle(a, sp);
        }
        _setLine(e, a, b);
      case _Drag.marquee:
        final m = Rect.fromPoints(_toSlide(_start), sp);
        _marquee = m;
        final inside = {
          for (final e in s._s.elements)
            if (m.contains(e.visualBounds.topLeft) && m.contains(e.visualBounds.bottomRight)) e.id,
        };
        s._sel = inside.isEmpty ? {} : SlideOps.withGroups(s._s, inside);
      case _Drag.none:
    }
    s._set(() {});
  }

  void _panEnd([DragEndDetails? _]) {
    final changed = _moved && _drag != _Drag.marquee && _drag != _Drag.none;
    _drag = _Drag.none;
    _marquee = null;
    _guides.clear();
    _handle = null;
    if (changed) {
      for (final e in s._selEls) {
        if (e.kind == ElKind.text) s._fitHeight(e);
      }
      s._changed();
    } else {
      s._set(() {});
    }
  }

  /// Lines snap to multiples of 15°.
  Offset _snapAngle(Offset from, Offset to) {
    final v = to - from;
    final len = v.distance;
    if (len < 1) return to;
    final deg = math.atan2(v.dy, v.dx) * 180 / math.pi;
    final snap = (deg / 15).round() * 15.0;
    if ((deg - snap).abs() > 3) return to;
    final r = snap * math.pi / 180;
    return from + Offset(math.cos(r), math.sin(r)) * len;
  }

  /// Sets a line's frame from its two end points.
  static void _setLine(SlideEl e, Offset a, Offset b) {
    e.frame = Rect.fromPoints(a, b);
    final right = b.dx >= a.dx, down = b.dy >= a.dy;
    // Our lines run top-left → bottom-right, or bottom-left → top-right when
    // flipped; the other two directions are those turned around.
    e.flip = right != down;
    e.rotation = right ? 0 : 180;
  }

  void _move(Offset delta) {
    final b0 = _box0;
    if (b0 == null) return;
    var dx = delta.dx, dy = delta.dy;
    _guides.clear();
    final thr = 6 / _k;
    final others = [
      for (final e in s._s.elements)
        if (!s._sel.contains(e.id)) e.visualBounds,
    ];
    final xs = <double>[
      0,
      d.width / 2,
      d.width,
      for (final o in others) ...[o.left, o.center.dx, o.right],
    ];
    final ys = <double>[
      0,
      d.height / 2,
      d.height,
      for (final o in others) ...[o.top, o.center.dy, o.bottom],
    ];
    double? best(List<double> cands, List<double> mine) {
      double? bestD;
      double? at;
      for (final m in mine) {
        for (final c in cands) {
          final dd = c - m;
          if (dd.abs() <= thr && (bestD == null || dd.abs() < bestD.abs())) {
            bestD = dd;
            at = c;
          }
        }
      }
      if (bestD == null) return null;
      _lastSnap = at!;
      return bestD;
    }

    final moved = b0.shift(Offset(dx, dy));
    final sx = best(xs, [moved.left, moved.center.dx, moved.right]);
    if (sx != null) {
      dx += sx;
      _guides.add((true, _lastSnap));
    }
    final sy = best(ys, [moved.top, moved.center.dy, moved.bottom]);
    if (sy != null) {
      dy += sy;
      _guides.add((false, _lastSnap));
    }
    for (final e in s._selEls) {
      e.frame = _orig[e.id]!.shift(Offset(dx, dy));
    }
  }

  double _lastSnap = 0;

  void _resize(Offset sp) {
    final h = _handle!;
    final els = s._selEls;
    const minSize = 8.0;
    if (els.length == 1) {
      final e = els.single;
      final f0 = _orig[e.id]!;
      final rot = _origRot[e.id]!;
      final c0 = f0.center;
      final q = rotateAround(sp, c0, -rot);
      var l = f0.left, t = f0.top, r = f0.right, b = f0.bottom;
      if (h.hx < 0) l = math.min(q.dx, r - minSize);
      if (h.hx > 0) r = math.max(q.dx, l + minSize);
      if (h.hy < 0) t = math.min(q.dy, b - minSize);
      if (h.hy > 0) b = math.max(q.dy, t + minSize);
      // Pictures keep their proportions from a corner.
      if (e.kind == ElKind.image && h.hx != 0 && h.hy != 0 && f0.height > 0) {
        final ratio = f0.width / f0.height;
        final w = r - l, hh = b - t;
        if (w / hh > ratio) {
          final nw = hh * ratio;
          if (h.hx < 0) {
            l = r - nw;
          } else {
            r = l + nw;
          }
        } else {
          final nh = w / ratio;
          if (h.hy < 0) {
            t = b - nh;
          } else {
            b = t + nh;
          }
        }
      }
      var nr = Rect.fromLTRB(l, t, r, b);
      // Keep the opposite handle where it was on screen.
      final anchorLocal = Offset(c0.dx - h.hx * f0.width / 2, c0.dy - h.hy * f0.height / 2);
      final anchorWorld = rotateAround(anchorLocal, c0, rot);
      final nowWorld = rotateAround(anchorLocal, nr.center, rot);
      nr = nr.shift(anchorWorld - nowWorld);
      e.frame = nr;
      return;
    }
    // Several objects: scale them into the dragged box.
    final b0 = _box0!;
    var l = b0.left, t = b0.top, r = b0.right, b = b0.bottom;
    if (h.hx < 0) l = math.min(sp.dx, r - minSize);
    if (h.hx > 0) r = math.max(sp.dx, l + minSize);
    if (h.hy < 0) t = math.min(sp.dy, b - minSize);
    if (h.hy > 0) b = math.max(sp.dy, t + minSize);
    for (final e in els) {
      e.frame = _orig[e.id]!;
    }
    // Rotated members scale by their visual box.
    SlideOps.scaleInto(els, b0, Rect.fromLTRB(l, t, r, b));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        const pad = 14.0;
        _k = math.max(0.05, math.min((box.maxWidth - 2 * pad) / d.width, (box.maxHeight - 2 * pad) / d.height));
        final w = d.width * _k, h = d.height * _k;
        _o = Offset((box.maxWidth - w) / 2, (box.maxHeight - h) / 2);
        return ColoredBox(
          color: t.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
          child: GestureDetector(
            key: const ValueKey('deck-canvas'),
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onTapUp: _tapUp,
            onLongPressStart: _longPress,
            onPanStart: _panStart,
            onPanUpdate: _panUpdate,
            onPanEnd: _panEnd,
            onPanCancel: _panEnd,
            child: Stack(
              children: [
                Positioned(
                  left: _o.dx,
                  top: _o.dy,
                  width: w,
                  height: h,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2))],
                    ),
                    child: FittedBox(
                      fit: BoxFit.fill,
                      child: SlideView(
                        deck: d,
                        slide: s._s,
                        hints: (r) => s._hint(l, r),
                        editingId: s._editId,
                        editor: s._textField,
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _SelectionPainter(this, t.colorScheme.primary, s._rev)),
                  ),
                ),
                if (s._multi)
                  Positioned(
                    top: 6,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: InputChip(
                        avatar: const Icon(Icons.select_all, size: 18),
                        label: Text(l.deckMultiSelect),
                        onDeleted: () => s._set(() => s._multi = false),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SelectionPainter extends CustomPainter {
  _SelectionPainter(this.c, this.color, this.rev);
  final _SlideCanvasState c;
  final Color color;
  final int rev;

  @override
  void paint(Canvas canvas, Size size) {
    final s = c.s;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final thin = Paint()
      ..color = color.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final els = s._selEls;
    // Every selected object gets an outline; a group or several objects
    // also get the box around them.
    for (final e in els) {
      if (e.id == s._editId) {
        final pts = [for (final p in e.corners) c._toScreen(p)];
        canvas.drawPath(Path()..addPolygon(pts, true), line..strokeWidth = 2);
        continue;
      }
      if (e.isLinear) continue;
      final pts = [for (final p in e.corners) c._toScreen(p)];
      canvas.drawPath(Path()..addPolygon(pts, true), els.length == 1 ? line : thin);
    }
    if (els.length > 1) {
      final b = SlideOps.bounds(els)!;
      final r = Rect.fromPoints(c._toScreen(b.topLeft), c._toScreen(b.bottomRight));
      _dashed(canvas, r, line);
    }
    final hs = c._handles();
    if (hs.isNotEmpty && els.length == 1 && !els.single.isLinear) {
      final rotH = hs.firstWhere((h) => h.rotate);
      final topMid = hs.firstWhere((h) => h.hx == 0 && h.hy == -1);
      canvas.drawLine(topMid.at, rotH.at, line);
    }
    for (final h in hs) {
      final fill = Paint()..color = Colors.white;
      if (h.rotate) {
        canvas.drawCircle(h.at, 8, fill);
        canvas.drawCircle(h.at, 8, line);
        final arc = Rect.fromCircle(center: h.at, radius: 4);
        canvas.drawArc(arc, -math.pi * 0.9, math.pi * 1.5, false, line..strokeWidth = 1.4);
        continue;
      }
      final corner = h.end >= 0 || (h.hx != 0 && h.hy != 0);
      if (corner) {
        canvas.drawCircle(h.at, 6.5, fill);
        canvas.drawCircle(h.at, 6.5, line);
      } else {
        final r = Rect.fromCenter(center: h.at, width: 10, height: 10);
        canvas.drawRect(r, fill);
        canvas.drawRect(r, line);
      }
    }
    final guide = Paint()
      ..color = const Color(0xFFE91E63)
      ..strokeWidth = 1;
    for (final (vertical, pos) in c._guides) {
      if (vertical) {
        final x = c._toScreen(Offset(pos, 0)).dx;
        canvas.drawLine(Offset(x, c._o.dy), Offset(x, c._o.dy + c.d.height * c._k), guide);
      } else {
        final y = c._toScreen(Offset(0, pos)).dy;
        canvas.drawLine(Offset(c._o.dx, y), Offset(c._o.dx + c.d.width * c._k, y), guide);
      }
    }
    final m = c._marquee;
    if (m != null) {
      final r = Rect.fromPoints(c._toScreen(m.topLeft), c._toScreen(m.bottomRight));
      canvas.drawRect(r, Paint()..color = color.withValues(alpha: 0.12));
      canvas.drawRect(r, thin);
    }
  }

  void _dashed(Canvas canvas, Rect r, Paint p) {
    final path = Path()..addRect(r);
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, math.min(d + 5, m.length)), p);
      }
    }
  }

  @override
  bool shouldRepaint(_SelectionPainter old) => true;
}
