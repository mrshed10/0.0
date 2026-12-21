import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart' show PdfImageExt;

import 'package:provider/provider.dart';

import '../../app/settings_controller.dart';
import '../../core/arabic/text_spec.dart';
import '../../core/document/doc_model.dart';
import '../../core/document/doc_repository.dart';
import '../../core/ocr/ocr_service.dart';
import '../../core/pdf/overlay_items.dart';
import '../../core/pdf/pdf_render_service.dart';
import '../../core/storage/app_paths.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import '../../shared/file_actions.dart';
import '../../shared/image_edit/image_edit_screen.dart';
import '../document/doc_editor_screen.dart';
import '../editor/editor_controller.dart';
import '../editor/studio_project.dart';
import '../tools/tool_widgets.dart';
import 'ocr_packs_dialog.dart';

/// Offline OCR: a scanned image or PDF page → raw editable text. Runs the
/// bundled Tesseract engine on the device (no internet, no cloud AI).
class OcrScreen extends StatefulWidget {
  const OcrScreen({super.key});

  @override
  State<OcrScreen> createState() => _OcrScreenState();
}

class _OcrScreenState extends State<OcrScreen> {
  String? _image;
  OcrLanguage _lang = OcrLanguage.both;
  bool _singleBlock = false;
  final _text = TextEditingController();
  int? _confidence;
  bool _running = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _setImage(String path) async {
    // Work on a private copy so edits never touch the user's original.
    final dest = p.join(
      AppPaths.instance.work.path,
      'ocr-${DateTime.now().microsecondsSinceEpoch}${p.extension(path).isEmpty ? '.png' : p.extension(path)}',
    );
    await File(path).copy(dest);
    if (!mounted) return;
    setState(() {
      _image = dest;
      _confidence = null;
    });
  }

  Future<void> _pickImage(ImageSource source) async {
    final x = await ImagePicker().pickImage(source: source, imageQuality: 100);
    if (x != null) await _setImage(x.path);
  }

  Future<void> _pickPdfPage() async {
    final l = AppLocalizations.of(context);
    final sel = await choosePdf(context);
    if (sel == null || !mounted) return;
    var page = 1;
    if (sel.pageCount > 1) {
      final v = await showTextInputDialog(
        context,
        title: l.ocrChoosePage,
        initial: '1',
        hint: '1 – ${sel.pageCount}',
        textDirection: TextDirection.ltr,
      );
      if (v == null || !mounted) return;
      page = (int.tryParse(v.trim()) ?? 1).clamp(1, sel.pageCount);
    }
    final out = await runWithProgress<String?>(context, () async {
      final doc = await PdfRenderService.open(sel.input);
      try {
        // 300 DPI is what Tesseract is trained for.
        final r = await PdfRenderService.renderPage(doc.pages[page - 1], 300, maxPixels: 4200);
        if (r == null) return null;
        final image = await r.createImage();
        r.dispose();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        final path = p.join(AppPaths.instance.work.path, 'ocr-page-${DateTime.now().microsecondsSinceEpoch}.png');
        await File(path).writeAsBytes(data!.buffer.asUint8List(), flush: true);
        return path;
      } finally {
        await doc.dispose();
      }
    });
    if (out != null && mounted) {
      setState(() {
        _image = out;
        _confidence = null;
      });
    }
  }

  Future<void> _edit(ImageEditMode mode) async {
    final src = _image;
    if (src == null) return;
    final edited = await editImage(context, src, mode: mode);
    if (edited != null && edited != src && mounted) setState(() => _image = edited);
  }

  Future<void> _run() async {
    final src = _image;
    if (src == null || _running) return;
    if (!await ensureOcrPacks(context, _lang.code) || !mounted) return;
    setState(() => _running = true);
    final l = AppLocalizations.of(context);
    try {
      final r = await runWithProgress(
        context,
        () => OcrService.instance.recognize(src, _lang, singleBlock: _singleBlock),
        message: l.ocrRunning,
      );
      if (r == null || !mounted) return;
      setState(() {
        _text.text = r.text;
        _confidence = r.confidence;
      });
      if (r.text.trim().isEmpty) showSnack(context, l.ocrNoText);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  bool get _rtl => _lang == OcrLanguage.arabic || (_lang == OcrLanguage.both && ocrMostlyArabic(_text.text));

  /// Sends the text to the A4 document creator (one paragraph per block of lines).
  Future<void> _toDocument() async {
    final l = AppLocalizations.of(context);
    final repo = context.read<DocRepository>();
    final paragraphs = ocrParagraphs(_text.text);
    if (paragraphs.isEmpty) return;
    final doc = RichDoc(
      id: repo.newId(),
      title: l.ocrDocTitle,
      updated: DateTime.now(),
      setup: PageSetup(rtl: _rtl, fontId: context.read<SettingsController>().defaultFontId),
      blocks: [
        for (final t in paragraphs) DocBlock(id: repo.newId(), runs: [TextRun(t)]),
      ],
    );
    await repo.save(doc);
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => DocEditorScreen(docId: doc.id)));
  }

