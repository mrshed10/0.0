import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/pdf/pdf_input.dart';
import '../core/pdf/pdf_page_service.dart';
import '../core/pdf/pdf_render_service.dart';
import '../core/pdf/pdf_stamp_service.dart';
import '../core/storage/library_repository.dart';
import '../core/utils/format.dart';
import '../core/utils/page_ranges.dart';
import '../l10n/gen/app_localizations.dart';
import 'dialogs.dart';
import 'file_actions.dart';

enum ExportKind { pdfPrint, pdfWeb, png, jpg }

/// What to export: format, quality and pages.
class ExportOptions {
  const ExportOptions({required this.kind, required this.pages, this.dpi = 300, this.quality = 85});
  final ExportKind kind;

  /// 1-based page numbers, in order.
  final List<int> pages;

  /// Image resolution (images and web PDF).
  final int dpi;

  /// JPEG quality 1..100 (JPG images and web PDF).
  final int quality;

  bool get isImages => kind == ExportKind.png || kind == ExportKind.jpg;
}

/// Asks for export options. [currentPage] enables "current page".
Future<ExportOptions?> showExportOptionsSheet(BuildContext context, {required int pageCount, int? currentPage}) {
  return showModalBottomSheet<ExportOptions>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ExportSheet(pageCount: pageCount, currentPage: currentPage),
  );
}

enum _Pages { all, current, range }

class _ExportSheet extends StatefulWidget {
  const _ExportSheet({required this.pageCount, this.currentPage});
  final int pageCount;
  final int? currentPage;

