import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import '../../core/document/doc_model.dart';
import '../../core/document/doc_render_service.dart';
import '../../core/pdf/pdf_input.dart';
import '../../core/pdf/pdf_render_service.dart';
import '../../core/storage/app_paths.dart';
import '../../core/storage/library_repository.dart';
import '../../core/utils/format.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import '../../shared/export_options.dart';
import '../../shared/file_actions.dart';
import 'page_setup_sheet.dart';
import '../../shared/error_text.dart';
import '../../core/utils/safe_io.dart';

/// Print preview: renders the document to A4 PDF pages exactly as they
/// will print, with export (library, device, share), print, and export as
/// 300 DPI PNG images (2480 × 3508 px per portrait page).
class DocPreviewScreen extends StatefulWidget {
  const DocPreviewScreen({super.key, required RichDoc this.doc})
    : customTitle = null,
      customId = null,
      customRender = null,
      customDetails = null,
      customPageSize = null;

  /// Preview of any PDF made by [render] (spreadsheets).
  const DocPreviewScreen.custom({
    super.key,
    required String title,
    required String id,
    required Future<Uint8List> Function() render,
    required String details,
    required Size pageSize,
  }) : doc = null,
       customTitle = title,
       customId = id,
       customRender = render,
       customDetails = details,
       customPageSize = pageSize;

  final RichDoc? doc;
  final String? customTitle;
  final String? customId;
  final Future<Uint8List> Function()? customRender;
  final String? customDetails;
  final Size? customPageSize;

  String get title => doc?.title ?? customTitle!;

  @override
  State<DocPreviewScreen> createState() => _DocPreviewScreenState();
}

class _DocPreviewScreenState extends State<DocPreviewScreen> {
  Uint8List? _bytes;
  int _pageCount = 0;
  Object? _error;
  LibraryItem? _saved;

  @override
  void initState() {
    super.initState();
    _render();
  }

  Future<void> _render() async {
    try {
      final bytes = await (widget.customRender?.call() ?? DocRenderService.render(widget.doc!));
      final pdf = sf.PdfDocument(inputBytes: bytes);
      final count = pdf.pages.count;
      pdf.dispose();
      if (mounted) {
        setState(() {
          _bytes = bytes;
          _pageCount = count;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  String get _fileName {
    final t = sanitizeFileName(widget.title.trim());
    return '${t.isEmpty ? 'document' : t}.pdf';
  }

  Future<LibraryItem> _saveToLibrary() async {
    if (_saved != null) return _saved!;
    final repo = context.read<LibraryRepository>();
    return _saved = await repo.addBytes(_bytes!, _fileName);
  }

  Future<String> _tempFile() async {
    final f = File(p.join(AppPaths.instance.work.path, _fileName));
    await writeFileAtomic(f, _bytes!);
    return f.path;
  }

  Future<void> _exportImages() async {
    final l = AppLocalizations.of(context);
    final path = await _tempFile();
    if (!mounted) return;
    // Exactly 2480 × 3508 px for A4 at 300 DPI; big posters get a lower DPI
    // so the images stay within phone memory.
    final page = widget.customPageSize ?? widget.doc!.setup.pageSize;
    final dpi = PageSetup.exportDpiFor(page);
    final px = PageSetup.pixelSize(page, dpi);
    final files = await runWithProgress(
      context,
      () => PdfRenderService.exportImages(
        PdfInput(path),
        pages: [for (var i = 1; i <= _pageCount; i++) i],
        format: ExportImageFormat.png,
        dpi: dpi,
        exactPixels: px,
      ),
    );
    if (files == null || files.isEmpty || !mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l.imagesExportedSize(files.length, '\u2066${px.width} × ${px.height}\u2069'),
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 150,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final f in files)
                      Padding(
                        padding: const EdgeInsets.all(4),
                        child: DecoratedBox(
                          decoration: BoxDecoration(border: Border.all(color: Colors.black12)),
                          child: Image.file(f, height: 140, cacheHeight: 280),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => FileActions.share([for (final f in files) f.path]),
                icon: const Icon(Icons.share_outlined),
                label: Text(l.shareAll),
              ),
              if (files.length == 1) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => FileActions.saveToDevice(ctx, files.first.path),
                  icon: const Icon(Icons.save_alt),
                  label: Text(l.actionSaveToDevice),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final ready = _bytes != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.preview),
        actions: [
          IconButton(
            tooltip: l.actionShare,
            onPressed: ready ? () async => FileActions.share([await _tempFile()]) : null,
            icon: const Icon(Icons.share_outlined),
          ),
          PopupMenuButton<String>(
            tooltip: l.moreActions,
            enabled: ready,
            onSelected: (v) async {
              // Print sits in the menu: beside the title, share, the menu
              // and «save to library» fill a phone's app bar.
              if (v == 'print') {
                await Printing.layoutPdf(onLayout: (_) async => _bytes!, name: widget.title);
              } else if (v == 'images') {
                await _exportImages();
              } else if (v == 'export') {
                final o = await showExportOptionsSheet(context, pageCount: _pageCount);
                if (o == null || !context.mounted) return;
                final path = await _tempFile();
                if (context.mounted) await runExport(context, PdfInput(path), o, widget.title, _pageCount);
              } else if (v == 'device') {
                final path = await _tempFile();
                if (context.mounted) await FileActions.saveToDevice(context, path);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'print',
                child: ListTile(leading: const Icon(Icons.print_outlined), title: Text(l.actionPrint)),
              ),
              PopupMenuItem(
                value: 'device',
                child: ListTile(leading: const Icon(Icons.save_alt), title: Text(l.actionSaveToDevice)),
              ),
              PopupMenuItem(
                value: 'export',
                child: ListTile(leading: const Icon(Icons.ios_share), title: Text(l.exportOptions)),
              ),
              PopupMenuItem(
                value: 'images',
                child: ListTile(
                  leading: const Icon(Icons.image_outlined),
                  title: Text(l.exportImages300('\u2066300 DPI\u2069')),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FilledButton.icon(
              onPressed: ready
                  ? () async {
                      final item = await _saveToLibrary();
                      if (context.mounted) FileActions.showResult(context, item);
                    }
                  : null,
              icon: const Icon(Icons.library_add_outlined),
              label: Text(l.saveToLibrary),
            ),
          ),
        ],
      ),
      body: _error != null
          ? Center(
              child: Padding(padding: const EdgeInsets.all(24), child: Text(friendlyErrorMessage(l, _error!))),
            )
          : !ready
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [const CircularProgressIndicator(), const SizedBox(height: 12), Text(l.rendering)],
              ),
            )
          : Column(
              children: [
                Expanded(
                  child: rx.PdfViewer.data(
                    _bytes!,
                    sourceName: 'doc-${widget.doc?.id ?? widget.customId}-${_bytes.hashCode}',
                    params: const rx.PdfViewerParams(backgroundColor: Color(0xFF9E9E9E)),
                  ),
                ),
                // What will print: page count, orientation and A4 size.
                Material(
                  color: Theme.of(context).colorScheme.surfaceContainer,
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      child: Row(
                        children: [
                          const Icon(Icons.description_outlined, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              l.printPreviewInfo(
                                l.pages(_pageCount),
                                widget.customDetails ??
                                    '${widget.doc!.setup.landscape ? l.landscape : l.portrait} · '
                                        '${pageDetailsText(l, widget.doc!.setup)}',
                              ),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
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
}