  /// Places the text as movable text boxes on new A4 pages in the studio editor.
  Future<void> _toPdfPage() async {
    final l = AppLocalizations.of(context);
    final text = _text.text.trim();
    if (text.isEmpty) return;
    final fontId = context.read<SettingsController>().defaultFontId;
    const page = PageSetup.a4;
    const margin = 42.0;
    final chunks = paginateText(
      text,
      (t) => TextItem(
        id: 'm',
        page: 1,
        position: Offset.zero,
        width: page.width - 2 * margin,
        text: t,
        fontId: fontId,
        fontSize: 12,
        lineHeight: 1.3,
      ),
      page.height - 2 * margin,
    );
    final items = <OverlayItem>[
      for (final (i, c) in chunks.indexed)
        TextItem(
          id: 'ocr-$i-${DateTime.now().microsecondsSinceEpoch}',
          page: i + 1,
          position: const Offset(margin, margin),
          width: page.width - 2 * margin,
          text: c,
          fontId: fontId,
          fontSize: 12,
          lineHeight: 1.3,
          direction: _rtl ? TextDir.rtl : TextDir.ltr,
        ),
    ];
    await openStudioProject(
      context,
      fileName: '${l.ocrDocTitle} ${fileStamp()}.pdf',
      pages: List.filled(chunks.length, page),
      layers: [StudioLayer(l.ocrLayerName, items)],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final hasText = _text.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: Text(l.toolOcr)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                color: cs.secondaryContainer,
                child: ListTile(leading: const Icon(Icons.wifi_off), title: Text(l.ocrOfflineNote), dense: true),
              ),
              const SizedBox(height: 8),
              SectionTitle(l.ocrSource),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(l.ocrFromGallery),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => _pickImage(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: Text(l.ocrFromCamera),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: _pickPdfPage,
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: Text(l.ocrFromPdf),
                  ),
                ],
              ),
              if (_image != null) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    color: cs.surfaceContainerHighest,
                    height: 260,
                    child: Image.file(File(_image!), fit: BoxFit.contain, key: ValueKey(_image)),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _edit(ImageEditMode.crop),
                      icon: const Icon(Icons.crop),
                      label: Text(l.ocrCropImage),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _edit(ImageEditMode.perspective),
                      icon: const Icon(Icons.crop_free),
                      label: Text(l.ocrStraighten),
                    ),
                  ],
                ),
              ],
              SectionTitle(l.ocrLanguage),
              SegmentedButton<OcrLanguage>(
                segments: [
                  ButtonSegment(value: OcrLanguage.arabic, label: Text(l.ocrLangArabic)),
                  ButtonSegment(value: OcrLanguage.english, label: Text(l.ocrLangEnglish)),
                  ButtonSegment(value: OcrLanguage.both, label: Text(l.ocrLangBoth)),
                ],
                selected: {_lang},
                onSelectionChanged: (s) => setState(() => _lang = s.first),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.ocrSingleBlock),
                subtitle: Text(l.ocrSingleBlockDesc),
                value: _singleBlock,
                onChanged: (v) => setState(() => _singleBlock = v),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 52,
                child: FilledButton.icon(
                  onPressed: _image == null || _running ? null : _run,
                  icon: const Icon(Icons.document_scanner_outlined),
                  label: Text(l.ocrExtract),
                ),
              ),
              if (_confidence != null) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(child: SectionTitle(l.ocrResult)),
                    Chip(label: Text(l.ocrConfidence('\u2066$_confidence%\u2069'))),
                  ],
                ),
                Text(l.ocrReviewHint, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 8),
                TextField(
                  controller: _text,
                  minLines: 8,
                  maxLines: 20,
                  textDirection: _rtl ? TextDirection.rtl : TextDirection.ltr,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: !hasText
                          ? null
                          : () async {
                              await Clipboard.setData(ClipboardData(text: _text.text));
                              if (context.mounted) showSnack(context, l.copied);
                            },
                      icon: const Icon(Icons.copy),
                      label: Text(l.actionCopy),
                    ),
                    OutlinedButton.icon(
                      onPressed: !hasText ? null : () => FileActions.share(const [], text: _text.text),
                      icon: const Icon(Icons.share_outlined),
                      label: Text(l.actionShare),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: !hasText ? null : _toDocument,
                      icon: const Icon(Icons.edit_document),
                      label: Text(l.ocrToDocument),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: !hasText ? null : _toPdfPage,
                      icon: const Icon(Icons.note_add_outlined),
                      label: Text(l.ocrToPdfPage),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

/// Splits OCR output into paragraphs: blank lines separate paragraphs and
/// the wrapped lines inside one are joined with spaces so they reflow.
/// Whether Arabic letters outnumber Latin ones. OCR output often starts with
/// a stray Latin fragment, so the first strong letter is not a safe guide.
bool ocrMostlyArabic(String text) {
  var ar = 0, lat = 0;
  for (final c in text.runes) {
    if ((c >= 0x0600 && c <= 0x06FF) || (c >= 0x0750 && c <= 0x077F) || (c >= 0xFB50 && c <= 0xFEFF)) {
      ar++;
    } else if ((c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A)) {
      lat++;
    }
  }
  return ar >= lat && ar > 0;
}

List<String> ocrParagraphs(String text) {
  final out = <String>[];
  final buf = <String>[];
  void flush() {
    if (buf.isNotEmpty) out.add(buf.join(' '));
    buf.clear();
  }

  for (final line in text.split('\n')) {
    if (line.trim().isEmpty) {
      flush();
    } else {
      buf.add(line.trim());
    }
  }
  flush();
  return out;
}

/// Splits [text] at line boundaries so each chunk, measured as the text item
/// [make] returns, fits in [maxHeight] points.
List<String> paginateText(String text, TextItem Function(String) make, double maxHeight) {
  final lines = text.split('\n');
  final pages = <String>[];
  var current = <String>[];
  bool fits(List<String> ls) {
    final t = make(ls.join('\n'));
    EditorController.measure(t);
    return t.measuredHeight <= maxHeight;
  }

  for (final line in lines) {
    current.add(line);
    if (current.length > 1 && !fits(current)) {
      current.removeLast();
      pages.add(current.join('\n'));
      current = [line];
    }
  }
  if (current.isNotEmpty) pages.add(current.join('\n'));
  return pages;
}
