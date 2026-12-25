import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../core/arabic/text_spec.dart';
import '../../core/fonts/font_manager.dart';
import '../../core/slides/deck_repository.dart';
import '../../core/slides/slide_model.dart';
import '../../core/slides/slide_ops.dart';
import '../../core/slides/slide_pdf.dart';
import '../../core/slides/slide_pptx.dart';
import '../../core/storage/app_paths.dart';
import '../../core/utils/format.dart';
import '../../core/utils/safe_io.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/color/color_editor.dart';
import '../../shared/dialogs.dart';
import '../../shared/file_result_sheet.dart';
import '../../shared/reveal_selected.dart';
import '../document/doc_preview_screen.dart';
import 'present_screen.dart';
import 'slide_view.dart';

part 'slide_canvas.dart';
part 'slide_ribbon.dart';
part 'slide_sheets.dart';

/// Presentation editor: the slide on a canvas, a strip of slide thumbnails
/// and a ribbon (File, Home, Insert, Format, Arrange, Design).
class DeckEditorScreen extends StatefulWidget {
  const DeckEditorScreen({super.key, required this.deckId});
  final String deckId;

  @override
  State<DeckEditorScreen> createState() => _DeckEditorScreenState();
}

class _DeckEditorScreenState extends State<DeckEditorScreen> {
  late final DeckRepository _repo = context.read<DeckRepository>();
  late Deck _deck;
  int _cur = 0;
  Set<String> _sel = {};
  String? _editId;
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _undo = <({Map deck, int cur})>[];
  final _redo = <({Map deck, int cur})>[];
  Timer? _saveTimer;
  DeckTab _tab = DeckTab.home;
  bool _multi = false;
  int _rev = 0;

