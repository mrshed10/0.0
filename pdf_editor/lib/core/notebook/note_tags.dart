import 'dart:math' as math;
import 'dart:ui';

import 'note_layout.dart';
import 'paper.dart';

/// A marker beside a paragraph, besides (or instead of) a checkbox.
enum NoteFlag { important, question, later }

/// What a paragraph is tagged with. Tags live beside the text, keyed by
/// paragraph, so the text itself (and the PDF's text layer) stays exactly
/// what was typed.
class NoteTag {
  NoteTag({required this.paragraph, this.todo = false, this.flag, this.done = false, DateTime? created, this.doneAt})
    : created = created ?? DateTime.now();

  /// Index of the paragraph ('\n'-separated) in the page's text.
  int paragraph;

  /// A to-do checkbox.
  bool todo;
  NoteFlag? flag;

  /// Ticked (a to-do) or resolved (a flag).
  bool done;
  DateTime created;
  DateTime? doneAt;

  bool get isEmpty => !todo && flag == null;

  NoteTag copy() => NoteTag(paragraph: paragraph, todo: todo, flag: flag, done: done, created: created, doneAt: doneAt);

  Map<String, Object?> toMap() => {
    'p': paragraph,
    if (todo) 'todo': true,
    if (flag != null) 'flag': flag!.name,
    if (done) 'done': true,
    'c': created.millisecondsSinceEpoch,
    if (doneAt != null) 'd': doneAt!.millisecondsSinceEpoch,
  };

  static NoteTag fromMap(Map m) => NoteTag(
    paragraph: (m['p'] as num).toInt(),
    todo: m['todo'] as bool? ?? false,
    flag: NoteFlag.values.where((f) => f.name == m['flag']).firstOrNull,
    done: m['done'] as bool? ?? false,
    created: DateTime.fromMillisecondsSinceEpoch((m['c'] as num?)?.toInt() ?? 0),
    doneAt: m['d'] == null ? null : DateTime.fromMillisecondsSinceEpoch((m['d'] as num).toInt()),
  );
}

/// Tag edits, free of storage and widgets.
class NoteTags {
  /// Paragraph index of code unit [offset] in [text].
  static int paragraphAt(String text, int offset) {
    var n = 0;
    final end = offset.clamp(0, text.length);
    for (var i = 0; i < end; i++) {
      if (text.codeUnitAt(i) == 10) n++;
    }
    return n;
  }

  /// Paragraphs a selection from [start] to [end] touches.
  static List<int> paragraphsIn(String text, int start, int end) {
    final a = paragraphAt(text, math.min(start, end)), b = paragraphAt(text, math.max(start, end));
    return [for (var i = a; i <= b; i++) i];
  }

  /// The text of paragraph [i].
  static String paragraphText(String text, int i) {
    final parts = text.split('\n');
    return i >= 0 && i < parts.length ? parts[i] : '';
  }

  static NoteTag? at(List<NoteTag> tags, int paragraph) => tags.where((t) => t.paragraph == paragraph).firstOrNull;

