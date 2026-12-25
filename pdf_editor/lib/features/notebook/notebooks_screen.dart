import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/notebook/notebook_model.dart';
import '../../core/notebook/notebook_repository.dart';
import '../../l10n/gen/app_localizations.dart';
import 'notebook_screen.dart';
import 'tasks_screen.dart';
import 'note_export.dart';

/// All notebooks.
class NotebooksScreen extends StatelessWidget {
  const NotebooksScreen({super.key});

  static Future<void> create(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final repo = context.read<NotebookRepository>();
    final nb = repo.create(title: l.untitledNotebook, sectionTitle: l.untitledSection, rtl: rtl);
    await Navigator.push(context, MaterialPageRoute(builder: (_) => NotebookScreen(notebookId: nb.id)));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final repo = context.watch<NotebookRepository>();
    final all = repo.all;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.toolNotebooks),
        actions: [
          IconButton(
            key: const ValueKey('open-tasks'),
            tooltip: l.tasksTitle,
            icon: const Icon(Icons.checklist_rtl),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TasksScreen())),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('new-notebook'),
        onPressed: () => create(context),
        icon: const Icon(Icons.add),
        label: Text(l.newNotebook),
      ),
      body: all.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(l.notebooksEmpty, textAlign: TextAlign.center),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 96),
              children: [for (final nb in all) _NotebookTile(nb: nb)],
            ),
    );
  }
}

class _NotebookTile extends StatelessWidget {
  const _NotebookTile({required this.nb});
  final Notebook nb;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final repo = context.read<NotebookRepository>();
    return Card(
      child: ListTile(
        key: ValueKey('notebook-${nb.id}'),
        leading: Container(
          width: 14,
          height: 44,
          decoration: BoxDecoration(color: nb.color, borderRadius: BorderRadius.circular(3)),
        ),
        title: Text(nb.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [for (final s in nb.sections) s.title].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => NotebookScreen(notebookId: nb.id))),
        trailing: PopupMenuButton<String>(
          onSelected: (v) async {
            switch (v) {
              case 'rename':
                final t = await promptText(context, l.actionRename, nb.title);
                if (t != null && t.trim().isNotEmpty) {
                  nb.title = t.trim();
                  await repo.save(nb);
                }
              case 'color':
                final c = await pickSwatch(context, nb.color);
                if (c != null) {
                  nb.color = c;
                  await repo.save(nb);
                }
              case 'docx':
                final locale = Localizations.maybeLocaleOf(context);
                await NoteExport.share(context, nb.title, () => NoteExport.notebookDocx(nb, repo, l, locale: locale));
              case 'delete':
                if (await confirm(context, l.deleteNotebookConfirm)) await repo.delete(nb);
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'rename', child: Text(l.actionRename)),
            PopupMenuItem(value: 'color', child: Text(l.notebookColor)),
            PopupMenuItem(value: 'docx', child: Text(l.exportWordDocx)),
            PopupMenuItem(value: 'delete', child: Text(l.actionDelete)),
          ],
        ),
      ),
    );
  }
}

/// Asks for a line of text.
Future<String?> promptText(BuildContext context, String title, String initial) {
  final l = AppLocalizations.of(context);
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(
        key: const ValueKey('prompt-field'),
        controller: c,
        autofocus: true,
        onSubmitted: (v) => Navigator.pop(d, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: Text(l.actionCancel)),
        FilledButton(
          key: const ValueKey('prompt-ok'),
          onPressed: () => Navigator.pop(d, c.text),
          child: Text(l.actionOk),
        ),
      ],
    ),
  ).whenComplete(c.dispose);
}

Future<bool> confirm(BuildContext context, String message) async {
  final l = AppLocalizations.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: Text(l.actionCancel)),
        FilledButton(
          key: const ValueKey('confirm-ok'),
          onPressed: () => Navigator.pop(d, true),
          child: Text(l.actionDelete),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// One of the section colours.
Future<Color?> pickSwatch(BuildContext context, Color current) => showModalBottomSheet<Color>(
  context: context,
  showDragHandle: true,
  builder: (c) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final (i, col) in NotebookOps.sectionColors.indexed)
            InkWell(
              key: ValueKey('swatch-$i'),
              customBorder: const CircleBorder(),
              onTap: () => Navigator.pop(c, col),
              child: CircleAvatar(
                radius: 20,
                backgroundColor: col,
                child: col.toARGB32() == current.toARGB32() ? const Icon(Icons.check, color: Colors.white) : null,
              ),
            ),
        ],
      ),
    ),
  ),
);
