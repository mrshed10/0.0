import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/pdf/pdf_page_service.dart';
import '../../../core/storage/library_repository.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../shared/dialogs.dart';
import '../tool_widgets.dart';

class MergeScreen extends StatefulWidget {
  const MergeScreen({super.key});

  @override
  State<MergeScreen> createState() => _MergeScreenState();
}

class _MergeScreenState extends State<MergeScreen> {
  final List<SelectedPdf> _files = [];
  final _name = TextEditingController(text: 'merged');

  Future<void> _addFromDevice() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    if (!mounted) return;
    final repo = context.read<LibraryRepository>();
    for (final f in files) {
      if (f.path == null) continue;
      final item = await repo.add(f.path!, displayName: f.name);
      if (!mounted) return;
      final s = await selectPath(context, item.path);
      if (s != null) setState(() => _files.add(s));
    }
  }

  Future<void> _addFromLibrary() async {
    final s = await choosePdf(context);
    if (s != null) setState(() => _files.add(s));
  }

  Future<void> _run() async {
    final l = AppLocalizations.of(context);
    if (_files.length < 2) {
      showSnack(context, l.mergeNeedTwo);
      return;
    }
    final bytes = await runWithProgress(context, () => PdfPageService.merge([for (final f in _files) f.input]));
    if (bytes != null && mounted) await saveToolOutput(context, bytes, '${_name.text.trim()}.pdf');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ToolPage(
      title: l.toolMerge,
      actionLabel: l.run,
      onAction: _files.length >= 2 ? _run : null,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _addFromDevice,
                icon: const Icon(Icons.folder_open),
                label: Text(l.actionPickFiles),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _addFromLibrary,
                icon: const Icon(Icons.library_books_outlined),
                label: Text(l.navLibrary),
              ),
            ),
          ],
        ),
        SectionTitle(l.selectedFiles(_files.length)),
        ReorderableListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: true,
          onReorderItem: (a, b) => setState(() {
            _files.insert(b, _files.removeAt(a));
          }),
          children: [
            for (var i = 0; i < _files.length; i++)
              Card(
                key: ObjectKey(_files[i]),
                child: ListTile(
                  leading: CircleAvatar(child: Text('${i + 1}')),
                  title: Text(_files[i].name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(l.pages(_files[i].pageCount)),
                  trailing: IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => _files.removeAt(i)),
                  ),
                ),
              ),
          ],
        ),
        SectionTitle(l.outputName),
        TextField(
          controller: _name,
          decoration: const InputDecoration(suffixText: '.pdf'),
        ),
      ],
    );
  }
}
