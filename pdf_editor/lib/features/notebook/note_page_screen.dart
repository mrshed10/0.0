import 'dart:async';
import 'dart:math' as math;
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:provider/provider.dart';

import '../../core/document/page_size.dart';
import '../../core/fonts/font_manager.dart';
import '../../core/notebook/note_ink.dart';
import '../../core/notebook/note_layout.dart';
import '../../core/notebook/note_pdf.dart';
import '../../core/notebook/note_tags.dart';
import '../../core/notebook/notebook_files.dart';
import '../../core/notebook/notebook_model.dart';
import '../../core/notebook/notebook_repository.dart';
import '../../core/notebook/paper.dart';
import '../../core/pdf/pdf_input.dart';
import '../../core/pdf/pdf_render_service.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/color/color_editor.dart';
import '../../shared/color/eyedropper.dart';
import '../document/doc_preview_screen.dart';
import 'ink_editor.dart';
import 'note_export.dart';
import 'note_ink_layer.dart';
import 'paper_painter.dart';

/// One notebook page: a title, its date and the text, written on the paper
/// as it will print. The text runs on continuously; a dashed rule shows
/// where each new sheet of the PDF begins.
class NotePageScreen extends StatefulWidget {
  const NotePageScreen({super.key, required this.pageId, this.focusParagraph});
  final String pageId;

  /// Opens scrolled to this paragraph, the caret at its start (from the
  /// tasks screen).
  final int? focusParagraph;

  /// Chooses a PDF to insert; a path, or null (tests replace it).
  static Future<String?> Function() pickPdf = () async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['pdf']);
    return files.isEmpty ? null : files.first.path;
  };

  /// Chooses a picture to insert; a path, or null (tests replace it).
  static Future<String?> Function() pickImage = () async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2400, imageQuality: 90);
    return x?.path;
  };

  @override
  State<NotePageScreen> createState() => _NotePageScreenState();
}

class _NotePageScreenState extends State<NotePageScreen> {
  /// What a text field keeps beside its text for the caret
  /// (cursor width + gap): the field is this much wider than the text.
  static const caretMargin = 3.0;

  late NotePage _page;
  late final TextEditingController _title;
  late final _NoteTextController _body;
  final _scroll = ScrollController();

  /// Paragraph the caret is in, for the tag bar.
  int _caretParagraph = 0;
  NotePagination? _layout;
  Timer? _save;
  Timer? _relayout;
  bool _dirty = false;

  late final InkEditor _ink;

  /// Open inserted PDFs, by file name, for drawing their pages.
  final _docs = <String, Future<rx.PdfDocument?>>{};

  /// Captures what the page shows, for the colour editor's eyedropper.
  final _captureKey = GlobalKey();

  /// Kept from the start: [dispose] saves through it.
  late final NotebookRepository _repo;
  String get _family => FontManager.instance.byId(_page.fontId).family;

