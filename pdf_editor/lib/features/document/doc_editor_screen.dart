import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/arabic/bidi.dart';
import '../../core/arabic/text_spec.dart';
import '../../core/document/doc_export.dart';
import '../../core/document/doc_model.dart';
import '../../core/document/doc_render_service.dart';
import '../../core/document/doc_repository.dart';
import '../../core/document/doc_text_tools.dart';
import '../../core/fonts/font_manager.dart';
import '../../core/storage/app_paths.dart';
import '../../core/utils/format.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/color_palette.dart';
import '../../shared/dialogs.dart';
import '../../shared/file_result_sheet.dart';
import '../../shared/image_edit/image_edit_screen.dart';
import '../../shared/reveal_selected.dart';
import '../fonts/fonts_screen.dart';
import '../signatures/signatures_screen.dart';
import 'doc_preview_screen.dart';
import 'page_setup_sheet.dart';
import 'rich_text_controller.dart';
import '../../core/utils/safe_io.dart';

part 'doc_ribbon.dart';
part 'doc_editor_tools.dart';

/// WYSIWYG document editor (a simplified Word): styles, lists, tables,
/// pictures, shapes, text boxes, links, footnotes and a table of contents,
/// with inline Arabic/English styling and a tabbed ribbon (File, Home,
/// Insert, Design, Layout, References, View). The draft is saved
/// automatically; the PDF is produced on export.
class DocEditorScreen extends StatefulWidget {
  const DocEditorScreen({super.key, required this.docId});
  final String docId;

  @override
  State<DocEditorScreen> createState() => _DocEditorScreenState();
}

class _DocEditorScreenState extends State<DocEditorScreen> {
  late final DocRepository _repo = context.read<DocRepository>();
  late RichDoc _doc;
  final _ctrls = <String, RichTextController>{};
  final _focus = <String, FocusNode>{};
  final _paperKey = GlobalKey();
  late final EyedropperSource _eyedropper = boundarySource(_paperKey);
  String? _activeId;
  double _scale = 1;
  double _contentWidth = 300;

  /// Print layout: exact page proportions. Web layout (phones): comfortable
  /// text size, lines reflow to the screen. Read mode: no editing.
  DocView? _view;
  double _zoom = 1;
  bool _grid = false;
  RibbonTab _tab = RibbonTab.home;
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  /// Style picked up by the format painter, waiting to be applied.
  RunStyle? _painter;

  /// Last copy inside the app, so paste keeps the formatting.
  List<TextRun>? _clipRuns;
  String? _clipText;

  // Find & replace.
  bool _finding = false;
  final _findCtrl = TextEditingController();
  final _replaceCtrl = TextEditingController();
  bool _matchCase = false, _wholeWord = false;
  List<_Hit> _hits = const [];
  int _hit = -1;

  /// Heading pages from the last layout (table of contents, navigation).
  Map<String, int> _headingPages = const {};
  final _blockKeys = <String, GlobalKey>{};

  // Table being edited: its cell fields and the focused cell.
  final _cellCtrls = <String, TextEditingController>{};
  final _cellFocus = <String, FocusNode>{};
  (int, int) _cell = (0, 0);

  bool get _readOnly => _view == DocView.read;
  Timer? _saveTimer;

  // Live page count after automatic pagination (null while unknown).
  Timer? _countTimer;
  int? _pages;
  bool _counting = false;
  int _countSeq = 0;

  @override
  void initState() {
    super.initState();
    _doc = _repo.byId(widget.docId)!;
    if (_doc.blocks.isEmpty) _doc.blocks.add(DocBlock(id: _repo.newId()));
    _scheduleCount(immediate: true);
  }

  /// Re-counts the pages shortly after the last edit, on a snapshot of the
  /// document; older answers are ignored.
  void _scheduleCount({bool immediate = false}) {
    _countTimer?.cancel();
    _countTimer = Timer(immediate ? const Duration(milliseconds: 300) : const Duration(milliseconds: 900), () async {
      if (!mounted) return;
      _syncAll();
      final snapshot = RichDoc.fromMap(_doc.toMap());
      final seq = ++_countSeq;
      setState(() => _counting = true);
      DocMeasure? m;
      try {
        m = await DocRenderService.measure(snapshot);
      } catch (_) {
        m = null;
      }
      if (!mounted || seq != _countSeq) return;
      setState(() {
        _counting = false;
        if (m != null) {
          _pages = m.pages;
          _headingPages = m.headingPages;
        }
      });
    });
  }

