import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show DragStartBehavior, PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../app/settings_controller.dart';
import '../../core/arabic/bidi.dart';
import '../../core/arabic/text_spec.dart';
import '../../core/editor/edit_project_store.dart';
import '../../core/fonts/font_manager.dart';
import '../../core/pdf/flatten_service.dart';
import '../../core/pdf/overlay_items.dart';
import '../../core/pdf/pdf_input.dart';
import '../../core/pdf/pdf_page_service.dart';
import '../../core/pdf/pdf_render_service.dart';
import '../../core/storage/app_paths.dart';
import '../../core/storage/library_repository.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/color_palette.dart';
import '../../shared/dialogs.dart';
import '../../shared/export_options.dart';
import '../../shared/file_actions.dart';
import '../../shared/image_edit/image_edit_screen.dart';
import '../../shared/pdf_access.dart';
import '../signatures/signatures_screen.dart';
import 'blank_canvas_sheet.dart';
import 'editor_controller.dart';
import 'item_style_sheets.dart';
import 'layers_sheet.dart';
import 'overlay_paint.dart';
import 'stamp_sheet.dart';
import '../../core/utils/safe_io.dart';
import '../../shared/error_text.dart';

/// Annotate a PDF: Arabic/English text with custom fonts, highlight,
/// underline, strikethrough, notes, freehand ink and marker, shapes, images
/// and signatures, organised in layers.
///
/// Editing is non-destructive: layers and items are saved automatically as
/// an editable project and the PDF only changes when the user saves
/// (everything visible is then flattened with embedded fonts).
class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.item});
  final LibraryItem item;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  EditorController? _controller;
  EditorController get c => _controller!;
  final _transform = TransformationController();
  final _pageKey = GlobalKey();
  late final EyedropperSource _eyedropper = boundarySource(_pageKey);
  rx.PdfDocument? _doc;
  PdfInput? _input;
  bool _failed = false;
  bool _projectLoaded = false;
  Timer? _autosave;
  int _savedRevision = 0;

  // Gesture state (page points).
  Offset? _dragStart;
  Offset? _dragNow;
  OverlayItem? _moving;
  InkItem? _drawing;
  ShapeItem? _shaping;
  Offset? _eraserAt;

  /// Repaints the stroke being drawn without rebuilding the page.
  final _live = ValueNotifier<int>(0);

  // Pointer state from the raw events (stylus pressure, palm rejection).
  bool _stylus = false;
  double _pressure = 1;
  Offset? _lastPt;
  Duration _eventTime = Duration.zero;
  Duration _lastTime = Duration.zero;
  bool _fingerPan = false;

  // Current page scale and canvas size (set while building).
  double _scale = 1;
  Size _canvasSize = Size.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    final l = AppLocalizations.of(context);
    _controller = EditorController(
      defaultFontId: context.read<SettingsController>().defaultFontId,
      layerName: (n) => '${l.layerDefaultName} $n',
    );
    c.addListener(_onChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  void _onChanged() {
    setState(() {});
    if (_projectLoaded && c.revision != _savedRevision) {
      _autosave?.cancel();
      _autosave = Timer(const Duration(milliseconds: 600), _persist);
    }
  }

  /// Saves the editable project (layers + items) for this file.
  Future<void> _persist() async {
    _autosave?.cancel();
    final ctrl = _controller;
    if (ctrl == null || !_projectLoaded) return;
    _savedRevision = ctrl.revision;
    final project = ctrl.toProject();
    final store = EditProjectStore.instance;
    if (project.isEmpty) {
      await store.delete(widget.item.id);
    } else {
      await store.save(widget.item.id, project);
    }
  }

  Future<void> _open() async {
    final input = await PdfAccess.resolve(context, widget.item.path);
    if (input == null) {
      if (mounted) Navigator.pop(context);
      return;
    }
    try {
      final doc = await PdfRenderService.open(input);
      final old = _doc;
      if (!mounted) return;
      setState(() {
        _doc = doc;
        _input = input;
        c.pageCount = doc.pages.length;
        if (c.page > c.pageCount) c.page = c.pageCount;
      });
      await old?.dispose();
      if (!_projectLoaded) _restoreProject(doc.pages.length);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _restoreProject(int pageCount) {
    final project = EditProjectStore.instance.load(widget.item.id);
    if (project != null && !project.isEmpty) {
      project.items.removeWhere((i) => i.page > pageCount);
      c.loadProject(project);
      if (project.items.isNotEmpty && mounted) showSnack(context, AppLocalizations.of(context).editsRestored);
    }
    _savedRevision = c.revision;
    _projectLoaded = true;
  }

  @override
  void dispose() {
    if (_autosave?.isActive ?? false) _persist();
    _autosave?.cancel();
    c.removeListener(_onChanged);
    c.dispose();
    _live.dispose();
    _transform.dispose();
    _doc?.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------------ save

  Future<void> _save() async {
    final l = AppLocalizations.of(context);
    if (_input == null) return;
    final mode = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.note_add_outlined),
              title: Text(l.saveAsNew),
              subtitle: Text(l.keepEditable),
              onTap: () => Navigator.pop(ctx, 0),
            ),
            ListTile(
              leading: const Icon(Icons.save_outlined),
              title: Text(l.overwrite),
              onTap: () => Navigator.pop(ctx, 1),
            ),
          ],
        ),
      ),
    );
    if (mode == null || !mounted) return;
    if (!await _confirmRedaction()) return;
    if (!mounted) return;
    final repo = context.read<LibraryRepository>();
    final items = c.renderOrder;
    final opacity = {for (final layer in c.layers) layer.id: layer.opacity};
    final blend = {for (final layer in c.layers) layer.id: layer.blend};
    final bytes = await runWithProgress(
      context,
      () => FlattenService.flatten(_input!, items, opacity: opacity, blend: blend),
      message: l.saving,
    );
    if (bytes == null || !mounted) return;
    if (mode == 1) {
      // The edits are now part of the PDF: the project is no longer needed.
      if (!await _writeBack(bytes)) return;
      final baked = c.items.toList();
      c.clear();
      _savedRevision = c.revision;
      await EditProjectStore.instance.delete(widget.item.id);
      await EditProjectStore.deleteImages(baked);
      await repo.contentChanged(widget.item);
      await _open();
      if (mounted) showSnack(context, l.editorSaved);
    } else {
      final base = p.basenameWithoutExtension(widget.item.name);
      final created = await repo.addBytes(bytes, '$base (edited).pdf');
      await _persist();
      if (mounted) FileActions.showResult(context, created);
    }
  }

  /// Redacted pages are rasterized on save/export; say so once per action.
  Future<bool> _confirmRedaction() async {
    if (!c.hasRedactions) return true;
    final l = AppLocalizations.of(context);
    final pages = FlattenService.redactedPages(c.items).toList()..sort();
    return confirmDialog(
      context,
      title: l.redactConfirmTitle,
      body: l.redactConfirmBody('\u2066${pages.join(', ')}\u2069'),
      confirmLabel: l.redactApply,
    );
  }

  /// Export with format / quality / pages options. The edits are
  /// flattened into a temporary copy first; the original is untouched.
  Future<void> _export() async {
    final l = AppLocalizations.of(context);
    final o = await showExportOptionsSheet(context, pageCount: c.pageCount, currentPage: c.page);
    if (o == null || !mounted) return;
    if (!await _confirmRedaction()) return;
    if (!mounted) return;
    var input = _input!;
    final base = p.basenameWithoutExtension(widget.item.name);
    final items = c.renderOrder;
    if (items.isNotEmpty) {
      final bytes = await runWithProgress(
        context,
        () => FlattenService.flatten(
          _input!,
          items,
          opacity: {for (final layer in c.layers) layer.id: layer.opacity},
          blend: {for (final layer in c.layers) layer.id: layer.blend},
        ),
        message: l.processing,
      );
      if (bytes == null || !mounted) return;
      final tmp = File(p.join(AppPaths.instance.work.path, '$base.pdf'));
      await tmp.writeAsBytes(bytes, flush: true);
      input = PdfInput(tmp.path);
    }
    if (!mounted) return;
    await runExport(context, input, o, base, c.pageCount);
  }

  /// Appends blank pages (any size / background) to the PDF itself; the
  /// existing pages are copied unchanged and the edits stay editable.
  Future<void> _addBlankPage() async {
    final l = AppLocalizations.of(context);
    final page = _doc!.pages[c.page - 1];
    final spec = await showBlankCanvasSheet(
      context,
      initial: Size(page.width, page.height),
      actionLabel: l.addBlankPageEnd,
      eyedropper: _eyedropper,
    );
    if (spec == null || !mounted) return;
    final n = c.pageCount;
    final bytes = await runWithProgress(context, () async {
      final blank = File(p.join(AppPaths.instance.work.path, 'blank-${DateTime.now().microsecondsSinceEpoch}.pdf'));
      await blank.writeAsBytes(
        PdfPageService.blankDocument(List.filled(spec.pages, spec.size), background: spec.background),
        flush: true,
      );
      try {
        return await PdfPageService.compose(
          [_input!, PdfInput(blank.path)],
          [for (var i = 1; i <= n; i++) PageEdit(i), for (var j = 1; j <= spec.pages; j++) PageEdit(j, source: 1)],
        );
      } finally {
        await blank.delete();
      }
    });
    if (bytes == null || !mounted) return;
    final repo = context.read<LibraryRepository>();
    if (!await _writeBack(bytes)) return;
    await repo.contentChanged(widget.item);
    await _open();
    if (!mounted) return;
    c.setPage(n + 1);
    showSnack(context, l.pageAdded);
  }

  Future<void> _discardAll() async {
    final l = AppLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      title: l.discardEdits,
      body: l.discardEditsConfirm,
      confirmLabel: l.discard,
    );
    if (!ok) return;
    final items = c.items.toList();
    c.clear();
    _savedRevision = c.revision;
    await EditProjectStore.instance.delete(widget.item.id);
    await EditProjectStore.deleteImages(items);
  }

  // ------------------------------------------------------------- dialogs

  Future<String?> _editTextDialog(String initial, {bool note = false}) {
    final l = AppLocalizations.of(context);
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(note ? l.toolNote : l.editText),
          content: SizedBox(
            width: 420,
            child: TextField(
              controller: controller,
              autofocus: true,
              minLines: 2,
              maxLines: 8,
              textDirection: Bidi.toFlutter(TextDir.auto, controller.text),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(hintText: note ? l.noteHint : l.typeHere),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.actionCancel)),
            FilledButton(onPressed: () => Navigator.pop(ctx, controller.text), child: Text(l.actionDone)),
          ],
        ),
      ),
    );
  }

  static Future<Size?> imageSize(String path) async {
    try {
      final codec = await ui.instantiateImageCodec(await File(path).readAsBytes());
      final frame = await codec.getNextFrame();
      final s = Size(frame.image.width.toDouble(), frame.image.height.toDouble());
      frame.image.dispose();
      return s;
    } catch (_) {
      return null;
    }
  }

  Future<void> _insertImage(Offset at, String path, {required bool signature}) async {
    final size = await imageSize(path);
    if (size == null) return;
    // Picker files live in the cache: keep a copy so the project can reopen.
    if (!signature) path = await EditProjectStore.keepImage(path);
    final page = _doc!.pages[c.page - 1];
    final w = math.min(signature ? 140.0 : 180.0, page.width * 0.8);
    final h = w * size.height / size.width;
    final rect = Rect.fromLTWH(
      (at.dx - w / 2).clamp(0, math.max(0, page.width - w)),
      (at.dy - h / 2).clamp(0, math.max(0, page.height - h)),
      w,
      h,
    );
    c.add(ImageItem(id: c.newId(), page: c.page, rect: rect, imagePath: path, isSignature: signature));
    c.setTool(EditorTool.select);
    c.select(c.items.last.id);
  }

  Future<void> _editImageItem(ImageItem it) async {
    final edited = await editImage(context, it.imagePath);
    if (edited == null || edited == it.imagePath || !mounted) return;
    final kept = await EditProjectStore.keepImage(edited);
    final size = await imageSize(kept);
    if (size == null) return;
    c.update(it, () {
      it.imagePath = kept;
      it.rect = Rect.fromLTWH(it.rect.left, it.rect.top, it.rect.width, it.rect.width * size.height / size.width);
    });
  }

  /// Replaces the picture of an image item, keeping its place and width.
  Future<void> _replaceImageItem(ImageItem it) async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2400, imageQuality: 92);
    if (x == null || !mounted) return;
    final kept = await EditProjectStore.keepImage(x.path);
    final size = await imageSize(kept);
    if (size == null) return;
    c.update(it, () {
      final center = it.rect.center;
      final w = it.rect.width, h = w * size.height / size.width;
      it.imagePath = kept;
      it.rect = Rect.fromCenter(center: center, width: w, height: h);
    });
  }

  /// "Lift" a picture that is part of the PDF page: the area is rendered
  /// into an editable image item, with a cover box (in the page's own
  /// color) hiding the original underneath. Both stay editable.
  Future<void> _liftImage(Rect r) async {
    final l = AppLocalizations.of(context);
    final page = _doc!.pages[c.page - 1];
    final area = r.intersect(Offset.zero & Size(page.width, page.height));
    if (area.isEmpty) return;
    final result = await runWithProgress(context, () async {
      const k = 3.0; // 216 DPI
      final img = await page.render(
        x: (area.left * k).round(),
        y: (area.top * k).round(),
        width: math.max(1, (area.width * k).round()),
        height: math.max(1, (area.height * k).round()),
        fullWidth: page.width * k,
        fullHeight: page.height * k,
        backgroundColor: 0xFFFFFFFF,
      );
      if (img == null) return null;
      // Cover color: the area's corner pixel (BGRA).
      final px = img.pixels;
      final cover = px.length >= 4 ? Color.fromARGB(255, px[2], px[1], px[0]) : const Color(0xFFFFFFFF);
      final ui.Image image = await img.createImage();
      img.dispose();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final path = p.join(AppPaths.instance.assets.path, 'lift-${c.newId()}.png');
      await File(path).writeAsBytes(data!.buffer.asUint8List(), flush: true);
      return (path, cover);
    });
    if (result == null || !mounted) return;
    final (path, cover) = result;
    c.checkpoint();
    c.add(
      ShapeItem(
        id: c.newId(),
        page: c.page,
        shape: ShapeKind.rectangle,
        start: area.topLeft,
        end: area.bottomRight,
        strokeColor: cover,
        fillColor: cover,
        strokeWidth: 0.5,
      ),
      select: false,
    );
    final item = ImageItem(id: c.newId(), page: c.page, rect: area, imagePath: path);
    c.add(item);
    c.imageLift = false;
    c.setTool(EditorTool.select);
    c.select(item.id);
    showSnack(context, l.imageLifted);
  }

  bool _ensureEditableLayer() {
    if (c.activeEditable) return true;
    showSnack(context, AppLocalizations.of(context).layerLocked);
    return false;
  }

  // ------------------------------------------------------------ gestures

  Future<void> _onTap(Offset pt) async {
    final page = _doc!.pages[c.page - 1];
    final creates = switch (c.tool) {
      EditorTool.text || EditorTool.note || EditorTool.image || EditorTool.signature || EditorTool.stamp => true,
      _ => false,
    };
    if (creates && !_ensureEditableLayer()) return;
    switch (c.tool) {
      case EditorTool.select:
        final hit = c.hitTest(pt);
        if (hit != null && hit.id == c.selectedId) {
          if (hit is TextItem) await _editItemText(hit);
          if (hit is NoteItem) await _editNote(hit);
        } else {
          c.select(hit?.id);
        }
      case EditorTool.text:
        final text = await _editTextDialog('');
        if (text == null || text.trim().isEmpty) return;
        final width = math.min(240.0, page.width - 16).clamp(60.0, page.width);
        final item = TextItem(
          id: c.newId(),
          page: c.page,
          position: Offset((pt.dx - width / 2).clamp(0, math.max(0, page.width - width)), pt.dy),
          width: width,
          text: text,
          fontId: c.textFontId,
          fontSize: c.textSize,
          color: c.textColor,
        );
        EditorController.measure(item);
        c.add(item);
        c.setTool(EditorTool.select);
        c.select(item.id);
      case EditorTool.note:
        final text = await _editTextDialog('', note: true);
        if (text == null || text.trim().isEmpty) return;
        c.add(NoteItem(id: c.newId(), page: c.page, position: pt - const Offset(11, 11), text: text));
      case EditorTool.image:
        if (c.imageLift) {
          showSnack(context, AppLocalizations.of(context).imageLiftHint);
          return;
        }
        final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2400, imageQuality: 92);
        if (x != null) await _insertImage(pt, x.path, signature: false);
      case EditorTool.signature:
        final s = await pickSignature(context);
        if (s != null) await _insertImage(pt, s.path, signature: true);
      case EditorTool.stamp:
        await _insertStamp(pt);
      case EditorTool.eraser:
        if (c.eraserMode == EraserMode.partial) {
          c.checkpoint();
          c.erasePartial(pt, c.eraserRadius);
        } else {
          final hit = c.hitTest(pt);
          if (hit != null) c.remove(hit.id);
        }
      case EditorTool.pan:
      case EditorTool.highlight:
      case EditorTool.underline:
      case EditorTool.strike:
      case EditorTool.ink:
      case EditorTool.marker:
      case EditorTool.shape:
      case EditorTool.redact:
        break;
    }
  }

  Future<void> _insertStamp(Offset at) async {
    final choice = await showStampSheet(context, eyedropper: _eyedropper);
    if (choice == null || !mounted) return;
    final (path, size) = await renderStampImage(choice);
    if (!mounted) return;
    final page = _doc!.pages[c.page - 1];
    final w = math.min(size.width, page.width * 0.6);
    final h = w * size.height / size.width;
    final item = ImageItem(
      id: c.newId(),
      page: c.page,
      rect: Rect.fromCenter(center: at, width: w, height: h),
      imagePath: path,
      isStamp: true,
    )..rotation = 352; // A slight tilt, like a rubber stamp.
    c.add(item);
    c.setTool(EditorTool.select);
    c.select(item.id);
  }

  Future<void> _editItemText(TextItem t) async {
    final text = await _editTextDialog(t.text);
    if (text == null) return;
    if (text.trim().isEmpty) {
      c.remove(t.id);
    } else {
      c.update(t, () => t.text = text);
    }
  }

  Future<void> _editNote(NoteItem n) async {
    final text = await _editTextDialog(n.text, note: true);
    if (text == null) return;
    if (text.trim().isEmpty) {
      c.remove(n.id);
    } else {
      c.update(n, () => n.text = text);
    }
  }

  void _onPointer(PointerEvent e) {
    _eventTime = e.timeStamp;
    _stylus = e.kind == PointerDeviceKind.stylus || e.kind == PointerDeviceKind.invertedStylus;
    if (_stylus) {
      final range = e.pressureMax - e.pressureMin;
      _pressure = range > 0 ? ((e.pressure - e.pressureMin) / range).clamp(0.0, 1.0) : 1.0;
    }
  }

  /// Pressure for the next point: the stylus's, or for a finger/mouse a
  /// value from the drawing speed (fast strokes are thinner, like a brush).
  double _nextPressure(Offset pt) {
    if (_stylus) return _pressure;
    final last = _lastPt;
    final ms = (_eventTime - _lastTime).inMicroseconds / 1000;
    _lastPt = pt;
    _lastTime = _eventTime;
    final prev = _drawing?.pressures?.last ?? 0.7;
    if (last == null || ms <= 0) return prev;
    // Speed in points per millisecond: ~0.1 slow writing, ~2 a fast flick.
    final speed = (pt - last).distance / ms;
    final target = (1.1 - speed * 0.45).clamp(0.2, 1.0);
    return prev * 0.75 + target * 0.25;
  }

  /// Pans the zoomed page with a finger (stylus-only mode).
  void _panBy(Offset localDelta) {
    final m = _transform.value.clone();
    final zoom = m.getMaxScaleOnAxis();
    final size = _canvasSize;
    // Keep the canvas covering the viewport (as InteractiveViewer does).
    final x = (m.storage[12] + localDelta.dx * zoom).clamp(math.min(0.0, size.width * (1 - zoom)), 0.0).toDouble();
    final y = (m.storage[13] + localDelta.dy * zoom).clamp(math.min(0.0, size.height * (1 - zoom)), 0.0).toDouble();
    m.setTranslationRaw(x, y, 0);
    _transform.value = m;
    setState(() {});
  }

  void _onPanStart(Offset pt) {
    _fingerPan = c.stylusOnly && c.tool.draws && !_stylus;
    if (_fingerPan) return;
    if (c.tool.draws && !_ensureEditableLayer()) return;
    _lastPt = pt;
    _lastTime = _eventTime;
    switch (c.tool) {
      case EditorTool.select:
        final hit = c.hitTest(pt);
        if (hit != null) {
          c.select(hit.id);
          c.checkpoint();
          _moving = hit;
        } else {
          c.select(null);
        }
      case EditorTool.ink:
        _drawing = InkItem(
          id: c.newId(),
          page: c.page,
          points: [pt],
          color: c.inkColor,
          width: c.inkWidth,
          pressures: c.inkPressure ? [_stylus ? _pressure : 0.7] : null,
        )..opacity = c.inkOpacity;
        c.add(_drawing!, select: false);
      case EditorTool.marker:
        _drawing = InkItem(
          id: c.newId(),
          page: c.page,
          points: [pt],
          color: c.markerColor.withValues(alpha: 1),
          width: c.markerWidth,
          marker: true,
        )..opacity = c.markerOpacity;
        c.add(_drawing!, select: false);
      case EditorTool.shape:
        _shaping = ShapeItem(
          id: c.newId(),
          page: c.page,
          shape: c.shapeKind,
          start: pt,
          end: pt,
          strokeColor: c.shapeStroke,
          fillColor: c.shapeFill,
          strokeWidth: c.shapeWidth,
          dashed: c.shapeDashed,
        );
        c.add(_shaping!, select: false);
      case EditorTool.image:
        if (c.imageLift) {
          _dragStart = pt;
          _dragNow = pt;
          setState(() {});
        }
      case EditorTool.redact:
        _shaping = RedactItem(id: c.newId(), page: c.page, start: pt, end: pt, color: c.redactColor);
        c.add(_shaping!, select: false);
      case EditorTool.highlight:
      case EditorTool.underline:
      case EditorTool.strike:
        _dragStart = pt;
        _dragNow = pt;
        setState(() {});
      case EditorTool.eraser:
        if (c.eraserMode == EraserMode.partial) {
          c.checkpoint();
          _eraserAt = pt;
          c.erasePartial(pt, c.eraserRadius);
        } else {
          final hit = c.hitTest(pt);
          if (hit != null) c.remove(hit.id);
        }
      default:
        break;
    }
  }

  void _onPanUpdate(Offset pt, Offset delta) {
    if (_fingerPan) {
      _panBy(delta * _scale);
      return;
    }
    switch (c.tool) {
      case EditorTool.select:
        if (_moving != null) {
          _moving!.translate(delta);
          c.touch();
        }
      case EditorTool.ink:
      case EditorTool.marker:
        final d = _drawing;
        if (d != null) {
          if ((pt - d.points.last).distance < 0.3) return;
          d.pressures?.add(_nextPressure(pt));
          d.points.add(pt);
          _live.value++;
        }
      case EditorTool.shape:
      case EditorTool.redact:
        if (_shaping != null) {
          _shaping!.end = pt;
          _live.value++;
        }
      case EditorTool.highlight:
      case EditorTool.underline:
      case EditorTool.strike:
      case EditorTool.image:
        if (_dragStart != null) setState(() => _dragNow = pt);
      case EditorTool.eraser:
        if (c.eraserMode == EraserMode.partial) {
          _eraserAt = pt;
          if (!c.erasePartial(pt, c.eraserRadius)) setState(() {});
        } else {
          final hit = c.hitTest(pt);
          if (hit != null) c.remove(hit.id);
        }
      default:
        break;
    }
  }

  /// Whether a highlighter stroke was meant as a straight line.
  static bool _nearlyStraight(InkItem k) {
    final a = k.points.first, b = k.points.last;
    final ab = b - a;
    final len = ab.distance;
    if (len < 24) return false;
    var dev = 0.0;
    for (final p in k.points) {
      final cross = ((p - a).dx * ab.dy - (p - a).dy * ab.dx).abs() / len;
      if (cross > dev) dev = cross;
    }
    return dev < math.max(5.0, k.width * 0.45) || dev / len < 0.05;
  }

  void _onPanEnd() {
    if (_fingerPan) {
      _fingerPan = false;
      return;
    }
    final ink = _drawing;
    if (ink != null) {
      if (ink.marker && c.markerStraighten && _nearlyStraight(ink)) {
        var a = ink.points.first, b = ink.points.last;
        // Almost level: make it exactly horizontal (lines of text).
        if ((b.dy - a.dy).abs() < (b.dx - a.dx).abs() * 0.08) b = Offset(b.dx, a.dy);
        ink.points = [a, b];
      }
      c.touch();
    }
    if (_dragStart != null && _dragNow != null && c.tool == EditorTool.image) {
      final r = Rect.fromPoints(_dragStart!, _dragNow!);
      if (r.width > 6 && r.height > 6) _liftImage(r);
    } else if (_dragStart != null && _dragNow != null) {
      var r = Rect.fromPoints(_dragStart!, _dragNow!);
      if (r.width > 4) {
        if (r.height < 10) r = Rect.fromCenter(center: r.center, width: r.width, height: 14);
        final kind = switch (c.tool) {
          EditorTool.highlight => MarkupKind.highlight,
          EditorTool.underline => MarkupKind.underline,
          _ => MarkupKind.strike,
        };
        final color = kind == MarkupKind.highlight ? c.highlightColor.withValues(alpha: 0.4) : c.lineColor;
        c.add(MarkupItem(id: c.newId(), page: c.page, kind: kind, rect: r, color: color), select: false);
      }
    }
    final shape = _shaping;
    if (shape != null) {
      if ((shape.end - shape.start).distance < 4) {
        // A tap, not a drag: drop the empty shape without an undo step.
        c.undo();
      } else {
        c.select(shape.id);
      }
    }
    _dragStart = _dragNow = null;
    _moving = null;
    _drawing = null;
    _shaping = null;
    _eraserAt = null;
    _lastPt = null;
    setState(() {});
  }

  // --------------------------------------------------------------- build

  void _openLayers() => showLayersSheet(context, c);

  /// Replaces the open PDF with [bytes] without ever truncating it: when the
  /// write fails (e.g. storage full) the original stays intact and the user
  /// is told why.
  Future<bool> _writeBack(List<int> bytes) async {
    try {
      await writeFileAtomic(File(widget.item.path), bytes);
      return true;
    } catch (e) {
      if (mounted) showSnack(context, friendlyErrorMessage(AppLocalizations.of(context), e));
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _persist();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            IconButton(tooltip: l.actionUndo, onPressed: c.canUndo ? c.undo : null, icon: const Icon(Icons.undo)),
            IconButton(tooltip: l.actionRedo, onPressed: c.canRedo ? c.redo : null, icon: const Icon(Icons.redo)),
            IconButton(
              tooltip: l.layers,
              onPressed: _doc == null ? null : _openLayers,
              icon: Badge(
                isLabelVisible: c.layers.length > 1,
                label: Text('${c.layers.length}'),
                child: const Icon(Icons.layers_outlined),
              ),
            ),
            PopupMenuButton<int>(
              tooltip: l.moreActions,
              onSelected: (v) {
                switch (v) {
                  case 0:
                    _discardAll();
                  case 1:
                    _export();
                  case 2:
                    _addBlankPage();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 1,
                  enabled: _doc != null,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.ios_share),
                    title: Text(l.exportOptions),
                  ),
                ),
                PopupMenuItem(
                  value: 2,
                  enabled: _doc != null,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.note_add_outlined),
                    title: Text(l.addBlankPageEnd),
                  ),
                ),
                PopupMenuItem(
                  value: 0,
                  enabled: c.items.isNotEmpty || c.layers.length > 1,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.layers_clear_outlined),
                    title: Text(l.discardEdits),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: FilledButton.icon(
                onPressed: c.items.isEmpty ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: Text(l.actionSave),
              ),
            ),
          ],
        ),
        body: _failed
            ? Center(child: Text(l.errorOpenFile))
            : _doc == null
            ? const Center(child: CircularProgressIndicator())
            : LayoutBuilder(
                builder: (context, cons) {
                  // Side tool rail (start side) on every screen size.
                  return Row(
                    children: [
                      _ToolRail(c: c),
                      const VerticalDivider(width: 1),
                      Expanded(
                        child: Column(
                          children: [
                            _OptionsBar(c: c, eyedropper: _eyedropper),
                            Expanded(child: _buildCanvas()),
                            SafeArea(
                              top: false,
                              child: _PageNav(c: c, onLayers: _openLayers),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }

  Widget _buildCanvas() {
    final page = _doc!.pages[c.page - 1];
    return LayoutBuilder(
      builder: (context, cons) {
        const pad = 12.0;
        final s = math.min((cons.maxWidth - 2 * pad) / page.width, (cons.maxHeight - 2 * pad) / page.height);
        final size = Size(page.width * s, page.height * s);
        final origin = Offset((cons.maxWidth - size.width) / 2, (cons.maxHeight - size.height) / 2);
        final panMode = c.tool == EditorTool.pan;
        _scale = s;
        _canvasSize = cons.biggest;

        return ClipRect(
          child: Stack(
            children: [
              InteractiveViewer(
                transformationController: _transform,
                panEnabled: panMode,
                scaleEnabled: panMode,
                minScale: 1,
                maxScale: 6,
                onInteractionUpdate: (_) => setState(() {}),
                child: SizedBox(
                  width: cons.maxWidth,
                  height: cons.maxHeight,
                  child: Stack(
                    children: [
                      Positioned(
                        left: origin.dx,
                        top: origin.dy,
                        width: size.width,
                        height: size.height,
                        child: _buildPage(page, s, size, panMode),
                      ),
                    ],
                  ),
                ),
              ),
              if (c.selected != null && c.selected!.page == c.page) _buildFloatingToolbar(origin, s, cons),
            ],
          ),
        );
      },
    );
  }

  /// Widget for one item, positioned in the page (scale [s]).
  /// Rotation (around the box center) and blend mode of a box item.
  Widget _styled(OverlayItem i, Widget child) {
    if (i.rotation != 0) child = Transform.rotate(angle: i.rotation * math.pi / 180, child: child);
    if (i.blend != LayerBlend.normal) child = _BlendBox(alpha: 1, mode: i.blend.flutter, child: child);
    return child;
  }

  Widget _itemWidget(OverlayItem i, double s, FontManager fm) {
    switch (i) {
      case TextItem t:
        return Positioned(
          left: t.position.dx * s,
          top: t.position.dy * s,
          width: t.width * s,
          child: _styled(
            t,
            Text(
              t.text,
              // Item opacity is part of the text and shadow colors.
              style: EditorController.textStyleFor(t, fm.byId(t.fontId).family, s),
              textAlign: EditorController.textAlignFor(t),
              textDirection: Bidi.toFlutter(t.direction, t.text),
              textScaler: TextScaler.noScaling,
            ),
          ),
        );
      case ImageItem im:
        return Positioned.fromRect(
          rect: Rect.fromLTWH(im.rect.left * s, im.rect.top * s, im.rect.width * s, im.rect.height * s),
          child: _styled(
            im,
            Image.file(
              File(im.imagePath),
              fit: BoxFit.fill,
              gaplessPlayback: true,
              opacity: im.opacity < 1 ? AlwaysStoppedAnimation(im.opacity) : null,
            ),
          ),
        );
      case NoteItem n:
        return Positioned(
          left: n.position.dx * s,
          top: n.position.dy * s,
          width: NoteItem.iconSize * s,
          height: NoteItem.iconSize * s,
          child: FittedBox(
            child: Icon(Icons.sticky_note_2, color: n.color, shadows: const [Shadow(blurRadius: 2)]),
          ),
        );
      default:
        final live = identical(i, _drawing) || identical(i, _shaping);
        return Positioned.fill(
          child: CustomPaint(painter: _VectorPainter(i, s, repaint: live ? _live : null)),
        );
    }
  }

  Widget _buildPage(rx.PdfPage page, double s, Size size, bool panMode) {
    final items = c.itemsOnPage(c.page);
    final fm = context.watch<FontManager>();
    final selected = c.selected;
    Offset toPt(Offset local) => local / s;

    // One stack per visible layer (bottom to top) so layer opacity applies
    // to the whole layer, and items keep their order inside it.
    final layerStacks = <Widget>[];
    for (final layer in c.layers) {
      if (!layer.visible) continue;
      final own = [
        for (final i in items)
          if (i.layerId == layer.id) _itemWidget(i, s, fm),
      ];
      if (own.isEmpty) continue;
      Widget stack = Stack(clipBehavior: Clip.none, children: own);
      if (layer.opacity < 1 || layer.blend != LayerBlend.normal) {
        // Composited as a group over the page and the layers below.
        stack = _BlendBox(alpha: layer.opacity, mode: layer.blend.flutter, child: stack);
      }
      layerStacks.add(Positioned.fill(child: stack));
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Everything visible on the page; also what the eyedropper samples.
        Positioned.fill(
          child: RepaintBoundary(
            key: _pageKey,
            child: IgnorePointer(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: rx.PdfPageView(
                      key: ValueKey('${_doc.hashCode}-${c.page}'),
                      document: _doc,
                      pageNumber: c.page,
                      maximumDpi: 400,
                    ),
                  ),
                  ...layerStacks,
                ],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _GuidesPainter(
                scale: s,
                selected: selected != null && selected.page == c.page ? selected.bounds : null,
                selectedRotation: selected?.rotation ?? 0,
                rotateKnob: selected != null && selected.rotatable && !panMode,
                dragRect: _dragStart != null && _dragNow != null ? Rect.fromPoints(_dragStart!, _dragNow!) : null,
                dragKind: c.tool,
                highlightColor: c.highlightColor,
                lineColor: c.lineColor,
                eraserAt: _eraserAt,
                eraserRadius: c.eraserRadius,
              ),
            ),
          ),
        ),
        if (!panMode)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              // Strokes start where the finger touched, not after the slop.
              dragStartBehavior: DragStartBehavior.down,
              onTapUp: (d) => _onTap(toPt(d.localPosition)),
              onPanStart: (d) => _onPanStart(toPt(d.localPosition)),
              onPanUpdate: (d) => _onPanUpdate(toPt(d.localPosition), d.delta / s),
              onPanEnd: (_) => _onPanEnd(),
              onPanCancel: _onPanEnd,
              // Inside the detector so pressure is known before its callbacks.
              child: Listener(behavior: HitTestBehavior.opaque, onPointerDown: _onPointer, onPointerMove: _onPointer),
            ),
          ),
        if (!panMode && selected != null && selected.page == c.page) ..._handles(selected, s),
      ],
    );
  }

  /// Distance of the rotation knob above the box, in screen pixels.
  static const _knobGap = 30.0;

  List<Widget> _handles(OverlayItem item, double s) {
    final out = <Widget>[];
    // Positions are drawn rotated; drag deltas are mapped back into the
    // item's unrotated frame, and the opposite corner stays where it is.
    Offset vis(Offset p) => item.rotation == 0 ? p : rotatePoint(p, item.bounds.center, item.rotation);
    Offset local(Offset d) => item.rotation == 0 ? d : rotatePoint(d, Offset.zero, -item.rotation);
    if (item is ShapeItem) {
      out
        ..add(_handle(vis(item.start), s, item, (d) => item.start += local(d), anchor: () => vis(item.end)))
        ..add(_handle(vis(item.end), s, item, (d) => item.end += local(d), anchor: () => vis(item.start)));
    } else if (item is TextItem || item is ImageItem) {
      final b = item.bounds;
      final rtlText = item is TextItem && Bidi.resolve(item.direction, item.text) == TextDir.rtl;
      // Handle on the trailing bottom corner (left for RTL text).
      out.add(
        _handle(vis(rtlText ? b.bottomLeft : b.bottomRight), s, item, (delta) {
          final dx = local(delta).dx;
          if (item is TextItem) {
            if (rtlText) {
              final newWidth = math.max(30.0, item.width - dx);
              item.position = Offset(item.position.dx + (item.width - newWidth), item.position.dy);
              item.width = newWidth;
            } else {
              item.width = math.max(30.0, item.width + dx);
            }
            EditorController.measure(item);
          } else if (item is ImageItem) {
            final aspect = item.rect.height / item.rect.width;
            final w = math.max(20.0, item.rect.width + dx);
            item.rect = Rect.fromLTWH(item.rect.left, item.rect.top, w, w * aspect);
          }
        }, anchor: () => vis(rtlText ? item.bounds.topRight : item.bounds.topLeft)),
      );
    }
    if (item is ImageItem) {
      // Free (non-proportional) resize from the side and bottom edges.
      final b = item.bounds;
      out
        ..add(
          _handle(
            vis(b.centerRight),
            s,
            item,
            (delta) {
              final w = math.max(10.0, item.rect.width + local(delta).dx);
              item.rect = Rect.fromLTWH(item.rect.left, item.rect.top, w, item.rect.height);
            },
            anchor: () => vis(item.bounds.centerLeft),
            icon: Icons.swap_horiz,
          ),
        )
        ..add(
          _handle(
            vis(b.bottomCenter),
            s,
            item,
            (delta) {
              final h = math.max(10.0, item.rect.height + local(delta).dy);
              item.rect = Rect.fromLTWH(item.rect.left, item.rect.top, item.rect.width, h);
            },
            anchor: () => vis(item.bounds.topCenter),
            icon: Icons.swap_vert,
          ),
        );
    }
    if (item.rotatable) out.add(_rotateKnob(item, s));
    return out;
  }

  /// Draggable knob at [at] (page points); [onDrag] receives deltas in
  /// points. [anchor] returns a point (drawn position) that must not move.
  Widget _handle(
    Offset at,
    double s,
    OverlayItem item,
    void Function(Offset delta) onDrag, {
    Offset Function()? anchor,
    IconData? icon,
    void Function(DragUpdateDetails d)? onUpdate,
  }) {
    const r = 16.0;
    return Positioned(
      left: at.dx * s - r,
      top: at.dy * s - r,
      width: r * 2,
      height: r * 2,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) => c.checkpoint(),
        onPanUpdate: (d) {
          if (onUpdate != null) {
            onUpdate(d);
          } else {
            final before = anchor?.call();
            onDrag(d.delta / s);
            if (before != null) {
              final shift = before - anchor!();
              if (shift.distance > 1e-6) item.translate(shift);
            }
          }
          c.touch();
        },
        child: Center(
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: const [BoxShadow(blurRadius: 2, color: Colors.black26)],
            ),
            child: icon == null ? null : Icon(icon, size: 13, color: Colors.white),
          ),
        ),
      ),
    );
  }

  /// Knob above the item: drag around the center to rotate (snaps to 45°).
  Widget _rotateKnob(OverlayItem item, double s) {
    final b = item.bounds;
    final at = rotatePoint(Offset(b.center.dx, b.top - _knobGap / s), b.center, item.rotation);
    return _handle(
      at,
      s,
      item,
      (_) {},
      icon: Icons.rotate_right,
      onUpdate: (d) {
        final box = _pageKey.currentContext?.findRenderObject() as RenderBox?;
        if (box == null) return;
        final v = box.globalToLocal(d.globalPosition) / s - item.bounds.center;
        if (v.distance < 2) return;
        var deg = math.atan2(v.dy, v.dx) * 180 / math.pi + 90;
        final snap = (deg / 45).round() * 45.0;
        if ((deg - snap).abs() < 4) deg = snap;
        item.rotation = deg % 360;
      },
    );
  }

  Widget _buildFloatingToolbar(Offset origin, double s, BoxConstraints cons) {
    final item = c.selected!;
    final b = item.visualBounds;
    final local = Rect.fromLTWH(origin.dx + b.left * s, origin.dy + b.top * s, b.width * s, b.height * s);
    final r = MatrixUtils.transformRect(_transform.value, local);
    const barH = 52.0;
    // Leave room for the rotation knob above the item.
    var top = r.top - barH - 8 - (item.rotatable ? _knobGap + 12 : 0);
    if (top < 4) top = math.min(r.bottom + 8, cons.maxHeight - barH - 4);
    final alignX = ((r.center.dx / cons.maxWidth) * 2 - 1).clamp(-1.0, 1.0);
    return Positioned(
      top: top,
      left: 8,
      right: 8,
      height: barH,
      child: Align(
        alignment: Alignment(alignX, 0),
        child: _FloatingToolbar(
          c: c,
          item: item,
          onEditText: _editItemText,
          onEditNote: _editNote,
          onEditImage: _editImageItem,
          onReplaceImage: _replaceImageItem,
          onAppearance: (it) => showAppearanceSheet(context, c, it),
          onTextStyle: (t) => showTextStyleSheet(context, c, t, eyedropper: _eyedropper),
          eyedropper: _eyedropper,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _VectorPainter extends CustomPainter {
  _VectorPainter(this.item, this.scale, {super.repaint});
  final OverlayItem item;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    paintVectorItemStyled(canvas, item);
    canvas.restore();
  }

  // Items are mutated in place during drags, so always repaint.
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

/// Selection outline, markup drag preview and eraser cursor.
class _GuidesPainter extends CustomPainter {
  _GuidesPainter({
    required this.scale,
    required this.selected,
    required this.selectedRotation,
    required this.rotateKnob,
    required this.dragRect,
    required this.dragKind,
    required this.highlightColor,
    required this.lineColor,
    required this.eraserAt,
    required this.eraserRadius,
  });

  final double scale;
  final Rect? selected;
  final double selectedRotation;
  final bool rotateKnob;
  final Rect? dragRect;
  final EditorTool dragKind;
  final Color highlightColor;
  final Color lineColor;
  final Offset? eraserAt;
  final double eraserRadius;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    if (dragRect != null && dragKind == EditorTool.image) {
      canvas.drawRect(dragRect!, Paint()..color = const Color(0x221E88E5));
      canvas.drawRect(
        dragRect!,
        Paint()
          ..color = const Color(0xFF1E88E5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2 / scale,
      );
    } else if (dragRect != null) {
      final kind = switch (dragKind) {
        EditorTool.highlight => MarkupKind.highlight,
        EditorTool.underline => MarkupKind.underline,
        _ => MarkupKind.strike,
      };
      final r = dragRect!.height < 10
          ? Rect.fromCenter(center: dragRect!.center, width: dragRect!.width, height: 14)
          : dragRect!;
      paintMarkup(canvas, kind, r, kind == MarkupKind.highlight ? highlightColor.withValues(alpha: 0.4) : lineColor);
    }
    final sel = selected;
    if (sel != null) {
      final pen = Paint()
        ..color = const Color(0xFF1E88E5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 / scale;
      canvas.save();
      final c = sel.center;
      canvas
        ..translate(c.dx, c.dy)
        ..rotate(selectedRotation * math.pi / 180)
        ..translate(-c.dx, -c.dy);
      canvas.drawRect(sel.inflate(3), pen);
      if (rotateKnob) {
        canvas.drawLine(Offset(c.dx, sel.top - 3), Offset(c.dx, sel.top - _EditorScreenState._knobGap / scale), pen);
      }
      canvas.restore();
    }
    if (eraserAt != null) {
      canvas.drawCircle(
        eraserAt!,
        eraserRadius,
        Paint()
          ..color = const Color(0x33000000)
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        eraserAt!,
        eraserRadius,
        Paint()
          ..color = const Color(0xFF424242)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1 / scale,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

// ---------------------------------------------------------------------------

/// Floating options shown right above the selected item.
class _FloatingToolbar extends StatelessWidget {
  const _FloatingToolbar({
    required this.c,
    required this.item,
    required this.onEditText,
    required this.onEditNote,
    required this.onEditImage,
    required this.onReplaceImage,
    required this.onAppearance,
    required this.onTextStyle,
    required this.eyedropper,
  });
  final EditorController c;
  final EyedropperSource eyedropper;
  final OverlayItem item;
  final Future<void> Function(TextItem) onEditText;
  final Future<void> Function(NoteItem) onEditNote;
  final Future<void> Function(ImageItem) onEditImage;
  final Future<void> Function(ImageItem) onReplaceImage;
  final Future<void> Function(OverlayItem) onAppearance;
  final Future<void> Function(TextItem) onTextStyle;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final fm = context.watch<FontManager>();
    final children = <Widget>[];
    final it = item;

    switch (it) {
      case TextItem _:
        final font = fm.byId(it.fontId);
        children.addAll([
          PopupMenuButton<String>(
            tooltip: l.font,
            initialValue: it.fontId,
            onSelected: (id) => c.update(it, () => it.fontId = id),
            itemBuilder: (_) => [
              for (final f in fm.all)
                PopupMenuItem(
                  value: f.id,
                  child: Text(f.displayName, style: TextStyle(fontFamily: f.family, fontSize: 18)),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 110),
                    child: Text(
                      font.displayName,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: font.family),
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down),
                ],
              ),
            ),
          ),
          _iconBtn(Icons.remove, l.fontSize, () => c.update(it, () => it.fontSize = math.max(4, it.fontSize - 1))),
          Text(it.fontSize.round().toString(), style: t.textTheme.labelLarge),
          _iconBtn(Icons.add, l.fontSize, () => c.update(it, () => it.fontSize = math.min(200, it.fontSize + 1))),
          _colorBtn(context, it.color, (col) => c.update(it, () => it.color = col)),
          _iconBtn(Icons.format_bold, l.bold, () => c.update(it, () => it.bold = !it.bold), active: it.bold),
          _iconBtn(
            switch (it.align) {
              TextAlignX.start => Icons.format_align_right,
              TextAlignX.center => Icons.format_align_center,
              TextAlignX.end => Icons.format_align_left,
            },
            switch (it.align) {
              TextAlignX.start => l.alignStart,
              TextAlignX.center => l.alignCenter,
              TextAlignX.end => l.alignEnd,
            },
            () => c.update(it, () => it.align = TextAlignX.values[(it.align.index + 1) % 3]),
          ),
          _iconBtn(
            switch (it.direction) {
              TextDir.auto => Icons.swap_horiz,
              TextDir.rtl => Icons.format_textdirection_r_to_l,
              TextDir.ltr => Icons.format_textdirection_l_to_r,
            },
            '${l.textDirection}: ${switch (it.direction) {
              TextDir.auto => l.dirAuto,
              TextDir.rtl => l.dirRtl,
              TextDir.ltr => l.dirLtr,
            }}',
            () => c.update(it, () => it.direction = TextDir.values[(it.direction.index + 1) % 3]),
          ),
          _iconBtn(Icons.text_format, l.textStyle, () => onTextStyle(it)),
          _iconBtn(Icons.edit_outlined, l.editText, () => onEditText(it)),
        ]);
      case MarkupItem _:
        children.add(
          _colorBtn(context, it.color, (col) {
            c.update(it, () => it.color = it.kind == MarkupKind.highlight ? col.withValues(alpha: 0.4) : col);
          }),
        );
      case InkItem _:
        children.addAll([
          _colorBtn(context, it.color, (col) => c.update(it, () => it.color = col), allowAlpha: true),
          _iconBtn(Icons.remove, l.strokeWidth, () => c.update(it, () => it.width = math.max(0.5, it.width - 0.5))),
          Text(it.width.toStringAsFixed(1), style: t.textTheme.labelLarge),
          _iconBtn(Icons.add, l.strokeWidth, () => c.update(it, () => it.width = math.min(40, it.width + 0.5))),
        ]);
      case RedactItem _:
        children.add(_colorBtn(context, it.color, (col) => c.update(it, () => it.color = col)));
      case ShapeItem _:
        children.addAll([
          _colorBtn(context, it.strokeColor, (col) => c.update(it, () => it.strokeColor = col), allowAlpha: true),
          if (!it.isLinear) _fillBtn(context, it),
          _iconBtn(
            Icons.remove,
            l.strokeWidth,
            () => c.update(it, () => it.strokeWidth = math.max(0.5, it.strokeWidth - 0.5)),
          ),
          Text(it.strokeWidth.toStringAsFixed(1), style: t.textTheme.labelLarge),
          _iconBtn(
            Icons.add,
            l.strokeWidth,
            () => c.update(it, () => it.strokeWidth = math.min(30, it.strokeWidth + 0.5)),
          ),
          _iconBtn(Icons.line_style, l.dashed, () => c.update(it, () => it.dashed = !it.dashed), active: it.dashed),
        ]);
      case ImageItem _:
        children.addAll([
          _iconBtn(Icons.crop_rotate, l.editImage, () => onEditImage(it)),
          _iconBtn(Icons.find_replace, l.replaceImage, () => onReplaceImage(it)),
          _iconBtn(Icons.rotate_left, l.rotateLeft, () => c.update(it, () => it.rotation = (it.rotation - 90) % 360)),
          _iconBtn(Icons.rotate_right, l.rotateRight, () => c.update(it, () => it.rotation = (it.rotation + 90) % 360)),
        ]);
      case NoteItem _:
        children.add(_iconBtn(Icons.edit_outlined, l.editText, () => onEditNote(it)));
        children.add(_colorBtn(context, it.color, (col) => c.update(it, () => it.color = col)));
    }

    children.addAll([
      const SizedBox(height: 28, child: VerticalDivider(width: 12)),
      _iconBtn(Icons.tune, l.appearance, () => onAppearance(it)),
      _iconBtn(Icons.copy_all_outlined, l.duplicate, () => c.duplicate(it)),
      _iconBtn(Icons.flip_to_front, l.bringToFront, () => c.reorderItem(it, toFront: true)),
      _iconBtn(Icons.flip_to_back, l.sendToBack, () => c.reorderItem(it, toFront: false)),
      if (c.layers.length > 1)
        PopupMenuButton<String>(
          tooltip: l.moveToLayer,
          icon: const Icon(Icons.move_down),
          onSelected: (id) => c.moveItemToLayer(it, id),
          itemBuilder: (_) => [
            for (final layer in c.layers.reversed)
              PopupMenuItem(value: layer.id, enabled: layer.id != it.layerId && !layer.locked, child: Text(layer.name)),
          ],
        ),
      _iconBtn(Icons.delete_outline, l.actionDelete, () => c.remove(it.id), color: t.colorScheme.error),
    ]);

    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(14),
      color: t.colorScheme.surfaceContainerHigh,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }

  Widget _iconBtn(IconData icon, String tooltip, VoidCallback onTap, {bool active = false, Color? color}) => IconButton(
    tooltip: tooltip,
    isSelected: active,
    visualDensity: VisualDensity.compact,
    icon: Icon(icon, color: color),
    onPressed: onTap,
  );

  Widget _colorBtn(BuildContext context, Color color, ValueChanged<Color> onColor, {bool allowAlpha = false}) =>
      IconButton(
        tooltip: AppLocalizations.of(context).color,
        visualDensity: VisualDensity.compact,
        onPressed: () async {
          final col = await showColorPicker(
            context,
            allowAlpha ? color : color.withValues(alpha: 1),
            allowAlpha: allowAlpha,
            eyedropper: eyedropper,
          );
          if (col != null) onColor(col);
        },
        icon: SwatchDot(color: allowAlpha ? color : color.withValues(alpha: 1), size: 22),
      );

  Widget _fillBtn(BuildContext context, ShapeItem s) {
    final l = AppLocalizations.of(context);
    return PopupMenuButton<int>(
      tooltip: l.fill,
      onSelected: (v) async {
        if (v == 0) {
          c.update(s, () => s.fillColor = null);
          return;
        }
        final col = await showColorPicker(
          context,
          s.fillColor ?? s.strokeColor.withValues(alpha: 0.3),
          allowAlpha: true,
          eyedropper: eyedropper,
        );
        if (col != null) c.update(s, () => s.fillColor = col);
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 1, child: Text(l.chooseColor)),
        PopupMenuItem(value: 0, child: Text(l.noFill)),
      ],
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: s.fillColor == null
            ? const Icon(Icons.format_color_reset_outlined)
            : Icon(Icons.format_color_fill, color: s.fillColor!.withValues(alpha: 1)),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

/// Vertical tool rail on the start side: scrollable, with labels and
/// tooltips, sized for fingers and stylus.
class _ToolRail extends StatelessWidget {
  const _ToolRail({required this.c});
  final EditorController c;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final markup = c.markupTool;
    final tools = [
      (EditorTool.select, Icons.near_me_outlined, l.toolSelect),
      (EditorTool.pan, Icons.pan_tool_outlined, l.toolPan),
      (EditorTool.text, Icons.text_fields, l.toolText),
      (EditorTool.ink, Icons.draw_outlined, l.toolInk),
      (EditorTool.marker, Icons.brush_outlined, l.toolMarker),
      (
        markup,
        switch (markup) {
          EditorTool.underline => Icons.format_underlined,
          EditorTool.strike => Icons.format_strikethrough,
          _ => Icons.highlight,
        },
        l.toolMarkup,
      ),
      (EditorTool.shape, Icons.category_outlined, l.toolShape),
      (EditorTool.image, Icons.image_outlined, l.toolImage),
      (EditorTool.signature, Icons.gesture, l.toolSignature),
      (EditorTool.stamp, Icons.approval_outlined, l.toolStamp),
      (EditorTool.redact, Icons.hide_source_outlined, l.toolRedact),
      (EditorTool.note, Icons.sticky_note_2_outlined, l.toolNote),
      (EditorTool.eraser, Icons.cleaning_services_outlined, l.toolEraser),
    ];
    return SafeArea(
      right: false,
      left: false,
      child: SizedBox(
        width: 68,
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 4),
          children: [
            for (final (tool, icon, label) in tools)
              _RailButton(
                icon: icon,
                label: label,
                selected: tool.isMarkup ? c.tool.isMarkup : c.tool == tool,
                onTap: () => c.setTool(tool),
              ),
          ],
        ),
      ),
    );
  }
}

class _RailButton extends StatelessWidget {
  const _RailButton({required this.icon, required this.label, required this.selected, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: label,
      preferBelow: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Material(
          color: selected ? cs.secondaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                children: [
                  Icon(icon, size: 24, color: selected ? cs.onSecondaryContainer : null),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(fontSize: 10.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Defaults for the active tool (color, size, thickness, font, shape).
class _OptionsBar extends StatelessWidget {
  const _OptionsBar({required this.c, required this.eyedropper});
  final EditorController c;
  final EyedropperSource eyedropper;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    Widget? content;
    switch (c.tool) {
      case EditorTool.text:
        final fm = context.watch<FontManager>();
        content = Row(
          children: [
            DropdownButton<String>(
              value: fm.byId(c.textFontId).id,
              underline: const SizedBox.shrink(),
              items: [
                for (final f in fm.all)
                  DropdownMenuItem(
                    value: f.id,
                    child: Text(f.displayName, style: TextStyle(fontFamily: f.family)),
                  ),
              ],
              onChanged: (v) {
                c.textFontId = v!;
                c.refresh();
              },
            ),
            const SizedBox(width: 8),
            Text('${l.fontSize}: ${c.textSize.round()}'),
            Expanded(
              child: Slider(
                value: c.textSize,
                min: 6,
                max: 72,
                onChanged: (v) {
                  c.textSize = v.roundToDouble();
                  c.refresh();
                },
              ),
            ),
            _swatch(context, c.textColor, (col) => c.textColor = col),
          ],
        );
      case EditorTool.highlight:
      case EditorTool.underline:
      case EditorTool.strike:
        final hl = c.tool == EditorTool.highlight;
        content = Row(
          children: [
            SegmentedButton<EditorTool>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: [
                ButtonSegment(value: EditorTool.highlight, icon: const Icon(Icons.highlight), tooltip: l.toolHighlight),
                ButtonSegment(
                  value: EditorTool.underline,
                  icon: const Icon(Icons.format_underlined),
                  tooltip: l.toolUnderline,
                ),
                ButtonSegment(
                  value: EditorTool.strike,
                  icon: const Icon(Icons.format_strikethrough),
                  tooltip: l.toolStrike,
                ),
              ],
              selected: {c.tool},
              onSelectionChanged: (sel) => c.setTool(sel.first),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: hl
                  ? _palette(c.highlightColor, (col) => c.highlightColor = col)
                  : _palette(c.lineColor, (col) => c.lineColor = col),
            ),
          ],
        );
      case EditorTool.ink:
        content = _scrollRow([
          _swatch(context, c.inkColor, (col) => c.inkColor = col, allowAlpha: true),
          _slider(l.strokeWidth, c.inkWidth, 0.5, 16, (v) => c.inkWidth = v, c.inkWidth.toStringAsFixed(1)),
          _slider(l.opacity, c.inkOpacity, 0.1, 1, (v) => c.inkOpacity = v, '${(c.inkOpacity * 100).round()}%'),
          _toggle(context, Icons.brush, l.brushPressure, c.inkPressure, (v) => c.inkPressure = v),
          _toggle(context, Icons.edit_note, l.stylusOnly, c.stylusOnly, (v) => c.stylusOnly = v),
        ]);
      case EditorTool.marker:
        content = _scrollRow([
          _swatch(context, c.markerColor, (col) => c.markerColor = col.withValues(alpha: 1)),
          _slider(l.strokeWidth, c.markerWidth, 4, 40, (v) => c.markerWidth = v, c.markerWidth.round().toString()),
          _slider(
            l.opacity,
            c.markerOpacity,
            0.15,
            0.9,
            (v) => c.markerOpacity = v,
            '${(c.markerOpacity * 100).round()}%',
          ),
          _toggle(context, Icons.straighten, l.straightenLines, c.markerStraighten, (v) => c.markerStraighten = v),
          _toggle(context, Icons.edit_note, l.stylusOnly, c.stylusOnly, (v) => c.stylusOnly = v),
        ]);
      case EditorTool.image:
        content = SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              SegmentedButton<bool>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: [
                  ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    label: Text(l.imageInsert),
                  ),
                  ButtonSegment(value: true, icon: const Icon(Icons.highlight_alt), label: Text(l.imageLift)),
                ],
                selected: {c.imageLift},
                onSelectionChanged: (v) {
                  c.imageLift = v.first;
                  c.refresh();
                },
              ),
              const SizedBox(width: 10),
              Text(c.imageLift ? l.imageLiftHint : l.imageInsertHint, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        );
      case EditorTool.redact:
        Widget preset(Color col, String label) => ChoiceChip(
          label: Text(label),
          avatar: SwatchDot(color: col, size: 18),
          selected: c.redactColor.toARGB32() == col.toARGB32(),
          onSelected: (_) {
            c.redactColor = col;
            c.refresh();
          },
        );
        content = SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              preset(const Color(0xFF000000), l.colorBlack),
              const SizedBox(width: 6),
              preset(const Color(0xFFFFFFFF), l.colorWhite),
              const SizedBox(width: 6),
              Tooltip(message: l.color, child: _swatch(context, c.redactColor, (col) => c.redactColor = col)),
              const SizedBox(width: 10),
              const Icon(Icons.info_outline, size: 18),
              const SizedBox(width: 4),
              Text(l.redactHint, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        );
      case EditorTool.shape:
        content = SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              SegmentedButton<ShapeKind>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: [
                  ButtonSegment(value: ShapeKind.rectangle, icon: const Icon(Icons.crop_square), tooltip: l.shapeRect),
                  ButtonSegment(
                    value: ShapeKind.ellipse,
                    icon: const Icon(Icons.circle_outlined),
                    tooltip: l.shapeEllipse,
                  ),
                  ButtonSegment(value: ShapeKind.line, icon: const Icon(Icons.horizontal_rule), tooltip: l.shapeLine),
                  ButtonSegment(value: ShapeKind.arrow, icon: const Icon(Icons.arrow_right_alt), tooltip: l.shapeArrow),
                ],
                selected: {c.shapeKind},
                onSelectionChanged: (s) {
                  c.shapeKind = s.first;
                  c.refresh();
                },
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: l.lineColor,
                child: _swatch(context, c.shapeStroke, (col) => c.shapeStroke = col, allowAlpha: true),
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: l.fill,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () async {
                    final col = await showColorPicker(
                      context,
                      c.shapeFill ?? c.shapeStroke.withValues(alpha: 0.3),
                      allowAlpha: true,
                      eyedropper: eyedropper,
                    );
                    if (col != null) {
                      c.shapeFill = col;
                      c.refresh();
                    }
                  },
                  child: c.shapeFill == null
                      ? const Padding(padding: EdgeInsets.all(4), child: Icon(Icons.format_color_fill))
                      : SwatchDot(color: c.shapeFill!, size: 30),
                ),
              ),
              if (c.shapeFill != null)
                IconButton(
                  tooltip: l.noFill,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.format_color_reset_outlined),
                  onPressed: () {
                    c.shapeFill = null;
                    c.refresh();
                  },
                ),
              IconButton(
                tooltip: l.dashed,
                isSelected: c.shapeDashed,
                icon: const Icon(Icons.line_style),
                onPressed: () {
                  c.shapeDashed = !c.shapeDashed;
                  c.refresh();
                },
              ),
              SizedBox(
                width: 150,
                child: Slider(
                  value: c.shapeWidth,
                  min: 0.5,
                  max: 12,
                  label: c.shapeWidth.toStringAsFixed(1),
                  onChanged: (v) {
                    c.shapeWidth = v;
                    c.refresh();
                  },
                ),
              ),
            ],
          ),
        );
      case EditorTool.eraser:
        content = Row(
          children: [
            SegmentedButton<EraserMode>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: [
                ButtonSegment(value: EraserMode.object, label: Text(l.eraserObject)),
                ButtonSegment(value: EraserMode.partial, label: Text(l.eraserPartial)),
              ],
              selected: {c.eraserMode},
              onSelectionChanged: (s) {
                c.eraserMode = s.first;
                c.refresh();
              },
            ),
            if (c.eraserMode == EraserMode.partial) ...[
              const SizedBox(width: 8),
              Text(l.eraserSize),
              Expanded(
                child: Slider(
                  value: c.eraserRadius,
                  min: 2,
                  max: 40,
                  onChanged: (v) {
                    c.eraserRadius = v;
                    c.refresh();
                  },
                ),
              ),
            ],
          ],
        );
      default:
        content = null;
    }
    if (content == null) return const SizedBox.shrink();
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4), child: content),
    );
  }

  /// Options that wrap onto a second line instead of hiding off-screen.
  Widget _scrollRow(List<Widget> children) =>
      Wrap(crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 2, children: children);

  /// Compact labeled slider for the options bar.
  Widget _slider(String label, double value, double min, double max, void Function(double) set, String shown) =>
      Padding(
        padding: const EdgeInsetsDirectional.only(start: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: const TextStyle(fontSize: 12)),
            SizedBox(
              width: 130,
              child: Slider(
                value: value.clamp(min, max),
                min: min,
                max: max,
                label: shown,
                onChanged: (v) {
                  set(v);
                  c.refresh();
                },
              ),
            ),
            SizedBox(width: 36, child: Text('\u2066$shown\u2069', style: const TextStyle(fontSize: 12))),
          ],
        ),
      );

  Widget _toggle(BuildContext context, IconData icon, String label, bool value, void Function(bool) set) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 6),
    child: FilterChip(
      visualDensity: VisualDensity.compact,
      avatar: Icon(icon, size: 18),
      label: Text(label),
      selected: value,
      showCheckmark: false,
      onSelected: (v) {
        set(v);
        c.refresh();
      },
    ),
  );

  Widget _palette(Color selected, void Function(Color) set) => SizedBox(
    height: 40,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Center(
        child: ColorPalette(
          selected: selected,
          eyedropper: eyedropper,
          onSelected: (col) {
            set(col);
            c.refresh();
          },
        ),
      ),
    ),
  );

  Widget _swatch(BuildContext context, Color color, void Function(Color) set, {bool allowAlpha = false}) => InkWell(
    customBorder: const CircleBorder(),
    onTap: () async {
      final col = await showColorPicker(context, color, allowAlpha: allowAlpha, eyedropper: eyedropper);
      if (col != null) {
        set(col);
        c.refresh();
      }
    },
    child: SwatchDot(color: color, size: 30),
  );
}

