import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../storage/hive_store.dart';
import 'note_tags.dart';
import 'notebook_files.dart';
import 'notebook_model.dart';
import 'paper.dart';

/// Stores notebooks: their structure in one box, page content in another.
class NotebookRepository extends ChangeNotifier {
  static const _uuid = Uuid();

  String newId() => _uuid.v4();

  List<Notebook> get all {
    final list = [for (final m in HiveStore.notebooks.values) Notebook.fromMap(m)];
    list.sort((a, b) => b.updated.compareTo(a.updated));
    return list;
  }

  Notebook? byId(String id) {
    final m = HiveStore.notebooks.get(id);
    return m == null ? null : Notebook.fromMap(m);
  }

  NotePage? page(String id) {
    final m = HiveStore.notePages.get(id);
    return m == null ? null : NotePage.fromMap(m);
  }

  /// A notebook with one section holding one empty page.
  Notebook create({
    required String title,
    required String sectionTitle,
    required bool rtl,
    Color color = const Color(0xFF6A1B9A),
    PaperSpec? paper,
  }) {
    final nb = Notebook(id: newId(), title: title, updated: DateTime.now(), color: color);
    final s = NoteSection(id: newId(), title: sectionTitle, color: NotebookOps.sectionColors.first);
    nb.sections.add(s);
    final page = _newPage(rtl, paper);
    s.pages.add(PageRef(id: page.id));
    HiveStore.notePages.put(page.id, page.toMap());
    save(nb);
    return nb;
  }

  NotePage _newPage(bool rtl, PaperSpec? paper) {
    final now = DateTime.now();
    return NotePage(id: newId(), created: now, updated: now, rtl: rtl, paper: paper?.copy());
  }

  Future<void> save(Notebook nb, {bool touch = true}) async {
    if (touch) nb.updated = DateTime.now();
    await HiveStore.notebooks.put(nb.id, nb.toMap());
    notifyListeners();
  }

  /// Saves a page and keeps its title in the notebook's page list.
  Future<void> savePage(NotePage page, {bool touch = true}) async {
    if (touch) page.updated = DateTime.now();
    await HiveStore.notePages.put(page.id, page.toMap());
    for (final nb in all) {
      final s = nb.sectionOf(page.id);
      if (s == null) continue;
      final ref = s.pages.firstWhere((r) => r.id == page.id);
      if (ref.title != page.title) {
        ref.title = page.title;
        await save(nb, touch: touch);
        return;
      }
      break;
    }
    notifyListeners();
  }

  Future<NoteSection> addSection(Notebook nb, String title) async {
    final used = {for (final s in nb.sections) s.color.toARGB32()};
    final color = NotebookOps.sectionColors.firstWhere(
      (c) => !used.contains(c.toARGB32()),
      orElse: () => NotebookOps.sectionColors[nb.sections.length % NotebookOps.sectionColors.length],
    );
    final s = NoteSection(id: newId(), title: title, color: color);
    nb.sections.add(s);
    await save(nb);
    return s;
  }

  Future<void> deleteSection(Notebook nb, NoteSection s) async {
    await HiveStore.notePages.deleteAll([for (final p in s.pages) p.id]);
    nb.sections.removeWhere((e) => e.id == s.id);
    await save(nb);
    await pruneFiles();
  }

  /// A new page after [after] (or at the end), or a subpage under it. The
  /// paper follows the page it is added next to.
  Future<PageRef> addPage(Notebook nb, NoteSection s, {String? after, bool sub = false, required bool rtl}) async {
    final near = after == null ? (s.pages.isEmpty ? null : page(s.pages.last.id)) : page(after);
    final p = _newPage(near?.rtl ?? rtl, near?.paper);
    await HiveStore.notePages.put(p.id, p.toMap());
    final ref = PageRef(id: p.id);
    NotebookOps.insertPage(s, ref, after: after, sub: sub);
    await save(nb);
    return ref;
  }

  Future<void> deletePage(Notebook nb, NoteSection s, String id) async {
    await HiveStore.notePages.deleteAll(NotebookOps.removePage(s, id));
    await save(nb);
    await pruneFiles();
  }

  Future<void> delete(Notebook nb) async {
    await HiveStore.notePages.deleteAll(nb.pageIds.toList());
    await HiveStore.notebooks.delete(nb.id);
    notifyListeners();
    await pruneFiles();
  }

  /// Deletes inserted PDFs and pictures no page uses any more.
  Future<int> pruneFiles() =>
      NotebookFiles.prune([for (final m in HiveStore.notePages.values) NotePage.fromMap(m).drawing.files]);

  /// Every tagged paragraph in every notebook, in notebook, section and
  /// page order.
  List<TaskEntry> tasks() {
    final out = <TaskEntry>[];
    for (final nb in all) {
      for (final s in nb.sections) {
        for (final ref in s.pages) {
          final page = this.page(ref.id);
          if (page == null || page.tags.isEmpty) continue;
          final paragraphs = page.text.split('\n');
          for (final t in page.tags) {
            if (t.paragraph >= paragraphs.length) continue;
            out.add(TaskEntry(notebook: nb, section: s, page: page, tag: t, text: paragraphs[t.paragraph]));
          }
        }
      }
    }
    return out;
  }

  /// Ticks or unticks a tagged paragraph.
  Future<void> setDone(String pageId, int paragraph, bool done) async {
    final p = page(pageId);
    if (p == null) return;
    p.tags = NoteTags.setDone(p.tags, paragraph, done);
    await savePage(p, touch: false);
  }
}

/// A tagged paragraph, with where it is.
class TaskEntry {
  const TaskEntry({
    required this.notebook,
    required this.section,
    required this.page,
    required this.tag,
    required this.text,
  });

  final Notebook notebook;
  final NoteSection section;
  final NotePage page;
  final NoteTag tag;

  /// The paragraph's text.
  final String text;
}