  /// Keeps [tags] on their paragraphs when [before] is edited into [after].
  ///
  /// The edit is the span between the texts' common start and common end.
  /// Paragraphs before it keep their index, those after it move by the
  /// number of line breaks added or removed. The paragraph the edit starts
  /// in keeps its tag; one the edit swallows whole, or merges into another,
  /// loses its tag. A line break typed at the very start of a paragraph
  /// pushes the paragraph, with its tag, down.
  static List<NoteTag> remap(String before, String after, List<NoteTag> tags) {
    if (tags.isEmpty || before == after) return tags;
    final maxCommon = math.min(before.length, after.length);
    var p = 0;
    while (p < maxCommon && before.codeUnitAt(p) == after.codeUnitAt(p)) {
      p++;
    }
    var s = 0;
    while (s < maxCommon - p && before.codeUnitAt(before.length - 1 - s) == after.codeUnitAt(after.length - 1 - s)) {
      s++;
    }
    final oldEnd = before.length - s; // the edit replaced before[p, oldEnd)
    final removed = before.substring(p, oldEnd), inserted = after.substring(p, after.length - s);
    final delta = '\n'.allMatches(inserted).length - '\n'.allMatches(removed).length;

    // Start offsets of the old paragraphs.
    final starts = <int>[0];
    for (var i = 0; i < before.length; i++) {
      if (before.codeUnitAt(i) == 10) starts.add(i + 1);
    }
    final pushDown = removed.isEmpty && inserted.endsWith('\n');
    final out = <NoteTag>[];
    for (final t in tags) {
      if (t.paragraph >= starts.length) continue;
      final start = starts[t.paragraph];
      // Index of its line break (or the end of the text).
      final end = t.paragraph + 1 < starts.length ? starts[t.paragraph + 1] - 1 : before.length;
      if (start < p || (start == p && !pushDown)) {
        // The edit starts inside this paragraph (or after it): it keeps its
        // index, unless the edit replaced all of it, line break included.
        if (start == p && removed.isNotEmpty && end < oldEnd) continue;
        out.add(t);
        continue;
      }
      // Starts after the edit's start: swallowed if it starts inside it.
      if (start < oldEnd) continue;
      // Otherwise it moved; it keeps its tag if it still starts a paragraph
      // (and was not merged into the one before).
      final moved = start + inserted.length - removed.length;
      if (moved == 0 || after.codeUnitAt(moved - 1) == 10) out.add(t..paragraph += delta);
    }
    // One tag per paragraph: the first one kept wins.
    final seen = <int>{};
    return [
      for (final t in out)
        if (seen.add(t.paragraph)) t,
    ]..sort((a, b) => a.paragraph.compareTo(b.paragraph));
  }

  /// Toggles a to-do checkbox on [paragraphs]: adds it to all of them,
  /// unless all already have one, then removes it.
  static List<NoteTag> toggleTodo(List<NoteTag> tags, List<int> paragraphs) {
    final all = paragraphs.every((i) => at(tags, i)?.todo ?? false);
    return _apply(tags, paragraphs, (t) {
      t.todo = !all;
      if (all) t.done = false;
    });
  }

  /// Sets [flag] on [paragraphs], or clears it if all already have it.
  static List<NoteTag> toggleFlag(List<NoteTag> tags, List<int> paragraphs, NoteFlag flag) {
    final all = paragraphs.every((i) => at(tags, i)?.flag == flag);
    return _apply(tags, paragraphs, (t) => t.flag = all ? null : flag);
  }

  /// Removes every tag from [paragraphs].
  static List<NoteTag> clear(List<NoteTag> tags, List<int> paragraphs) => [
    for (final t in tags)
      if (!paragraphs.contains(t.paragraph)) t,
  ];

  static List<NoteTag> setDone(List<NoteTag> tags, int paragraph, bool done) {
    final t = at(tags, paragraph);
    if (t == null) return tags;
    t
      ..done = done
      ..doneAt = done ? DateTime.now() : null;
    return tags;
  }

  static List<NoteTag> _apply(List<NoteTag> tags, List<int> paragraphs, void Function(NoteTag) fn) {
    final out = [for (final t in tags) t];
    for (final i in paragraphs) {
      var t = at(out, i);
      if (t == null) {
        t = NoteTag(paragraph: i);
        out.add(t);
      }
      fn(t);
    }
    return [
      for (final t in out)
        if (!t.isEmpty) t,
    ]..sort((a, b) => a.paragraph.compareTo(b.paragraph));
  }
}

/// One stroke or fill of a tag's icon, in points.
class TagShape {
  const TagShape({required this.points, required this.color, this.fill = false, this.closed = false, this.width = 1});

  final List<Offset> points;
  final Color color;
  final bool fill;
  final bool closed;
  final double width;
}

/// Where tag icons go and what they look like, for the editor and the PDF
/// alike. Icons sit in the margin on the reading-start side, level with the
/// paragraph's first line, so tagging never moves the text off its lines.
class TagGlyphs {
  static const todoColor = Color(0xFF1565C0);
  static const doneColor = Color(0xFF2E7D32);
  static const importantColor = Color(0xFFF9A825);
  static const questionColor = Color(0xFF6A1B9A);
  static const laterColor = Color(0xFFEF6C00);

