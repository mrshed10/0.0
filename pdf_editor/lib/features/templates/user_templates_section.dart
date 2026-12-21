import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../core/pdf/overlay_items.dart';
import '../../core/storage/app_paths.dart';
import '../../core/storage/library_repository.dart';
import '../../core/templates/user_templates.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import '../../shared/link_import.dart';
import '../editor/editor_screen.dart';
import '../editor/studio_project.dart';

/// Imports a design template (PDF, DOCX or image) from the device or a link.
Future<UserTemplate?> importDesignTemplate(BuildContext context) async {
  final l = AppLocalizations.of(context);
  final repo = context.read<UserTemplateRepository>();
  final source = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(title: Text(l.tplImport), subtitle: Text(l.tplImportHint)),
          ListTile(
            leading: const Icon(Icons.folder_open_outlined),
            title: Text(l.importFromDevice),
            onTap: () => Navigator.pop(c, 'device'),
          ),
          ListTile(
            leading: const Icon(Icons.link),
            title: Text(l.importFromLink),
            subtitle: Text(l.importFromLinkNote),
            onTap: () => Navigator.pop(c, 'link'),
          ),
        ],
      ),
    ),
  );
  if (source == null || !context.mounted) return null;
  Uint8List? bytes;
  var name = '';
  if (source == 'device') {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'docx', 'png', 'jpg', 'jpeg', 'webp'],
    );
    final f = files.firstOrNull;
    if (f == null || f.path == null) return null;
    bytes = await File(f.path!).readAsBytes();
    name = f.name;
  } else {
    final f = await downloadFromLink(context, title: l.tplImport);
    bytes = f?.bytes;
    name = f?.fileName ?? '';
  }
  if (bytes == null || !context.mounted) return null;
  String? error;
  final data = bytes;
  final t = await runWithProgress<UserTemplate?>(context, () async {
    try {
      return await repo.import(data, name);
    } on TemplateImportException catch (e) {
      error = switch (e.reason) {
        'encrypted' => l.tplImportEncrypted,
        'empty' => l.tplImportEmpty,
        _ => l.tplImportUnsupported,
      };
      return null;
    }
  });
  if (!context.mounted) return null;
  if (error != null) showSnack(context, error!);
  if (t != null) showSnack(context, l.tplImported(t.name));
  return t;
}

/// Opens a copy of [t] in the layers studio; the template stays unchanged.
Future<void> openDesignTemplate(BuildContext context, UserTemplate t) async {
  final l = AppLocalizations.of(context);
  final fileName = '${t.name} ${fileStamp()}.pdf';
  if (t.kind == UserTemplateKind.pdf) {
    final lib = context.read<LibraryRepository>();
    final item = await lib.addBytes(await File(t.path).readAsBytes(), fileName);
    if (!context.mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => EditorScreen(item: item)));
    return;
  }
  // Image: a page with the picture's proportions, the picture on a
  // background layer and an empty layer for the user's own content.
  final copy = p.join(AppPaths.instance.assets.path, 'tpl-${const Uuid().v4()}${p.extension(t.path)}');
  await File(t.path).copy(copy);
  const w = 595.28;
  final h = t.width > 0 ? (w * t.height / t.width).clamp(200.0, 2400.0) : 841.89;
  if (!context.mounted) return;
  await openStudioProject(
    context,
    fileName: fileName,
    pages: [Size(w, h)],
    layers: [
      StudioLayer(l.tplLayerBackground, [
        ImageItem(id: const Uuid().v4(), page: 1, rect: Rect.fromLTWH(0, 0, w, h), imagePath: copy),
      ]),
      StudioLayer(l.tplLayerContent, []),
    ],
  );
}

/// "My templates": imported designs, shown above the built-in templates.
class UserTemplatesSection extends StatelessWidget {
  const UserTemplatesSection({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final repo = context.watch<UserTemplateRepository>();
    final items = repo.items;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(l.tplMine, style: t.textTheme.titleMedium)),
              const SizedBox(width: 8),
              Flexible(
                child: FilledButton.tonalIcon(
                  onPressed: () async {
                    final tpl = await importDesignTemplate(context);
                    if (tpl != null && context.mounted) await openDesignTemplate(context, tpl);
                  },
                  icon: const Icon(Icons.file_download_outlined),
                  label: Text(l.tplImport, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            Text(l.tplMineEmpty, style: t.textTheme.bodySmall)
          else
            SizedBox(
              height: 178,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => _TemplateCard(template: items[i]),
              ),
            ),
        ],
      ),
    );
  }
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({required this.template});
  final UserTemplate template;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final thumb = template.thumbPath;
    return SizedBox(
      width: 120,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openDesignTemplate(context, template),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ColoredBox(
                  color: t.colorScheme.surfaceContainerHighest,
                  child: thumb != null && File(thumb).existsSync()
                      ? Image.file(File(thumb), fit: BoxFit.cover, cacheWidth: 300)
                      : Icon(Icons.dashboard_customize_outlined, size: 40, color: t.colorScheme.primary),
                ),
              ),
              Row(
                children: [
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      template.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.labelMedium,
                    ),
                  ),
                  PopupMenuButton<String>(
                    padding: EdgeInsets.zero,
                    iconSize: 18,
                    onSelected: (v) async {
                      final repo = context.read<UserTemplateRepository>();
                      if (v == 'open') {
                        await openDesignTemplate(context, template);
                      } else if (v == 'rename') {
                        final name = await showTextInputDialog(context, title: l.rename, initial: template.name);
                        if (name != null && name.trim().isNotEmpty) await repo.rename(template, name);
                      } else if (v == 'delete') {
                        final ok = await confirmDialog(
                          context,
                          title: l.tplDeleteConfirm,
                          confirmLabel: l.actionDelete,
                        );
                        if (ok) await repo.delete(template);
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'open', child: Text(l.tplOpenInStudio)),
                      PopupMenuItem(value: 'rename', child: Text(l.rename)),
                      PopupMenuItem(value: 'delete', child: Text(l.actionDelete)),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