  @override
  void dispose() {
    _countTimer?.cancel();
    _saveTimer?.cancel();
    _syncAll();
    DocText.pruneNotes(_doc);
    _repo.save(_doc);
    _findCtrl.dispose();
    _replaceCtrl.dispose();
    for (final c in [..._ctrls.values, ..._cellCtrls.values]) {
      c.dispose();
    }
    for (final f in _cellFocus.values) {
      f.dispose();
    }
    for (final f in _focus.values) {
      f.dispose();
    }
    super.dispose();
  }

  // ------------------------------------------------------------- helpers

  DocBlock? get _active => _doc.blocks.where((b) => b.id == _activeId).firstOrNull;
  RichTextController? get _activeCtrl => _activeId == null ? null : _ctrls[_activeId];

  void _syncAll() {
    for (final b in _doc.blocks) {
      final c = _ctrls[b.id];
      if (c != null) b.runs = c.runs;
    }
  }

  void _set(VoidCallback f) => setState(f);

  // Programmatic changes (find highlights, footnote numbers) that must not
  // count as edits of their own.
  int _quietDepth = 0;
  void _quiet(VoidCallback f) {
    _quietDepth++;
    try {
      f();
    } finally {
      _quietDepth--;
    }
  }

  Widget _keyed(DocBlock b, Widget w) => KeyedSubtree(key: _blockKeys.putIfAbsent(b.id, GlobalKey.new), child: w);

  void _preview() {
    _syncAll();
    _repo.save(_doc);
    Navigator.push(context, MaterialPageRoute(builder: (_) => DocPreviewScreen(doc: _doc)));
  }