  @override
  void initState() {
    super.initState();
    _deck = _repo.byId(widget.deckId)!;
    if (_deck.slides.isEmpty) _deck.slides.add(SlideOps.newSlide(SlideLayout.blank, _deck, _repo.newId));
    _focus.addListener(() {
      if (!_focus.hasFocus && _editId != null) _commitEdit();
    });
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    if (_editId != null) _applyText();
    _repo.save(_deck);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ state

  Slide get _s => _deck.slides[_cur];
  List<SlideEl> get _selEls => SlideOps.pick(_s, _sel);
  SlideEl? get _first => _selEls.firstOrNull;
  List<SlideEl> get _textEls => [
    for (final e in _selEls)
      if (e.hasText) e,
  ];

  void _set(VoidCallback fn) => setState(fn);

  void _snapshot() {
    _undo.add((deck: _deck.toMap(), cur: _cur));
    if (_undo.length > 60) _undo.removeAt(0);
    _redo.clear();
  }

  /// Runs [fn] as one undoable change.
  void _mutate(VoidCallback fn) {
    _snapshot();
    fn();
    _changed();
  }

  void _changed() {
    if (!mounted) return;
    setState(() => _rev++);
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 700), _save);
  }

  Future<void> _save() => _repo.save(_deck);

  void _restore(({Map deck, int cur}) snap) {
    _deck = Deck.fromMap(snap.deck);
    _cur = snap.cur.clamp(0, _deck.slides.length - 1);
    final ids = {for (final e in _s.elements) e.id};
    _sel = _sel.where(ids.contains).toSet();
    _editId = null;
    _changed();
  }

  void _doUndo() {
    _commitEdit();
    if (_undo.isEmpty) return;
    _redo.add((deck: _deck.toMap(), cur: _cur));
    _restore(_undo.removeLast());
  }

  void _doRedo() {
    _commitEdit();
    if (_redo.isEmpty) return;
    _undo.add((deck: _deck.toMap(), cur: _cur));
    _restore(_redo.removeLast());
  }

  void _select(Set<String> ids) => setState(() => _sel = ids.isEmpty ? {} : SlideOps.withGroups(_s, ids));

  void _goTo(int i) {
    _commitEdit();
    setState(() {
      _cur = i.clamp(0, _deck.slides.length - 1);
      _sel = {};
    });
  }

  String _hint(AppLocalizations l, PhRole r) => switch (r) {
    PhRole.title => l.hintTitle,
    PhRole.subtitle => l.hintSubtitle,
    PhRole.headA || PhRole.headB => l.hintColumnHead,
    PhRole.body || PhRole.bodyA || PhRole.bodyB => l.hintBody,
  };

  // ------------------------------------------------------------ text

  void _beginEdit(SlideEl e) {
    if (!e.hasText) return;
    _commitEdit();
    _snapshot();
    setState(() {
      _sel = {e.id};
      _editId = e.id;
      _text.text = e.text;
      _text.selection = TextSelection.collapsed(offset: e.text.length);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editId == e.id) _focus.requestFocus();
    });
  }

  void _applyText() {
    final e = _editId == null ? null : _s.byId(_editId!);
    if (e == null) return;
    e.text = _text.text;
    _fitHeight(e);
  }

  /// Text boxes grow to fit their text, as in PowerPoint.
  void _fitHeight(SlideEl e) {
    if (e.kind != ElKind.text || e.rotation != 0) return;
    final need = SlideView.textHeight(e, _deck);
    if (need <= e.frame.height + 0.5) return;
    final grow = need - e.frame.height;
    final top = switch (e.vAlign) {
      VAlign.top => e.frame.top,
      VAlign.middle => e.frame.top - grow / 2,
      VAlign.bottom => e.frame.top - grow,
    };
    e.frame = Rect.fromLTWH(e.frame.left, math.max(0, top), e.frame.width, need);
  }

  void _onTextChanged(String v) {
    _applyText();
    setState(() {});
  }

  void _commitEdit() {
    if (_editId == null) return;
    _applyText();
    final e = _s.byId(_editId!);
    // An empty text box that is not a placeholder goes away.
    if (e != null &&
        e.kind == ElKind.text &&
        !e.isPlaceholder &&
        e.text.trim().isEmpty &&
        e.fill == null &&
        e.stroke == null) {
      _s.elements.remove(e);
      _sel.remove(e.id);
    }
    _editId = null;
    if (_focus.hasFocus) _focus.unfocus();
    _changed();
  }

  Widget _textField(SlideEl e, TextStyle style, TextAlign align, TextDirection dir) => TextField(
    key: const ValueKey('deck-text-field'),
    controller: _text,
    focusNode: _focus,
    style: style,
    textAlign: align,
    textDirection: SlideView.directionOf(e, _deck, _text.text),
    maxLines: null,
    keyboardType: TextInputType.multiline,
    cursorColor: style.color,
    decoration: const InputDecoration.collapsed(hintText: ''),
    onChanged: _onTextChanged,
  );

  // ------------------------------------------------------------ slides

  Future<void> _addSlide() async {
    _commitEdit();
    final layout = await _pickLayout(_s.layout == SlideLayout.title ? SlideLayout.titleContent : _s.layout);
    if (layout == null) return;
    _mutate(() {
      final s = SlideOps.newSlide(layout, _deck, _repo.newId);
      // New slides keep the current slide's own background.
      if (_s.background.kind != BgKind.theme) s.background = _s.background.copy();
      _deck.slides.insert(_cur + 1, s);
      _cur++;
      _sel = {};
    });
  }

  void _duplicateSlide() {
    _commitEdit();
    _mutate(() {
      _deck.slides.insert(_cur + 1, SlideOps.copySlide(_s, _repo.newId));
      _cur++;
      _sel = {};
    });
  }

  void _deleteSlide() {
    _commitEdit();
    final l = AppLocalizations.of(context);
    if (_deck.slides.length == 1) {
      showSnack(context, l.deckLastSlide);
      return;
    }
    _mutate(() {
      _deck.slides.removeAt(_cur);
      _cur = math.min(_cur, _deck.slides.length - 1);
      _sel = {};
    });
    showSnack(
      context,
      l.deckSlideDeleted,
      action: SnackBarAction(label: l.actionUndo, onPressed: _doUndo),
    );
  }

  void _moveSlide(int from, int to) {
    if (from == to) return;
    _mutate(() {
      final s = _deck.slides.removeAt(from);
      _deck.slides.insert(to, s);
      _cur = to;
    });
  }

  Future<void> _changeLayout() async {
    _commitEdit();
    final layout = await _pickLayout(_s.layout);
    if (layout == null) return;
    _mutate(() {
      SlideOps.applyLayout(_s, layout, _deck, _repo.newId);
      _sel = {};
    });
  }

  // ------------------------------------------------------------ insert

  void _insert(SlideEl e, {bool edit = false}) {
    _commitEdit();
    _mutate(() {
      _s.elements.add(e);
      _sel = {e.id};
      _multi = false;
    });
    if (edit) _beginEdit(e);
  }

  void _insertText() {
    final w = _deck.width * 0.5;
    final e = SlideEl(
      id: _repo.newId(),
      kind: ElKind.text,
      frame: Rect.fromLTWH((_deck.width - w) / 2, _deck.height * 0.42, w, 40),
      fontSize: 24,
      dir: _deck.rtl ? TextDir.rtl : TextDir.ltr,
    );
    e.frame = Rect.fromLTWH(e.frame.left, e.frame.top, w, SlideView.textHeight(e, _deck));
    _insert(e, edit: true);
  }

  void _insertShape(ShapeType type) {
    final linear = type == ShapeType.line || type == ShapeType.arrow;
    final w = _deck.width * 0.22;
    final h = linear ? 0.0 : (type == ShapeType.rect || type == ShapeType.roundRect ? w * 0.6 : w);
    _insert(
      SlideEl(
        id: _repo.newId(),
        kind: ElKind.shape,
        shape: type,
        frame: Rect.fromLTWH((_deck.width - w) / 2, (_deck.height - h) / 2, w, h),
        fill: linear ? null : const SlideColor.slot(ThemeSlots.accent1),
        stroke: linear ? const SlideColor.slot(ThemeSlots.text) : null,
        strokeWidth: linear ? 3 : 0,
        color: const SlideColor.slot(ThemeSlots.bg),
        align: TextAlignX.center,
        vAlign: VAlign.middle,
        fontSize: 20,
        dir: _deck.rtl ? TextDir.rtl : TextDir.ltr,
      ),
    );
  }

  Future<String?> _pickImage() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2400, maxHeight: 2400);
    if (x == null) return null;
    return _repo.copyImage(x.path);
  }

  Future<void> _insertPicture() async {
    _commitEdit();
    final path = await _pickImage();
    if (path == null || !mounted) return;
    final size = DeckPptx.imageSize(await File(path).readAsBytes()) ?? const Size(4, 3);
    final k = math.min(_deck.width * 0.6 / size.width, _deck.height * 0.6 / size.height);
    final w = size.width * k, h = size.height * k;
    _insert(
      SlideEl(
        id: _repo.newId(),
        kind: ElKind.image,
        frame: Rect.fromLTWH((_deck.width - w) / 2, (_deck.height - h) / 2, w, h),
        imagePath: path,
      ),
    );
  }

  Future<void> _replacePicture() async {
    final e = _first;
    if (e == null || e.kind != ElKind.image) return;
    final path = await _pickImage();
    if (path == null || !mounted) return;
    final size = DeckPptx.imageSize(await File(path).readAsBytes());
    _mutate(() {
      e.imagePath = path;
      // Keep the width, follow the new picture's proportions.
      if (size != null && !size.isEmpty && e.rotation == 0) {
        e.frame = Rect.fromLTWH(e.frame.left, e.frame.top, e.frame.width, e.frame.width * size.height / size.width);
      }
    });
  }

  // ------------------------------------------------------------ arrange

  void _deleteSelection() {
    if (_sel.isEmpty) return;
    _commitEdit();
    _mutate(() {
      _s.elements.removeWhere((e) => _sel.contains(e.id));
      _sel = {};
    });
  }

  void _duplicateSelection() {
    if (_sel.isEmpty) return;
    _commitEdit();
    _mutate(() => _sel = SlideOps.duplicate(_s, _sel, _repo.newId));
  }

  void _zMove(ZMove m) {
    if (_sel.isEmpty) return;
    _mutate(() => SlideOps.zMove(_s, _sel, m));
  }

  void _group() {
    final l = AppLocalizations.of(context);
    if (SlideOps.units(_s, _sel).length < 2) {
      showSnack(context, l.deckGroupHint);
      return;
    }
    _mutate(() {
      SlideOps.group(_s, _sel, _repo.newId);
      _multi = false;
    });
  }

  void _ungroup() {
    if (!_selEls.any((e) => e.group != null)) return;
    _mutate(() => SlideOps.ungroup(_s, _sel));
  }

  void _align(AlignOp op) {
    if (_sel.isEmpty) return;
    _mutate(() => SlideOps.align(_s, _sel, op, _deck.size));
  }

  void _distribute(bool horizontal) {
    if (SlideOps.units(_s, _sel).length < 3) {
      showSnack(context, AppLocalizations.of(context).deckDistributeHint);
      return;
    }
    _mutate(() => SlideOps.distribute(_s, _sel, horizontal: horizontal));
  }

  void _rotate(double? by) {
    if (_sel.isEmpty) return;
    _mutate(() {
      for (final e in _selEls) {
        e.rotation = by == null ? 0 : (e.rotation + by) % 360;
      }
    });
  }

  /// Applies [fn] to the selected elements (or the text ones).
  void _style(void Function(SlideEl e) fn, {bool textOnly = false}) {
    final els = textOnly ? _textEls : _selEls;
    if (els.isEmpty) return;
    if (_editId != null) _applyText();
    _mutate(() {
      for (final e in els) {
        fn(e);
        if (textOnly) _fitHeight(e);
      }
    });
  }

  // ------------------------------------------------------------ files

  Future<void> _exportPdf() async {
    _commitEdit();
    await _save();
    if (!mounted) return;
    final l = AppLocalizations.of(context);
    final deck = Deck.fromMap(_deck.toMap());
    final ratio = switch (deck.ratio) {
      SlideRatio.wide => '16:9',
      SlideRatio.standard => '4:3',
      SlideRatio.custom => l.deckRatioCustom,
    };
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DocPreviewScreen.custom(
          title: deck.title,
          id: '${deck.id}-$_rev',
          render: () => SlidePdf.render(deck),
          details: [ratio, l.deckSlides(deck.slides.length)].join(' · '),
          pageSize: deck.size,
        ),
      ),
    );
  }

  Future<void> _exportPptx() async {
    _commitEdit();
    final l = AppLocalizations.of(context);
    final name = '${sanitizeFileName(_deck.title.trim().isEmpty ? 'presentation' : _deck.title.trim())}.pptx';
    final deck = Deck.fromMap(_deck.toMap());
    final file = await runWithProgress(context, () async {
      final f = File(p.join(AppPaths.instance.work.path, name));
      await writeFileAtomic(f, await DeckPptx.export(deck));
      return f;
    }, message: l.sheetExporting);
    if (file == null || !mounted) return;
    await showFileResultSheet(context, file, onSaveToLibrary: true);
  }

  Future<void> _present({bool fromStart = false}) async {
    _commitEdit();
    await Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PresentScreen(deck: Deck.fromMap(_deck.toMap()), start: fromStart ? 0 : _cur),
      ),
    );
  }

  Future<void> _rename() async {
    final l = AppLocalizations.of(context);
    final t = await showTextInputDialog(context, title: l.actionRename, initial: _deck.title);
    if (t == null || t.trim().isEmpty) return;
    _mutate(() => _deck.title = t.trim());
  }

  // ------------------------------------------------------------ UI

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final editing = _editId != null;
    return PopScope(
      canPop: !editing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _commitEdit();
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          title: InkWell(
            onTap: _rename,
            child: Text(_deck.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          actions: [
            if (editing)
              IconButton(
                key: const ValueKey('deck-done'),
                tooltip: l.actionDone,
                onPressed: _commitEdit,
                icon: const Icon(Icons.check),
              ),
            IconButton(
              key: const ValueKey('deck-undo'),
              tooltip: l.actionUndo,
              onPressed: _undo.isEmpty ? null : _doUndo,
              icon: const Icon(Icons.undo),
            ),
            IconButton(tooltip: l.actionRedo, onPressed: _redo.isEmpty ? null : _doRedo, icon: const Icon(Icons.redo)),
            IconButton(
              key: const ValueKey('deck-present'),
              tooltip: l.deckPresent,
              onPressed: _present,
              icon: const Icon(Icons.play_circle_outline),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(child: _SlideCanvas(state: this)),
            if (!keyboard) ...[_SlideStrip(state: this), _DeckRibbon(state: this)],
          ],
        ),
      ),
    );
  }
}

