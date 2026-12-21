import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/arabic/bidi.dart';
import '../../core/arabic/text_spec.dart';
import '../../core/editor/edit_project_store.dart';
import '../../core/fonts/font_manager.dart';
import '../../core/pdf/overlay_items.dart';

enum EditorTool {
  select,
  pan,
  text,
  highlight,
  underline,
  strike,
  note,
  ink,
  marker,
  shape,
  image,
  signature,
  stamp,
  redact,
  eraser;

  bool get isMarkup => this == highlight || this == underline || this == strike;

  /// Tools that draw with a drag (stylus-only mode lets fingers pan instead).
  bool get draws => isMarkup || this == ink || this == marker || this == shape || this == redact;
}

enum EraserMode { object, partial }

class _Snapshot {
  _Snapshot(this.layers, this.items, this.active);
  final List<EditorLayer> layers;
  final List<OverlayItem> items;
  final String active;
}

/// State of one editing session: layers, overlay items, current tool,
/// selection and undo/redo history (which covers layer changes too).
class EditorController extends ChangeNotifier {
  EditorController({required String defaultFontId, String Function(int n)? layerName})
    : textFontId = defaultFontId,
      _layerName = layerName ?? ((n) => 'Layer $n') {
    final first = EditorLayer(id: newId(), name: _layerName(1));
    _layers.add(first);
    activeLayerId = first.id;
  }

  final _uuid = const Uuid();
  final String Function(int n) _layerName;
  final List<EditorLayer> _layers = [];
  final List<OverlayItem> _items = [];
  final List<_Snapshot> _undo = [];
  final List<_Snapshot> _redo = [];

  EditorTool tool = EditorTool.select;
  String? selectedId;
  late String activeLayerId;
  int page = 1;
  int pageCount = 1;
  bool dirty = false;

  /// Incremented on every content change (drives autosave).
  int revision = 0;

  // Tool defaults.
  String textFontId;
  double textSize = 16;
  Color textColor = const Color(0xFF000000);
  Color highlightColor = const Color(0xFFFFEB3B);
  Color lineColor = const Color(0xFFD32F2F);
  Color inkColor = const Color(0xFF1565C0);
  double inkWidth = 2.5;
  Color markerColor = const Color(0xFFFFEB3B);
  double markerWidth = 14;
  ShapeKind shapeKind = ShapeKind.rectangle;
  Color shapeStroke = const Color(0xFFD32F2F);
  Color? shapeFill;
  double shapeWidth = 2;
  bool shapeDashed = false;

  /// Fill of new redaction boxes (black or white are the usual choices).
  Color redactColor = const Color(0xFF000000);

  /// Image tool mode: drag over a picture of the page to make it editable.
  bool imageLift = false;
  EraserMode eraserMode = EraserMode.object;
  double eraserRadius = 8;

  /// Pen opacity (0..1) and brush mode (width follows stylus pressure or,
  /// with a finger, drawing speed).
  double inkOpacity = 1;
  bool inkPressure = false;

  /// Highlighter opacity and straight-line snapping.
  double markerOpacity = 0.45;
  bool markerStraighten = true;

  /// Palm rejection: when on, only a stylus draws; fingers pan the page.
  bool stylusOnly = false;

  /// Last text-markup tool, shown by the single markup button.
  EditorTool markupTool = EditorTool.highlight;

  String newId() => _uuid.v4();

  // --------------------------------------------------------------- layers

  List<EditorLayer> get layers => List.unmodifiable(_layers);

  EditorLayer? layerById(String id) {
    for (final l in _layers) {
      if (l.id == id) return l;
    }
    return null;
  }

  EditorLayer get activeLayer => layerById(activeLayerId) ?? _layers.last;

  /// Whether new items can go on the active layer.
  bool get activeEditable => activeLayer.visible && !activeLayer.locked;

  int _layerIndex(String id) {
    final i = _layers.indexWhere((l) => l.id == id);
    return i < 0 ? 0 : i;
  }

  bool _itemEditable(OverlayItem i) {
    final l = layerById(i.layerId);
    return l == null || (l.visible && !l.locked);
  }

  bool isVisible(OverlayItem i) => i is RedactItem || (layerById(i.layerId)?.visible ?? true);

  bool get hasRedactions => _items.any((i) => i is RedactItem);