  static Color flagColor(NoteFlag f) => switch (f) {
    NoteFlag.important => importantColor,
    NoteFlag.question => questionColor,
    NoteFlag.later => laterColor,
  };

  /// Side of an icon.
  static double size(PaperSpec p) => math.min(p.spacingPt * 0.62, 11.5);

  /// Boxes of a tag's icons on line slot [slot]: the checkbox nearest the
  /// text, the flag beyond it.
  static List<(Rect, bool todo)> boxes(PaperSpec p, NoteTag t, int slot, double baseline, bool rtl) {
    final c = NoteLayout.contentRect(p);
    final s = size(p);
    final cy = NoteLayout.slotTop(p, slot) + baseline - NoteLayout.fontSize(p) * 0.32;
    final out = <(Rect, bool)>[];
    // Past the margin line (6 pt out), inside the 36 pt margin.
    var x = rtl ? c.right + 8 : c.left - 8 - s;
    void add(bool todo) {
      out.add((Rect.fromLTWH(x, cy - s / 2, s, s), todo));
      x += rtl ? s + 2 : -(s + 2);
    }

    if (t.todo) add(true);
    if (t.flag != null) add(false);
    return out;
  }

  /// The shapes of one icon in [box].
  static List<TagShape> shapes(NoteTag t, bool todo, Rect box) {
    final s = box.width;
    Offset at(double fx, double fy) => Offset(box.left + fx * s, box.top + fy * s);
    if (todo) {
      final frame = [at(0.05, 0.05), at(0.95, 0.05), at(0.95, 0.95), at(0.05, 0.95)];
      return [
        if (t.done) TagShape(points: frame, color: doneColor, fill: true, closed: true),
        TagShape(points: frame, color: t.done ? doneColor : todoColor, closed: true, width: s * 0.1),
        if (t.done)
          TagShape(
            points: [at(0.22, 0.52), at(0.42, 0.72), at(0.8, 0.28)],
            color: const Color(0xFFFFFFFF),
            width: s * 0.14,
          ),
      ];
    }
    final color = flagColor(t.flag!).withValues(alpha: t.done ? 0.4 : 1);
    switch (t.flag!) {
      case NoteFlag.important:
        // A five-pointed star.
        final pts = <Offset>[];
        for (var k = 0; k < 10; k++) {
          final r = k.isEven ? 0.5 : 0.21;
          final a = -math.pi / 2 + k * math.pi / 5;
          pts.add(at(0.5 + r * math.cos(a), 0.54 + r * math.sin(a)));
        }
        return [TagShape(points: pts, color: color, fill: true, closed: true)];
      case NoteFlag.question:
        // A disc with a question mark cut out in white.
        final hook = [
          for (var k = 0; k <= 10; k++)
            at(
              0.5 + 0.16 * math.cos(math.pi + k * math.pi * 1.25 / 10),
              0.4 + 0.15 * math.sin(math.pi + k * math.pi * 1.25 / 10),
            ),
          at(0.5, 0.6),
        ];
        return [
          TagShape(points: _circle(at(0.5, 0.5), s * 0.48), color: color, fill: true, closed: true),
          TagShape(points: hook, color: const Color(0xFFFFFFFF), width: s * 0.11),
          TagShape(points: _circle(at(0.5, 0.76), s * 0.06), color: const Color(0xFFFFFFFF), fill: true, closed: true),
        ];
      case NoteFlag.later:
        // A clock.
        return [
          TagShape(points: _circle(at(0.5, 0.5), s * 0.44), color: color, closed: true, width: s * 0.1),
          TagShape(points: [at(0.5, 0.22), at(0.5, 0.5), at(0.7, 0.62)], color: color, width: s * 0.1),
        ];
    }
  }

  static List<Offset> _circle(Offset c, double r) => [
    for (var k = 0; k < 24; k++) Offset(c.dx + r * math.cos(k * math.pi / 12), c.dy + r * math.sin(k * math.pi / 12)),
  ];

  /// Colour of a finished to-do's text.
  static const doneText = Color(0xFF8A8F98);
}
