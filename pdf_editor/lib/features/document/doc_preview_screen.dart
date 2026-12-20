import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../core/document/doc_model.dart';
import '../../core/document/doc_render_service.dart';
import '../../core/storage/app_paths.dart';
import '../../core/storage/library_repository.dart';
import '../../core/utils/format.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/file_actions.dart';

/// Renders the document to an A4 PDF and shows it, with save/share/print.
class DocPreviewScreen extends StatefulWidget {
  const DocPreviewScreen({super.key, required this.doc});
  final RichDoc doc;

  @override
  State<DocPreviewScreen> createState() => _DocPreviewScreenState();
}

class _DocPreviewScreenState extends State<DocPreviewScreen> {
  Uint8List? _bytes;
  Object? _error;
  LibraryItem? _saved;

  @override
  void initState() {
    super.initState();
    _render();
  }

  Future<void> _render() async {
    try {
      final bytes = await DocRenderService.render(widget.doc);
      if (mounted) setState(() => _bytes = bytes);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  String get _fileName {
    final t = sanitizeFileName(widget.doc.title.trim());
    return '${t.isEmpty ? 'document' : t}.pdf';
  }

  Future<LibraryItem> _saveToLibrary() async {
    if (_saved != null) return _saved!;
    final repo = context.read<LibraryRepository>();
    return _saved = await repo.addBytes(_bytes!, _fileName);
  }

  Future<String> _tempFile() async {
    final f = File(p.join(AppPaths.instance.work.path, _fileName));
    await f.writeAsBytes(_bytes!, flush: true);
    return f.path;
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
          IconButton(
            tooltip: l.actionPrint,
            onPressed: ready ? () => Printing.layoutPdf(onLayout: (_) async => _bytes!, name: widget.doc.title) : null,
            icon: const Icon(Icons.print_outlined),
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
              child: Padding(padding: const EdgeInsets.all(24), child: Text(l.errorGeneric('$_error'))),
            )
          : !ready
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [const CircularProgressIndicator(), const SizedBox(height: 12), Text(l.rendering)],
              ),
            )
          : rx.PdfViewer.data(
              _bytes!,
              sourceName: 'doc-${widget.doc.id}-${_bytes.hashCode}',
              params: const rx.PdfViewerParams(backgroundColor: Color(0xFF9E9E9E)),
            ),
    );
  }
}
