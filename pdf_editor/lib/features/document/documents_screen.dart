import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/settings_controller.dart';
import '../../core/document/doc_model.dart';
import '../../core/document/doc_repository.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import 'doc_editor_screen.dart';
import 'doc_preview_screen.dart';

/// Drafts of A4 documents created in the app.
class DocumentsScreen extends StatelessWidget {
  const DocumentsScreen({super.key});

  Future<void> _create(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final repo = context.read<DocRepository>();
    final doc = repo.create(
      title: l.untitledDocument,
      rtl: Directionality.of(context) == TextDirection.rtl,
      fontId: context.read<SettingsController>().defaultFontId,
    );
    await _open(context, doc);
  }

  Future<void> _open(BuildContext context, RichDoc doc) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => DocEditorScreen(docId: doc.id)));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final repo = context.watch<DocRepository>();
    final docs = repo.all;
    final date = DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag()).add_Hm();
    return Scaffold(
      appBar: AppBar(title: Text(l.toolCreateDocument)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _create(context),
        icon: const Icon(Icons.note_add_outlined),
        label: Text(l.newDocument),
      ),
      body: docs.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.description_outlined,
                      size: 72,
                      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 16),
                    Text(l.documentsEmpty, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
              itemCount: docs.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final d = docs[i];
                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: const Icon(Icons.description_outlined, size: 36),
                    title: Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      [date.format(d.updated), if (d.previewText.isNotEmpty) d.previewText].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => _open(context, d),
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) async {
                        switch (v) {
                          case 'export':
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => DocPreviewScreen(doc: d)));
                          case 'rename':
                            final t = await showTextInputDialog(context, title: l.actionRename, initial: d.title);
                            if (t != null && t.trim().isNotEmpty) {
                              d.title = t.trim();
                              await repo.save(d);
                            }
                          case 'duplicate':
                            await repo.duplicate(d, '${d.title} (2)');
                          case 'delete':
                            if (await confirmDialog(
                              context,
                              title: l.deleteDocumentConfirm,
                              confirmLabel: l.actionDelete,
                            )) {
                              await repo.delete(d);
                            }
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'export', child: Text(l.exportPdf)),
                        PopupMenuItem(value: 'rename', child: Text(l.actionRename)),
                        PopupMenuItem(value: 'duplicate', child: Text(l.duplicate)),
                        PopupMenuItem(value: 'delete', child: Text(l.actionDelete)),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
