import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/office/text_export.dart';
import '../../core/storage/app_paths.dart';
import '../../core/utils/format.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import '../../shared/file_actions.dart';
import '../tools/tool_widgets.dart';
import '../../core/utils/safe_io.dart';

/// Exports the text of a PDF to .txt, .docx or .html on the device.
class PdfTextExportScreen extends StatefulWidget {
  const PdfTextExportScreen({super.key});

  @override
  State<PdfTextExportScreen> createState() => _PdfTextExportScreenState();
}

class _PdfTextExportScreenState extends State<PdfTextExportScreen> {
  SelectedPdf? _pdf;
  TextExportFormat _format = TextExportFormat.docx;

  String _label(AppLocalizations l, TextExportFormat f) => switch (f) {
    TextExportFormat.docx => l.exportFormatDocx,
    TextExportFormat.txt => l.exportFormatTxt,
    TextExportFormat.html => l.exportFormatHtml,
  };

  Future<void> _run() async {
    final l = AppLocalizations.of(context);
    final pdf = _pdf!;
    final file = await runWithProgress<File?>(context, () async {
      final pages = await TextExport.extract(pdf.input);
      if (pages.every((t) => t.trim().isEmpty)) return null;
      final out = File(p.join(AppPaths.instance.work.path, '${sanitizeFileName(pdf.baseName)}${_format.extension}'));
      await writeFileAtomic(out, TextExport.build(_format, pdf.baseName, pages));
      return out;
    }, message: l.exportTextReading);
    if (!mounted) return;
    if (file == null) {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          icon: const Icon(Icons.document_scanner_outlined),
          title: Text(l.exportTextEmpty),
          content: Text(l.exportTextEmptyHint),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: Text(l.actionOk))],
        ),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.task_alt),
              title: Text(p.basename(file.path)),
              subtitle: Text(formatBytes(file.lengthSync())),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.save_alt),
              title: Text(l.actionSaveToDevice),
              onTap: () async {
                Navigator.pop(c);
                await FileActions.saveToDevice(context, file.path);
              },
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: Text(l.actionShare),
              onTap: () async {
                Navigator.pop(c);
                await FileActions.share([file.path]);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ToolPage(
      title: l.toolTextExport,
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
        SectionTitle(l.exportTextFormat),
        RadioGroup<TextExportFormat>(
          groupValue: _format,
          onChanged: (v) => setState(() => _format = v!),
          child: Column(
            children: [
              for (final f in TextExportFormat.values)
                RadioListTile(
                  value: f,
                  title: Text(_label(l, f)),
                  subtitle: Text(f.extension.substring(1).toUpperCase()),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(l.exportTextNote, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