  @override
  State<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<_ExportSheet> {
  ExportKind _kind = ExportKind.pdfPrint;
  int _dpi = 300;
  double _quality = 85;
  _Pages _pages = _Pages.all;
  final _range = TextEditingController();

  @override
  void dispose() {
    _range.dispose();
    super.dispose();
  }

  List<int>? get _pageList => switch (_pages) {
    _Pages.all => [for (var i = 1; i <= widget.pageCount; i++) i],
    _Pages.current => [widget.currentPage ?? 1],
    _Pages.range => parsePageRanges(_range.text, widget.pageCount)?.expand((g) => g).toList(),
  };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final images = _kind == ExportKind.png || _kind == ExportKind.jpg;
    final pages = _pageList;
    Widget kindTile(ExportKind k, IconData icon, String title, String desc) => RadioListTile<ExportKind>(
      value: k,
      contentPadding: EdgeInsets.zero,
      secondary: Icon(icon),
      title: Text(title),
      subtitle: Text(desc),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.exportTitle, style: t.textTheme.titleLarge),
              RadioGroup<ExportKind>(
                groupValue: _kind,
                onChanged: (k) => setState(() => _kind = k!),
                child: Column(
                  children: [
                    kindTile(ExportKind.pdfPrint, Icons.print_outlined, l.exportPdfPrint, l.exportPdfPrintDesc),
                    kindTile(ExportKind.pdfWeb, Icons.public, l.exportPdfWeb, l.exportPdfWebDesc),
                    kindTile(ExportKind.png, Icons.image_outlined, l.exportPng, l.exportPngDesc),
                    kindTile(ExportKind.jpg, Icons.photo_outlined, l.exportJpg, l.exportJpgDesc),
                  ],
                ),
              ),
              if (_kind != ExportKind.pdfPrint) ...[
                const Divider(),
                Text(l.resolution, style: t.textTheme.labelLarge),
                const SizedBox(height: 6),
                SegmentedButton<int>(
                  segments: [
                    for (final d in images ? const [150, 300, 600] : const [72, 110, 150])
                      ButtonSegment(value: d, label: Text('\u2066$d DPI\u2069')),
                  ],
                  selected: {_dpiFor(images)},
                  onSelectionChanged: (v) => setState(() => _dpi = v.first),
                ),
              ],
              if (_kind == ExportKind.jpg || _kind == ExportKind.pdfWeb)
                Row(
                  children: [
                    Text(l.webQuality, style: t.textTheme.labelLarge),
                    Expanded(
                      child: Slider(
                        value: _quality,
                        min: 30,
                        max: 100,
                        divisions: 14,
                        label: '${_quality.round()}',
                        onChanged: (v) => setState(() => _quality = v),
                      ),
                    ),
                    Text('${_quality.round()}%'),
                  ],
                ),
              const Divider(),
              Text(l.exportPages, style: t.textTheme.labelLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [
                  ChoiceChip(
                    label: Text('${l.pagesAll} (${widget.pageCount})'),
                    selected: _pages == _Pages.all,
                    onSelected: (_) => setState(() => _pages = _Pages.all),
                  ),
                  if (widget.currentPage != null)
                    ChoiceChip(
                      label: Text(l.pagesCurrent),
                      selected: _pages == _Pages.current,
                      onSelected: (_) => setState(() => _pages = _Pages.current),
                    ),
                  ChoiceChip(
                    label: Text(l.pagesRange),
                    selected: _pages == _Pages.range,
                    onSelected: (_) => setState(() => _pages = _Pages.range),
                  ),
                ],
              ),
              if (_pages == _Pages.range)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextField(
                    controller: _range,
                    autofocus: true,
                    keyboardType: TextInputType.text,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      hintText: l.pagesRangeHint,
                      border: const OutlineInputBorder(),
                      errorText: _range.text.isNotEmpty && pages == null ? l.invalidPageRange : null,
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: pages == null || pages.isEmpty
                    ? null
                    : () => Navigator.pop(
                        context,
                        ExportOptions(kind: _kind, pages: pages, dpi: _dpiFor(images), quality: _quality.round()),
                      ),
                icon: const Icon(Icons.ios_share),
                label: Text(l.exportAction),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The chosen DPI, falling back to a valid value for the kind.
  int _dpiFor(bool images) {
    final allowed = images ? const [150, 300, 600] : const [72, 110, 150];
    if (allowed.contains(_dpi)) return _dpi;
    return images ? 300 : 110;
  }
}

/// Exports [input] with [o]: PDFs go to the library (with the usual result
/// sheet), images to an export folder with share / save actions.
Future<void> runExport(BuildContext context, PdfInput input, ExportOptions o, String baseName, int pageCount) async {
  final l = AppLocalizations.of(context);
  final repo = context.read<LibraryRepository>();
  final all = o.pages.length == pageCount && [for (var i = 0; i < pageCount; i++) o.pages[i] == i + 1].every((b) => b);

  if (o.isImages) {
    final files = await runWithProgress(
      context,
      () => PdfRenderService.exportImages(
        input,
        pages: o.pages,
        format: o.kind == ExportKind.png ? ExportImageFormat.png : ExportImageFormat.jpg,
        dpi: o.dpi.toDouble(),
        jpegQuality: o.quality,
      ),
      message: l.processing,
    );
    if (files == null || files.isEmpty || !context.mounted) return;
    await showImagesResult(context, files);
    return;
  }

  final bytes = await runWithProgress(context, () async {
    var src = input;
    if (!all) {
      // Only the chosen pages (lossless copy).
      final part = (await PdfPageService.extractGroups(input, [o.pages])).first;
      final tmp = File('${Directory.systemTemp.path}/export-${DateTime.now().microsecondsSinceEpoch}.pdf');
      await tmp.writeAsBytes(part, flush: true);
      src = PdfInput(tmp.path);
    }
    final Uint8List out = o.kind == ExportKind.pdfPrint
        ? PdfStampService.compressLossless(src)
        : await PdfStampService.compressStrong(src, dpi: o.dpi.toDouble(), quality: o.quality);
    if (src != input) await File(src.path).delete();
    return out;
  }, message: l.processing);
  if (bytes == null || !context.mounted) return;
  final suffix = o.kind == ExportKind.pdfPrint ? 'print' : 'web';
  final item = await repo.addBytes(bytes, sanitizeFileName('$baseName ($suffix).pdf'));
  if (!context.mounted) return;
  showSnack(context, l.exportedFile('\u2066${formatBytes(bytes.length)}\u2069'));
  FileActions.showResult(context, item);
}

/// Thumbnails of exported images with share and save actions.
Future<void> showImagesResult(BuildContext context, List<File> files, {String? title}) {
  final l = AppLocalizations.of(context);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title ?? l.imagesExported(files.length), style: Theme.of(ctx).textTheme.titleMedium),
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
