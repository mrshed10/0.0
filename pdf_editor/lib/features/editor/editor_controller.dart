import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/arabic/bidi.dart';
import '../../core/arabic/text_spec.dart';
import '../../core/fonts/font_manager.dart';
import '../../core/pdf/overlay_items.dart';

enum EditorTool { select, pan, text, highlight, underline, strike, note, ink, image, signature, eraser }

/// State of one editing session: overlay items per page, current tool,
/// selection and undo/redo history.
class EditorController extends ChangeNotifier {
  EditorController({required String defaultFontId}) : textFontId = defaultFontId;

  final _uuid = const Uuid();
  final List<OverlayItem> _items = [];
  final List<List<OverlayItem>> _undo = [];
  final List<List<OverlayItem>> _redo = [];

  EditorTool tool = EditorTool.select;
  String? selectedId;
  int page = 1;
  int pageCount = 1;
  bool dirty = false;

  // Tool defaults.
  String textFontId;
  double textSize = 16;
  Color textColor = const Color(0xFF000000);
  Color highlightColor = const Color(0xFFFFEB3B);
  Color lineColor = const Color(0xFFD32F2F);
  Color inkColor = const Color(0xFF1565C0);
  double inkWidth = 2.5;

  String newId() => _uuid.v4();

  List<OverlayItem> get items => List.unmodifiable(_items);
  List<OverlayItem> itemsOnPage(int p) => _items.where((i) => i.page == p).toList();

  OverlayItem? get selected {
    for (final i in _items) {
      if (i.id == selectedId) return i;
    }
    return null;
  }

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  List<OverlayItem> _snapshot() => [for (final i in _items) i.copy()];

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
    _items
      ..clear()
      ..addAll(_undo.removeLast());
    selectedId = null;
    notifyListeners();
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(_snapshot());
    _items
      ..clear()
      ..addAll(_redo.removeLast());
    selectedId = null;
    notifyListeners();
  }

  void setTool(EditorTool t) {
    tool = t;
    if (t != EditorTool.select) selectedId = null;
    notifyListeners();
  }

  void setPage(int p) {
    page = p.clamp(1, pageCount);
    selectedId = null;
    notifyListeners();
  }

  void add(OverlayItem item, {bool select = true}) {
    checkpoint();
    _items.add(item);
    if (select) selectedId = item.id;
    notifyListeners();
  }

  void select(String? id) {
    selectedId = id;
    notifyListeners();
  }

  void remove(String id) {
    checkpoint();
    _items.removeWhere((i) => i.id == id);
    if (selectedId == id) selectedId = null;
    notifyListeners();
  }

  /// Mutates an item with undo support.
  void update(OverlayItem item, void Function() change, {bool record = true}) {
    if (record) checkpoint();
    change();
    if (item is TextItem) measure(item);
    dirty = true;
    notifyListeners();
  }

  /// Notifies without recording (for continuous drags after a checkpoint).
  void touch() {
    dirty = true;
    notifyListeners();
  }

  void clear() {
    _items.clear();
    _undo.clear();
    _redo.clear();
    selectedId = null;
    dirty = false;
    notifyListeners();
  }

  /// Topmost item at [p] (page points) on the current page.
  OverlayItem? hitTest(Offset p) {
    for (final i in _items.reversed) {
      if (i.page != page) continue;
      if (i is InkItem) {
        if (i.bounds.contains(p) && i.points.any((q) => (q - p).distance <= i.width + 8)) return i;
      } else if (i.bounds.inflate(4).contains(p)) {
        return i;
      }
    }
    return null;
  }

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

  static TextStyle textStyleFor(TextItem t, String family, double scale) => TextStyle(
    fontFamily: family,
    fontSize: t.fontSize * scale,
    color: t.color,
    fontWeight: t.bold ? FontWeight.w700 : FontWeight.w400,
  );

  static TextAlign textAlignFor(TextItem t) => switch (t.align) {
    TextAlignX.start => TextAlign.start,
    TextAlignX.center => TextAlign.center,
    TextAlignX.end => TextAlign.end,
  };
}
