import 'dart:ui';

import 'note_ink.dart';
import 'note_tags.dart';
import 'paper.dart';

/// A notebook: coloured sections, each a list of pages and subpages.
///
/// The structure (titles, colours, order) is stored apart from page content
/// ([NotePage]), so typing on a page never rewrites the whole notebook.
class Notebook {
  Notebook({
    required this.id,
    required this.title,
    required this.updated,
    this.color = const Color(0xFF6A1B9A),
    List<NoteSection>? sections,
  }) : sections = sections ?? [];

  final String id;
  String title;
  DateTime updated;
  Color color;
  final List<NoteSection> sections;

  /// Every page id in the notebook.
  Iterable<String> get pageIds => [
    for (final s in sections)
      for (final p in s.pages) p.id,
  ];

  /// The section holding page [pageId].
  NoteSection? sectionOf(String pageId) {
    for (final s in sections) {
      if (s.pages.any((p) => p.id == pageId)) return s;
    }
    return null;
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'title': title,
    'updated': updated.millisecondsSinceEpoch,
    'color': color.toARGB32(),
    'sections': [for (final s in sections) s.toMap()],
  };

  static Notebook fromMap(Map m) => Notebook(
    id: m['id'] as String,
    title: m['title'] as String? ?? '',
    updated: DateTime.fromMillisecondsSinceEpoch((m['updated'] as num?)?.toInt() ?? 0),
    color: Color((m['color'] as num?)?.toInt() ?? 0xFF6A1B9A),
    sections: [for (final s in (m['sections'] as List? ?? const [])) NoteSection.fromMap(s as Map)],
  );
}

class NoteSection {
  NoteSection({required this.id, required this.title, required this.color, List<PageRef>? pages}) : pages = pages ?? [];

  final String id;
  String title;
  Color color;

  /// In order; a subpage follows its page.
  final List<PageRef> pages;

  Map<String, Object?> toMap() => {
    'id': id,
    'title': title,
    'color': color.toARGB32(),
    'pages': [for (final p in pages) p.toMap()],
  };

  static NoteSection fromMap(Map m) => NoteSection(
    id: m['id'] as String,
    title: m['title'] as String? ?? '',
    color: Color((m['color'] as num?)?.toInt() ?? 0xFF1565C0),
    pages: [for (final p in (m['pages'] as List? ?? const [])) PageRef.fromMap(p as Map)],
  );
}

/// A page's place in a section. [level] 0 is a page, 1 a subpage.
class PageRef {
  PageRef({required this.id, this.title = '', this.level = 0});
  final String id;
  String title;
  int level;

  Map<String, Object?> toMap() => {'id': id, 'title': title, 'level': level};

  static PageRef fromMap(Map m) =>
      PageRef(id: m['id'] as String, title: m['title'] as String? ?? '', level: (m['level'] as num?)?.toInt() ?? 0);
}

/// A page's content.
class NotePage {
  NotePage({
    required this.id,
    required this.created,
    required this.updated,
    this.title = '',
    this.text = '',
    this.rtl = true,
    this.fontId = 'naskh',
    PaperSpec? paper,
    List<NoteTag>? tags,
    NoteDrawing? drawing,
  }) : paper = paper ?? PaperSpec(),
       tags = tags ?? [],
       drawing = drawing ?? NoteDrawing();

  final String id;
  String title;
  DateTime created;
  DateTime updated;

  /// Paragraphs separated by '\n'.
  String text;

  /// The page's reading direction: alignment and the margin line's side.
  bool rtl;
  String fontId;
  PaperSpec paper;

  /// Tags of paragraphs, at most one per paragraph, in paragraph order.
  List<NoteTag> tags;

  /// Ink, pictures, tables and inserted PDFs.
  NoteDrawing drawing;

  /// Paragraph indexes of finished to-dos (drawn grey and struck through).
  Set<int> get doneTodos => {
    for (final t in tags)
      if (t.todo && t.done) t.paragraph,
  };

  Map<String, Object?> toMap() => {
    'id': id,
    'title': title,
    'created': created.millisecondsSinceEpoch,
    'updated': updated.millisecondsSinceEpoch,
    'text': text,
    'rtl': rtl,
    'font': fontId,
    'paper': paper.toMap(),
    if (tags.isNotEmpty) 'tags': [for (final t in tags) t.toMap()],
    if (!drawing.isEmpty) 'ink': drawing.toMap(),
  };