  @override
  void initState() {
    super.initState();
    _repo = context.read<NotebookRepository>();
    _page = _repo.page(widget.pageId)!;
    _title = TextEditingController(text: _page.title)..addListener(_onTitle);
    _body = _NoteTextController(text: _page.text)
      ..done = _page.doneTodos
      ..addListener(_onBody);
    _ink = InkEditor(
      _page,
      onChanged: () {
        if (mounted) setState(() {});
        _changed();
      },
    );
    _ink.pointsPerPixel = _pointsPerPixel;
    final focus = widget.focusParagraph;
    if (focus != null) WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(focus));
  }

  /// Scrolls to paragraph [i] and puts the caret at its start.
  void _reveal(int i) {
    if (!mounted) return;
    final p = _page.paper;
    final line = _layout?.firstLines[i];
    if (line == null) return;
    // The paper sits 8 px down the scroll view, scaled to the screen.
    final y = 8 + NoteLayout.slotTop(p, NoteLayout.headerLines + line) * _screenScale();
    if (_scroll.hasClients) {
      _scroll.jumpTo((y - 96).clamp(0.0, _scroll.position.maxScrollExtent));
    }
    var start = 0;
    for (var k = 0; k < i; k++) {
      start = _page.text.indexOf('\n', start) + 1;
    }
    _body.selection = TextSelection.collapsed(offset: start);
  }

  final _sheetKey = GlobalKey();

  /// Screen pixels per point of paper.
  double _screenScale() {
    final box = _sheetKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return 1;
    final w = box.localToGlobal(Offset(box.size.width, 0)).dx - box.localToGlobal(Offset.zero).dx;
    return w / box.size.width;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _layout ??= _paginate();
  }

  @override
  void dispose() {
    _save?.cancel();
    _relayout?.cancel();
    final repo = _repo;
    final saved = _dirty ? repo.savePage(_page) : Future<void>.value();
    // With the undo history gone, files nothing uses any more can go.
    unawaited(saved.then((_) => repo.pruneFiles()).catchError((_) => 0));
    _ink.dispose();
    for (final d in _docs.values) {
      d.then((doc) => doc?.dispose()).ignore();
    }
    _title.dispose();
    _body.dispose();
    _scroll.dispose();
    super.dispose();
  }

  NotePagination _paginate() => NoteLayout.paginate(_page, _family, locale: Localizations.maybeLocaleOf(context));

  void _changed() {
    _dirty = true;
    _save?.cancel();
    _save = Timer(const Duration(milliseconds: 600), () {
      _dirty = false;
      _repo.savePage(_page);
    });
  }

  void _onTitle() {
    if (_title.text == _page.title) return;
    setState(() => _page.title = _title.text);
    _changed();
  }

  void _onBody() {
    final sel = _body.selection;
    final caret = NoteTags.paragraphAt(_body.text, sel.isValid ? sel.extentOffset : _body.text.length);
    if (_body.text == _page.text) {
      if (caret != _caretParagraph) setState(() => _caretParagraph = caret);
      return;
    }
    // Tags follow their paragraphs through the edit.
    _page.tags = NoteTags.remap(_page.text, _body.text, _page.tags);
    _body.done = _page.doneTodos;
    _caretParagraph = caret;
    _page.text = _body.text;
    _changed();
    // Re-spreading long text over sheets takes a few milliseconds: not on
    // every keystroke.
    _relayout?.cancel();
    _relayout = Timer(const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _layout = _paginate());
    });
  }

  /// Paragraphs the selection covers (the caret's, without one).
  List<int> _selectedParagraphs() {
    final sel = _body.selection;
    final text = _body.text;
    if (!sel.isValid) return [NoteTags.paragraphAt(text, text.length)];
    return NoteTags.paragraphsIn(text, sel.start, sel.end);
  }

  /// Applies a tag change to the page.
  void _retag(List<NoteTag> Function(List<NoteTag>) fn) {
    setState(() {
      _page.tags = fn(_page.tags);
      _body.done = _page.doneTodos;
    });
    _changed();
  }

  void _toggleDone(int paragraph) {
    final t = NoteTags.at(_page.tags, paragraph);
    if (t == null) return;
    _retag((tags) => NoteTags.setDone(tags, paragraph, !t.done));
  }

  /// Tag icons on the paper: (tag, its icon boxes), in points, slots
  /// counted from the title's.
  List<(NoteTag, List<(Rect, bool)>)> _marks(NotePagination layout) {
    final firsts = layout.firstLines;
    return [
      for (final t in _page.tags)
        if (firsts[t.paragraph] != null)
          (
            // A copy: tags change in place, and the painter compares the
            // marks it drew with the new ones.
            t.copy(),
            TagGlyphs.boxes(_page.paper, t, NoteLayout.headerLines + firsts[t.paragraph]!, layout.baseline, _page.rtl),
          ),
    ];
  }

  /// A tap in the margin ticks the to-do (or resolves the flag) beside it.
  void _onPaperTap(Offset at, List<(NoteTag, List<(Rect, bool)>)> marks) {
    final p = _page.paper;
    final c = NoteLayout.contentRect(p);
    final inMargin = _page.rtl ? at.dx > c.right : at.dx < c.left;
    if (!inMargin) return;
    for (final (t, boxes) in marks) {
      if (boxes.isEmpty) continue;
      // The whole margin beside the line: icons are small on a phone.
      final top = boxes.first.$1.center.dy - p.spacingPt / 2;
      if (at.dy >= top && at.dy < top + p.spacingPt) {
        _toggleDone(t.paragraph);
        return;
      }
    }
  }

  /// Applies a paper or direction change.
  void _update(VoidCallback fn) {
    setState(() {
      fn();
      _layout = _paginate();
    });
    _changed();
  }

  Future<void> _exportDocx() async {
    final l = AppLocalizations.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    _save?.cancel();
    _dirty = false;
    await _repo.savePage(_page);
    if (!mounted) return;
    final page = NotePage.fromMap(_page.toMap());
    await NoteExport.share(context, page.title, () => NoteExport.pageDocx(page, l, locale: locale));
  }

  Future<void> _preview() async {
    final l = AppLocalizations.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    _save?.cancel();
    _dirty = false;
    await _repo.savePage(_page);
    if (!mounted) return;
    final page = NotePage.fromMap(_page.toMap());
    final sheets = NotePdf.sheetCount(page, _paginate());
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DocPreviewScreen.custom(
          title: page.title.trim().isEmpty ? l.untitledPage : page.title,
          id: '${page.id}-${page.updated.millisecondsSinceEpoch}',
          render: () => NotePdf.render(page, locale: locale, images: _readFile, pdfs: _readFile),
          details: l.noteSheets(sheets),
          pageSize: page.paper.size,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final p = _page.paper;
    final layout = _layout!;
    final content = NoteLayout.contentRect(p);
    final dir = _page.rtl ? TextDirection.rtl : TextDirection.ltr;
    final first = NoteLayout.firstSheetLines(p), per = NoteLayout.linesPerSheet(p);
    final total = layout.lines.length;
    // Room for the text plus a few empty lines, for whatever is drawn
    // further down, and never less than a sheet.
    final inkSlots = ((_page.drawing.bottomOf(NoteSurface.text) - content.top) / p.spacingPt).ceil() + 4;
    final slots = math.max(math.max(NoteLayout.headerLines + total + 6, inkSlots), per);
    final breaks = [for (var b = first; NoteLayout.headerLines + b < slots; b += per) NoteLayout.headerLines + b];
    final ink = NoteLayout.textColor(p);
    final k = NoteLayout.layoutScale(p);
    final titleStyle = NoteLayout.textStyle(p, _family, NoteLayout.titleSize(p), ink, bold: true);
    final bodyStyle = NoteLayout.bodyStyle(p, _family);
    final height = content.top + slots * p.spacingPt + NoteLayout.bottomMargin;

    final marks = _marks(layout);
    final textSheet = SizedBox(
      key: const ValueKey('note-paper-sheet'),
      width: p.size.width,
      height: height,
      child: GestureDetector(
        key: _sheetKey,
        behavior: HitTestBehavior.translucent,
        onTapUp: (d) => _onPaperTap(d.localPosition, marks),
        child: CustomPaint(
          foregroundPainter: TagMarksPainter(marks),
          painter: NotePaperPainter(
            paper: p,
            rtl: _page.rtl,
            baseline: layout.baseline,
            breaks: breaks,
            labels: [for (var i = 0; i < breaks.length; i++) l.noteSheetN(i + 2)],
            labelStyle: TextStyle(fontSize: 7, color: ink.withValues(alpha: 0.55)),
          ),
          child: Stack(
            children: [
              // Highlighter ink: over the paper, under the text.
              Positioned.fill(
                child: InkStrokesLayer(editor: _ink, surface: NoteSurface.text, highlighters: true),
              ),
              Padding(
                padding: EdgeInsets.only(
                  top: content.top,
                  left: content.left,
                  right: p.size.width - content.right - caretMargin / k,
                ),
                child: Directionality(
                  textDirection: dir,
                  // Each text is laid out in layout units and scaled back to points
                  // (see NoteLayout.layoutScale); the caret's margin stays outside
                  // the writing area at any scale.
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _InLayoutUnits(
                        scale: k,
                        child: SizedBox(
                          height: p.spacingPt * k,
                          child: TextField(
                            key: const ValueKey('note-title'),
                            controller: _title,
                            textDirection: dir,
                            cursorWidth: 2,
                            style: titleStyle,
                            strutStyle: NoteLayout.strut(p, _family, NoteLayout.titleSize(p)),
                            decoration: InputDecoration.collapsed(
                              hintText: l.noteTitleHint,
                              hintStyle: titleStyle.copyWith(color: ink.withValues(alpha: 0.35)),
                            ),
                          ),
                        ),
                      ),
                      _InLayoutUnits(
                        scale: k,
                        child: SizedBox(
                          height: p.spacingPt * k,
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(end: caretMargin),
                            child: Text(
                              NotePdf.dateLabel(_page),
                              style: NoteLayout.textStyle(
                                p,
                                _family,
                                NoteLayout.dateSize(p),
                                ink.withValues(alpha: 0.6),
                              ),
                              strutStyle: NoteLayout.strut(p, _family, NoteLayout.dateSize(p)),
                            ),
                          ),
                        ),
                      ),
                      _InLayoutUnits(
                        scale: k,
                        child: TextField(
                          key: const ValueKey('note-body'),
                          controller: _body,
                          textDirection: dir,
                          cursorWidth: 2,
                          maxLines: null,
                          minLines: first,
                          keyboardType: TextInputType.multiline,
                          style: bodyStyle,
                          strutStyle: NoteLayout.bodyStrut(p, _family),
                          decoration: InputDecoration.collapsed(
                            hintText: l.noteBodyHint,
                            hintStyle: bodyStyle.copyWith(color: ink.withValues(alpha: 0.35)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final paper = SizedBox(width: p.size.width, height: height, child: _surfaceStack(NoteSurface.text, textSheet));
    final sheetCount = NotePdf.sheetCount(_page, layout);

    return Scaffold(
      backgroundColor: t.colorScheme.surfaceContainerHighest,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _page.title.trim().isEmpty ? l.untitledPage : _page.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(l.noteSheets(sheetCount), key: const ValueKey('note-sheet-count'), style: t.textTheme.bodySmall),
          ],
        ),
        actions: [
          IconButton(
            key: const ValueKey('note-paper'),
            tooltip: l.pageTabPaper,
            icon: const Icon(Icons.grid_on_outlined),
            onPressed: () => _paperSheet(context),
          ),
          IconButton(
            key: const ValueKey('note-docx'),
            tooltip: l.exportWordDocx,
            icon: const Icon(Icons.description_outlined),
            onPressed: _exportDocx,
          ),
          IconButton(
            key: const ValueKey('note-pdf'),
            tooltip: l.exportPdf,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: _preview,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: RepaintBoundary(
              key: _captureKey,
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
                child: ListView(
                  key: const ValueKey('note-scroll'),
                  controller: _scroll,
                  // While drawing, one finger draws and two scroll (see
                  // InkInputLayer).
                  physics: _ink.tool == NoteTool.type ? null : const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  children: [
                    // The paper is laid out in points and scaled to the
                    // screen's width, so lines break exactly where they will
                    // in the PDF.
                    FittedBox(
                      fit: BoxFit.fitWidth,
                      child: Material(elevation: 2, color: p.pageColor, child: paper),
                    ),
                    for (final a in _page.drawing.attachments) ...[
                      _attachmentHeader(a, l),
                      for (var i = 0; i < a.pages.length; i++) _pdfSheet(a, i, l),
                    ],
                  ],
                ),
              ),
            ),
          ),
          // Above the keyboard; counts as part of the text field, so using
          // it keeps the selection it acts on.
          TextFieldTapRegion(
            child: Material(
              color: t.colorScheme.surface,
              elevation: 3,
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _toolBar(l),
                    const Divider(height: 1),
                    // Follows the selection, which changes without a rebuild
                    // of the page.
                    ListenableBuilder(
                      listenable: _ink,
                      builder: (context, _) => switch (_ink.tool) {
                        NoteTool.type => _tagBar(l),
                        NoteTool.lasso when _ink.selected.isNotEmpty => _selectionBar(l),
                        _ => _optionsBar(l),
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tagBar(AppLocalizations l) {
    final t = Theme.of(context);
    final current = NoteTags.at(_page.tags, _caretParagraph);
    Widget button(String key, IconData icon, Color color, String tip, bool on, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: IconButton(
        key: ValueKey(key),
        tooltip: tip,
        isSelected: on,
        style: IconButton.styleFrom(backgroundColor: on ? color.withValues(alpha: 0.16) : null),
        icon: Icon(icon, color: color),
        onPressed: onTap,
      ),
    );
    return _row([
      button(
        'tag-todo',
        Icons.check_box_outlined,
        TagGlyphs.todoColor,
        l.tagTodo,
        current?.todo ?? false,
        () => _retag((tags) => NoteTags.toggleTodo(tags, _selectedParagraphs())),
      ),
      for (final (f, icon, label) in [
        (NoteFlag.important, Icons.star_rounded, l.tagImportant),
        (NoteFlag.question, Icons.help_rounded, l.tagQuestion),
        (NoteFlag.later, Icons.schedule_rounded, l.tagLater),
      ])
        button(
          'tag-${f.name}',
          icon,
          TagGlyphs.flagColor(f),
          label,
          current?.flag == f,
          () => _retag((tags) => NoteTags.toggleFlag(tags, _selectedParagraphs(), f)),
        ),
      button(
        'tag-clear',
        Icons.label_off_outlined,
        t.colorScheme.onSurfaceVariant,
        l.tagClear,
        false,
        () => _retag((tags) => NoteTags.clear(tags, _selectedParagraphs())),
      ),
      const VerticalDivider(indent: 10, endIndent: 10),
      button(
        'tag-done',
        Icons.task_alt,
        TagGlyphs.doneColor,
        l.tasksMarkDone,
        current?.done ?? false,
        current == null ? () {} : () => _toggleDone(_caretParagraph),
      ),
    ]);
  }

  // ---- Drawing ----------------------------------------------------------

  final _surfaceKeys = <String, GlobalKey>{};

  /// [base] with what is placed and drawn on [surface] over it, and, while
  /// a drawing tool is on, the layer that takes the fingers.
  Widget _surfaceStack(String surface, Widget base) => Stack(
    key: _surfaceKeys.putIfAbsent(surface, GlobalKey.new),
    children: [
      Positioned.fill(child: base),
      Positioned.fill(
        child: InkBoxesLayer(
          editor: _ink,
          surface: surface,
          paper: _page.paper,
          family: _family,
          rtl: _page.rtl,
          file: _fileOf,
        ),
      ),
      Positioned.fill(
        child: InkStrokesLayer(editor: _ink, surface: surface, highlighters: false),
      ),
      Positioned.fill(
        child: InkSelectionLayer(editor: _ink, surface: surface, color: Theme.of(context).colorScheme.primary),
      ),
      if (_ink.tool != NoteTool.type)
        Positioned.fill(
          child: InkInputLayer(
            key: ValueKey('ink-input-$surface'),
            editor: _ink,
            surface: surface,
            onScroll: _scrollBy,
          ),
        ),
    ],
  );

  /// Points of [surface] per logical pixel: each sheet fills the width.
  double _pointsPerPixel(String surface) {
    final view = _captureKey.currentContext?.findRenderObject() as RenderBox?;
    final width = view != null && view.hasSize ? view.size.width : 0.0;
    return width > 0 ? _surfaceWidth(surface) / width : 1;
  }

  void _scrollBy(double dy) {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    _scroll.jumpTo((pos.pixels + dy).clamp(pos.minScrollExtent, pos.maxScrollExtent));
  }

  static File? _fileOf(String name) {
    try {
      return NotebookFiles.file(name);
    } catch (_) {
      // No app folders (tests).
      return null;
    }
  }

  static Uint8List? _readFile(String name) {
    try {
      return _fileOf(name)?.readAsBytesSync();
    } catch (_) {
      return null;
    }
  }

  Widget _attachmentHeader(NoteAttachment a, AppLocalizations l) => Padding(
    key: ValueKey('note-pdf-${a.id}'),
    padding: const EdgeInsetsDirectional.fromSTEB(14, 14, 4, 2),
    child: Row(
      children: [
        const Icon(Icons.picture_as_pdf_outlined, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
        IconButton(
          key: ValueKey('note-pdf-remove-${a.id}'),
          tooltip: l.noteRemovePdf,
          icon: const Icon(Icons.delete_outline),
          onPressed: () => _removeAttachment(a),
        ),
      ],
    ),
  );

  Widget _pdfSheet(NoteAttachment a, int i, AppLocalizations l) {
    final size = a.pages[i];
    final surface = NoteSurface.pdf(a.id, i);
    final label = l.notePdfPageN(a.name, i + 1);
    return Padding(
      key: ValueKey('note-pdf-page-${a.id}-$i'),
      padding: const EdgeInsets.only(top: 8),
      child: FittedBox(
        fit: BoxFit.fitWidth,
        child: Material(
          elevation: 2,
          color: Colors.white,
          child: SizedBox(
            width: size.width,
            height: size.height,
            child: Semantics(
              label: label,
              child: _surfaceStack(
                surface,
                Stack(
                  children: [
                    Positioned.fill(
                      child: PdfPageImage(render: () => _renderPdfPage(a, i), size: size, label: label),
                    ),
                    Positioned.fill(
                      child: InkStrokesLayer(editor: _ink, surface: surface, highlighters: true),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<ui.Image?> _renderPdfPage(NoteAttachment a, int i) async {
    final doc = await _docs.putIfAbsent(a.file, () async {
      final f = _fileOf(a.file);
      if (f == null || !f.existsSync()) return null;
      try {
        return await PdfRenderService.open(PdfInput(f.path));
      } catch (_) {
        return null;
      }
    });
    if (doc == null || i >= doc.pages.length) return null;
    final r = await PdfRenderService.renderPage(doc.pages[i], 160, maxPixels: 2400);
    if (r == null) return null;
    try {
      return await r.createImage();
    } finally {
      r.dispose();
    }
  }

  Future<void> _removeAttachment(NoteAttachment a) async {
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.noteRemovePdf),
        content: Text(l.noteRemovePdfConfirm(a.name)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l.actionCancel)),
          FilledButton(
            key: const ValueKey('note-pdf-remove-ok'),
            onPressed: () => Navigator.pop(c, true),
            child: Text(l.actionDelete),
          ),
        ],
      ),
    );
    if (ok == true && mounted) _ink.removeAttachment(a.id);
  }

  /// The surface in the middle of the screen, and the point there.
  (String, Offset) _target() {
    final view = _captureKey.currentContext?.findRenderObject() as RenderBox?;
    if (view != null && view.hasSize) {
      final center = view.localToGlobal(view.size.center(Offset.zero));
      for (final e in _surfaceKeys.entries) {
        final box = e.value.currentContext?.findRenderObject() as RenderBox?;
        if (box == null || !box.attached || !box.hasSize) continue;
        final local = box.globalToLocal(center);
        if ((Offset.zero & box.size).contains(local)) return (e.key, local);
      }
    }
    final c = NoteLayout.contentRect(_page.paper);
    return (NoteSurface.text, Offset(c.center.dx, c.top + 4 * _page.paper.spacingPt));
  }

  /// Width of [surface], points.
  double _surfaceWidth(String surface) {
    final pdf = NoteSurface.parsePdf(surface);
    if (pdf != null) {
      for (final a in _page.drawing.attachments) {
        if (a.id == pdf.$1 && pdf.$2 < a.pages.length) return a.pages[pdf.$2].width;
      }
    }
    return _page.paper.size.width;
  }

  /// A box of [size] centred at [at], kept inside the surface's width.
  Rect _place(String surface, Offset at, Size size) {
    final w = _surfaceWidth(surface);
    final left = (at.dx - size.width / 2).clamp(0.0, math.max(0.0, w - size.width)).toDouble();
    return Rect.fromLTWH(left, math.max(0.0, at.dy - size.height / 2), size.width, size.height);
  }

  void _say(String text) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _insertPdf() async {
    final l = AppLocalizations.of(context);
    final path = await NotePageScreen.pickPdf();
    if (path == null || !mounted) return;
    try {
      final a = await NotebookFiles.importPdf(path, id: _ink.newId());
      if (!mounted) return;
      _ink.addAttachment(a);
      // Show its first page.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final ctx = _surfaceKeys[NoteSurface.pdf(a.id, 0)]?.currentContext;
          if (ctx != null && ctx.mounted) Scrollable.ensureVisible(ctx, alignment: 0.05);
        });
      });
    } catch (_) {
      if (mounted) _say(l.noteInsertPdfFailed);
    }
  }

  Future<void> _insertImage() async {
    final l = AppLocalizations.of(context);
    final path = await NotePageScreen.pickImage();
    if (path == null || !mounted) return;
    try {
      final bytes = await File(path).readAsBytes();
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final desc = await ui.ImageDescriptor.encoded(buffer);
      final px = Size(desc.width.toDouble(), desc.height.toDouble());
      desc.dispose();
      buffer.dispose();
      if (px.isEmpty) throw const FormatException('empty image');
      final name = await NotebookFiles.importFile(path);
      if (!mounted) return;
      final (surface, at) = _target();
      final w = _surfaceWidth(surface) * 0.45;
      _ink.addBox(
        NoteImage(
          id: _ink.newId(),
          surface: surface,
          rect: _place(surface, at, Size(w, w * px.height / px.width)),
          file: name,
        ),
      );
    } catch (_) {
      if (mounted) _say(l.noteInsertFailed);
    }
  }

  Future<void> _insertTable() async {
    final (surface, at) = _target();
    const rows = 3, columns = 3;
    final w = _surfaceWidth(surface) * 0.7;
    final rowHeight = surface == NoteSurface.text ? _page.paper.spacingPt : 22.0;
    final table = NoteTable(
      id: _ink.newId(),
      surface: surface,
      rect: _place(surface, at, Size(w, rows * rowHeight)),
      cells: NoteTable.blank(rows, columns),
    );
    setState(() => _ink.addBox(table));
    await _editTable(table);
  }

  Future<void> _editTable(NoteTable table) async {
    final result = await showDialog<(List<List<String>>, bool)>(
      context: context,
      builder: (_) => _TableEditor(table: table, rtl: _page.rtl),
    );
    if (result == null || !mounted) return;
    final (cells, header) = result;
    _ink.edit((d) {
      for (final b in d.boxes) {
        if (b is! NoteTable || b.id != table.id) continue;
        final rowHeight = b.rect.height / b.rows;
        b.cells = cells;
        b.header = header;
        b.rect = Rect.fromLTWH(b.rect.left, b.rect.top, b.rect.width, rowHeight * b.rows);
      }
    });
  }

  /// A bar of buttons that scrolls sideways on a narrow screen.
  Widget _row(List<Widget> children) => SizedBox(
    height: 52,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Row(children: children),
    ),
  );

  Widget _toolBar(AppLocalizations l) {
    final t = Theme.of(context);
    Widget tool(NoteTool tool, IconData icon, String tip) {
      final on = _ink.tool == tool;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1),
        child: IconButton(
          key: ValueKey('ink-tool-${tool.name}'),
          tooltip: tip,
          isSelected: on,
          visualDensity: VisualDensity.compact,
          style: IconButton.styleFrom(backgroundColor: on ? t.colorScheme.primaryContainer : null),
          icon: Icon(icon, color: on ? t.colorScheme.onPrimaryContainer : null),
          onPressed: () {
            // Drawing needs the whole screen: the keyboard goes.
            if (tool != NoteTool.type) FocusManager.instance.primaryFocus?.unfocus();
            setState(() => _ink.tool = tool);
          },
        ),
      );
    }

    return ListenableBuilder(
      listenable: _ink,
      builder: (context, _) => _row([
        tool(NoteTool.type, Icons.keyboard_outlined, l.noteToolType),
        tool(NoteTool.pen, Icons.gesture, l.noteToolPen),
        tool(NoteTool.highlighter, Icons.border_color_outlined, l.noteToolHighlighter),
        tool(NoteTool.eraser, Icons.cleaning_services_outlined, l.toolEraser),
        tool(NoteTool.lasso, Icons.highlight_alt, l.noteToolLasso),
        const VerticalDivider(indent: 10, endIndent: 10, width: 10),
        IconButton(
          key: const ValueKey('ink-undo'),
          visualDensity: VisualDensity.compact,
          tooltip: l.actionUndo,
          icon: const Icon(Icons.undo),
          onPressed: _ink.history.canUndo ? _ink.undo : null,
        ),
        IconButton(
          key: const ValueKey('ink-redo'),
          visualDensity: VisualDensity.compact,
          tooltip: l.actionRedo,
          icon: const Icon(Icons.redo),
          onPressed: _ink.history.canRedo ? _ink.redo : null,
        ),
        PopupMenuButton<String>(
          key: const ValueKey('note-insert'),
          style: IconButton.styleFrom(visualDensity: VisualDensity.compact),
          tooltip: l.noteInsert,
          icon: const Icon(Icons.add_box_outlined),
          onSelected: (v) => switch (v) {
            'pdf' => _insertPdf(),
            'image' => _insertImage(),
            _ => _insertTable(),
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              key: const ValueKey('insert-pdf'),
              value: 'pdf',
              child: ListTile(leading: const Icon(Icons.picture_as_pdf_outlined), title: Text(l.noteInsertPdf)),
            ),
            PopupMenuItem(
              key: const ValueKey('insert-image'),
              value: 'image',
              child: ListTile(leading: const Icon(Icons.image_outlined), title: Text(l.noteInsertImage)),
            ),
            PopupMenuItem(
              key: const ValueKey('insert-table'),
              value: 'table',
              child: ListTile(leading: const Icon(Icons.table_chart_outlined), title: Text(l.insertTable)),
            ),
          ],
        ),
      ]),
    );
  }

  static const _penColors = [
    Color(0xFF000000),
    Color(0xFF1565C0),
    Color(0xFFD32F2F),
    Color(0xFF2E7D32),
    Color(0xFF6A1B9A),
    Color(0xFFEF6C00),
  ];

  static const _highlighterColors = [
    Color(0xFFFFEB3B),
    Color(0xFF69F0AE),
    Color(0xFFFF80AB),
    Color(0xFF80D8FF),
    Color(0xFFFFAB40),
  ];

  Widget _optionsBar(AppLocalizations l) {
    final t = Theme.of(context);
    final hint = TextStyle(color: t.colorScheme.onSurfaceVariant, fontSize: 12);
    Widget centred(Widget w) => Center(child: w);
    return ListenableBuilder(
      listenable: _ink,
      builder: (context, _) {
        switch (_ink.tool) {
          case NoteTool.pen || NoteTool.highlighter:
            final hl = _ink.tool == NoteTool.highlighter;
            final color = hl ? _ink.highlighterColor : _ink.penColor;
            final width = hl ? _ink.highlighterWidth : _ink.penWidth;
            void setColor(Color c) => setState(() {
              if (hl) {
                _ink.highlighterColor = c;
              } else {
                _ink.penColor = c;
              }
            });
            final widths = hl ? InkEditor.highlighterWidths : InkEditor.penWidths;
            return _row([
              for (final (i, c) in (hl ? _highlighterColors : _penColors).indexed)
                centred(
                  InkWell(
                    key: ValueKey('ink-color-$i'),
                    customBorder: const CircleBorder(),
                    onTap: () => setColor(c),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: SwatchDot(color: c, size: 28, selected: c.toARGB32() == color.toARGB32()),
                    ),
                  ),
                ),
              centred(
                Padding(
                  padding: const EdgeInsets.all(4),
                  child: Tooltip(
                    message: l.customColor,
                    child: InkWell(
                      key: const ValueKey('ink-color-custom'),
                      customBorder: const CircleBorder(),
                      onTap: () async {
                        final c = await showColorEditor(
                          context,
                          initial: color,
                          allowAlpha: !hl,
                          eyedropper: boundarySource(_captureKey),
                        );
                        if (c != null) setColor(c);
                      },
                      child: const CircleAvatar(radius: 14, child: Icon(Icons.colorize, size: 16)),
                    ),
                  ),
                ),
              ),
              const VerticalDivider(indent: 10, endIndent: 10),
              for (final (i, w) in widths.indexed)
                IconButton(
                  key: ValueKey('ink-width-$i'),
                  tooltip: '${l.strokeWidth} ${w.toStringAsFixed(1)}',
                  isSelected: w == width,
                  style: IconButton.styleFrom(backgroundColor: w == width ? t.colorScheme.secondaryContainer : null),
                  onPressed: () => setState(() {
                    if (hl) {
                      _ink.highlighterWidth = w;
                    } else {
                      _ink.penWidth = w;
                    }
                  }),
                  icon: Container(
                    width: 24,
                    height: (hl ? w / 2.2 : w * 2.2).clamp(2.0, 14.0),
                    decoration: BoxDecoration(
                      color: hl ? color.withValues(alpha: NoteStroke.highlighterAlpha + 0.2) : color,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              const VerticalDivider(indent: 10, endIndent: 10),
              centred(Text(l.noteTwoFingers, style: hint)),
            ]);
          case NoteTool.eraser:
            return _row([
              for (final (partial, label, key) in [
                (false, l.eraserObject, 'eraser-whole'),
                (true, l.eraserPartial, 'eraser-partial'),
              ])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: centred(
                    ChoiceChip(
                      key: ValueKey(key),
                      label: Text(label),
                      selected: _ink.partialEraser == partial,
                      onSelected: (_) => setState(() => _ink.partialEraser = partial),
                    ),
                  ),
                ),
              const VerticalDivider(indent: 10, endIndent: 10),
              centred(Text(l.noteTwoFingers, style: hint)),
            ]);
          case NoteTool.lasso || NoteTool.type:
            return _row([
              centred(
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(l.noteLassoHint, style: hint),
                ),
              ),
            ]);
        }
      },
    );
  }

  Widget _selectionBar(AppLocalizations l) => ListenableBuilder(
    listenable: _ink,
    builder: (context, _) {
      final table = _ink.selectedTable;
      return _row([
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(l.noteSelectionCount(_ink.selected.length), key: const ValueKey('sel-count')),
          ),
        ),
        IconButton(
          key: const ValueKey('sel-delete'),
          tooltip: l.actionDelete,
          icon: const Icon(Icons.delete_outline),
          onPressed: _ink.deleteSelection,
        ),
        IconButton(
          key: const ValueKey('sel-duplicate'),
          tooltip: l.duplicate,
          icon: const Icon(Icons.copy_all_outlined),
          onPressed: _ink.duplicateSelection,
        ),
        IconButton(
          key: const ValueKey('sel-rotate'),
          tooltip: l.rotateRight,
          icon: const Icon(Icons.rotate_right),
          onPressed: _ink.rotateSelection,
        ),
        if (table != null)
          IconButton(
            key: const ValueKey('sel-edit-table'),
            tooltip: l.noteEditTable,
            icon: const Icon(Icons.table_chart_outlined),
            onPressed: () => _editTable(table),
          ),
        IconButton(
          key: const ValueKey('sel-clear'),
          tooltip: l.noteClearSelection,
          icon: const Icon(Icons.deselect),
          onPressed: _ink.clearSelection,
        ),
      ]);
    },
  );

  static const _pageColors = [
    Color(0xFFFFFFFF),
    Color(0xFFFFF8E1),
    Color(0xFFFFF9C4),
    Color(0xFFE3F2FD),
    Color(0xFFE8F5E9),
    Color(0xFFFCE4EC),
    Color(0xFFECEFF1),
    Color(0xFF263238),
  ];

  String _spacingName(AppLocalizations l, PaperSpacing s) => switch (s.id) {
    'wide' => l.spacingWide,
    'college' => l.spacingCollege,
    'narrow' => l.spacingNarrow,
    '5mm' => l.spacing5mm,
    _ => l.spacingQuarterIn,
  };

  Future<void> _paperSheet(BuildContext context) async {
    final l = AppLocalizations.of(context);
    var custom = _page.paper.sizeId == PageSizePreset.customId;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          final p = _page.paper;
          void apply(VoidCallback fn) {
            _update(fn);
            set(() {});
          }

          final spacings = PaperSpacing.forStyle(p.style);
          return SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(c).viewInsets.bottom),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.pageSize, style: Theme.of(c).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final id in Paper.sizeIds)
                        ChoiceChip(
                          key: ValueKey('paper-size-$id'),
                          label: Text(PageSizePreset.byId(id)!.label),
                          selected: !custom && p.sizeId == id,
                          onSelected: (_) {
                            custom = false;
                            apply(() => p.setPreset(id));
                          },
                        ),
                      ChoiceChip(
                        key: const ValueKey('paper-size-custom'),
                        label: Text(l.paperCustom),
                        selected: custom,
                        onSelected: (_) => set(() => custom = true),
                      ),
                    ],
                  ),
                  if (custom) ...[
                    const SizedBox(height: 8),
                    _CustomSize(
                      size: p.size,
                      onApply: (w, h, unit) {
                        double clamp(double v) =>
                            unit.fromMm(unit.toMm(v).clamp(PageSizePreset.customMinMm, PageSizePreset.customMaxMm));
                        apply(() => p.setCustom(clamp(w), clamp(h), unit));
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(l.pageOrientation, style: Theme.of(c).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(l.portrait, key: const ValueKey('paper-portrait')),
                        icon: const Icon(Icons.crop_portrait),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text(l.landscape, key: const ValueKey('paper-landscape')),
                        icon: const Icon(Icons.crop_landscape),
                      ),
                    ],
                    selected: {p.landscape},
                    onSelectionChanged: (v) => apply(() => p.landscape = v.first),
                  ),
                  const SizedBox(height: 12),
                  Text(l.paperStyle, style: Theme.of(c).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final (s, label, icon) in [
                        (PaperStyle.ruled, l.paperRuled, Icons.notes),
                        (PaperStyle.grid, l.paperGrid, Icons.grid_4x4),
                        (PaperStyle.dots, l.paperDots, Icons.more_horiz),
                        (PaperStyle.blank, l.paperBlank, Icons.crop_square),
                      ])
                        ChoiceChip(
                          key: ValueKey('paper-style-${s.name}'),
                          avatar: Icon(icon, size: 18),
                          label: Text(label),
                          selected: p.style == s,
                          onSelected: (_) => apply(() {
                            p.style = s;
                            final ok = PaperSpacing.forStyle(s);
                            if (!ok.any((e) => (e.points - p.spacingPt).abs() < 0.01)) p.spacingPt = ok.first.points;
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(l.lineSpacing, style: Theme.of(c).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final s in spacings)
                        ChoiceChip(
                          key: ValueKey('paper-spacing-${s.id}'),
                          label: Text(_spacingName(l, s)),
                          selected: (p.spacingPt - s.points).abs() < 0.01,
                          onSelected: (_) => apply(() => p.spacingPt = s.points),
                        ),
                    ],
                  ),
                  if (p.style == PaperStyle.ruled)
                    SwitchListTile(
                      key: const ValueKey('paper-margin'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(l.marginLine),
                      value: p.marginLine,
                      onChanged: (v) => apply(() => p.marginLine = v),
                    ),
                  const SizedBox(height: 8),
                  Text(l.pageColor, style: Theme.of(c).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (i, col) in _pageColors.indexed)
                        InkWell(
                          key: ValueKey('paper-color-$i'),
                          customBorder: const CircleBorder(),
                          onTap: () => apply(() => p.pageColor = col),
                          child: _Swatch(color: col, selected: p.pageColor.toARGB32() == col.toARGB32()),
                        ),
                      InkWell(
                        key: const ValueKey('paper-color-custom'),
                        customBorder: const CircleBorder(),
                        onTap: () async {
                          final col = await showColorEditor(c, initial: p.pageColor, allowAlpha: false);
                          if (col != null) apply(() => p.pageColor = col);
                        },
                        child: Tooltip(
                          message: l.customColor,
                          child: const CircleAvatar(radius: 16, child: Icon(Icons.colorize, size: 18)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(l.pageDirection, style: Theme.of(c).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(value: true, label: Text(l.deckDirRtl, key: const ValueKey('page-rtl'))),
                      ButtonSegment(value: false, label: Text(l.deckDirLtr, key: const ValueKey('page-ltr'))),
                    ],
                    selected: {_page.rtl},
                    onSelectionChanged: (v) => apply(() => _page.rtl = v.first),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The body's text: finished to-dos grey and struck through. Spans only
/// split at line breaks and change only colour and decoration, so lines
/// break exactly as in the plain text.
class _NoteTextController extends TextEditingController {
  _NoteTextController({super.text});

  Set<int> done = {};

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    if (done.isEmpty || (withComposing && value.isComposingRangeValid)) {
      return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    }
    final parts = text.split('\n');
    final struck = style?.copyWith(
      color: TagGlyphs.doneText,
      decoration: TextDecoration.lineThrough,
      decorationColor: TagGlyphs.doneText,
    );
    return TextSpan(
      style: style,
      children: [
        for (final (i, s) in parts.indexed)
          TextSpan(text: i < parts.length - 1 ? '$s\n' : s, style: done.contains(i) ? struck : null),
      ],
    );
  }
}

/// Lays [child] out [scale] times as wide as the space it is given, then
/// scales it down to fit: text inside is laid out in layout units and shown
/// in points.
class _InLayoutUnits extends StatelessWidget {
  const _InLayoutUnits({required this.scale, required this.child});
  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (scale == 1) return child;
    return LayoutBuilder(
      builder: (context, c) => FittedBox(
        fit: BoxFit.fitWidth,
        alignment: AlignmentDirectional.topStart,
        child: SizedBox(width: c.maxWidth * scale, child: child),
      ),
    );
  }
}

/// Width and height of a custom paper, in a unit of the user's choice.
/// Owns its fields, so they live exactly as long as the sheet shows them.
class _CustomSize extends StatefulWidget {
  const _CustomSize({required this.size, required this.onApply});

  /// The paper's current size, in points.
  final Size size;
  final void Function(double w, double h, PageUnit unit) onApply;

  @override
  State<_CustomSize> createState() => _CustomSizeState();
}

class _CustomSizeState extends State<_CustomSize> {
  var _unit = PageUnit.mm;
  final _w = TextEditingController(), _h = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fill();
  }

  void _fill() {
    _w.text = _unit.format(Paper.ptToMm(widget.size.width));
    _h.text = _unit.format(Paper.ptToMm(widget.size.height));
  }

  @override
  void dispose() {
    _w.dispose();
    _h.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Row(
      children: [
        Expanded(
          child: TextField(
            key: const ValueKey('paper-custom-w'),
            controller: _w,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: l.paperWidth, isDense: true),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            key: const ValueKey('paper-custom-h'),
            controller: _h,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: l.paperHeight, isDense: true),
          ),
        ),
        const SizedBox(width: 8),
        DropdownButton<PageUnit>(
          key: const ValueKey('paper-custom-unit'),
          value: _unit,
          items: [for (final u in PageUnit.values) DropdownMenuItem(value: u, child: Text(u.symbol))],
          onChanged: (u) => setState(() {
            _unit = u!;
            _fill();
          }),
        ),
        IconButton(
          key: const ValueKey('paper-custom-apply'),
          tooltip: l.actionApply,
          icon: const Icon(Icons.check),
          onPressed: () {
            final a = double.tryParse(_w.text.trim()), b = double.tryParse(_h.text.trim());
            if (a != null && b != null && a > 0 && b > 0) widget.onApply(a, b, _unit);
          },
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.selected});
  final Color color;
  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 32,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(
        color: selected ? Theme.of(context).colorScheme.primary : Colors.black26,
        width: selected ? 3 : 1,
      ),
    ),
  );
}

/// Edits a quick table's cells, its size and its header row.
class _TableEditor extends StatefulWidget {
  const _TableEditor({required this.table, required this.rtl});
  final NoteTable table;
  final bool rtl;

  @override
  State<_TableEditor> createState() => _TableEditorState();
}

class _TableEditorState extends State<_TableEditor> {
  late List<List<TextEditingController>> _cells;
  late bool _header;

  static const maxSize = 12;

  @override
  void initState() {
    super.initState();
    _header = widget.table.header;
    _cells = [
      for (final row in widget.table.cells) [for (final c in row) TextEditingController(text: c)],
    ];
  }

  @override
  void dispose() {
    for (final row in _cells) {
      for (final c in row) {
        c.dispose();
      }
    }
    super.dispose();
  }

  int get _rows => _cells.length;
  int get _columns => _cells.first.length;

  void _resize(int rows, int columns) {
    if (rows < 1 || columns < 1 || rows > maxSize || columns > maxSize) return;
    setState(() {
      while (_rows > rows) {
        for (final c in _cells.removeLast()) {
          c.dispose();
        }
      }
      while (_rows < rows) {
        _cells.add([for (var c = 0; c < _columns; c++) TextEditingController()]);
      }
      for (final row in _cells) {
        while (row.length > columns) {
          row.removeLast().dispose();
        }
        while (row.length < columns) {
          row.add(TextEditingController());
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    Widget stepper(String label, String key, int value, void Function(int) set) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label),
        IconButton(
          key: ValueKey('$key-less'),
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: value > 1 ? () => set(value - 1) : null,
        ),
        Text('$value', key: ValueKey('$key-value')),
        IconButton(
          key: ValueKey('$key-more'),
          icon: const Icon(Icons.add_circle_outline),
          onPressed: value < maxSize ? () => set(value + 1) : null,
        ),
      ],
    );
    return AlertDialog(
      title: Text(l.noteEditTable),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                stepper(l.tableRows, 'table-rows', _rows, (v) => _resize(v, _columns)),
                stepper(l.tableColumns, 'table-columns', _columns, (v) => _resize(_rows, v)),
              ],
            ),
            SwitchListTile(
              key: const ValueKey('table-header'),
              contentPadding: EdgeInsets.zero,
              title: Text(l.tableHeaderRow),
              value: _header,
              onChanged: (v) => setState(() => _header = v),
            ),
            Flexible(
              child: SingleChildScrollView(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Directionality(
                    textDirection: widget.rtl ? TextDirection.rtl : TextDirection.ltr,
                    child: Column(
                      children: [
                        for (var r = 0; r < _rows; r++)
                          Row(
                            children: [
                              for (var c = 0; c < _columns; c++)
                                Padding(
                                  padding: const EdgeInsets.all(2),
                                  child: SizedBox(
                                    width: 110,
                                    child: TextField(
                                      key: ValueKey('cell-$r-$c'),
                                      controller: _cells[r][c],
                                      style: TextStyle(fontWeight: _header && r == 0 ? FontWeight.bold : null),
                                      decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.actionCancel)),
        FilledButton(
          key: const ValueKey('table-done'),
          onPressed: () => Navigator.pop(context, (
            [
              for (final row in _cells) [for (final c in row) c.text],
            ],
            _header,
          )),
          child: Text(l.actionDone),
        ),
      ],
    );
  }
}
