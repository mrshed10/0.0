import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../core/arabic/text_spec.dart';
import '../../core/document/doc_export.dart';
import '../../core/document/doc_model.dart';
import '../../core/document/doc_render_service.dart';
import '../../core/document/doc_repository.dart';
import '../../core/fonts/font_manager.dart';
import '../../core/storage/app_paths.dart';
import '../../core/utils/format.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/color_palette.dart';
import '../../shared/dialogs.dart';
import '../../shared/file_result_sheet.dart';
import '../../shared/image_edit/image_edit_screen.dart';
import '../fonts/fonts_screen.dart';
import '../signatures/signatures_screen.dart';
import 'doc_preview_screen.dart';
import 'page_setup_sheet.dart';
import 'rich_text_controller.dart';
import '../../core/utils/safe_io.dart';

/// WYSIWYG editor for A4 documents: headings, paragraphs, lists, quotes,
/// images, dividers and page breaks, with inline Arabic/English styling.
/// The draft is saved automatically; the PDF is produced on export.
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

  /// True: exact A4 proportions. False (phones): comfortable text size,
  /// lines reflow to the screen; the PDF preview shows the real layout.
  bool? _printLayout;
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
      int? pages;
      try {
        pages = await DocRenderService.pageCount(snapshot);
      } catch (_) {
        pages = null;
      }
      if (!mounted || seq != _countSeq) return;
      setState(() {
        _counting = false;
        if (pages != null) _pages = pages;
      });
    });
  }

  @override
  void dispose() {
    _countTimer?.cancel();
    _saveTimer?.cancel();
    _syncAll();
    _repo.save(_doc);
    for (final c in _ctrls.values) {
      c.dispose();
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

  void _changed() {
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
    final decorations = [if (st.underline) TextDecoration.underline, if (st.strike) TextDecoration.lineThrough];
    return TextStyle(
      fontFamily: fm.byId(st.fontId ?? _doc.setup.fontId).family,
      fontSize: (st.size ?? bs.size) * _scale,
      color: st.color ?? bs.color,
      fontWeight: st.bold || bs.bold ? FontWeight.w700 : FontWeight.w400,
      fontStyle: st.italic || bs.italic ? FontStyle.italic : FontStyle.normal,
      decoration: decorations.isEmpty ? TextDecoration.none : TextDecoration.combine(decorations),
      backgroundColor: st.highlight,
      height: _doc.setup.lineHeight,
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
      if (f.hasFocus && _activeId != b.id) setState(() => _activeId = b.id);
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
    if (b == null || !b.type.isText) return;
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

  Future<void> _pageSetup() async {
    await showPageSetupSheet(
      context,
      _doc.setup,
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
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      appBar: AppBar(
        title: InkWell(
          onTap: _rename,
          child: Text(_doc.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        actions: [
          IconButton(
            tooltip: l.printLayout,
            isSelected: _printLayout ?? false,
            icon: const Icon(Icons.phone_android),
            selectedIcon: const Icon(Icons.article_outlined),
            onPressed: () => setState(() => _printLayout = !(_printLayout ?? false)),
          ),
          IconButton(tooltip: l.pageSetup, icon: const Icon(Icons.tune), onPressed: _pageSetup),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FilledButton.icon(onPressed: _export, icon: const Icon(Icons.ios_share), label: Text(l.exportAs)),
          ),
        ],
      ),
      body: Column(
        children: [
          _PageCountBar(
            pages: _pages,
            counting: _counting,
            details: pageDetailsText(l, _doc.setup),
            onPreview: () {
              _syncAll();
              _repo.save(_doc);
              Navigator.push(context, MaterialPageRoute(builder: (_) => DocPreviewScreen(doc: _doc)));
            },
            onSetup: _pageSetup,
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, cons) {
                final print = _printLayout ??= cons.maxWidth >= 700;
                final paperW = math.min(cons.maxWidth - 16, 820.0);
                final s = _doc.setup;
                final page = s.pageSize;
                _scale = print ? paperW / page.width : 1.35;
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
                return SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: RepaintBoundary(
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
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: _buildBlocks(prefixes),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          _FormatBar(state: this),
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
      if (b.type != BlockType.image || b.wrap == ImageWrap.none) {
        out.add(_buildBlock(b, i, prefixes[i]));
        i++;
        continue;
      }
      final imgW = math.min(_doc.setup.contentWidth * b.imageWidth * _scale, _contentWidth * 0.7);
      final imgH = imgW * _aspectOf(b.imagePath);
      final textW = math.max(40.0, _contentWidth - imgW - 10 * _scale);
      final beside = <Widget>[];
      var used = 0.0;
      var j = i + 1;
      while (j < blocks.length && blocks[j].type.isText && used < imgH) {
        final t = blocks[j];
        final size = (BlockStyle.of(t.type, _doc.setup).size) * _scale;
        final lines = (t.plainText.length * size * 0.5 / textW).ceil().clamp(1, 1000);
        used += lines * size * _doc.setup.lineHeight + size * 0.5;
        beside.add(_buildBlock(t, j, prefixes[j]));
        j++;
      }
      final image = SizedBox(width: imgW, child: _buildBlock(b, i, null));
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
        setState(() => _activeId = b.id);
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
    return Padding(
      padding: EdgeInsets.only(top: index == 0 ? 0 : bs.spaceBefore * _scale, bottom: bs.spaceAfter * _scale),
      child: content,
    );
  }
}

// ---------------------------------------------------------------------------

/// Formatting toolbar for the focused block (stays above the keyboard).
class _FormatBar extends StatelessWidget {
  const _FormatBar({required this.state});
  final _DocEditorScreenState state;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final s = state;
    final b = s._active;
    final c = s._activeCtrl;
    final text = b != null && b.type.isText && c != null;
    final st = text ? c.currentStyle : RunStyle.plain;
    final bs = b == null ? null : BlockStyle.of(b.type, s._doc.setup);
    final fm = context.watch<FontManager>();
    final rtl = b != null && s._dir(b) == TextDir.rtl;

    Widget btn(IconData icon, String tip, VoidCallback? onTap, {bool active = false}) => IconButton(
      tooltip: tip,
      isSelected: active,
      visualDensity: VisualDensity.compact,
      icon: Icon(icon),
      onPressed: onTap,
    );
    Widget sep() => const SizedBox(height: 28, child: VerticalDivider(width: 12));

    final children = <Widget>[];
    if (text) {
      children.addAll([
        Tooltip(
          message: rtl ? l.switchToLtr : l.switchToRtl,
          child: ActionChip(
            visualDensity: VisualDensity.compact,
            avatar: Icon(rtl ? Icons.format_textdirection_r_to_l : Icons.format_textdirection_l_to_r, size: 18),
            label: Text(rtl ? 'ع RTL' : 'EN LTR', textDirection: TextDirection.ltr),
            onPressed: s._toggleDirection,
          ),
        ),
        sep(),
      ]);
    }
    if (text) {
      final typeLabel = switch (b.type) {
        BlockType.heading1 => l.heading1,
        BlockType.heading2 => l.heading2,
        BlockType.heading3 => l.heading3,
        BlockType.quote => l.quote,
        BlockType.bullet => l.bulletList,
        BlockType.numbered => l.numberedList,
        _ => l.paragraph,
      };
      children.addAll([
        PopupMenuButton<BlockType>(
          tooltip: l.blockStyle,
          onSelected: s._setType,
          itemBuilder: (_) => [
            for (final (type, label) in [
              (BlockType.paragraph, l.paragraph),
              (BlockType.heading1, l.heading1),
              (BlockType.heading2, l.heading2),
              (BlockType.heading3, l.heading3),
              (BlockType.quote, l.quote),
              (BlockType.bullet, l.bulletList),
              (BlockType.numbered, l.numberedList),
            ])
              CheckedPopupMenuItem(value: type, checked: b.type == type, child: Text(label)),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(typeLabel, style: t.textTheme.labelLarge),
                const Icon(Icons.arrow_drop_down),
              ],
            ),
          ),
        ),
        sep(),
        btn(Icons.format_bold, l.bold, () => s._toggle((x) => x.bold, (x, v) => x.copyWith(bold: v)), active: st.bold),
        btn(
          Icons.format_italic,
          l.italic,
          () => s._toggle((x) => x.italic, (x, v) => x.copyWith(italic: v)),
          active: st.italic,
        ),
        btn(
          Icons.format_underlined,
          l.toolUnderline,
          () => s._toggle((x) => x.underline, (x, v) => x.copyWith(underline: v)),
          active: st.underline,
        ),
        btn(
          Icons.format_strikethrough,
          l.toolStrike,
          () => s._toggle((x) => x.strike, (x, v) => x.copyWith(strike: v)),
          active: st.strike,
        ),
        sep(),
        PopupMenuButton<String>(
          tooltip: l.font,
          onSelected: (id) => id.isEmpty ? s._openFonts() : s._style((x) => x.copyWith(fontId: id)),
          itemBuilder: (_) => [
            for (final f in fm.all)
              CheckedPopupMenuItem(
                value: f.id,
                checked: f.id == (st.fontId ?? s._doc.setup.fontId),
                child: Text(f.displayName, style: TextStyle(fontFamily: f.family, fontSize: 18)),
              ),
            const PopupMenuDivider(),
            PopupMenuItem(
              value: '',
              child: ListTile(leading: const Icon(Icons.add), title: Text(l.addFonts)),
            ),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 96),
                  child: Text(
                    fm.byId(st.fontId ?? s._doc.setup.fontId).displayName,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: fm.byId(st.fontId ?? s._doc.setup.fontId).family),
                  ),
                ),
                const Icon(Icons.arrow_drop_down),
              ],
            ),
          ),
        ),
        btn(
          Icons.text_decrease,
          l.fontSize,
          () => s._style((x) => x.copyWith(size: math.max(6, (x.size ?? bs!.size) - 1))),
        ),
        PopupMenuButton<double>(
          tooltip: l.fontSize,
          initialValue: (st.size ?? bs!.size).roundToDouble(),
          onSelected: (v) => s._style((x) => x.copyWith(size: v)),
          itemBuilder: (_) => [
            for (final v in const [
              8.0,
              9.0,
              10.0,
              11.0,
              12.0,
              14.0,
              16.0,
              18.0,
              20.0,
              24.0,
              28.0,
              32.0,
              36.0,
              48.0,
              72.0,
            ])
              PopupMenuItem(value: v, child: Text('${v.round()}')),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              border: Border.all(color: t.colorScheme.outlineVariant),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text('${(st.size ?? bs!.size).round()}', style: t.textTheme.labelLarge),
          ),
        ),
        btn(
          Icons.text_increase,
          l.fontSize,
          () => s._style((x) => x.copyWith(size: math.min(96, (x.size ?? bs!.size) + 1))),
        ),
        IconButton(
          tooltip: l.textColor,
          visualDensity: VisualDensity.compact,
          onPressed: () async {
            final col = await showColorEditor(context, initial: st.color ?? bs!.color, eyedropper: s._eyedropper);
            if (col != null) s._style((x) => x.copyWith(color: col));
          },
          icon: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.format_color_text, size: 20),
              Container(width: 20, height: 4, color: st.color ?? bs!.color),
            ],
          ),
        ),
        PopupMenuButton<int>(
          tooltip: l.highlightColor,
          icon: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.border_color_outlined, size: 20),
              Container(width: 20, height: 4, color: st.highlight ?? Colors.transparent),
            ],
          ),
          onSelected: (v) async {
            if (v == 0) {
              s._style((x) => x.copyWith(clearHighlight: true));
              return;
            }
            final col = await showColorEditor(
              context,
              initial: st.highlight ?? const Color(0xFFFFF176),
              eyedropper: s._eyedropper,
            );
            if (col != null) s._style((x) => x.copyWith(highlight: col));
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 1, child: Text(l.chooseColor)),
            PopupMenuItem(value: 0, enabled: st.highlight != null, child: Text(l.removeHighlight)),
          ],
        ),
        btn(Icons.format_clear, l.clearFormatting, () => s._style((_) => RunStyle.plain)),
        sep(),
      ]);
    }
    if (b != null) {
      final aligns = [
        (BlockAlign.start, rtl ? Icons.format_align_right : Icons.format_align_left, l.alignStart),
        (BlockAlign.center, Icons.format_align_center, l.alignCenter),
        (BlockAlign.end, rtl ? Icons.format_align_left : Icons.format_align_right, l.alignEnd),
        if (b.type.isText) (BlockAlign.justify, Icons.format_align_justify, l.alignJustify),
      ];
      for (final (a, icon, tip) in aligns) {
        children.add(
          btn(icon, tip, () {
            b.align = a;
            s._changed();
          }, active: b.align == a),
        );
      }
      if (b.type.isText) {
        children.addAll([
          btn(
            Icons.format_list_bulleted,
            l.bulletList,
            () => s._setType(BlockType.bullet),
            active: b.type == BlockType.bullet,
          ),
          btn(
            Icons.format_list_numbered,
            l.numberedList,
            () => s._setType(BlockType.numbered),
            active: b.type == BlockType.numbered,
          ),
        ]);
      }
      if (b.type == BlockType.image) {
        children.addAll([
          btn(Icons.crop_rotate, l.editImage, () => s._editImageBlock(b)),
          PopupMenuButton<String>(
            tooltip: l.textWrap,
            icon: Icon(switch (b.wrap) {
              ImageWrap.textRight => Icons.format_textdirection_l_to_r,
              ImageWrap.textLeft => Icons.format_textdirection_r_to_l,
              ImageWrap.none => Icons.wrap_text,
            }),
            onSelected: (v) => s._setTextPosition(b, v),
            itemBuilder: (_) => [
              for (final (v, icon, label) in [
                ('above', Icons.vertical_align_top, l.textAboveImage),
                ('below', Icons.vertical_align_bottom, l.textBelowImage),
                ('right', Icons.format_textdirection_l_to_r, l.textRightOfImage),
                ('left', Icons.format_textdirection_r_to_l, l.textLeftOfImage),
              ])
                PopupMenuItem(
                  value: v,
                  child: ListTile(leading: Icon(icon), title: Text(label)),
                ),
            ],
          ),
          btn(Icons.photo_size_select_small, l.smaller, () {
            b.imageWidth = math.max(0.15, b.imageWidth - 0.1);
            s._changed();
          }),
          Text('${(b.imageWidth * 100).round()}%', style: t.textTheme.labelLarge),
          btn(Icons.photo_size_select_large, l.larger, () {
            b.imageWidth = math.min(1, b.imageWidth + 0.1);
            s._changed();
          }),
        ]);
      }
      children.add(sep());
    }
    children.addAll([
      PopupMenuButton<String>(
        tooltip: l.insert,
        icon: const Icon(Icons.add_box_outlined),
        onSelected: (v) => switch (v) {
          'image' => s._insertImage(),
          'signature' => s._insertSignature(),
          'divider' => s._insertAfterActive(DocBlock(id: s._repo.newId(), type: BlockType.divider)),
          _ => s._insertAfterActive(DocBlock(id: s._repo.newId(), type: BlockType.pageBreak)),
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'image',
            child: ListTile(leading: const Icon(Icons.image_outlined), title: Text(l.toolImage)),
          ),
          PopupMenuItem(
            value: 'signature',
            child: ListTile(leading: const Icon(Icons.draw_outlined), title: Text(l.insertSignature)),
          ),
          PopupMenuItem(
            value: 'divider',
            child: ListTile(leading: const Icon(Icons.horizontal_rule), title: Text(l.divider)),
          ),
          PopupMenuItem(
            value: 'break',
            child: ListTile(leading: const Icon(Icons.insert_page_break_outlined), title: Text(l.pageBreak)),
          ),
        ],
      ),
      if (b != null) ...[
        btn(Icons.arrow_upward, l.moveUp, () => s._moveActive(-1)),
        btn(Icons.arrow_downward, l.moveDown, () => s._moveActive(1)),
        btn(Icons.delete_outline, l.deleteBlock, s._deleteActive),
      ],
    ]);

    // Taps on the toolbar count as taps inside the text field, so the
    // keyboard stays open while formatting.
    return TextFieldTapRegion(
      child: Material(
        color: t.colorScheme.surfaceContainer,
        elevation: 4,
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              children: [for (final w in children) Center(child: w)],
            ),
          ),
        ),
      ),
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