class _PageNav extends StatelessWidget {
  const _PageNav({required this.c, required this.onLayers});
  final EditorController c;
  final VoidCallback onLayers;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final layer = c.activeLayer;
    return Row(
      children: [
        // The layer button takes the room the page controls leave.
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 8),
              child: Tooltip(
                message: l.activeLayer,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: Icon(
                    layer.locked
                        ? Icons.lock_outline
                        : layer.visible
                        ? Icons.layers_outlined
                        : Icons.visibility_off_outlined,
                    size: 18,
                  ),
                  label: Text(layer.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onPressed: onLayers,
                ),
              ),
            ),
          ),
        ),
        IconButton(onPressed: c.page > 1 ? () => c.setPage(c.page - 1) : null, icon: const Icon(Icons.navigate_before)),
        Text(l.pageOf(c.page, c.pageCount)),
        IconButton(
          onPressed: c.page < c.pageCount ? () => c.setPage(c.page + 1) : null,
          icon: const Icon(Icons.navigate_next),
        ),
      ],
    );
  }
}

/// Paints its child into a layer composited with [alpha] and [mode] (a
/// blend mode applies against what is already painted below: the page and
/// lower layers). Unlike [Opacity] it adds no compositing layer, so the
/// blend reaches the page.
class _BlendBox extends SingleChildRenderObjectWidget {
  const _BlendBox({required this.alpha, required this.mode, super.child});
  final double alpha;
  final BlendMode mode;

  @override
  _RenderBlend createRenderObject(BuildContext context) => _RenderBlend(alpha, mode);

  @override
  void updateRenderObject(BuildContext context, _RenderBlend r) {
    r
      ..alpha = alpha
      ..mode = mode;
  }
}

class _RenderBlend extends RenderProxyBox {
  _RenderBlend(this._alpha, this._mode);
  double _alpha;
  BlendMode _mode;

  set alpha(double v) {
    if (v == _alpha) return;
    _alpha = v;
    markNeedsPaint();
  }

  set mode(BlendMode v) {
    if (v == _mode) return;
    _mode = v;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null || _alpha <= 0) return;
    if (_alpha >= 1 && _mode == BlendMode.srcOver) {
      context.paintChild(child, offset);
      return;
    }
    if (child.needsCompositing) {
      // A child with its own layers cannot share the canvas layer.
      context.pushOpacity(offset, (_alpha * 255).round(), (ctx, o) => ctx.paintChild(child, o));
      return;
    }
    context.canvas.saveLayer(
      null,
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, _alpha.clamp(0.0, 1.0))
        ..blendMode = _mode,
    );
    context.paintChild(child, offset);
    context.canvas.restore();
  }
}