/// Thumbnails of every slide; long-press and drag to reorder.
class _SlideStrip extends StatelessWidget {
  const _SlideStrip({required this.state});
  final _DeckEditorScreenState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final d = s._deck;
    final t = Theme.of(context);
    const h = 64.0;
    final w = h * d.width / d.height;
    return Material(
      color: t.colorScheme.surfaceContainerLow,
      child: SizedBox(
        height: h + 30,
        child: Row(
          children: [
            Expanded(
              child: ReorderableListView.builder(
                key: const ValueKey('deck-strip'),
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                itemCount: d.slides.length,
                onReorderItem: s._moveSlide,
                proxyDecorator: (child, _, _) => Material(elevation: 6, child: child),
                itemBuilder: (context, i) {
                  final sl = d.slides[i];
                  final current = i == s._cur;
                  return Padding(
                    key: ValueKey(sl.id),
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          key: ValueKey('slide-thumb-$i'),
                          onTap: () => current ? _slideMenu(context, s) : s._goTo(i),
                          child: Container(
                            width: w,
                            height: h,
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: current ? t.colorScheme.primary : t.colorScheme.outlineVariant,
                                width: current ? 2.5 : 1,
                              ),
                            ),
                            child: IgnorePointer(
                              child: SlideThumb(deck: d, slide: sl),
                            ),
                          ),
                        ),
                        Text(
                          '${i + 1}',
                          style: t.textTheme.labelSmall?.copyWith(
                            color: current ? t.colorScheme.primary : null,
                            fontWeight: current ? FontWeight.bold : null,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            IconButton.filledTonal(
              key: const ValueKey('add-slide'),
              tooltip: AppLocalizations.of(context).deckNewSlide,
              onPressed: s._addSlide,
              icon: const Icon(Icons.add),
            ),
            const SizedBox(width: 6),
          ],
        ),
      ),
    );
  }

  void _slideMenu(BuildContext context, _DeckEditorScreenState s) {
    final l = AppLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.dashboard_outlined),
              title: Text(l.deckChangeLayout),
              onTap: () {
                Navigator.pop(c);
                s._changeLayout();
              },
            ),
            ListTile(
              leading: const Icon(Icons.wallpaper_outlined),
              title: Text(l.deckBackground),
              onTap: () {
                Navigator.pop(c);
                s._backgroundSheet();
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy_all_outlined),
              title: Text(l.deckDuplicateSlide),
              onTap: () {
                Navigator.pop(c);
                s._duplicateSlide();
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: Text(l.deckDeleteSlide),
              onTap: () {
                Navigator.pop(c);
                s._deleteSlide();
              },
            ),
          ],
        ),
      ),
    );
  }
}