  void _changed() {
    if (_quietDepth > 0) return;
    _renumberNotes();
    if (_finding) _refreshHits(keepCurrent: true);
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 700), () {
      _syncAll();
      _repo.save(_doc);
    });
    _scheduleCount();
    if (mounted) setState(() {});
  }

  TextDir _dir(DocBlock b) => DocRenderService.resolvedDir(
    DocBlock(id: b.id, dir: b.dir, runs: [TextRun(_ctrls[b.id]?.plainText ?? b.plainText)]),
    _doc.setup,
  );

  TextStyle _textStyle(DocBlock b, RunStyle st) {
    final bs = BlockStyle.of(b.type, _doc.setup);
    final fm = FontManager.instance;
    final link = st.link != null;
    final small = st.script != TextScript.normal || st.note != null;
    final decorations = [if (st.underline || link) TextDecoration.underline, if (st.strike) TextDecoration.lineThrough];
    return TextStyle(
      fontFamily: fm.byId(st.fontId ?? _doc.setup.fontId).family,
      fontSize: (st.size ?? bs.size) * _scale * (small ? 0.68 : 1),
      color: st.color ?? (link || st.note != null ? DocRenderService.linkColor : bs.color),
      fontWeight: st.bold || bs.bold ? FontWeight.w700 : FontWeight.w400,
      fontStyle: st.italic || bs.italic ? FontStyle.italic : FontStyle.normal,
      decoration: decorations.isEmpty ? TextDecoration.none : TextDecoration.combine(decorations),
      backgroundColor: st.highlight,
      height: b.lineHeight ?? _doc.setup.lineHeight,
    );
  }

  RichTextController _ctrlFor(DocBlock b) => _ctrls.putIfAbsent(b.id, () {
    final c = RichTextController(runs: b.runs, styleOf: (st) => _textStyle(b, st));
    c.onNewline = (offset) => _split(b, offset);
    c.onMergeBackward = () => _mergeBackward(b);
    c.addListener(_changed);
    return c;
  });

  FocusNode _focusFor(DocBlock b) => _focus.putIfAbsent(b.id, () {
    final f = FocusNode();
    f.addListener(() {
      if (f.hasFocus && (_activeId != b.id || _tab == RibbonTab.object)) {
        setState(() {
          _activeId = b.id;
          if (_tab == RibbonTab.object && b.type != BlockType.textBox) _tab = RibbonTab.home;
          if (b.type == BlockType.textBox) _tab = RibbonTab.object;
        });
      }
    });
    return f;
  });

  void _focusBlock(DocBlock b, {int? caret}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _ctrls[b.id];
      if (c != null) {
        c.selection = TextSelection.collapsed(offset: (caret ?? c.text.length).clamp(1, c.text.length));
      }
      _focus[b.id]?.requestFocus();
    });
  }

  void _disposeBlock(String id) {
    final c = _ctrls.remove(id);
    final f = _focus.remove(id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      c?.dispose();
      f?.dispose();
    });
  }

  // -------------------------------------------------------- split / merge

  static List<List<TextRun>> _splitLines(List<TextRun> runs) {
    final lines = <List<TextRun>>[[]];
    for (final r in runs) {
      final parts = r.text.split('\n');
      for (var i = 0; i < parts.length; i++) {
        if (i > 0) lines.add([]);
        if (parts[i].isNotEmpty) lines.last.add(TextRun(parts[i], r.style));
      }
    }
    return lines;
  }

  void _split(DocBlock b, int offset) {
    final c = _ctrls[b.id];
    if (c == null || !_doc.blocks.contains(b)) return;
    final lines = _splitLines(c.runs);
    if (lines.length < 2) return;
    // Enter on an empty list item / quote leaves the list.
    if (lines.length == 2 && lines.every((l) => l.isEmpty) && (b.type.isList || b.type == BlockType.quote)) {
      c.setRuns(const []);
      setState(() => b.type = BlockType.paragraph);
      _changed();
      return;
    }
    c.setRuns(lines.first);
    b.runs = lines.first;
    final nextType = b.type.isHeading || b.type == BlockType.quote ? BlockType.paragraph : b.type;
    var index = _doc.blocks.indexOf(b);
    DocBlock? last;
    for (final line in lines.skip(1)) {
      last = DocBlock(id: _repo.newId(), type: nextType, align: b.align, dir: b.dir, runs: line);
      _doc.blocks.insert(++index, last);
    }
    setState(() {});
    _changed();
    if (last != null) _focusBlock(last, caret: 1);
  }

  void _mergeBackward(DocBlock b) {
    final i = _doc.blocks.indexOf(b);
    if (i < 0) return;
    if (b.type.isList || b.type == BlockType.quote) {
      setState(() => b.type = BlockType.paragraph);
      _changed();
      return;
    }
    if (i == 0) return;
    final prev = _doc.blocks[i - 1];
    if (!prev.type.isText) {
      // Backspace after an image/divider removes it.
      setState(() => _doc.blocks.removeAt(i - 1));
      _changed();
      return;
    }
    final pc = _ctrlFor(prev);
    final c = _ctrls[b.id]!;
    final join = pc.text.length;
    pc.setRuns([...pc.runs, ...c.runs], caret: join);
    prev.runs = pc.runs;
    setState(() => _doc.blocks.removeAt(i));
    _disposeBlock(b.id);
    _changed();
    _focusBlock(prev, caret: join);
  }

  // -------------------------------------------------------------- actions

  void _setType(BlockType t) {
    final b = _active;
    if (b == null || !b.type.isText || b.type == BlockType.textBox) return;
    setState(() => b.type = b.type == t && t != BlockType.paragraph ? BlockType.paragraph : t);
    _changed();
  }

  void _style(RunStyle Function(RunStyle) f) {
    _activeCtrl?.apply(f);
    _changed();
  }

  void _toggle(bool Function(RunStyle) get, RunStyle Function(RunStyle, bool) set) {
    final c = _activeCtrl;
    if (c == null) return;
    final on = c.all(get);
    _style((s) => set(s, !on));
  }

  void _insertAfterActive(DocBlock nb, {bool addParagraphAfter = true}) {
    var i = _active == null ? _doc.blocks.length - 1 : _doc.blocks.indexOf(_active!);
    _doc.blocks.insert(++i, nb);
    DocBlock? para;
    if (addParagraphAfter && (i == _doc.blocks.length - 1 || !_doc.blocks[i + 1].type.isText)) {
      para = DocBlock(id: _repo.newId(), dir: nb.dir);
      _doc.blocks.insert(i + 1, para);
    }
    setState(() => _activeId = nb.type.isText ? nb.id : _activeId);
    _changed();
    if (para != null) _focusBlock(para, caret: 1);
  }

  Future<void> _insertImage() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 3000);
    if (x == null) return;
    final path = await _repo.copyAsset(x.path);
    final block = DocBlock(id: _repo.newId(), type: BlockType.image, imagePath: path, align: BlockAlign.center);
    _insertAfterActive(block);
    if (!mounted) return;
    setState(() => _activeId = block.id);
    showSnack(context, AppLocalizations.of(context).imageDragHint);
  }

  /// Inserts a saved (or newly drawn) handwritten signature as a
  /// transparent image, aligned to the end of the line.
  Future<void> _insertSignature() async {
    final sig = await pickSignature(context);
    if (sig == null || !mounted) return;
    final path = await _repo.copyAsset(sig.path);
    _insertAfterActive(
      DocBlock(id: _repo.newId(), type: BlockType.image, imagePath: path, align: BlockAlign.end, imageWidth: 0.35),
    );
  }

  /// Quick RTL ⇄ LTR switch for the active paragraph. New paragraphs
  /// created with Enter keep the direction.
  void _toggleDirection() {
    final b = _active;
    if (b == null || !b.type.isText) return;
    // Start/end alignment is relative, so it follows the new direction.
    b.dir = _dir(b) == TextDir.rtl ? TextDir.ltr : TextDir.rtl;
    _changed();
  }

  Future<void> _openFonts() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const FontsScreen()));
    if (mounted) setState(() {});
  }

  /// Crop / straighten an image block; the edited copy replaces it.
  Future<void> _editImageBlock(DocBlock b) async {
    final old = b.imagePath;
    if (old == null) return;
    final edited = await editImage(context, old);
    if (edited == null || edited == old || !mounted) return;
    final path = await _repo.copyAsset(edited);
    setState(() => b.imagePath = path);
    _changed();
    try {
      await File(old).delete();
    } catch (_) {}
  }

  void _moveActive(int delta) {
    final b = _active;
    if (b == null) return;
    final i = _doc.blocks.indexOf(b);
    final j = i + delta;
    if (j < 0 || j >= _doc.blocks.length) return;
    setState(() {
      _doc.blocks.removeAt(i);
      _doc.blocks.insert(j, b);
    });
    _changed();
    if (b.type.isText) _focusBlock(b);
  }

  void _deleteActive() {
    final b = _active;
    if (b == null) return;
    final i = _doc.blocks.indexOf(b);
    setState(() {
      _doc.blocks.removeAt(i);
      if (_doc.blocks.isEmpty) _doc.blocks.add(DocBlock(id: _repo.newId()));
      _activeId = null;
    });
    _disposeBlock(b.id);
    _changed();
  }

  Future<void> _rename() async {
    final l = AppLocalizations.of(context);
    final t = await showTextInputDialog(context, title: l.actionRename, initial: _doc.title);
    if (t == null || t.trim().isEmpty) return;
    setState(() => _doc.title = t.trim());
    _changed();
  }

  Future<void> _pageSetup({int tab = 0}) async {
    await showPageSetupSheet(
      context,
      _doc.setup,
      initialTab: tab,
      eyedropper: _eyedropper,
      onChanged: () {
        setState(() {});
        _changed();
      },
    );
  }

  /// Save / export as PDF (preview), DOCX, TXT, HTML, XLSX or PPTX.
  Future<void> _export() async {
    final l = AppLocalizations.of(context);
    _syncAll();
    await _repo.save(_doc);
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    final format = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(l.exportAs, style: Theme.of(c).textTheme.titleMedium),
              ),
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_outlined),
                title: Text(l.exportFmtPdf),
                subtitle: Text(l.exportFmtPdfDesc),
                onTap: () => Navigator.pop(c, 'pdf'),
              ),
              for (final (f, icon, title, desc) in [
                (DocExportFormat.docx, Icons.description_outlined, l.exportFormatDocx, l.exportFmtDocxDesc),
                (DocExportFormat.txt, Icons.notes, l.exportFormatTxt, l.exportFmtTxtDesc),
                (DocExportFormat.html, Icons.html, l.exportFormatHtml, l.exportFmtHtmlDesc),
                (DocExportFormat.xlsx, Icons.table_chart_outlined, l.exportFmtXlsx, l.exportFmtXlsxDesc),
                (DocExportFormat.pptx, Icons.slideshow_outlined, l.exportFmtPptx, l.exportFmtPptxDesc),
              ])
                ListTile(
                  leading: Icon(icon),
                  title: Text('$title (${f.extension.substring(1).toUpperCase()})'),
                  subtitle: Text(desc),
                  onTap: () => Navigator.pop(c, f),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || format == null) return;
    if (format == 'pdf') {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => DocPreviewScreen(doc: _doc)));
      return;
    }
    final f = format as DocExportFormat;
    final name = '${sanitizeFileName(_doc.title.isEmpty ? 'document' : _doc.title)}${f.extension}';
    final file = await runWithProgress<File>(context, () async {
      final out = File(p.join(AppPaths.instance.work.path, name));
      await writeFileAtomic(out, DocExport.build(f, _doc));
      return out;
    });
    if (file == null || !mounted) return;
    await showFileResultSheet(
      context,
      file,
      onSaveToLibrary: f == DocExportFormat.docx || f == DocExportFormat.xlsx || f == DocExportFormat.pptx,
    );
  }

  // ----------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    context.watch<FontManager>();
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      drawer: _NavigationPane(state: this),
      appBar: AppBar(
        title: InkWell(
          onTap: _rename,
          child: Text(_doc.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        actions: [
          IconButton(tooltip: l.findReplace, icon: const Icon(Icons.manage_search), onPressed: () => _toggleFind(true)),
          IconButton(tooltip: l.pageSetup, icon: const Icon(Icons.tune), onPressed: _pageSetup),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FilledButton.icon(onPressed: _export, icon: const Icon(Icons.ios_share), label: Text(l.exportAs)),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_finding) _FindBar(state: this),
          if (!_finding)
            _PageCountBar(
              pages: _pages,
              counting: _counting,
              details: pageDetailsText(l, _doc.setup),
              onPreview: _preview,
              onSetup: _pageSetup,
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, cons) {
                final view = _view ??= cons.maxWidth >= 700 ? DocView.print : DocView.web;
                final print = view == DocView.print;
                final fit = math.min(cons.maxWidth - 16, 820.0);
                final paperW = print ? fit * _zoom : fit;
                final s = _doc.setup;
                final page = s.pageSize;
                _scale = print ? paperW / page.width : (view == DocView.read ? 1.5 : 1.35) * _zoom;
                final pad = print
                    ? EdgeInsets.fromLTRB(
                        s.marginSide * _scale,
                        s.marginTop * _scale,
                        s.marginSide * _scale,
                        s.marginBottom * _scale,
                      )
                    : const EdgeInsets.fromLTRB(18, 22, 18, 40);
                _contentWidth = paperW - pad.horizontal;
                final prefixes = DocRenderService.prefixes(_doc);
                Widget scroller(Widget child) => paperW > cons.maxWidth - 16
                    ? SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: child,
                      )
                    : Center(child: child);
                return SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: scroller(
                    RepaintBoundary(
                      key: _paperKey,
                      child: Container(
                        width: paperW,
                        constraints: BoxConstraints(minHeight: print ? page.height * _scale : cons.maxHeight - 32),
                        decoration: BoxDecoration(
                          color: s.pageColor ?? Colors.white,
                          boxShadow: const [BoxShadow(blurRadius: 8, color: Color(0x33000000), offset: Offset(0, 2))],
                          borderRadius: BorderRadius.circular(2),
                        ),
                        padding: pad,
                        child: Theme(
                          // The paper is always light, whatever the app theme.
                          data: ThemeData.light(useMaterial3: true),
                          child: CustomPaint(
                            foregroundPainter: _grid ? _GridPainter(PageSetup.mm * 5 * _scale) : null,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [..._buildBlocks(prefixes), ..._buildNotes()],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          _Ribbon(state: this),
        ],
      ),
    );
  }

  /// Image aspect ratios (height / width), loaded lazily for the layout.
  final _aspect = <String, double>{};

  double _aspectOf(String? path) {
    if (path == null) return 0.75;
    final known = _aspect[path];
    if (known != null) return known;
    _aspect[path] = 0.75;
    final stream = FileImage(File(path)).resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener((info, _) {
      _aspect[path] = info.image.height / info.image.width;
      stream.removeListener(listener);
      if (mounted) setState(() {});
    }, onError: (_, _) => stream.removeListener(listener));
    stream.addListener(listener);
    return 0.75;
  }

  /// Blocks in order; a picture with text beside it takes the following
  /// text blocks into a row, as many as fit next to it (like the PDF).
  List<Widget> _buildBlocks(List<String?> prefixes) {
    final out = <Widget>[];
    final blocks = _doc.blocks;
    var i = 0;
    while (i < blocks.length) {
      final b = blocks[i];
      if (!(b.type == BlockType.image || b.type == BlockType.textBox) || b.wrap == ImageWrap.none) {
        out.add(_keyed(b, _buildBlock(b, i, prefixes[i])));
        i++;
        continue;
      }
      final imgW = math.min(_doc.setup.contentWidth * b.imageWidth * _scale, _contentWidth * 0.7);
      final imgH = b.type == BlockType.image
          ? imgW * _aspectOf(b.imagePath)
          : (b.plainText.length * _doc.setup.fontSize * _scale * 0.5 / imgW).ceil().clamp(1, 1000) *
                    _doc.setup.fontSize *
                    _scale *
                    _doc.setup.lineHeight +
                12 * _scale;
      final textW = math.max(40.0, _contentWidth - imgW - 10 * _scale);
      final beside = <Widget>[];
      var used = 0.0;
      var j = i + 1;
      while (j < blocks.length && blocks[j].type.isText && used < imgH) {
        final t = blocks[j];
        final size = (BlockStyle.of(t.type, _doc.setup).size) * _scale;
        final lines = (t.plainText.length * size * 0.5 / textW).ceil().clamp(1, 1000);
        used += lines * size * _doc.setup.lineHeight + size * 0.5;
        beside.add(_keyed(t, _buildBlock(t, j, prefixes[j])));
        j++;
      }
      final image = SizedBox(width: imgW, child: _keyed(b, _buildBlock(b, i, null)));
      final text = Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: beside),
      );
      out.add(
        Directionality(
          // Physical sides: the picture stays left or right in both languages.
          textDirection: TextDirection.ltr,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: b.wrap == ImageWrap.textRight
                ? [image, SizedBox(width: 10 * _scale), _ltrChild(text)]
                : [_ltrChild(text), SizedBox(width: 10 * _scale), image],
          ),
        ),
      );
      i = j;
    }
    return out;
  }

  /// Restores the document direction inside the physical-direction row.
  Widget _ltrChild(Widget w) => w is Expanded
      ? Expanded(
          child: Directionality(textDirection: _doc.setup.rtl ? TextDirection.rtl : TextDirection.ltr, child: w.child),
        )
      : w;

  // Drag of the selected picture: horizontal = side / alignment,
  // vertical = position among the blocks.
  Offset _drag = Offset.zero;

  void _endImageDrag(DocBlock b) {
    final d = _drag;
    setState(() => _drag = Offset.zero);
    final steps = (d.dy / (40 * _scale)).truncate();
    if (steps != 0) {
      final i = _doc.blocks.indexOf(b);
      final j = (i + steps).clamp(0, _doc.blocks.length - 1);
      _doc.blocks
        ..removeAt(i)
        ..insert(j, b);
    }
    final threshold = 36.0;
    if (d.dx.abs() > threshold) {
      final right = d.dx > 0;
      final rtl = _doc.setup.rtl;
      if (b.wrap != ImageWrap.none) {
        // Floating picture: dragging across moves it to the other side.
        b.wrap = right ? ImageWrap.textLeft : ImageWrap.textRight;
      } else {
        final current = switch (b.align) {
          BlockAlign.center => 0,
          BlockAlign.end => rtl ? -1 : 1,
          _ => rtl ? 1 : -1,
        };
        final next = (current + (right ? 1 : -1)).clamp(-1, 1);
        b.align = switch (next) {
          0 => BlockAlign.center,
          1 => rtl ? BlockAlign.start : BlockAlign.end,
          _ => rtl ? BlockAlign.end : BlockAlign.start,
        };
      }
    }
    setState(() {});
    _changed();
  }

  /// Text above / below / right / left of the active picture.
  void _setTextPosition(DocBlock b, String where) {
    final i = _doc.blocks.indexOf(b);
    setState(() {
      switch (where) {
        case 'right':
          b.wrap = ImageWrap.textRight;
        case 'left':
          b.wrap = ImageWrap.textLeft;
        case 'above':
          b.wrap = ImageWrap.none;
          // Put the picture after the next text block.
          if (i + 1 < _doc.blocks.length && _doc.blocks[i + 1].type.isText) {
            _doc.blocks
              ..removeAt(i)
              ..insert(i + 1, b);
          }
        default:
          b.wrap = ImageWrap.none;
          if (i > 0 && _doc.blocks[i - 1].type.isText) {
            _doc.blocks
              ..removeAt(i)
              ..insert(i - 1, b);
          }
      }
    });
    _changed();
  }

  Widget _buildBlock(DocBlock b, int index, String? prefix) {
    final l = AppLocalizations.of(context);
    final bs = BlockStyle.of(b.type, _doc.setup);
    final dir = _dir(b) == TextDir.rtl ? TextDirection.rtl : TextDirection.ltr;
    final selected = _activeId == b.id;
    final cs = Theme.of(context).colorScheme;

    Widget selectable(Widget child) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        FocusScope.of(context).unfocus();
        setState(() {
          _activeId = b.id;
          _tab = RibbonTab.object;
        });
      },
      child: Container(
        decoration: BoxDecoration(border: Border.all(color: selected ? cs.primary : Colors.transparent, width: 2)),
        child: child,
      ),
    );

    switch (b.type) {
      case BlockType.pageBreak:
        return selectable(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                const Expanded(child: Divider(color: Colors.black38)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(l.pageBreak, style: const TextStyle(color: Colors.black54, fontSize: 12)),
                ),
                const Expanded(child: Divider(color: Colors.black38)),
              ],
            ),
          ),
        );
      case BlockType.table:
        return selectable(_buildTable(b, dir));
      case BlockType.shape:
        final sh = b.shape ??= ShapeData();
        final w = math.min(_doc.setup.contentWidth * b.imageWidth * _scale, _contentWidth);
        final h = (sh.isLine ? math.max(12.0, sh.strokeWidth * 8) : sh.height) * _scale;
        return selectable(
          Padding(
            padding: EdgeInsets.symmetric(vertical: 4 * _scale),
            child: Align(
              alignment: switch (b.align) {
                BlockAlign.center => Alignment.center,
                BlockAlign.end => AlignmentDirectional.centerEnd.resolve(dir),
                _ => AlignmentDirectional.centerStart.resolve(dir),
              },
              child: CustomPaint(
                size: Size(w, h),
                painter: _ShapePainter(sh, _scale, rtl: dir == TextDirection.rtl),
              ),
            ),
          ),
        );
      case BlockType.toc:
        return selectable(_buildToc(b, dir));
      case BlockType.divider:
        return selectable(
          Padding(
            padding: EdgeInsets.symmetric(vertical: 6 * _scale),
            child: const Divider(height: 1, thickness: 0.8, color: Color(0xFFB0BEC5)),
          ),
        );
      case BlockType.image:
        final floating = b.wrap != ImageWrap.none;
        final w = floating ? double.infinity : math.min(_doc.setup.contentWidth * b.imageWidth * _scale, _contentWidth);
        final file = b.imagePath == null ? null : File(b.imagePath!);
        final picture = SizedBox(
          width: w,
          child: file != null && file.existsSync()
              ? Image.file(file, fit: BoxFit.fitWidth)
              : const AspectRatio(aspectRatio: 4 / 3, child: Placeholder()),
        );
        return GestureDetector(
          // Drag the selected picture to move it.
          onPanStart: selected ? (_) => setState(() => _drag = Offset.zero) : null,
          onPanUpdate: selected ? (d) => setState(() => _drag += d.delta) : null,
          onPanEnd: selected ? (_) => _endImageDrag(b) : null,
          child: Transform.translate(
            offset: selected ? _drag : Offset.zero,
            child: selectable(
              Padding(
                padding: EdgeInsets.only(bottom: _doc.setup.fontSize * 0.6 * _scale),
                child: floating
                    ? picture
                    : Align(
                        alignment: switch (b.align) {
                          BlockAlign.center => Alignment.center,
                          BlockAlign.end => AlignmentDirectional.centerEnd.resolve(dir),
                          _ => AlignmentDirectional.centerStart.resolve(dir),
                        },
                        child: picture,
                      ),
              ),
            ),
          ),
        );
      default:
        break;
    }

    final c = _ctrlFor(b);
    final field = TextField(
      controller: c,
      focusNode: _focusFor(b),
      readOnly: _readOnly,
      showCursor: !_readOnly,
      maxLines: null,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.newline,
      textDirection: dir,
      textAlign: switch (b.align) {
        BlockAlign.start => TextAlign.start,
        BlockAlign.center => TextAlign.center,
        BlockAlign.end => TextAlign.end,
        BlockAlign.justify => TextAlign.justify,
      },
      style: _textStyle(b, RunStyle.plain),
      cursorColor: cs.primary,
      decoration: const InputDecoration.collapsed(hintText: null),
    );

    // The field always holds the invisible sentinel, so draw the hint here.
    final hint = c.plainText.isNotEmpty
        ? null
        : (index == 0 && b.type.isHeading ? l.docTitleHint : (index <= 1 ? l.docBodyHint : null));
    // Same widget structure with or without the hint, so the field keeps
    // its state (and the keyboard connection) when the first letter is typed.
    Widget content = Stack(
      children: [
        if (hint != null)
          Positioned.fill(
            child: IgnorePointer(
              child: Text(
                hint,
                textDirection: dir,
                textAlign: b.align == BlockAlign.center ? TextAlign.center : TextAlign.start,
                style: _textStyle(b, RunStyle.plain).copyWith(color: Colors.black26),
              ),
            ),
          ),
        KeyedSubtree(key: ValueKey('field-${b.id}'), child: field),
      ],
    );
    // A Row in every case (zero-width marker when not indented) keeps the
    // structure stable when the block type changes.
    content = Row(
      textDirection: dir,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: bs.indent * _scale,
          child: bs.indent == 0
              ? null
              : b.type == BlockType.quote
              ? Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Container(
                    width: 3 * _scale,
                    height: bs.size * _doc.setup.lineHeight * _scale,
                    color: const Color(0xFFB0BEC5),
                  ),
                )
              : Text(
                  prefix ?? '',
                  textAlign: TextAlign.center,
                  textDirection: dir,
                  style: _textStyle(
                    b,
                    RunStyle.plain,
                  ).copyWith(fontWeight: FontWeight.w400, fontStyle: FontStyle.normal),
                ),
        ),
        Expanded(child: content),
      ],
    );
    final fbs = BlockStyle.forBlock(b, _doc.setup);
    if (b.type == BlockType.textBox) {
      final boxW = math.min(_doc.setup.contentWidth * b.imageWidth * _scale, _contentWidth);
      final box = Container(
        width: b.wrap == ImageWrap.none ? boxW : double.infinity,
        padding: EdgeInsets.all(6 * _scale),
        decoration: BoxDecoration(
          color: b.shade,
          border: Border.all(
            color: b.boxBorder ?? (selected ? cs.primary : Colors.black12),
            width: b.boxBorder == null ? 1 : 0.8 * _scale,
          ),
        ),
        child: content,
      );
      content = b.wrap != ImageWrap.none
          ? box
          : Align(
              alignment: switch (b.align) {
                BlockAlign.center => Alignment.center,
                BlockAlign.end => AlignmentDirectional.centerEnd.resolve(dir),
                _ => AlignmentDirectional.centerStart.resolve(dir),
              },
              child: box,
            );
    } else if (b.boxed) {
      content = Container(
        padding: EdgeInsets.all(4 * _scale),
        decoration: BoxDecoration(
          color: b.shade,
          border: b.boxBorder == null ? null : Border.all(color: b.boxBorder!, width: 0.8 * _scale),
        ),
        child: content,
      );
    }
    return Padding(
      padding: EdgeInsets.only(top: index == 0 ? 0 : fbs.spaceBefore * _scale, bottom: fbs.spaceAfter * _scale),
      child: content,
    );
  }
}

/// "3 pages · A4 · 210 × 297 mm": the live result of automatic pagination.
class _PageCountBar extends StatelessWidget {
  const _PageCountBar({
    required this.pages,
    required this.counting,
    required this.details,
    required this.onPreview,
    required this.onSetup,
  });

  final int? pages;
  final bool counting;
  final String details;
  final VoidCallback onPreview;
  final VoidCallback onSetup;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(
          children: [
            Tooltip(
              message: l.docPagesTooltip,
              child: ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: counting && pages == null
                    ? const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.auto_stories_outlined, size: 18),
                label: Text(pages == null ? l.docPagesCounting : l.docPagesLive(pages!)),
                onPressed: onPreview,
              ),
            ),
            if (counting && pages != null)
              const Padding(
                padding: EdgeInsetsDirectional.only(start: 6),
                child: SizedBox.square(dimension: 12, child: CircularProgressIndicator(strokeWidth: 1.5)),
              ),
            const SizedBox(width: 8),
            Expanded(
              child: InkWell(
                onTap: onSetup,
                child: Text(details, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