  static NotePage fromMap(Map m) => NotePage(
    id: m['id'] as String,
    title: m['title'] as String? ?? '',
    created: DateTime.fromMillisecondsSinceEpoch((m['created'] as num?)?.toInt() ?? 0),
    updated: DateTime.fromMillisecondsSinceEpoch((m['updated'] as num?)?.toInt() ?? 0),
    text: m['text'] as String? ?? '',
    rtl: m['rtl'] as bool? ?? true,
    fontId: m['font'] as String? ?? 'naskh',
    paper: m['paper'] is Map ? PaperSpec.fromMap(m['paper'] as Map) : null,
    tags: [
      for (final t in (m['tags'] as List?) ?? const [])
        if (t is Map) NoteTag.fromMap(t),
    ],
    drawing: NoteDrawing.fromMap(m['ink'] as Map?),
  );
}

/// Structure edits, kept free of storage so they can be tested directly.
class NotebookOps {
  /// Section colours offered, as in OneNote's tabs.
  static const sectionColors = [
    Color(0xFF1565C0),
    Color(0xFFC62828),
    Color(0xFF2E7D32),
    Color(0xFFEF6C00),
    Color(0xFF6A1B9A),
    Color(0xFF00838F),
    Color(0xFFAD1457),
    Color(0xFF5D4037),
  ];

  /// Index just past [i] and its subpages.
  static int blockEnd(List<PageRef> pages, int i) {
    var j = i + 1;
    if (pages[i].level == 0) {
      while (j < pages.length && pages[j].level > 0) {
        j++;
      }
    }
    return j;
  }

  /// Inserts [page] after [after] (and its subpages), or at the end. A
  /// subpage goes under [after]'s page.
  static void insertPage(NoteSection s, PageRef page, {String? after, bool sub = false}) {
    final i = after == null ? -1 : s.pages.indexWhere((p) => p.id == after);
    if (i < 0) {
      page.level = sub && s.pages.isNotEmpty ? 1 : 0;
      s.pages.add(page);
      return;
    }
    page.level = sub ? 1 : s.pages[i].level;
    // A subpage of a page lands after that page's existing subpages; a page
    // after a page lands after its whole block.
    final at = sub && s.pages[i].level == 0 ? blockEnd(s.pages, i) : (page.level == 0 ? blockEnd(s.pages, i) : i + 1);
    s.pages.insert(at, page);
  }

  /// Removes a page and, for a page, its subpages. Returns the removed ids.
  static List<String> removePage(NoteSection s, String id) {
    final i = s.pages.indexWhere((p) => p.id == id);
    if (i < 0) return const [];
    final end = blockEnd(s.pages, i);
    final removed = [for (final p in s.pages.sublist(i, end)) p.id];
    s.pages.removeRange(i, end);
    return removed;
  }

  /// Makes a page a subpage of the page above; false if there is none.
  static bool indent(NoteSection s, String id) {
    final i = s.pages.indexWhere((p) => p.id == id);
    if (i <= 0 || s.pages[i].level == 1) return false;
    // Its own subpages come along, still under it in the list.
    final end = blockEnd(s.pages, i);
    for (var j = i; j < end; j++) {
      s.pages[j].level = 1;
    }
    return true;
  }

  static bool outdent(NoteSection s, String id) {
    final i = s.pages.indexWhere((p) => p.id == id);
    if (i < 0 || s.pages[i].level == 0) return false;
    s.pages[i].level = 0;
    return true;
  }

  /// Moves a page (with its subpages) or a subpage one place up or down
  /// among its siblings.
  static bool move(NoteSection s, String id, int delta) {
    final i = s.pages.indexWhere((p) => p.id == id);
    if (i < 0) return false;
    final level = s.pages[i].level;
    final end = blockEnd(s.pages, i);
    final block = s.pages.sublist(i, end);
    if (delta < 0) {
      // The previous sibling's start.
      var j = i - 1;
      while (j >= 0 && s.pages[j].level > level) {
        j--;
      }
      if (j < 0 || s.pages[j].level < level) return false;
      s.pages.removeRange(i, end);
      s.pages.insertAll(j, block);
    } else {
      if (end >= s.pages.length || s.pages[end].level < level) return false;
      final nextEnd = level == 0 ? blockEnd(s.pages, end) : end + 1;
      final next = s.pages.sublist(end, nextEnd);
      s.pages.removeRange(i, nextEnd);
      s.pages.insertAll(i, [...next, ...block]);
    }
    return true;
  }
}
