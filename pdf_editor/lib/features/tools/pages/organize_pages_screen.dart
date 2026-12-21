import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart' as rx;

import '../../../core/pdf/pdf_input.dart';
import '../../../core/pdf/pdf_page_service.dart';
import '../../../core/pdf/pdf_render_service.dart';
import '../../../core/pdf/pdf_stamp_service.dart';
import '../../../core/storage/app_paths.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../shared/dialogs.dart';
import '../../../shared/image_edit/image_edit_screen.dart';
import '../../editor/blank_canvas_sheet.dart';
import '../tool_widgets.dart';

/// Page manager: drag & drop reordering (several selected pages move
/// together), rotate, delete, duplicate, crop, blank pages and pages from
/// other files, with undo/redo. Uncropped pages are copied losslessly.
class OrganizePagesScreen extends StatefulWidget {
  const OrganizePagesScreen({super.key, this.initialPath});
  final String? initialPath;

  @override
  State<OrganizePagesScreen> createState() => _OrganizePagesScreenState();
}

class _OrganizePagesScreenState extends State<OrganizePagesScreen> {
  SelectedPdf? _pdf;
  final List<PdfInput> _inputs = [];
  final List<rx.PdfDocument> _docs = [];
  List<PageEdit> _pages = [];
  final Set<int> _selected = {}; // page keys
  final List<List<PageEdit>> _undo = [];
  final List<List<PageEdit>> _redo = [];
  int _nextKey = 1;

  // Drag & drop.
  final _scroll = ScrollController();
  final _gridKey = GlobalKey();
  List<int> _dragging = const [];
  int? _dropIndex; // insertion index 0..n
  Timer? _autoScroll;
  double _autoScrollSpeed = 0;

  static const _a4 = Size(595.28, 841.89);

