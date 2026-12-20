import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../app/settings_controller.dart';
import '../../core/arabic/bidi.dart';
import '../../core/arabic/text_spec.dart';
import '../../core/fonts/font_manager.dart';
import '../../core/pdf/overlay_items.dart';
import '../../core/pdf/pdf_input.dart';
import '../../core/pdf/pdf_render_service.dart';
import '../../core/pdf/pdf_stamp_service.dart';
import '../../core/storage/library_repository.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/color_palette.dart';
import '../../shared/dialogs.dart';
import '../../shared/file_actions.dart';
import '../../shared/ink_path.dart';
import '../../shared/pdf_access.dart';
import '../signatures/signatures_screen.dart';
import 'editor_controller.dart';

/// Annotate a PDF: Arabic/English text with custom fonts, highlight,
/// underline, strikethrough, notes, freehand ink, images and signatures.
/// Everything is flattened into the PDF on save with embedded fonts.
class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.item});
  final LibraryItem item;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  late final EditorController c;
  final _transform = TransformationController();
  final _pageKey = GlobalKey();
  late final EyedropperSource _eyedropper = boundarySource(_pageKey);
  rx.PdfDocument? _doc;
  PdfInput? _input;
  bool _failed = false;

  // Gesture state (page points).
  Offset? _dragStart;
  Offset? _dragNow;
  OverlayItem? _moving;
  InkItem? _drawing;

  @override
  void initState() {
    super.initState();
    c = EditorController(defaultFontId: context.read<SettingsController>().defaultFontId);
    c.addListener(_rebuild);
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  void _rebuild() => setState(() {});

  Future<void> _open() async {
    final input = await PdfAccess.resolve(context, widget.item.path);
    if (input == null) {
      if (mounted) Navigator.pop(context);
      return;
    }
    try {
      final doc = await PdfRenderService.open(input);
      final old = _doc;
      setState(() {
        _doc = doc;
        _input = input;
        c.pageCount = doc.pages.length;
        if (c.page > c.pageCount) c.page = c.pageCount;
      });
      await old?.dispose();
    } catch (_) {
      setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    c.removeListener(_rebuild);
    c.dispose();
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
    final repo = context.read<LibraryRepository>();
    final bytes = await runWithProgress(
      context,
      () => PdfStampService.applyOverlays(_input!, c.items),
      message: l.saving,
    );
    if (bytes == null || !mounted) return;
    if (mode == 1) {
      await File(widget.item.path).writeAsBytes(bytes, flush: true);
      c.clear();
      await repo.contentChanged(widget.item);
      await _open();
      if (mounted) showSnack(context, l.editorSaved);
    } else {
      final base = p.basenameWithoutExtension(widget.item.name);
      final created = await repo.addBytes(bytes, '$base (edited).pdf');
      c.clear();
      if (mounted) FileActions.showResult(context, created);
    }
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

  Future<Size?> _imageSize(String path) async {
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
    final size = await _imageSize(path);
    if (size == null) return;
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

  // ------------------------------------------------------------ gestures

  Future<void> _onTap(Offset pt) async {
    final page = _doc!.pages[c.page - 1];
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
        final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2400, imageQuality: 92);
        if (x != null) await _insertImage(pt, x.path, signature: false);
      case EditorTool.signature:
        final s = await pickSignature(context);
        if (s != null) await _insertImage(pt, s.path, signature: true);
      case EditorTool.eraser:
        final hit = c.hitTest(pt);
        if (hit != null) c.remove(hit.id);
      case EditorTool.pan:
      case EditorTool.highlight:
      case EditorTool.underline:
      case EditorTool.strike:
      case EditorTool.ink:
        break;
    }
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

  void _onPanStart(Offset pt) {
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
        _drawing = InkItem(id: c.newId(), page: c.page, points: [pt], color: c.inkColor, width: c.inkWidth);
        c.add(_drawing!, select: false);
      case EditorTool.highlight:
      case EditorTool.underline:
      case EditorTool.strike:
        _dragStart = pt;
        _dragNow = pt;
        setState(() {});
      case EditorTool.eraser:
        final hit = c.hitTest(pt);
        if (hit != null) c.remove(hit.id);
      default:
        break;
    }
  }

  void _onPanUpdate(Offset pt, Offset delta) {
    switch (c.tool) {
      case EditorTool.select:
        if (_moving != null) {
          _moving!.translate(delta);
          c.touch();
        }
      case EditorTool.ink:
        _drawing?.points.add(pt);
        c.touch();
      case EditorTool.highlight:
      case EditorTool.underline:
      case EditorTool.strike:
        setState(() => _dragNow = pt);
      case EditorTool.eraser:
        final hit = c.hitTest(pt);
        if (hit != null) c.remove(hit.id);
      default:
        break;
    }
  }

  void _onPanEnd() {
    if (_dragStart != null && _dragNow != null) {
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
    _dragStart = _dragNow = null;
    _moving = null;
    _drawing = null;
    setState(() {});
  }

  // --------------------------------------------------------------- build

  Future<bool> _confirmLeave() async {
    if (!c.dirty || c.items.isEmpty) return true;
    final l = AppLocalizations.of(context);
    return confirmDialog(context, title: l.unsavedChanges, confirmLabel: l.discard);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return PopScope(
      canPop: !c.dirty || c.items.isEmpty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) {
          c.clear();
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            IconButton(tooltip: l.actionUndo, onPressed: c.canUndo ? c.undo : null, icon: const Icon(Icons.undo)),
            IconButton(tooltip: l.actionRedo, onPressed: c.canRedo ? c.redo : null, icon: const Icon(Icons.redo)),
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
                  final wide = cons.maxWidth >= 720;
                  final canvas = Column(
                    children: [
                      _OptionsBar(c: c, eyedropper: _eyedropper),
                      Expanded(child: _buildCanvas()),
                      _PageNav(c: c),
                    ],
                  );
                  if (wide) {
                    return Row(
                      children: [
                        _ToolStrip(c: c, vertical: true),
                        const VerticalDivider(width: 1),
                        Expanded(child: canvas),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      Expanded(child: canvas),
                      const Divider(height: 1),
                      _ToolStrip(c: c, vertical: false),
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

  Widget _buildPage(rx.PdfPage page, double s, Size size, bool panMode) {
    final items = c.itemsOnPage(c.page);
    final fm = context.watch<FontManager>();
    final selected = c.selected;
    Offset toPt(Offset local) => local / s;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Everything visible on the page; also what the eyedropper samples.
        Positioned.fill(
          child: RepaintBoundary(
            key: _pageKey,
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
                Positioned.fill(
                  child: CustomPaint(
                    painter: _OverlayPainter(
                      items: items,
                      scale: s,
                      selectedId: c.selectedId,
                      dragRect: _dragStart != null && _dragNow != null ? Rect.fromPoints(_dragStart!, _dragNow!) : null,
                      dragKind: c.tool,
                      highlightColor: c.highlightColor,
                      lineColor: c.lineColor,
                    ),
                  ),
                ),
                for (final i in items)
                  if (i is TextItem)
                    Positioned(
                      left: i.position.dx * s,
                      top: i.position.dy * s,
                      width: i.width * s,
                      child: IgnorePointer(
                        child: Text(
                          i.text,
                          style: EditorController.textStyleFor(i, fm.byId(i.fontId).family, s),
                          textAlign: EditorController.textAlignFor(i),
                          textDirection: Bidi.toFlutter(i.direction, i.text),
                          textScaler: TextScaler.noScaling,
                        ),
                      ),
                    )
                  else if (i is ImageItem)
                    Positioned.fromRect(
                      rect: Rect.fromLTWH(i.rect.left * s, i.rect.top * s, i.rect.width * s, i.rect.height * s),
                      child: IgnorePointer(child: Image.file(File(i.imagePath), fit: BoxFit.fill)),
                    )
                  else if (i is NoteItem)
                    Positioned(
                      left: i.position.dx * s,
                      top: i.position.dy * s,
                      width: NoteItem.iconSize * s,
                      height: NoteItem.iconSize * s,
                      child: IgnorePointer(
                        child: FittedBox(
                          child: Icon(Icons.sticky_note_2, color: i.color, shadows: const [Shadow(blurRadius: 2)]),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
        if (!panMode)
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _onTap(toPt(d.localPosition)),
              onPanStart: (d) => _onPanStart(toPt(d.localPosition)),
              onPanUpdate: (d) => _onPanUpdate(toPt(d.localPosition), d.delta / s),
              onPanEnd: (_) => _onPanEnd(),
            ),
          ),
        if (!panMode && selected != null && selected.page == c.page && (selected is TextItem || selected is ImageItem))
          _resizeHandle(selected, s),
      ],
    );
  }

  Widget _resizeHandle(OverlayItem item, double s) {
    final b = item.bounds;
    final rtlText = item is TextItem && Bidi.resolve(item.direction, item.text) == TextDir.rtl;
    // Handle on the trailing bottom corner (left for RTL text).
    final corner = rtlText ? b.bottomLeft : b.bottomRight;
    const r = 14.0;
    return Positioned(
      left: corner.dx * s - r,
      top: corner.dy * s - r,
      width: r * 2,
      height: r * 2,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) => c.checkpoint(),
        onPanUpdate: (d) {
          final dx = d.delta.dx / s;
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
          c.touch();
        },
        child: Center(
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFloatingToolbar(Offset origin, double s, BoxConstraints cons) {
    final item = c.selected!;
    final b = item.bounds;
    final local = Rect.fromLTWH(origin.dx + b.left * s, origin.dy + b.top * s, b.width * s, b.height * s);
    final r = MatrixUtils.transformRect(_transform.value, local);
    const barH = 52.0;
    var top = r.top - barH - 8;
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
          eyedropper: _eyedropper,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _OverlayPainter extends CustomPainter {
  _OverlayPainter({
    required this.items,
    required this.scale,
    required this.selectedId,
    required this.dragRect,
    required this.dragKind,
    required this.highlightColor,
    required this.lineColor,
  });

  final List<OverlayItem> items;
  final double scale;
  final String? selectedId;
  final Rect? dragRect;
  final EditorTool dragKind;
  final Color highlightColor;
  final Color lineColor;

  void _markup(Canvas canvas, MarkupKind kind, Rect r, Color color) {
    switch (kind) {
      case MarkupKind.highlight:
        canvas.drawRect(
          r,
          Paint()
            ..color = color
            ..blendMode = BlendMode.multiply,
        );
      case MarkupKind.underline:
        canvas.drawLine(r.bottomLeft, r.bottomRight, strokePaint(color, math.max(1.0, r.height * 0.08)));
      case MarkupKind.strike:
        canvas.drawLine(
          Offset(r.left, r.center.dy),
          Offset(r.right, r.center.dy),
          strokePaint(color, math.max(1.0, r.height * 0.08)),
        );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(scale);
    for (final i in items) {
      if (i is MarkupItem) _markup(canvas, i.kind, i.rect, i.color);
      if (i is InkItem) canvas.drawPath(smoothPath(i.points), strokePaint(i.color, i.width));
    }
    if (dragRect != null) {
      final kind = switch (dragKind) {
        EditorTool.highlight => MarkupKind.highlight,
        EditorTool.underline => MarkupKind.underline,
        _ => MarkupKind.strike,
      };
      final r = dragRect!.height < 10
          ? Rect.fromCenter(center: dragRect!.center, width: dragRect!.width, height: 14)
          : dragRect!;
      _markup(canvas, kind, r, kind == MarkupKind.highlight ? highlightColor.withValues(alpha: 0.4) : lineColor);
    }
    for (final i in items) {
      if (i.id == selectedId) {
        canvas.drawRect(
          i.bounds.inflate(3),
          Paint()
            ..color = const Color(0xFF1E88E5)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 / scale,
        );
      }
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
    required this.eyedropper,
  });
  final EditorController c;
  final EyedropperSource eyedropper;
  final OverlayItem item;
  final Future<void> Function(TextItem) onEditText;
  final Future<void> Function(NoteItem) onEditNote;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final fm = context.watch<FontManager>();
    final children = <Widget>[];
    final it = item;

    if (it is TextItem) {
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
        _iconBtn(Icons.edit_outlined, l.editText, () => onEditText(it)),
      ]);
    } else if (it is MarkupItem) {
      children.add(
        _colorBtn(context, it.color, (col) {
          c.update(it, () => it.color = it.kind == MarkupKind.highlight ? col.withValues(alpha: 0.4) : col);
        }),
      );
    } else if (it is InkItem) {
      children.add(_colorBtn(context, it.color, (col) => c.update(it, () => it.color = col), allowAlpha: true));
    } else if (it is NoteItem) {
      children.add(_iconBtn(Icons.edit_outlined, l.editText, () => onEditNote(it)));
      children.add(_colorBtn(context, it.color, (col) => c.update(it, () => it.color = col)));
    }
    children.add(_iconBtn(Icons.delete_outline, l.actionDelete, () => c.remove(it.id), color: t.colorScheme.error));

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
}

// ---------------------------------------------------------------------------

class _ToolStrip extends StatelessWidget {
  const _ToolStrip({required this.c, required this.vertical});
  final EditorController c;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tools = [
      (EditorTool.select, Icons.near_me_outlined, l.toolSelect),
      (EditorTool.pan, Icons.pan_tool_outlined, l.toolPan),
      (EditorTool.text, Icons.text_fields, l.toolText),
      (EditorTool.highlight, Icons.highlight, l.toolHighlight),
      (EditorTool.underline, Icons.format_underlined, l.toolUnderline),
      (EditorTool.strike, Icons.format_strikethrough, l.toolStrike),
      (EditorTool.note, Icons.sticky_note_2_outlined, l.toolNote),
      (EditorTool.ink, Icons.draw_outlined, l.toolInk),
      (EditorTool.image, Icons.image_outlined, l.toolImage),
      (EditorTool.signature, Icons.gesture, l.toolSignature),
      (EditorTool.eraser, Icons.cleaning_services_outlined, l.toolEraser),
    ];
    final buttons = [
      for (final (tool, icon, label) in tools)
        Padding(
          padding: const EdgeInsets.all(2),
          child: vertical
              ? IconButton(
                  tooltip: label,
                  isSelected: c.tool == tool,
                  style: IconButton.styleFrom(
                    backgroundColor: c.tool == tool ? Theme.of(context).colorScheme.secondaryContainer : null,
                  ),
                  icon: Icon(icon),
                  onPressed: () => c.setTool(tool),
                )
              : _LabeledTool(icon: icon, label: label, selected: c.tool == tool, onTap: () => c.setTool(tool)),
        ),
    ];
    if (vertical) {
      return SizedBox(
        width: 64,
        child: SingleChildScrollView(child: Column(children: buttons)),
      );
    }
    return SafeArea(
      top: false,
      child: SizedBox(
        height: 64,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          children: buttons,
        ),
      ),
    );
  }
}

class _LabeledTool extends StatelessWidget {
  const _LabeledTool({required this.icon, required this.label, required this.selected, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        width: 68,
        decoration: BoxDecoration(
          color: selected ? cs.secondaryContainer : null,
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 22),
            const SizedBox(height: 2),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}

/// Defaults for the active tool (color, size, thickness, font).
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
                c.touch();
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
                  c.touch();
                },
              ),
            ),
            _swatch(context, c.textColor, (col) => c.textColor = col),
          ],
        );
      case EditorTool.highlight:
        content = _palette(c.highlightColor, (col) => c.highlightColor = col);
      case EditorTool.underline:
      case EditorTool.strike:
        content = _palette(c.lineColor, (col) => c.lineColor = col);
      case EditorTool.ink:
        content = Row(
          children: [
            _swatch(context, c.inkColor, (col) => c.inkColor = col, allowAlpha: true),
            const SizedBox(width: 8),
            Text(l.strokeWidth),
            Expanded(
              child: Slider(
                value: c.inkWidth,
                min: 0.5,
                max: 12,
                onChanged: (v) {
                  c.inkWidth = v;
                  c.touch();
                },
              ),
            ),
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
            c.touch();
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
        c.touch();
      }
    },
    child: SwatchDot(color: color, size: 30),
  );
}

class _PageNav extends StatelessWidget {
  const _PageNav({required this.c});
  final EditorController c;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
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
