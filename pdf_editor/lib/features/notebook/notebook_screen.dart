import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/notebook/notebook_model.dart';
import '../../core/notebook/notebook_repository.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/reveal_selected.dart';
import 'note_page_screen.dart';
import 'notebooks_screen.dart';
import 'tasks_screen.dart';

/// A notebook: its coloured sections as tabs, the chosen section's pages
/// (subpages indented) below.
class NotebookScreen extends StatefulWidget {
  const NotebookScreen({super.key, required this.notebookId});
  final String notebookId;

  @override
  State<NotebookScreen> createState() => _NotebookScreenState();
}

class _NotebookScreenState extends State<NotebookScreen> {
  String? _sectionId;

  NotebookRepository get _repo => context.read<NotebookRepository>();

  Future<void> _open(String pageId) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => NotePageScreen(pageId: pageId)));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final nb = context.watch<NotebookRepository>().byId(widget.notebookId);
    if (nb == null) return const Scaffold();
    final section = nb.sections.firstWhere((s) => s.id == _sectionId, orElse: () => nb.sections.first);
    final rtl = Directionality.of(context) == TextDirection.rtl;

    return Scaffold(
      appBar: AppBar(
        title: Text(nb.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: SizedBox(
            height: 52,
            child: ListView(
              key: const ValueKey('note-sections'),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              children: [
                for (final s in nb.sections)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: RevealWhenSelected(
                      selected: s.id == section.id,
                      child: GestureDetector(
                        onLongPress: () => _sectionMenu(nb, s),
                        child: ChoiceChip(
                          key: ValueKey('section-${s.id}'),
                          avatar: CircleAvatar(backgroundColor: s.color, radius: 7),
                          label: Text(s.title),
                          selected: s.id == section.id,
                          selectedColor: s.color.withValues(alpha: 0.25),
                          side: BorderSide(color: s.color, width: s.id == section.id ? 2 : 1),
                          onSelected: (_) => setState(() => _sectionId = s.id),
                        ),
                      ),
                    ),
                  ),
                ActionChip(
                  key: const ValueKey('new-section'),
                  avatar: const Icon(Icons.add, size: 18),
                  label: Text(l.newSection),
                  onPressed: () async {
                    final s = await _repo.addSection(nb, l.untitledSection);
                    setState(() => _sectionId = s.id);
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            key: const ValueKey('open-tasks'),
            tooltip: l.tasksTitle,
            icon: const Icon(Icons.checklist_rtl),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TasksScreen(notebookId: nb.id))),
          ),
          IconButton(
            key: const ValueKey('section-menu'),
            tooltip: l.sectionOptions,
            icon: const Icon(Icons.more_vert),
            onPressed: () => _sectionMenu(nb, section),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('new-page'),
        onPressed: () async {
          final ref = await _repo.addPage(nb, section, rtl: rtl);
          await _open(ref.id);
        },
        icon: const Icon(Icons.note_add_outlined),
        label: Text(l.newPage),
      ),
      body: Container(
        decoration: BoxDecoration(
          border: BorderDirectional(start: BorderSide(color: section.color, width: 6)),
        ),
        child: section.pages.isEmpty
            ? Center(child: Text(l.sectionEmpty))
            : ListView(
                padding: const EdgeInsets.only(bottom: 96),
                children: [
                  for (final (i, ref) in section.pages.indexed)
                    ListTile(
                      key: ValueKey('page-${ref.id}'),
                      contentPadding: EdgeInsetsDirectional.only(start: 16 + 28.0 * ref.level, end: 4),
                      leading: Icon(
                        ref.level == 0 ? Icons.description_outlined : Icons.subdirectory_arrow_left,
                        color: section.color,
                        textDirection: rtl ? TextDirection.ltr : TextDirection.rtl,
                      ),
                      title: Text(
                        ref.title.trim().isEmpty ? l.untitledPage : ref.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ref.level == 0 ? t.textTheme.titleSmall : null,
                      ),
                      onTap: () => _open(ref.id),
                      trailing: PopupMenuButton<String>(
                        key: ValueKey('page-menu-$i'),
                        onSelected: (v) => _pageAction(nb, section, ref, v, rtl),
                        itemBuilder: (_) => [
                          if (ref.level == 0)
                            PopupMenuItem(value: 'sub', key: const ValueKey('page-sub'), child: Text(l.newSubpage)),
                          if (ref.level == 0 && i > 0)
                            PopupMenuItem(
                              value: 'indent',
                              key: const ValueKey('page-indent'),
                              child: Text(l.pageMakeSub),
                            ),
                          if (ref.level == 1)
                            PopupMenuItem(
                              value: 'outdent',
                              key: const ValueKey('page-outdent'),
                              child: Text(l.pagePromote),
                            ),
                          PopupMenuItem(value: 'up', key: const ValueKey('page-up'), child: Text(l.moveUp)),
                          PopupMenuItem(value: 'down', key: const ValueKey('page-down'), child: Text(l.moveDown)),
                          PopupMenuItem(
                            value: 'delete',
                            key: const ValueKey('page-delete'),
                            child: Text(l.actionDelete),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  Future<void> _pageAction(Notebook nb, NoteSection s, PageRef ref, String v, bool rtl) async {
    final l = AppLocalizations.of(context);
    switch (v) {
      case 'sub':
        final sub = await _repo.addPage(nb, s, after: ref.id, sub: true, rtl: rtl);
        await _open(sub.id);
        return;
      case 'indent':
        NotebookOps.indent(s, ref.id);
      case 'outdent':
        NotebookOps.outdent(s, ref.id);
      case 'up':
        NotebookOps.move(s, ref.id, -1);
      case 'down':
        NotebookOps.move(s, ref.id, 1);
      case 'delete':
        if (!await confirm(context, l.deletePageConfirm)) return;
        await _repo.deletePage(nb, s, ref.id);
        return;
    }
    await _repo.save(nb);
  }

  Future<void> _sectionMenu(Notebook nb, NoteSection s) async {
    final l = AppLocalizations.of(context);
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('section-rename'),
              leading: const Icon(Icons.edit_outlined),
              title: Text(l.actionRename),
              onTap: () => Navigator.pop(c, 'rename'),
            ),
            ListTile(
              key: const ValueKey('section-color'),
              leading: Icon(Icons.circle, color: s.color),
              title: Text(l.notebookColor),
              onTap: () => Navigator.pop(c, 'color'),
            ),
            if (nb.sections.length > 1)
              ListTile(
                key: const ValueKey('section-delete'),
                leading: const Icon(Icons.delete_outline),
                title: Text(l.actionDelete),
                onTap: () => Navigator.pop(c, 'delete'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || v == null) return;
    switch (v) {
      case 'rename':
        final name = await promptText(context, l.actionRename, s.title);
        if (name == null || name.trim().isEmpty) return;
        s.title = name.trim();
      case 'color':
        final c = await pickSwatch(context, s.color);
        if (c == null) return;
        s.color = c;
      case 'delete':
        if (!mounted || !await confirm(context, l.deleteSectionConfirm)) return;
        await _repo.deleteSection(nb, s);
        setState(() => _sectionId = null);
        return;
    }
    await _repo.save(nb);
  }
}