  @override
  void initState() {
    super.initState();
    if (widget.initialPath != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final s = await selectPath(context, widget.initialPath!);
        if (s != null) await _load(s);
      });
    }
  }

  @override
  void dispose() {
    _autoScroll?.cancel();
    _scroll.dispose();
    for (final d in _docs) {
      d.dispose();
    }
    super.dispose();
  }

  Future<void> _pick() async {
    final s = await choosePdf(context);
    if (s != null) await _load(s);
  }

  Future<void> _load(SelectedPdf s) async {
    final doc = await PdfRenderService.open(s.input);
    final old = List.of(_docs);
    setState(() {
      _pdf = s;
      _inputs
        ..clear()
        ..add(s.input);
      _docs
        ..clear()
        ..add(doc);
      _pages = [for (var i = 1; i <= doc.pages.length; i++) PageEdit(i, key: _nextKey++)];
      _selected.clear();
      _undo.clear();
      _redo.clear();
    });
    for (final d in old) {
      await d.dispose();
    }
  }

  // ------------------------------------------------------------- history

  void _edit(void Function() change) {
    _undo.add(List.of(_pages));
    if (_undo.length > 100) _undo.removeAt(0);
    _redo.clear();
    setState(change);
  }

  void _undoStep() {
    if (_undo.isEmpty) return;
    setState(() {
      _redo.add(_pages);
      _pages = _undo.removeLast();
      _selected.removeWhere((k) => !_pages.any((e) => e.key == k));
    });
  }

  void _redoStep() {
    if (_redo.isEmpty) return;
    setState(() {
      _undo.add(_pages);
      _pages = _redo.removeLast();
      _selected.removeWhere((k) => !_pages.any((e) => e.key == k));
    });
  }

  // ------------------------------------------------------------- helpers

  /// Selected page indexes in document order.
  List<int> get _selectedIdx => [
    for (var i = 0; i < _pages.length; i++)
      if (_selected.contains(_pages[i].key)) i,
  ];

  /// Index after the last selected page (or the end).
  int get _insertAt => _selected.isEmpty ? _pages.length : _selectedIdx.last + 1;

  /// Displayed page size (points), rotation and blank pages included.
  Size _displaySize(PageEdit e) {
    Size s;
    if (e.isBlank) {
      s = e.blankSize!;
    } else {
      final pg = _docs[e.source].pages[e.pageNumber - 1];
      s = Size(pg.width, pg.height);
    }
    return e.quarterTurns.isOdd ? Size(s.height, s.width) : s;
  }

  // ------------------------------------------------------------- actions

  void _rotate(int delta) {
    final targets = _selected.isEmpty ? {for (final e in _pages) e.key} : _selected;
    _edit(() {
      _pages = [for (final e in _pages) targets.contains(e.key) ? e.rotated(delta) : e];
    });
  }

  void _delete() {
    final l = AppLocalizations.of(context);
    if (_selected.isEmpty) return;
    if (_selected.length >= _pages.length) {
      showSnack(context, l.cannotDeleteAll);
      return;
    }
    _edit(() {
      _pages = [
        for (final e in _pages)
          if (!_selected.contains(e.key)) e,
      ];
      _selected.clear();
    });
  }

  void _duplicate() {
    if (_selected.isEmpty) return;
    _edit(() {
      final copies = <int>{};
      final out = <PageEdit>[];
      for (final e in _pages) {
        out.add(e);
        if (_selected.contains(e.key)) {
          final c = e.copyWith(key: _nextKey++);
          copies.add(c.key);
          out.add(c);
        }
      }
      _pages = out;
      _selected
        ..clear()
        ..addAll(copies);
    });
  }

  /// Blank pages of any size and color (defaults to the neighbour's size).
  Future<void> _insertBlank() async {
    final l = AppLocalizations.of(context);
    final at = _insertAt;
    final ref = at > 0 ? _displaySize(_pages[at - 1]) : _a4;
    final spec = await showBlankCanvasSheet(context, initial: ref, actionLabel: l.insertBlankPage);
    if (spec == null || !mounted) return;
    final added = [
      for (var i = 0; i < spec.pages; i++)
        PageEdit(
          0,
          blankSize: spec.size,
          blankColor: spec.background.toARGB32() == 0xFFFFFFFF ? null : spec.background,
          key: _nextKey++,
        ),
    ];
    _edit(() {
      _pages.insertAll(at, added);
      _selected
        ..clear()
        ..addAll(added.map((e) => e.key));
    });
  }

  /// Renders page [e] (its own rotation applied, not ours) to a PNG.
  Future<String?> _renderPage(PageEdit e, double longSide, String tag) async {
    final page = _docs[e.source].pages[e.pageNumber - 1];
    final k = longSide / math.max(page.width, page.height);
    return runWithProgress<String?>(context, () async {
      final image = await page.renderForDisplay(fullWidth: page.width * k, fullHeight: page.height * k);
      if (image == null) return null;
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final out = p.join(AppPaths.instance.work.path, 'page-$tag-${DateTime.now().microsecondsSinceEpoch}.png');
      await File(out).writeAsBytes(data!.buffer.asUint8List(), flush: true);
      return out;
    });
  }

  /// Manual perspective correction of a scanned page: drag the 4 corners
  /// of the page, then it is replaced by the straightened image.
  Future<void> _perspective() async {
    final idx = _selectedIdx;
    if (idx.length != 1) return;
    final e = _pages[idx.first];
    if (e.isBlank) return;
    final shown = await _renderPage(e, 2200, 'persp');
    if (shown == null || !mounted) return;
    final edited = await editImage(context, shown, mode: ImageEditMode.perspective, quarterTurns: e.quarterTurns);
    try {
      await File(shown).delete();
    } catch (_) {}
    if (edited == null || edited == shown || !mounted) return;
    final disp = _displaySize(e);
    final path = await runWithProgress(context, () async {
      final data = await File(edited).readAsBytes();
      final codec = await ui.instantiateImageCodec(data);
      final frame = await codec.getNextFrame();
      final w = frame.image.width.toDouble(), h = frame.image.height.toDouble();
      frame.image.dispose();
      // Same long side as the page, aspect of the straightened image.
      final long = math.max(disp.width, disp.height);
      final size = w >= h ? Size(long, long * h / w) : Size(long * w / h, long);
      final pdf = PdfStampService.imagePagePdf(data, size);
      final out = p.join(AppPaths.instance.work.path, 'straight-${DateTime.now().microsecondsSinceEpoch}.pdf');
      await File(out).writeAsBytes(pdf, flush: true);
      try {
        await File(edited).delete();
      } catch (_) {}
      return out;
    });
    if (path == null || !mounted) return;
    final input = PdfInput(path);
    final doc = await PdfRenderService.open(input);
    final source = _docs.length;
    _inputs.add(input);
    _docs.add(doc);
    final page = PageEdit(1, source: source, key: _nextKey++);
    _edit(() {
      _pages[idx.first] = page;
      _selected
        ..clear()
        ..add(page.key);
    });
  }

  Future<void> _addFromFile() async {
    final s = await choosePdf(context);
    if (s == null || !mounted) return;
    final doc = await PdfRenderService.open(s.input);
    final source = _docs.length;
    final at = _insertAt;
    final added = [for (var i = 1; i <= doc.pages.length; i++) PageEdit(i, source: source, key: _nextKey++)];
    _inputs.add(s.input);
    _docs.add(doc);
    _edit(() {
      _pages.insertAll(at, added);
      _selected
        ..clear()
        ..addAll(added.map((e) => e.key));
    });
  }

  Future<void> _crop() async {
    final idx = _selectedIdx;
    if (idx.isEmpty) return;
    final first = _pages[idx.first];
    if (first.isBlank) return;
    // Rendered with its own rotation; the editor adds ours.
    final path = await _renderPage(first, 1400, 'crop');
    if (path == null || !mounted) return;
    final rect = await pickCropRect(context, path, quarterTurns: first.quarterTurns, initial: first.crop);
    try {
      await File(path).delete();
    } catch (_) {}
    if (rect == null) return;
    final full = rect.left <= 0.001 && rect.top <= 0.001 && rect.right >= 0.999 && rect.bottom >= 0.999;
    final targets = idx.toSet();
    _edit(() {
      _pages = [
        for (var i = 0; i < _pages.length; i++)
          targets.contains(i) && !_pages[i].isBlank
              ? (full ? _pages[i].copyWith(clearCrop: true) : _pages[i].copyWith(crop: rect))
              : _pages[i],
      ];
    });
  }

  void _removeCrop() {
    _edit(() {
      _pages = [for (final e in _pages) _selected.contains(e.key) ? e.copyWith(clearCrop: true) : e];
    });
  }

  Future<void> _save() async {
    final pdf = _pdf!;
    final bytes = await runWithProgress(context, () => PdfPageService.compose(_inputs, _pages));
    if (bytes == null || !mounted) return;
    final saved = await saveToolOutput(context, bytes, '${pdf.baseName} (organized).pdf');
    if (saved != null) {
      _undo.clear();
      _redo.clear();
    }
  }

  // ------------------------------------------------------------- drag & drop

  void _startDrag(PageEdit e) {
    setState(() {
      if (_selected.contains(e.key)) {
        _dragging = [for (final i in _selectedIdx) _pages[i].key];
      } else {
        _dragging = [e.key];
      }
    });
  }

  void _endDrag() {
    _autoScroll?.cancel();
    _autoScroll = null;
    _autoScrollSpeed = 0;
    setState(() {
      _dragging = const [];
      _dropIndex = null;
    });
  }

  void _drop(int insertIndex) {
    final moving = _dragging.toSet();
    if (moving.isEmpty) return;
    final block = [
      for (final e in _pages)
        if (moving.contains(e.key)) e,
    ];
    final rest = [
      for (final e in _pages)
        if (!moving.contains(e.key)) e,
    ];
    // Insertion index among the pages that stay.
    var at = 0;
    for (var i = 0; i < insertIndex && i < _pages.length; i++) {
      if (!moving.contains(_pages[i].key)) at++;
    }
    final result = [...rest.take(at), ...block, ...rest.skip(at)];
    if (_same(result, _pages)) return;
    _edit(() => _pages = result);
  }

  static bool _same(List<PageEdit> a, List<PageEdit> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].key != b[i].key) return false;
    }
    return true;
  }

  /// Scrolls the grid while a page is dragged near its top or bottom edge.
  void _onDragUpdate(DragUpdateDetails d) {
    final box = _gridKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final local = box.globalToLocal(d.globalPosition);
    const edge = 72.0;
    double speed = 0;
    if (local.dy < edge) {
      speed = -(edge - local.dy) / edge * 18;
    } else if (local.dy > box.size.height - edge) {
      speed = (local.dy - (box.size.height - edge)) / edge * 18;
    }
    _autoScrollSpeed = speed;
    if (speed == 0) {
      _autoScroll?.cancel();
      _autoScroll = null;
    } else {
      _autoScroll ??= Timer.periodic(const Duration(milliseconds: 16), (_) {
        if (!_scroll.hasClients || _autoScrollSpeed == 0) return;
        final pos = _scroll.position;
        _scroll.jumpTo((pos.pixels + _autoScrollSpeed).clamp(pos.minScrollExtent, pos.maxScrollExtent));
      });
    }
  }

  // ------------------------------------------------------------- build

  Future<bool> _confirmLeave() async {
    if (_undo.isEmpty) return true;
    final l = AppLocalizations.of(context);
    return confirmDialog(context, title: l.unsavedChanges, confirmLabel: l.discard);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final loaded = _docs.isNotEmpty;
    final hasSel = _selected.isNotEmpty;
    return PopScope(
      canPop: _undo.isEmpty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) {
          _undo.clear();
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(hasSel ? l.selectedCount(_selected.length) : l.toolOrganize),
          actions: [
            if (loaded) ...[
              IconButton(
                tooltip: l.actionUndo,
                onPressed: _undo.isEmpty ? null : _undoStep,
                icon: const Icon(Icons.undo),
              ),
              IconButton(
                tooltip: l.actionRedo,
                onPressed: _redo.isEmpty ? null : _redoStep,
                icon: const Icon(Icons.redo),
              ),
              IconButton(
                tooltip: hasSel ? l.clearSelection : l.selectAll,
                icon: Icon(hasSel ? Icons.deselect : Icons.select_all),
                onPressed: () => setState(() {
                  if (hasSel) {
                    _selected.clear();
                  } else {
                    _selected.addAll(_pages.map((e) => e.key));
                  }
                }),
              ),
            ],
            IconButton(tooltip: l.actionPickFile, icon: const Icon(Icons.folder_open), onPressed: _pick),
            if (loaded)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.save_outlined),
                  label: Text(l.actionSave),
                ),
              ),
          ],
        ),
        bottomNavigationBar: loaded ? _actionBar(l, hasSel) : null,
        body: !loaded
            ? Center(
                child: FilledButton.icon(
                  onPressed: _pick,
                  icon: const Icon(Icons.folder_open),
                  label: Text(l.actionPickFile),
                ),
              )
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                    child: Text(
                      hasSel ? l.selectedCount(_selected.length) : l.organizeHint2,
                      textAlign: TextAlign.center,
                      style: hasSel ? Theme.of(context).textTheme.titleMedium : null,
                    ),
                  ),
                  Expanded(child: _grid()),
                ],
              ),
      ),
    );
  }

  Widget _actionBar(AppLocalizations l, bool hasSel) {
    final cropped = _pages.any((e) => _selected.contains(e.key) && e.crop != null);
    final canCrop = _selectedIdx.isNotEmpty && !_pages[_selectedIdx.first].isBlank;
    Widget act(IconData icon, String label, VoidCallback? onTap) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: _BarAction(icon: icon, label: label, onTap: onTap),
    );
    return BottomAppBar(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          act(Icons.rotate_left, l.rotateLeft, () => _rotate(3)),
          act(Icons.rotate_right, l.rotateRight, () => _rotate(1)),
          act(Icons.copy_all_outlined, l.duplicate, hasSel ? _duplicate : null),
          act(Icons.crop, l.cropPage, canCrop ? _crop : null),
          act(Icons.crop_free_outlined, l.perspectivePage, canCrop && _selected.length == 1 ? _perspective : null),
          if (cropped) act(Icons.crop_free, l.removeCrop, _removeCrop),
          act(Icons.note_add_outlined, l.insertBlankPage, _insertBlank),
          act(Icons.post_add, l.addPagesFromFile, _addFromFile),
          act(Icons.delete_outline, l.actionDelete, hasSel ? _delete : null),
        ],
      ),
    );
  }

  Widget _grid() {
    return GridView.builder(
      key: _gridKey,
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 150,
        childAspectRatio: 0.68,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: _pages.length,
      itemBuilder: (context, i) => _tile(i),
    );
  }

  Widget _thumb(PageEdit e, {double? dpi}) {
    final s = _displaySize(e);
    Widget page;
    if (e.isBlank) {
      page = ColoredBox(color: e.blankColor ?? Colors.white);
    } else {
      page = RotatedBox(
        quarterTurns: e.quarterTurns,
        child: rx.PdfPageView(
          key: ValueKey('${e.source}-${e.pageNumber}'),
          document: _docs[e.source],
          pageNumber: e.pageNumber,
          maximumDpi: dpi ?? 72,
        ),
      );
    }
    return Center(
      child: AspectRatio(
        aspectRatio: s.width / s.height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 3, offset: Offset(0, 1))],
            border: e.isBlank ? Border.all(color: const Color(0x22000000)) : null,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              page,
              if (e.crop != null) CustomPaint(painter: _CropShade(e.crop!)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(int i) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final e = _pages[i];
    final selected = _selected.contains(e.key);
    final dragged = _dragging.contains(e.key);

    final tile = Column(
      children: [
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              border: Border.all(color: selected ? cs.primary : Colors.transparent, width: 3),
              borderRadius: BorderRadius.circular(8),
              color: selected ? cs.primaryContainer.withValues(alpha: 0.35) : null,
            ),
            padding: const EdgeInsets.all(4),
            child: Stack(
              children: [
                Positioned.fill(child: _thumb(e)),
                if (selected)
                  PositionedDirectional(top: 2, start: 2, child: Icon(Icons.check_circle, color: cs.primary, size: 22)),
                if (e.isBlank || e.crop != null || e.source > 0)
                  PositionedDirectional(
                    bottom: 2,
                    end: 2,
                    child: Icon(
                      e.isBlank
                          ? Icons.note_outlined
                          : e.crop != null
                          ? Icons.crop
                          : Icons.post_add,
                      size: 16,
                      color: cs.outline,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          e.isBlank ? '${i + 1} · ${l.blankPage}' : '${i + 1}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelMedium,
        ),
      ],
    );

    final count = _dragging.length;
    final feedback = Material(
      color: Colors.transparent,
      child: SizedBox(
        width: 96,
        height: 136,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (count > 1)
              Positioned.fill(
                left: 6,
                top: 6,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: cs.outline),
                  ),
                ),
              ),
            Positioned.fill(right: count > 1 ? 6 : 0, bottom: count > 1 ? 6 : 0, child: _thumb(e)),
            if (count > 1)
              Positioned(
                top: -8,
                right: -8,
                child: CircleAvatar(
                  radius: 14,
                  backgroundColor: cs.primary,
                  child: Text('$count', style: TextStyle(color: cs.onPrimary, fontSize: 12)),
                ),
              ),
          ],
        ),
      ),
    );

    // The two halves of a tile are drop targets for "before" and "after".
    Widget half(int insertIndex) => Expanded(
      child: DragTarget<int>(
        onWillAcceptWithDetails: (_) {
          if (_dropIndex != insertIndex) setState(() => _dropIndex = insertIndex);
          return true;
        },
        onLeave: (_) {
          if (_dropIndex == insertIndex) setState(() => _dropIndex = null);
        },
        onAcceptWithDetails: (_) => _drop(insertIndex),
        builder: (context, cand, rej) => const SizedBox.expand(),
      ),
    );

    final showBefore = _dragging.isNotEmpty && _dropIndex == i;
    final showAfter = _dragging.isNotEmpty && _dropIndex == i + 1 && (i + 1) % _columns(context) == 0;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: LongPressDraggable<int>(
            data: e.key,
            feedback: feedback,
            onDragStarted: () => _startDrag(e),
            onDragUpdate: _onDragUpdate,
            onDragEnd: (_) => _endDrag(),
            onDraggableCanceled: (_, _) => _endDrag(),
            childWhenDragging: Opacity(opacity: 0.3, child: tile),
            child: GestureDetector(
              onTap: () => setState(() => selected ? _selected.remove(e.key) : _selected.add(e.key)),
              child: Opacity(opacity: dragged ? 0.3 : 1, child: tile),
            ),
          ),
        ),
        if (_dragging.isNotEmpty) Positioned.fill(child: Row(children: [half(i), half(i + 1)])),
        if (showBefore) const PositionedDirectional(top: 0, bottom: 18, start: -7, child: _DropBar()),
        if (showAfter) const PositionedDirectional(top: 0, bottom: 18, end: -7, child: _DropBar()),
      ],
    );
  }

  int _columns(BuildContext context) {
    final box = _gridKey.currentContext?.findRenderObject() as RenderBox?;
    final w = (box?.size.width ?? MediaQuery.sizeOf(context).width) - 24;
    // SliverGridDelegateWithMaxCrossAxisExtent: ceil(w / (extent + spacing)).
    return math.max(1, (w / (150 + 10)).ceil());
  }
}

class _DropBar extends StatelessWidget {
  const _DropBar();

  @override
  Widget build(BuildContext context) => Container(
    width: 4,
    decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary, borderRadius: BorderRadius.circular(2)),
  );
}

class _BarAction extends StatelessWidget {
  const _BarAction({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final color = onTap == null ? t.disabledColor : null;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: SizedBox(
        width: 76,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: t.textTheme.labelSmall?.copyWith(color: color, height: 1.1),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dims the part of a thumbnail outside the crop.
class _CropShade extends CustomPainter {
  _CropShade(this.crop);
  final Rect crop;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTRB(
      crop.left * size.width,
      crop.top * size.height,
      crop.right * size.width,
      crop.bottom * size.height,
    );
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRect(r),
      Paint()..color = const Color(0x88000000),
    );
    canvas.drawRect(
      r,
      Paint()
        ..color = const Color(0xFF1E88E5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _CropShade old) => old.crop != crop;
}
