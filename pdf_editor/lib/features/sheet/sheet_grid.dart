part of 'sheet_editor_screen.dart';

const double _rowHeadW = 44;
const double _colHeadH = 26;

/// Logical pixels per point at 100 % zoom.
const double _pxPerPt = 1.3;
const double _pad = 3;

/// Row and column positions (pixels from the first cell) of the part of
/// the sheet the grid can scroll over.
class _Geo {
  _Geo(this.s, this.k, Set<int> hidden) {
    rows = math.min(SheetXlsx.maxRows, math.max(s.lastRow + 1, 0) + 200);
    cols = math.min(SheetXlsx.maxCols, math.max(s.lastCol + 1, 0) + 26);
    ys = List<double>.filled(rows + 1, 0);
    for (var r = 0; r < rows; r++) {
      ys[r + 1] = ys[r] + (hidden.contains(r) ? 0 : s.rowHeight(r) * k);
    }
    xs = List<double>.filled(cols + 1, 0);
    for (var c = 0; c < cols; c++) {
      xs[c + 1] = xs[c] + s.colWidth(c) * k;
    }
    fr = s.freezeRow ? 1 : 0;
    fc = s.freezeCol ? 1 : 0;
  }

  final Sheet s;
  final double k;
  late final int rows;
  late final int cols;
  late final List<double> ys;
  late final List<double> xs;
  late final int fr;
  late final int fc;

  double get frozenH => ys[fr];
  double get frozenW => xs[fc];

  static int _find(List<double> a, double v) {
    var lo = 0, hi = a.length - 2;
    if (v <= 0) return 0;
    if (v >= a[hi + 1]) return hi;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (a[mid] <= v) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  int rowAt(double y) => _find(ys, y);
  int colAt(double x) => _find(xs, x);
}

enum _HitKind { corner, colHead, rowHead, cell }

class _Hit {
  const _Hit(this.kind, this.row, this.col, {this.resize, this.filter = false, this.arrow = false});
  final _HitKind kind;
  final int row;
  final int col;

  /// The row or column whose far edge is under the finger.
  final int? resize;
  final bool filter;
  final bool arrow;
}

class _SheetGrid extends StatefulWidget {
  const _SheetGrid({super.key, required this.state});
  final _SheetEditorScreenState state;

  @override
  State<_SheetGrid> createState() => _SheetGridState();
}

class _SheetGridState extends State<_SheetGrid> with SingleTickerProviderStateMixin {
  double _ox = 0, _oy = 0;
  Size _size = Size.zero;
  _Geo? _geo;
  Object? _geoKey;
  Set<int> _hidden = const {};
  final _texts = <String, TextPainter>{};
  Object? _textKey;

  // Gestures
  double _zoomStart = 1;
  ({bool col, int index, double start, double moved})? _resizing;
  CellRef? _anchor;
  _HitKind? _dragKind;
  late final Ticker _ticker = createTicker(_tick);
  FrictionSimulation? _fx, _fy;

  _SheetEditorScreenState get st => widget.state;
  Sheet get s => st._s;
  bool get rtl => s.rtl;

  @override
  void dispose() {
    _ticker.dispose();
    for (final t in _texts.values) {
      t.dispose();
    }
    super.dispose();
  }

  _Geo get geo {
    final key = (st._rev, st._si, st._zoom, s.freezeRow, s.freezeCol, s.filterOn);
    if (_geo == null || _geoKey != key) {
      _hidden = s.filterOn ? SheetOps.hiddenRows(s, st._calc, st._si) : const {};
      _geo = _Geo(s, _pxPerPt * st._zoom, _hidden);
      _geoKey = key;
    }
    return _geo!;
  }

  double get _maxX => math.max(0, geo.xs.last - (_size.width - _rowHeadW));
  double get _maxY => math.max(0, geo.ys.last - (_size.height - _colHeadH));