  EditorLayer addLayer() {
    checkpoint();
    var n = _layers.length + 1;
    while (_layers.any((l) => l.name == _layerName(n))) {
      n++;
    }
    final layer = EditorLayer(id: newId(), name: _layerName(n));
    _layers.add(layer);
    activeLayerId = layer.id;
    _changed();
    return layer;
  }

  void setActiveLayer(String id) {
    activeLayerId = id;
    final s = selected;
    if (s != null && s.layerId != id) selectedId = null;
    notifyListeners();
  }

  void updateLayer(EditorLayer layer, void Function() change, {bool record = true}) {
    if (record) checkpoint();
    change();
    if (!layer.visible || layer.locked) {
      final s = selected;
      if (s != null && s.layerId == layer.id) selectedId = null;
    }
    _changed();
  }

  /// [from]/[to] are indexes in bottom-to-top order.
  void moveLayer(int from, int to) {
    if (from == to || from < 0 || from >= _layers.length) return;
    checkpoint();
    final l = _layers.removeAt(from);
    _layers.insert(to.clamp(0, _layers.length), l);
    _changed();
  }

  /// Deletes a layer and its items. The last layer cannot be deleted.
  void deleteLayer(String id) {
    if (_layers.length <= 1) return;
    checkpoint();
    final i = _layerIndex(id);
    _layers.removeAt(i);
    _items.removeWhere((it) => it.layerId == id);
    if (activeLayerId == id) activeLayerId = _layers[(i - 1).clamp(0, _layers.length - 1)].id;
    if (selected == null) selectedId = null;
    _changed();
  }

  /// Merges a layer into the one below it, baking its opacity into colors
  /// where possible (images keep the lower layer's opacity).
  void mergeDown(String id) {
    final i = _layerIndex(id);
    if (i == 0) return;
    checkpoint();
    final upper = _layers[i];
    final lower = _layers[i - 1];
    final ratio = lower.opacity == 0 ? 1.0 : (upper.opacity / lower.opacity).clamp(0.0, 1.0);
    // Keep the upper items above the lower ones.
    final moved = _items.where((it) => it.layerId == upper.id).toList();
    _items.removeWhere((it) => it.layerId == upper.id);
    for (final it in moved) {
      it.layerId = lower.id;
      if (ratio < 1) it.opacity *= ratio;
      // The layer's blend mode moves onto its items.
      if (upper.blend != LayerBlend.normal && it.blend == LayerBlend.normal) it.blend = upper.blend;
    }
    _items.addAll(moved);
    _layers.removeAt(i);
    if (activeLayerId == upper.id) activeLayerId = lower.id;
    _changed();
  }

  void moveItemToLayer(OverlayItem item, String layerId) {
    if (item.layerId == layerId) return;
    checkpoint();
    _items.remove(item);
    item.layerId = layerId;
    _items.add(item);
    _changed();
  }

  // ---------------------------------------------------------------- items

  List<OverlayItem> get items => List.unmodifiable(_items);

  /// Items on page [p] in paint order (layer order, then insertion order).
  List<OverlayItem> itemsOnPage(int p) {
    final list = _items.where((i) => i.page == p).toList();
    final order = {for (var k = 0; k < _layers.length; k++) _layers[k].id: k};
    final pos = {for (var k = 0; k < _items.length; k++) _items[k]: k};
    list.sort((a, b) {
      // Redactions always cover everything else on the page.
      final ra = a is RedactItem, rb = b is RedactItem;
      if (ra != rb) return ra ? 1 : -1;
      final la = order[a.layerId] ?? 0, lb = order[b.layerId] ?? 0;
      return la != lb ? la.compareTo(lb) : pos[a]!.compareTo(pos[b]!);
    });
    return list;
  }

  /// Visible items of every page in paint order, for flattening.
  List<OverlayItem> get renderOrder {
    final pages = {for (final i in _items) i.page}.toList()..sort();
    return [
      for (final p in pages)
        for (final i in itemsOnPage(p))
          if (isVisible(i)) i,
    ];
  }

  OverlayItem? get selected {
    for (final i in _items) {
      if (i.id == selectedId) return i;
    }
    return null;
  }

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  _Snapshot _snapshot() =>
      _Snapshot([for (final l in _layers) l.copy()], [for (final i in _items) i.copy()], activeLayerId);

  void _restore(_Snapshot s) {
    _layers
      ..clear()
      ..addAll(s.layers);
    _items
      ..clear()
      ..addAll(s.items);
    activeLayerId = s.active;
    selectedId = null;
    _changed();
  }

