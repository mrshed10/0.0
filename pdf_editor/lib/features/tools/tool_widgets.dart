import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../core/pdf/pdf_input.dart';
import '../../core/fonts/font_manager.dart';
import '../../core/pdf/pdf_page_service.dart';
import '../../core/pdf/pdf_stamp_service.dart';
import '../../core/storage/library_repository.dart';
import '../../core/utils/format.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/file_actions.dart';
import '../../shared/pdf_access.dart';

class SelectedPdf {
  SelectedPdf(this.input, this.name, this.pageCount);
  final PdfInput input;
  final String name;
  final int pageCount;
  String get baseName => p.basenameWithoutExtension(name);
}

/// Lets the user pick a PDF from the library or the device, resolves its
/// password and page count.
Future<SelectedPdf?> choosePdf(BuildContext context) async {
  final l = AppLocalizations.of(context);
  final repo = context.read<LibraryRepository>();
  final path = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.75),
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.folder_open),
              title: Text(l.actionPickFile),
              onTap: () async {
                final f = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
                if (f.isNotEmpty && f.first.path != null && ctx.mounted) {
                  final item = await repo.add(f.first.path!, displayName: f.first.name);
                  if (ctx.mounted) Navigator.pop(ctx, item.path);
                }
              },
            ),
            const Divider(),
            for (final item in repo.items)
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_outlined),
                title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(formatBytes(item.sizeBytes)),
                onTap: () => Navigator.pop(ctx, item.path),
              ),
          ],
        ),
      ),
    ),
  );
  if (path == null || !context.mounted) return null;
  return selectPath(context, path);
}

Future<SelectedPdf?> selectPath(BuildContext context, String path) async {
  final input = await PdfAccess.resolve(context, path);
  if (input == null) return null;
  final count = await PdfPageService.pageCount(input);
  return SelectedPdf(input, p.basename(path), count);
}

/// Card showing the chosen PDF with a button to change it.
class PdfSourceCard extends StatelessWidget {
  const PdfSourceCard({super.key, required this.selected, required this.onPick});
  final SelectedPdf? selected;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = selected;
    return Card(
      child: ListTile(
        leading: const Icon(Icons.picture_as_pdf, size: 36),
        title: Text(s?.name ?? l.actionPickFile, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: s == null ? null : Text('${l.pages(s.pageCount)} • ${formatBytes(fileSize(s.input.path))}'),
        trailing: FilledButton.tonal(onPressed: onPick, child: Text(l.actionPickFile)),
        onTap: onPick,
      ),
    );
  }
}

/// Standard layout for tool screens: centered, max 720 wide, action at bottom.
class ToolPage extends StatelessWidget {
  const ToolPage({super.key, required this.title, required this.children, required this.actionLabel, this.onAction});
  final String title;
  final List<Widget> children;
  final String actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(padding: const EdgeInsets.all(16), children: children),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed: onAction,
                  icon: const Icon(Icons.play_arrow),
                  label: Text(actionLabel),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );
}

/// Saves tool output into the library and offers to open it.
Future<LibraryItem?> saveToolOutput(BuildContext context, Uint8List bytes, String fileName) async {
  final repo = context.read<LibraryRepository>();
  final item = await repo.addBytes(bytes, sanitizeFileName(fileName));
  if (context.mounted) FileActions.showResult(context, item);
  return item;
}

/// Reads a file, returning null on error.
Uint8List? tryRead(String path) {
  try {
    return File(path).readAsBytesSync();
  } catch (_) {
    return null;
  }
}

/// Choice chips for stamp positions.
class PositionSelector extends StatelessWidget {
  const PositionSelector({super.key, required this.value, required this.options, required this.onChanged});
  final StampPosition value;
  final List<StampPosition> options;
  final ValueChanged<StampPosition> onChanged;

  static String label(AppLocalizations l, StampPosition p) => switch (p) {
    StampPosition.topLeft => l.posTopLeft,
    StampPosition.topCenter => l.posTopCenter,
    StampPosition.topRight => l.posTopRight,
    StampPosition.center => l.posCenter,
    StampPosition.bottomLeft => l.posBottomLeft,
    StampPosition.bottomCenter => l.posBottomCenter,
    StampPosition.bottomRight => l.posBottomRight,
    StampPosition.tiled => l.posTiled,
  };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final p in options)
          ChoiceChip(label: Text(label(l, p)), selected: value == p, onSelected: (_) => onChanged(p)),
      ],
    );
  }
}

/// Dropdown of installed fonts, each rendered in its own typeface.
class FontDropdown extends StatelessWidget {
  const FontDropdown({super.key, required this.value, required this.onChanged, this.label});
  final String value;
  final String? label;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final fm = context.watch<FontManager>();
    return DropdownButtonFormField<String>(
      initialValue: fm.byId(value).id,
      decoration: InputDecoration(labelText: label ?? AppLocalizations.of(context).font),
      items: [
        for (final f in fm.all)
          DropdownMenuItem(
            value: f.id,
            child: Text(f.displayName, style: TextStyle(fontFamily: f.family, fontSize: 17)),
          ),
      ],
      onChanged: (v) => onChanged(v!),
    );
  }
}
