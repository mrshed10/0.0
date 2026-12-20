import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../core/pdf/pdf_render_service.dart';
import '../../../core/utils/page_ranges.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../shared/dialogs.dart';
import '../../../shared/file_actions.dart';
import '../tool_widgets.dart';

class PdfToImagesScreen extends StatefulWidget {
  const PdfToImagesScreen({super.key});

  @override
  State<PdfToImagesScreen> createState() => _PdfToImagesScreenState();
}

class _PdfToImagesScreenState extends State<PdfToImagesScreen> {
  SelectedPdf? _pdf;
  ExportImageFormat _format = ExportImageFormat.jpg;
  double _dpi = 150;
  bool _all = true;
  final _ranges = TextEditingController();
  List<File> _results = [];

  Future<void> _run() async {
    final l = AppLocalizations.of(context);
    final pdf = _pdf!;
    List<int> pages;
    if (_all) {
      pages = [for (var i = 1; i <= pdf.pageCount; i++) i];
    } else {
      final parsed = parsePageRanges(_ranges.text, pdf.pageCount);
      if (parsed == null) {
        showSnack(context, l.invalidRanges);
        return;
      }
      pages = parsed.expand((g) => g).toList();
    }
    final files = await runWithProgress(
      context,
      () => PdfRenderService.exportImages(pdf.input, pages: pages, format: _format, dpi: _dpi),
    );
    if (files == null || !mounted) return;
    setState(() => _results = files);
    showSnack(context, l.imagesExported(files.length));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ToolPage(
      title: l.toolPdfToImages,
      actionLabel: l.run,
      onAction: _pdf == null ? null : _run,
      children: [
        PdfSourceCard(
          selected: _pdf,
          onPick: () async {
            final s = await choosePdf(context);
            if (s != null) setState(() => _pdf = s);
          },
        ),
        SectionTitle(l.imageFormat),
        SegmentedButton<ExportImageFormat>(
          segments: const [
            ButtonSegment(value: ExportImageFormat.jpg, label: Text('JPG')),
            ButtonSegment(value: ExportImageFormat.png, label: Text('PNG')),
          ],
          selected: {_format},
          onSelectionChanged: (s) => setState(() => _format = s.first),
        ),
        SectionTitle('${l.resolution}: ${_dpi.round()}'),
        Slider(value: _dpi, min: 72, max: 300, divisions: 19, onChanged: (v) => setState(() => _dpi = v)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _all,
          onChanged: (v) => setState(() => _all = v),
          title: Text(l.allPages),
        ),
        if (!_all)
          TextField(
            controller: _ranges,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: l.pageRanges),
          ),
        if (_results.isNotEmpty) ...[
          SectionTitle(l.imagesExported(_results.length)),
          SizedBox(
            height: 140,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final f in _results)
                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: GestureDetector(
                      onTap: () => FileActions.share([f.path]),
                      child: Image.file(f, height: 130, cacheHeight: 260),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: () => FileActions.share([for (final f in _results) f.path]),
            icon: const Icon(Icons.share_outlined),
            label: Text(l.shareAll),
          ),
        ],
      ],
    );
  }
}
