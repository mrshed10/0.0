import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/notebook/note_tags.dart';
import '../../core/notebook/notebook_repository.dart';
import '../../l10n/gen/app_localizations.dart';
import 'note_page_screen.dart';

enum _Status { open, done, all }

/// Every to-do and tagged paragraph of every notebook in one list: filter by
/// state, tag, notebook and section; tick it off, or open its page there.
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key, this.notebookId});

  /// Starts filtered to this notebook.
  final String? notebookId;

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  var _status = _Status.open;

  /// 'todo', a [NoteFlag]'s name, or null for all.
  String? _kind;
  String? _notebook;
  String? _section;

  @override
  void initState() {
    super.initState();
    _notebook = widget.notebookId;
  }

  bool _matchesKind(NoteTag t) => switch (_kind) {
    null => true,
    'todo' => t.todo,
    final k => t.flag?.name == k,
  };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final repo = context.watch<NotebookRepository>();
    final notebooks = repo.all;
    if (_notebook != null && !notebooks.any((n) => n.id == _notebook)) _notebook = null;
    final sections = _notebook == null ? const [] : notebooks.firstWhere((n) => n.id == _notebook).sections;
    if (_section != null && !sections.any((s) => s.id == _section)) _section = null;

    final scoped = [
      for (final e in repo.tasks())
        if ((_notebook == null || e.notebook.id == _notebook) &&
            (_section == null || e.section.id == _section) &&
            _matchesKind(e.tag))
          e,
    ];
    final open = scoped.where((e) => !e.tag.done).length;
    final shown = [
      for (final e in scoped)
        if (_status == _Status.all || (_status == _Status.done) == e.tag.done) e,
    ];

    return Scaffold(
      appBar: AppBar(title: Text(l.tasksTitle)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: SegmentedButton<_Status>(
              segments: [
                ButtonSegment(
                  value: _Status.open,
                  label: Text(l.tasksOpen, key: const ValueKey('tasks-open')),
                ),
                ButtonSegment(
                  value: _Status.done,
                  label: Text(l.tasksDone, key: const ValueKey('tasks-done')),
                ),
                ButtonSegment(
                  value: _Status.all,
                  label: Text(l.tasksAll, key: const ValueKey('tasks-all')),
                ),
              ],
              selected: {_status},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => _status = v.first),
            ),
          ),
          // All five fit on a phone in two rows: no filter hides off screen.
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final (kind, icon, color, label) in [
                  (null, Icons.label_outline, t.colorScheme.onSurfaceVariant, l.tasksAllTags),
                  ('todo', Icons.check_box_outlined, TagGlyphs.todoColor, l.tagTodo),
                  ('important', Icons.star_rounded, TagGlyphs.importantColor, l.tagImportant),
                  ('question', Icons.help_rounded, TagGlyphs.questionColor, l.tagQuestion),
                  ('later', Icons.schedule_rounded, TagGlyphs.laterColor, l.tagLater),
                ])
                  ChoiceChip(
                    key: ValueKey('filter-${kind ?? 'any'}'),
                    avatar: Icon(icon, size: 18, color: color),
                    label: Text(label),
                    selected: _kind == kind,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _kind = kind),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButton<String?>(
                    key: const ValueKey('filter-notebook'),
                    isExpanded: true,
                    value: _notebook,
                    items: [
                      DropdownMenuItem(value: null, child: Text(l.tasksAllNotebooks)),
                      for (final n in notebooks)
                        DropdownMenuItem(
                          value: n.id,
                          child: Text(n.title, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() {
                      _notebook = v;
                      _section = null;
                    }),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButton<String?>(
                    key: const ValueKey('filter-section'),
                    isExpanded: true,
                    value: _section,
                    items: [
                      DropdownMenuItem(value: null, child: Text(l.tasksAllSections)),
                      for (final s in sections)
                        DropdownMenuItem(
                          value: s.id,
                          child: Row(
                            children: [
                              CircleAvatar(radius: 5, backgroundColor: s.color),
                              const SizedBox(width: 6),
                              Flexible(child: Text(s.title, overflow: TextOverflow.ellipsis)),
                            ],
                          ),
                        ),
                    ],
                    onChanged: sections.isEmpty ? null : (v) => setState(() => _section = v),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Text(
              l.tasksSummary(open, scoped.length - open),
              key: const ValueKey('tasks-summary'),
              style: t.textTheme.bodySmall,
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: shown.isEmpty
                ? Center(child: Text(l.tasksEmpty))
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: shown.length,
                    itemBuilder: (context, i) => _TaskTile(entry: shown[i]),
                  ),
          ),
        ],
      ),
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.entry});
  final TaskEntry entry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final e = entry;
    final id = '${e.page.id}-${e.tag.paragraph}';
    final page = e.page.title.trim().isEmpty ? l.untitledPage : e.page.title;
    final text = e.text.trim().isEmpty ? l.tasksEmptyParagraph : e.text.trim();
    return ListTile(
      key: ValueKey('task-$id'),
      leading: Checkbox(
        key: ValueKey('task-check-$id'),
        value: e.tag.done,
        activeColor: TagGlyphs.doneColor,
        onChanged: (v) => context.read<NotebookRepository>().setDone(e.page.id, e.tag.paragraph, v ?? false),
      ),
      title: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textDirection: e.page.rtl ? TextDirection.rtl : TextDirection.ltr,
        style: e.tag.done ? TextStyle(color: TagGlyphs.doneText, decoration: TextDecoration.lineThrough) : null,
      ),
      subtitle: Row(
        children: [
          CircleAvatar(radius: 5, backgroundColor: e.section.color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '${e.notebook.title} › ${e.section.title} › $page',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.textTheme.bodySmall,
            ),
          ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (e.tag.todo) const Icon(Icons.check_box_outlined, size: 20, color: TagGlyphs.todoColor),
          if (e.tag.flag != null)
            Icon(
              switch (e.tag.flag!) {
                NoteFlag.important => Icons.star_rounded,
                NoteFlag.question => Icons.help_rounded,
                NoteFlag.later => Icons.schedule_rounded,
              },
              size: 20,
              color: TagGlyphs.flagColor(e.tag.flag!),
            ),
        ],
      ),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => NotePageScreen(pageId: e.page.id, focusParagraph: e.tag.paragraph),
        ),
      ),
    );
  }
}