  void _clamp() {
    _ox = _ox.clamp(0, _maxX);
    _oy = _oy.clamp(0, _maxY);
  }

  void resetScroll() => setState(() => _ox = _oy = 0);

  /// Scrolls just enough to show [ref].
  void reveal(CellRef ref) {
    if (_size == Size.zero) return;
    final g = geo;
    if (ref.row >= g.rows || ref.col >= g.cols) {
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) => reveal(ref));
      return;
    }
    final viewW = _size.width - _rowHeadW - g.frozenW, viewH = _size.height - _colHeadH - g.frozenH;
    if (ref.col >= g.fc) {
      final x0 = g.xs[ref.col] - g.frozenW, x1 = g.xs[ref.col + 1] - g.frozenW;
      if (x0 < _ox) _ox = x0;
      if (x1 > _ox + viewW) _ox = math.min(x0, x1 - viewW);
    }
    if (ref.row >= g.fr) {
      final y0 = g.ys[ref.row] - g.frozenH, y1 = g.ys[ref.row + 1] - g.frozenH;
      if (y0 < _oy) _oy = y0;
      if (y1 > _oy + viewH) _oy = math.min(y0, y1 - viewH);
    }
    _clamp();
    setState(() {});
  }

  // ------------------------------------------------------- hit testing

  _Hit? _hit(Offset p) {
    final g = geo;
    final sx = rtl ? _size.width - p.dx : p.dx, sy = p.dy;
    if (sx < _rowHeadW && sy < _colHeadH) return const _Hit(_HitKind.corner, 0, 0);
    final cx = sx - _rowHeadW, cy = sy - _colHeadH;
    final x = cx < g.frozenW ? cx : cx + _ox;
    final y = cy < g.frozenH ? cy : cy + _oy;
    final col = g.colAt(x), row = g.rowAt(y);
    const edge = 12.0;
    if (sy < _colHeadH) {
      int? resize;
      if ((g.xs[col + 1] - x).abs() < edge) {
        resize = col;
      } else if (col > 0 && (x - g.xs[col]).abs() < edge) {
        resize = col - 1;
      }
      return _Hit(_HitKind.colHead, 0, col, resize: resize);
    }
    if (sx < _rowHeadW) {
      int? resize;
      if ((g.ys[row + 1] - y).abs() < edge * 0.8) {
        resize = row;
      } else if (row > 0 && (y - g.ys[row]).abs() < edge * 0.8) {
        resize = row - 1;
      }
      return _Hit(_HitKind.rowHead, row, 0, resize: resize);
    }
    final m = s.mergeAt(row, col);
    final right = g.xs[(m?.right ?? col) + 1];
    final nearEnd = right - x < 26 * math.max(st._zoom, 0.8);
    final filter = s.filterOn && row == 0 && col <= math.max(s.lastCol, 0) && nearEnd;
    final arrow = nearEnd && s.validationAt(row, col) != null;
    final r = m?.top ?? row, c = m?.left ?? col;
    return _Hit(_HitKind.cell, r, c, filter: filter, arrow: arrow);
  }

  void _onTap(TapUpDetails d) {
    _ticker.stop();
    final h = _hit(d.localPosition);
    if (h == null) return;
    switch (h.kind) {
      case _HitKind.corner:
        st._commitEdit();
        st._selectAll();
      case _HitKind.colHead:
        st._commitEdit();
        st._selectColumns(h.col, h.col);
      case _HitKind.rowHead:
        st._commitEdit();
        st._selectRows(h.row, h.row);
      case _HitKind.cell:
        st._tapCell(CellRef(h.row, h.col), onArrow: h.arrow, onFilter: h.filter);
    }
  }

  // ------------------------------------------------------ scroll & zoom

  void _onScaleStart(ScaleStartDetails d) {
    _ticker.stop();
    _zoomStart = st._zoom;
    _resizing = null;
    if (d.pointerCount == 1) {
      final h = _hit(d.localFocalPoint);
      if (h != null && h.resize != null && (h.kind == _HitKind.colHead || h.kind == _HitKind.rowHead)) {
        final col = h.kind == _HitKind.colHead;
        st._commitEdit();
        st._undo.add(st._book.toMap());
        st._redo.clear();
        _resizing = (col: col, index: h.resize!, start: col ? s.colWidth(h.resize!) : s.rowHeight(h.resize!), moved: 0);
      }
    }
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    final rz = _resizing;
    if (rz != null) {
      final delta = rz.col ? (rtl ? -d.focalPointDelta.dx : d.focalPointDelta.dx) : d.focalPointDelta.dy;
      final moved = rz.moved + delta;
      _resizing = (col: rz.col, index: rz.index, start: rz.start, moved: moved);
      final size = math.max(Sheet.minSize, rz.start + moved / geo.k);
      (rz.col ? s.colWidths : s.rowHeights)[rz.index] = size.roundToDouble();
      st._rev++;
      setState(() {});
      return;
    }
    if (d.pointerCount >= 2) {
      final oldK = geo.k;
      final z = (_zoomStart * d.scale).clamp(0.5, 3.0);
      if ((z - st._zoom).abs() > 0.005) {
        final fx = (rtl ? _size.width - d.localFocalPoint.dx : d.localFocalPoint.dx) - _rowHeadW;
        final fy = d.localFocalPoint.dy - _colHeadH;
        final contentX = (fx + _ox) / oldK, contentY = (fy + _oy) / oldK;
        st._zoom = z;
        final k = geo.k;
        _ox = contentX * k - fx;
        _oy = contentY * k - fy;
      }
    }
    final dx = rtl ? -d.focalPointDelta.dx : d.focalPointDelta.dx;
    _ox -= dx;
    _oy -= d.focalPointDelta.dy;
    _clamp();
    st._set(() {});
  }

  void _onScaleEnd(ScaleEndDetails d) {
    if (_resizing != null) {
      _resizing = null;
      st._changed();
      return;
    }
    final v = d.velocity.pixelsPerSecond;
    if (v.distance < 80 || d.pointerCount > 0) return;
    _fx = FrictionSimulation(0.12, _ox, rtl ? v.dx : -v.dx);
    _fy = FrictionSimulation(0.12, _oy, -v.dy);
    _ticker
      ..stop()
      ..start();
  }

  void _tick(Duration elapsed) {
    final t = elapsed.inMicroseconds / 1e6;
    final fx = _fx, fy = _fy;
    if (fx == null || fy == null) return;
    _ox = fx.x(t);
    _oy = fy.x(t);
    final before = (_ox, _oy);
    _clamp();
    if ((fx.isDone(t) && fy.isDone(t)) ||
        before != (_ox, _oy) && (_ox == 0 || _ox == _maxX) && (_oy == 0 || _oy == _maxY)) {
      _ticker.stop();
    }
    setState(() {});
  }

  // ---------------------------------------------------------- long press

  void _onLongPressStart(LongPressStartDetails d) {
    _ticker.stop();
    final h = _hit(d.localPosition);
    if (h == null || h.kind == _HitKind.corner) return;
    HapticFeedback.selectionClick();
    _dragKind = h.kind;
    _anchor = CellRef(h.row, h.col);
    if (!st._editingFormula) st._commitEdit();
    _dragTo(h);
  }

  void _onLongPressMove(LongPressMoveUpdateDetails d) {
    final p = d.localPosition;
    // Scroll when the finger reaches an edge.
    const band = 36.0, step = 14.0;
    final sx = rtl ? _size.width - p.dx : p.dx;
    if (p.dy > _size.height - band) _oy += step;
    if (p.dy < _colHeadH + geo.frozenH + band && _oy > 0) _oy -= step;
    if (sx > _size.width - band) _ox += step;
    if (sx < _rowHeadW + geo.frozenW + band && _ox > 0) _ox -= step;
    _clamp();
    final h = _hit(p);
    if (h != null) _dragTo(h);
  }

  void _dragTo(_Hit h) {
    final a = _anchor;
    if (a == null) return;
    switch (_dragKind) {
      case _HitKind.colHead:
        st._selectColumns(a.col, h.col);
      case _HitKind.rowHead:
        st._selectRows(a.row, h.row);
      case _HitKind.cell:
        st._dragSelect(a, CellRef(h.row, h.col));
      default:
    }
  }

  // ------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final family = t.textTheme.bodyMedium?.fontFamily;
    final key = (st._rev, st._si, st._zoom, st._showFormulas, family);
    if (_textKey != key) {
      for (final tp in _texts.values) {
        tp.dispose();
      }
      _texts.clear();
      _textKey = key;
    }
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        if (size != _size) {
          _size = size;
          _clamp();
        }
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: _onTap,
          onScaleStart: _onScaleStart,
          onScaleUpdate: _onScaleUpdate,
          onScaleEnd: _onScaleEnd,
          onLongPressStart: _onLongPressStart,
          onLongPressMoveUpdate: _onLongPressMove,
          onLongPressEnd: (_) => _anchor = null,
          child: ClipRect(
            child: CustomPaint(
              key: const ValueKey('sheet-grid'),
              size: size,
              painter: _GridPainter(
                grid: this,
                geo: geo,
                family: family,
                scheme: t.colorScheme,
                editing: st._editing,
                editText: st._edit.text,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter({
    required this.grid,
    required this.geo,
    required this.family,
    required this.scheme,
    required this.editing,
    required this.editText,
  });

  final _SheetGridState grid;
  final _Geo geo;
  final String? family;
  final ColorScheme scheme;
  final CellRef? editing;
  final String editText;

  _SheetEditorScreenState get st => grid.st;
  Sheet get s => grid.s;
  bool get rtl => s.rtl;
  late Size size;

  /// A rectangle in start-based coordinates turned into a screen one.
  Rect _vis(Rect r) => rtl ? Rect.fromLTRB(size.width - r.right, r.top, size.width - r.left, r.bottom) : r;

  double _x(int c, bool frozen) => _rowHeadW + geo.xs[c] - (frozen ? 0 : grid._ox);
  double _y(int r, bool frozen) => _colHeadH + geo.ys[r] - (frozen ? 0 : grid._oy);

  Rect _rangeRect(CellRange g, bool fRows, bool fCols) => Rect.fromLTRB(
    _x(g.left, fCols),
    _y(g.top, fRows),
    _x(math.min(g.right + 1, geo.cols), fCols),
    _y(math.min(g.bottom + 1, geo.rows), fRows),
  );

  @override
  void paint(Canvas canvas, Size size) {
    this.size = size;
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final g = geo;
    final w = size.width, h = size.height;
    final bodyX = _rowHeadW + g.frozenW, bodyY = _colHeadH + g.frozenH;
    final r0 = math.max(g.fr, g.rowAt(grid._oy + g.frozenH)), r1 = g.rowAt(grid._oy + h - _colHeadH);
    final c0 = math.max(g.fc, g.colAt(grid._ox + g.frozenW)), c1 = g.colAt(grid._ox + w - _rowHeadW);
    final regions = [
      (Rect.fromLTRB(bodyX, bodyY, w, h), r0, r1, c0, c1, false, false),
      if (g.fr > 0) (Rect.fromLTRB(bodyX, _colHeadH, w, bodyY), 0, g.fr - 1, c0, c1, true, false),
      if (g.fc > 0) (Rect.fromLTRB(_rowHeadW, bodyY, bodyX, h), r0, r1, 0, g.fc - 1, false, true),
      if (g.fr > 0 && g.fc > 0)
        (Rect.fromLTRB(_rowHeadW, _colHeadH, bodyX, bodyY), 0, g.fr - 1, 0, g.fc - 1, true, true),
    ];
    for (final (clip, ra, rb, ca, cb, fRows, fCols) in regions) {
      if (clip.width <= 0 || clip.height <= 0) continue;
      canvas.save();
      canvas.clipRect(_vis(clip));
      _cells(canvas, ra, rb, ca, cb, fRows, fCols);
      _selection(canvas, fRows, fCols);
      canvas.restore();
    }
    _headers(canvas, r0, r1, c0, c1);
    // Frozen panes divider.
    final divider = Paint()
      ..color = const Color(0xFF9E9E9E)
      ..strokeWidth = 1.5;
    if (g.fr > 0) canvas.drawLine(Offset(0, bodyY), Offset(w, bodyY), divider);
    if (g.fc > 0) {
      final x = rtl ? w - bodyX : bodyX;
      canvas.drawLine(Offset(x, 0), Offset(x, h), divider);
    }
  }

  void _cells(Canvas canvas, int ra, int rb, int ca, int cb, bool fRows, bool fCols) {
    final g = geo;
    final fill = Paint();
    // Fills.
    for (var r = ra; r <= rb; r++) {
      if (g.ys[r + 1] == g.ys[r]) continue;
      final row = s.cells[r];
      if (row == null) continue;
      for (final e in row.entries) {
        final c = e.key;
        if (c < ca || c > cb || e.value.style.fill == null || s.mergeAt(r, c) != null) continue;
        fill.color = e.value.style.fill!;
        canvas.drawRect(_vis(Rect.fromLTRB(_x(c, fCols), _y(r, fRows), _x(c + 1, fCols), _y(r + 1, fRows))), fill);
      }
    }
    // Gridlines.
    if (s.gridlines) {
      final line = Paint()
        ..color = const Color(0xFFE0E0E0)
        ..strokeWidth = 1;
      final top = _y(ra, fRows), bottom = _y(rb + 1, fRows), left = _x(ca, fCols), right = _x(cb + 1, fCols);
      for (var c = ca; c <= cb + 1; c++) {
        final x = rtl ? size.width - _x(c, fCols) : _x(c, fCols);
        canvas.drawLine(Offset(x, top), Offset(x, bottom), line);
      }
      for (var r = ra; r <= rb + 1; r++) {
        if (r > ra && g.ys[r] == g.ys[r - 1]) continue;
        final y = _y(r, fRows);
        canvas.drawLine(Offset(rtl ? size.width - right : left, y), Offset(rtl ? size.width - left : right, y), line);
      }
    }
    // Merges cover the lines inside them.
    final view = CellRange(ra, ca, rb, cb);
    final merges = [
      for (final m in s.merges)
        if (m.intersects(view)) m,
    ];
    for (final m in merges) {
      final rect = _vis(_rangeRect(m, fRows, fCols));
      final style = s.style(m.top, m.left);
      canvas.drawRect(rect.deflate(0.5), fill..color = style.fill ?? Colors.white);
      if (s.gridlines) {
        canvas.drawRect(
          rect,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = const Color(0xFFE0E0E0),
        );
      }
    }
    // Borders.
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFF424242)
      ..strokeWidth = 1;
    for (var r = ra; r <= rb; r++) {
      final row = s.cells[r];
      if (row == null || g.ys[r + 1] == g.ys[r]) continue;
      for (final e in row.entries) {
        final c = e.key;
        if (c < ca || c > cb || !e.value.style.border) continue;
        final m = s.mergeAt(r, c);
        if (m != null && (m.top != r || m.left != c)) continue;
        final cr = m != null
            ? _rangeRect(m, fRows, fCols)
            : Rect.fromLTRB(_x(c, fCols), _y(r, fRows), _x(c + 1, fCols), _y(r + 1, fRows));
        canvas.drawRect(_vis(cr), border);
      }
    }
    // Text.
    for (var r = ra; r <= rb; r++) {
      final row = s.cells[r];
      if (row == null || g.ys[r + 1] == g.ys[r]) continue;
      for (final c in row.keys.toList()..sort()) {
        if (c < ca || c > cb) continue;
        if (editing == CellRef(r, c)) continue;
        final m = s.mergeAt(r, c);
        if (m != null) continue;
        _text(canvas, r, c, Rect.fromLTRB(_x(c, fCols), _y(r, fRows), _x(c + 1, fCols), _y(r + 1, fRows)), cb, fCols);
      }
    }
    for (final m in merges) {
      if (editing == m.start) continue;
      _text(canvas, m.top, m.left, _rangeRect(m, fRows, fCols), cb, fCols, merged: true);
    }
    // Filter buttons on the header row.
    if (s.filterOn && ra == 0) {
      for (var c = ca; c <= math.min(cb, math.max(s.lastCol, 0)); c++) {
        _button(
          canvas,
          Rect.fromLTRB(_x(c, fCols), _y(0, fRows), _x(c + 1, fCols), _y(1, fRows)),
          Icons.filter_list,
          active: s.filters[c]?.isNotEmpty ?? false,
        );
      }
    }
  }

  void _button(Canvas canvas, Rect cell, IconData icon, {bool active = false}) {
    final side = math.min(18.0 * math.max(st._zoom, 0.8), cell.height - 2);
    if (side < 8) return;
    final r = _vis(Rect.fromLTWH(cell.right - side - 2, cell.center.dy - side / 2, side, side));
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(3)),
      Paint()..color = active ? scheme.primary : const Color(0xFFF5F5F5),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(3)),
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xFFBDBDBD),
    );
    final tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: side * 0.8,
          color: active ? scheme.onPrimary : const Color(0xFF616161),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, r.center - Offset(tp.width / 2, tp.height / 2));
    tp.dispose();
  }

  TextPainter _painter(String text, CellStyle style, double width, bool wrap, TextAlign align, TextDirection dir) {
    final key = '$text\u0000${style.hashCode}\u0000${wrap ? width.round() : 0}\u0000$align\u0000$dir';
    final hit = grid._texts[key];
    if (hit != null) return hit;
    if (grid._texts.length > 2500) {
      for (final t in grid._texts.values) {
        t.dispose();
      }
      grid._texts.clear();
    }
    final deco = [if (style.underline) TextDecoration.underline, if (style.strike) TextDecoration.lineThrough];
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: family,
          fontSize: style.size * geo.k,
          height: 1.25,
          fontWeight: style.bold ? FontWeight.bold : FontWeight.normal,
          fontStyle: style.italic ? FontStyle.italic : FontStyle.normal,
          decoration: deco.isEmpty ? null : TextDecoration.combine(deco),
          color: style.color ?? const Color(0xFF212121),
        ),
      ),
      textAlign: align,
      textDirection: dir,
      maxLines: wrap ? null : 1,
    );
    if (wrap) {
      final w = math.max(width, 1.0);
      tp.layout(minWidth: w, maxWidth: w);
    } else {
      tp.layout();
    }
    return grid._texts[key] = tp;
  }

  void _text(Canvas canvas, int r, int c, Rect rect, int lastCol, bool fCols, {bool merged = false}) {
    final text = st._showFormulas
        ? SheetOps.editText(s, r, c)
        : st._calc.display(st._si, r, c, arabicNames: st._arabic);
    if (text.isEmpty) return;
    final style = s.style(r, c);
    final ax = st._showFormulas ? TextAlignX.start : st._calc.alignOf(st._si, r, c);
    // Sheet terms → screen: start is the right side of a right-to-left sheet.
    final visualLeft = (ax == TextAlignX.start) != rtl;
    final align = ax == TextAlignX.center ? TextAlign.center : (visualLeft ? TextAlign.left : TextAlign.right);
    final firstStrong = Bidi.firstStrong(text);
    final dir = firstStrong == TextDir.rtl
        ? TextDirection.rtl
        : (firstStrong == TextDir.ltr ? TextDirection.ltr : (rtl ? TextDirection.rtl : TextDirection.ltr));
    final inner = rect.width - 2 * _pad;
    final tp = _painter(text, style, inner, style.wrap, align, dir);
    var clip = rect;
    if (!style.wrap && !merged && ax == TextAlignX.start && tp.width > inner) {
      // Text runs on over empty neighbours, as in Excel.
      var cc = c + 1;
      while (cc <= lastCol + 3 && cc < geo.cols && s.raw(r, cc).isEmpty && s.mergeAt(r, cc) == null) {
        clip = Rect.fromLTRB(clip.left, clip.top, _x(cc + 1, fCols), clip.bottom);
        if (clip.width - 2 * _pad >= tp.width) break;
        cc++;
      }
    }
    final v = _vis(clip);
    double dx;
    if (style.wrap) {
      dx = v.left + _pad;
    } else if (align == TextAlign.center) {
      dx = v.center.dx - tp.width / 2;
    } else if (align == TextAlign.left) {
      dx = v.left + _pad;
    } else {
      dx = v.right - _pad - tp.width;
    }
    final dy = switch (style.vAlign) {
      VAlign.top => v.top + 1,
      VAlign.middle => v.center.dy - tp.height / 2,
      VAlign.bottom => v.bottom - tp.height - 1,
    };
    canvas.save();
    canvas.clipRect(v.deflate(0.5));
    tp.paint(canvas, Offset(dx, tp.height > v.height ? v.top + 1 : dy));
    canvas.restore();
  }

  void _selection(Canvas canvas, bool fRows, bool fCols) {
    final sel = st._sel;
    final rect = _vis(_rangeRect(sel, fRows, fCols));
    final cur = s.mergeAt(st._cur.row, st._cur.col) ?? CellRange(st._cur.row, st._cur.col, st._cur.row, st._cur.col);
    final curRect = _vis(_rangeRect(cur, fRows, fCols));
    if (!sel.isSingle && sel != cur) {
      canvas.save();
      canvas.clipPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(rect)
          ..addRect(curRect),
      );
      canvas.drawRect(rect, Paint()..color = scheme.primary.withValues(alpha: 0.12));
      canvas.restore();
    }
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..color = scheme.primary
      ..strokeWidth = 2;
    canvas.drawRect(rect.deflate(1), stroke);
    if (sel != cur) canvas.drawRect(curRect.deflate(1), stroke..strokeWidth = 1.2);
    // The cell being typed in shows the typed text.
    final e = editing;
    if (e != null) {
      final m = s.mergeAt(e.row, e.col) ?? CellRange(e.row, e.col, e.row, e.col);
      var r = _rangeRect(m, fRows, fCols);
      final style = s.style(e.row, e.col);
      final firstStrong = Bidi.firstStrong(editText);
      final dir = editText.startsWith('=') || firstStrong == TextDir.ltr
          ? TextDirection.ltr
          : (firstStrong == TextDir.rtl || rtl ? TextDirection.rtl : TextDirection.ltr);
      final tp = _painter(editText, style.copyWith(hAlign: HAlign.left), 0, false, TextAlign.left, dir);
      if (tp.width + 2 * _pad > r.width) r = Rect.fromLTWH(r.left, r.top, tp.width + 2 * _pad + 4, r.height);
      final v = _vis(r);
      canvas.drawRect(v, Paint()..color = Colors.white);
      canvas.drawRect(v.deflate(1), stroke..strokeWidth = 2);
      final visualLeft = dir == TextDirection.ltr;
      final dx = visualLeft ? v.left + _pad : v.right - _pad - tp.width;
      tp.paint(canvas, Offset(dx, v.center.dy - tp.height / 2));
    }
    // Drop-down arrow on the active cell.
    if (e == null && s.validationAt(st._cur.row, st._cur.col) != null) {
      final rr = _rangeRect(cur, fRows, fCols);
      _button(canvas, rr, Icons.arrow_drop_down);
    }
  }

  void _headers(Canvas canvas, int r0, int r1, int c0, int c1) {
    final g = geo;
    final w = size.width, h = size.height;
    final bg = Paint()..color = scheme.surfaceContainerHigh;
    final hi = Paint()..color = scheme.primary.withValues(alpha: 0.22);
    final line = Paint()
      ..color = const Color(0xFFBDBDBD)
      ..strokeWidth = 1;
    final sel = st._sel;
    final textStyle = TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant);
    final selStyle = textStyle.copyWith(color: scheme.primary, fontWeight: FontWeight.bold);

    void label(String t, Rect r, bool on) {
      final tp = TextPainter(
        text: TextSpan(text: t, style: on ? selStyle : textStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      if (tp.width > r.width + 4 || r.height < 6) {
        tp.dispose();
        return;
      }
      tp.paint(canvas, r.center - Offset(tp.width / 2, tp.height / 2));
      tp.dispose();
    }

    // Column letters.
    canvas.drawRect(_vis(Rect.fromLTRB(0, 0, w, _colHeadH)), bg);
    for (final (frozen, a, b, clipLeft) in [
      (false, c0, c1, _rowHeadW + g.frozenW),
      if (g.fc > 0) (true, 0, g.fc - 1, _rowHeadW),
    ]) {
      canvas.save();
      canvas.clipRect(_vis(Rect.fromLTRB(clipLeft, 0, frozen ? _rowHeadW + g.frozenW : w, _colHeadH)));
      for (var c = a; c <= b; c++) {
        final r = _vis(Rect.fromLTRB(_x(c, frozen), 0, _x(c + 1, frozen), _colHeadH));
        final on = c >= sel.left && c <= sel.right;
        if (on) canvas.drawRect(r, hi);
        canvas.drawLine(Offset(rtl ? r.left : r.right, 0), Offset(rtl ? r.left : r.right, _colHeadH), line);
        label(CellRef.colName(c), r, on);
      }
      canvas.restore();
    }
    // Row numbers.
    canvas.drawRect(_vis(Rect.fromLTRB(0, _colHeadH, _rowHeadW, h)), bg);
    for (final (frozen, a, b, clipTop) in [
      (false, r0, r1, _colHeadH + g.frozenH),
      if (g.fr > 0) (true, 0, g.fr - 1, _colHeadH),
    ]) {
      canvas.save();
      canvas.clipRect(_vis(Rect.fromLTRB(0, clipTop, _rowHeadW, frozen ? _colHeadH + g.frozenH : h)));
      for (var r = a; r <= b; r++) {
        if (g.ys[r + 1] == g.ys[r]) continue;
        final rect = _vis(Rect.fromLTRB(0, _y(r, frozen), _rowHeadW, _y(r + 1, frozen)));
        final on = r >= sel.top && r <= sel.bottom;
        if (on) canvas.drawRect(rect, hi);
        canvas.drawLine(Offset(rect.left, rect.bottom), Offset(rect.right, rect.bottom), line);
        final hiddenAbove = r > 0 && g.ys[r] == g.ys[r - 1];
        label('${r + 1}', rect, on);
        if (hiddenAbove) {
          canvas.drawLine(
            Offset(rect.left, rect.top),
            Offset(rect.right, rect.top),
            Paint()
              ..color = scheme.primary
              ..strokeWidth = 2,
          );
        }
      }
      canvas.restore();
    }
    // Corner and header edges.
    canvas.drawRect(_vis(Rect.fromLTRB(0, 0, _rowHeadW, _colHeadH)), Paint()..color = scheme.surfaceContainerHighest);
    canvas.drawLine(Offset(0, _colHeadH), Offset(w, _colHeadH), line);
    final hx = rtl ? w - _rowHeadW : _rowHeadW;
    canvas.drawLine(Offset(hx, 0), Offset(hx, h), line);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