  void _changed() {
    revision++;
    dirty = true;
    notifyListeners();
  }

  /// Records the current state for undo. Call *before* mutating.
  void checkpoint() {
    _undo.add(_snapshot());
    if (_undo.length > 100) _undo.removeAt(0);
    _redo.clear();
    dirty = true;
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(_snapshot());
    _restore(_undo.removeLast());
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(_snapshot());
    _restore(_redo.removeLast());
  }

  void setTool(EditorTool t) {
    tool = t;
    if (t.isMarkup) markupTool = t;
    if (t != EditorTool.select) selectedId = null;
    notifyListeners();
  }

  void setPage(int p) {
    page = p.clamp(1, pageCount);
    selectedId = null;
    notifyListeners();
  }

  /// Adds [item] to the active layer.
  void add(OverlayItem item, {bool select = true}) {
    checkpoint();
    item.layerId = activeLayer.id;
    _items.add(item);
    if (select) selectedId = item.id;
    _changed();
  }

  void select(String? id) {
    selectedId = id;
    notifyListeners();
  }

  void remove(String id) {
    checkpoint();
    _items.removeWhere((i) => i.id == id);
    if (selectedId == id) selectedId = null;
    _changed();
  }

  /// Duplicates [item] slightly offset, on the same layer.
  OverlayItem duplicate(OverlayItem item) {
    checkpoint();
    final c = item.cloneAs(newId(), offset: const Offset(12, 12));
    _items.insert(_items.indexOf(item) + 1, c);
    selectedId = c.id;
    _changed();
    return c;
  }

  /// Moves [item] one step up or down among the items of its layer on the
  /// same page.
  void stepItem(OverlayItem item, {required bool forward}) {
    final peers = [
      for (final it in _items)
        if (it.layerId == item.layerId && it.page == item.page) it,
    ];
    final i = peers.indexOf(item);
    final j = forward ? i + 1 : i - 1;
    if (i < 0 || j < 0 || j >= peers.length) return;
    checkpoint();
    final a = _items.indexOf(item), b = _items.indexOf(peers[j]);
    _items[a] = peers[j];
    _items[b] = item;
    _changed();
  }

  /// Moves [item] to the top (or bottom) of its layer.
  void reorderItem(OverlayItem item, {required bool toFront}) {
    checkpoint();
    final sameLayer = [
      for (var k = 0; k < _items.length; k++)
        if (_items[k].layerId == item.layerId) k,
    ];
    _items.remove(item);
    if (toFront) {
      _items.add(item);
    } else {
      _items.insert(sameLayer.isEmpty ? 0 : sameLayer.first.clamp(0, _items.length), item);
    }
    _changed();
  }

  /// Mutates an item with undo support.
  void update(OverlayItem item, void Function() change, {bool record = true}) {
    if (record) checkpoint();
    change();
    if (item is TextItem) measure(item);
    _changed();
  }

  /// Notifies without recording (for continuous drags after a checkpoint).
  void touch() => _changed();

  /// Notifies a UI-only change (tool options): no autosave.
  void refresh() => notifyListeners();

  void clear() {
    _items.clear();
    _undo.clear();
    _redo.clear();
    _layers
      ..clear()
      ..add(EditorLayer(id: newId(), name: _layerName(1)));
    activeLayerId = _layers.first.id;
    selectedId = null;
    dirty = false;
    revision++;
    notifyListeners();
  }

  // -------------------------------------------------------------- erasing

  /// Erases the parts of ink strokes on the current page within [radius]
  /// of [p]. Call [checkpoint] once at the start of the gesture.
  bool erasePartial(Offset p, double radius) {
    var changed = false;
    for (var k = _items.length - 1; k >= 0; k--) {
      final it = _items[k];
      if (it is! InkItem || it.page != page || !_itemEditable(it)) continue;
      if (!it.bounds.inflate(radius).contains(p)) continue;
      final pieces = it.eraseAround(p, radius);
      if (pieces.length == 1 && identical(pieces.first, it.points)) continue;
      changed = true;
      _items.removeAt(k);
      for (var j = pieces.length - 1; j >= 0; j--) {
        final piece = InkItem(
          id: j == 0 ? it.id : newId(),
          page: it.page,
          layerId: it.layerId,
          points: pieces[j],
          color: it.color,
          width: it.width,
          marker: it.marker,
          pressures: it.pressures == null ? null : _pressuresFor(it, pieces[j]),
        );
        _items.insert(k, it.copyBase(piece));
      }
    }
    if (changed) {
      if (selected == null) selectedId = null;
      _changed();
    }
    return changed;
  }

  /// Pressure of the nearest original point for each resampled point.
  static List<double> _pressuresFor(InkItem src, List<Offset> pts) {
    final out = <double>[];
    var from = 0;
    for (final p in pts) {
      var best = from, bestD = double.infinity;
      // Points advance along the stroke: search a window after the last hit.
      for (var i = from; i < src.points.length && i < from + 64; i++) {
        final d = (src.points[i] - p).distanceSquared;
        if (d < bestD) {
          bestD = d;
          best = i;
        }
      }
      from = best;
      out.add(src.pressures![best.clamp(0, src.pressures!.length - 1)]);
    }
    return out;
  }

  /// Topmost editable item at [p] (page points) on the current page.
  OverlayItem? hitTest(Offset p) {
    for (final i in itemsOnPage(page).reversed) {
      if (!_itemEditable(i)) continue;
      switch (i) {
        case InkItem ink:
          if (ink.bounds.inflate(4).contains(p) && ink.distanceTo(p) <= ink.width / 2 + 8) return i;
        case ShapeItem s:
          if (s.hit(p, 8)) return i;
        default:
          if (i.bounds.inflate(4).contains(i.unrotate(p))) return i;
      }
    }
    return null;
  }

  // ---------------------------------------------------------- persistence

  EditProject toProject() => EditProject(
    layers: [for (final l in _layers) l.copy()],
    items: [for (final i in _items) i.copy()],
    activeLayerId: activeLayerId,
    updated: DateTime.now(),
  );

  void loadProject(EditProject p) {
    _layers
      ..clear()
      ..addAll(p.layers.isEmpty ? [EditorLayer(id: newId(), name: _layerName(1))] : p.layers);
    final ids = {for (final l in _layers) l.id};
    _items
      ..clear()
      ..addAll(p.items);
    for (final i in _items) {
      if (!ids.contains(i.layerId)) i.layerId = _layers.first.id;
      if (i is TextItem) measure(i);
    }
    activeLayerId = ids.contains(p.activeLayerId) ? p.activeLayerId : _layers.last.id;
    _undo.clear();
    _redo.clear();
    selectedId = null;
    dirty = false;
    notifyListeners();
  }

  // ----------------------------------------------------------------- text

  /// Measures a text item's height (points) with Flutter's text engine.
  static void measure(TextItem t) {
    final font = FontManager.instance.byId(t.fontId);
    final painter = TextPainter(
      text: TextSpan(text: t.text.isEmpty ? ' ' : t.text, style: textStyleFor(t, font.family, 1)),
      textDirection: Bidi.toFlutter(t.direction, t.text),
      textAlign: textAlignFor(t),
    )..layout(maxWidth: t.width);
    t.measuredHeight = painter.height;
    painter.dispose();
  }

  static TextStyle textStyleFor(TextItem t, String family, double scale) {
    final base = TextStyle(
      fontFamily: family,
      fontSize: t.fontSize * scale,
      color: t.color.withValues(alpha: t.color.a * t.opacity),
      fontWeight: t.bold ? FontWeight.w700 : FontWeight.w400,
      letterSpacing: t.letterSpacing == 0 ? null : t.letterSpacing * t.fontSize * scale,
      shadows: t.shadowColor == null
          ? null
          : [
              Shadow(
                color: t.shadowColor!.withValues(alpha: t.shadowColor!.a * t.color.a * t.opacity),
                offset: t.shadowOffset * scale,
              ),
            ],
    );
    if (t.lineHeight == 1) return base;
    // The PDF engine multiplies the font's natural line height; Flutter's
    // `height` multiplies the font size, so convert with the font's ratio.
    return base.copyWith(height: _naturalRatio(family) * t.lineHeight);
  }

  static final Map<String, double> _ratios = {};

  static double _naturalRatio(String family) => _ratios.putIfAbsent(family, () {
    final p = TextPainter(
      text: TextSpan(
        text: 'Ag',
        style: TextStyle(fontFamily: family, fontSize: 100),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final r = p.height / 100;
    p.dispose();
    return r;
  });

  static TextAlign textAlignFor(TextItem t) => switch (t.align) {
    TextAlignX.start => TextAlign.start,
    TextAlignX.center => TextAlign.center,
    TextAlignX.end => TextAlign.end,
  };
}
