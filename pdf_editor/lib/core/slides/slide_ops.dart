import 'dart:math' as math;
import 'dart:ui';

import '../arabic/text_spec.dart';
import 'slide_model.dart';

enum ZMove { forward, backward, front, back }

enum AlignOp { left, hCenter, right, top, vMiddle, bottom }

/// Slide layouts and the arrange operations (layers, groups, alignment).
abstract final class SlideOps {
  // ------------------------------------------------------------ layouts

  /// The placeholders of [layout] for a slide of [size].
  static List<SlideEl> placeholders(SlideLayout layout, Size size, bool rtl, String Function() newId) {
    final w = size.width, h = size.height;
    final m = w * 0.06;
    SlideEl ph(
      PhRole role,
      Rect r,
      double fs, {
      bool bold = false,
      TextAlignX align = TextAlignX.start,
      VAlign v = VAlign.top,
      String color = ThemeSlots.text,
      bool bullets = false,
    }) => SlideEl(
      id: newId(),
      kind: ElKind.text,
      frame: r,
      role: role,
      fontSize: fs,
      bold: bold,
      align: align,
      vAlign: v,
      color: SlideColor.slot(color),
      bullets: bullets,
      dir: rtl ? TextDir.rtl : TextDir.ltr,
    );
    final titleTop = Rect.fromLTWH(m, h * 0.06, w - 2 * m, h * 0.16);
    switch (layout) {
      case SlideLayout.title:
        return [
          ph(
            PhRole.title,
            Rect.fromLTWH(m, h * 0.26, w - 2 * m, h * 0.26),
            44,
            bold: true,
            align: TextAlignX.center,
            v: VAlign.bottom,
          ),
          ph(
            PhRole.subtitle,
            Rect.fromLTWH(m, h * 0.56, w - 2 * m, h * 0.16),
            24,
            align: TextAlignX.center,
            color: ThemeSlots.text2,
          ),
        ];
      case SlideLayout.titleContent:
        return [
          ph(PhRole.title, titleTop, 34, bold: true, v: VAlign.middle),
          ph(PhRole.body, Rect.fromLTWH(m, h * 0.26, w - 2 * m, h * 0.66), 22, bullets: true),
        ];
      case SlideLayout.comparison:
        final gap = w * 0.04;
        final cw = (w - 2 * m - gap) / 2;
        // The first column is on the reading side.
        final xa = rtl ? m + cw + gap : m;
        final xb = rtl ? m : m + cw + gap;
        return [
          ph(PhRole.title, titleTop, 34, bold: true, v: VAlign.middle),
          ph(
            PhRole.headA,
            Rect.fromLTWH(xa, h * 0.25, cw, h * 0.1),
            24,
            bold: true,
            color: ThemeSlots.accent1,
            v: VAlign.bottom,
          ),
          ph(PhRole.bodyA, Rect.fromLTWH(xa, h * 0.37, cw, h * 0.55), 20, bullets: true),
          ph(
            PhRole.headB,
            Rect.fromLTWH(xb, h * 0.25, cw, h * 0.1),
            24,
            bold: true,
            color: ThemeSlots.accent2,
            v: VAlign.bottom,
          ),
          ph(PhRole.bodyB, Rect.fromLTWH(xb, h * 0.37, cw, h * 0.55), 20, bullets: true),
        ];
      case SlideLayout.blank:
        return [];
    }
  }

  static Slide newSlide(SlideLayout layout, Deck deck, String Function() newId) =>
      Slide(id: newId(), layout: layout, elements: placeholders(layout, deck.size, deck.rtl, newId));

  /// Switches [s] to [layout]: placeholders of the new layout take the text
  /// of the old ones with the same role; any other text is kept as a plain
  /// text box, and empty placeholders go.
  static void applyLayout(Slide s, SlideLayout layout, Deck deck, String Function() newId) {
    final fresh = placeholders(layout, deck.size, deck.rtl, newId);
    final byRole = {for (final e in fresh) e.role!: e};
    final kept = <SlideEl>[];
    for (final e in s.elements) {
      if (e.role == null) {
        kept.add(e);
        continue;
      }
      final target = byRole[e.role];
      if (target != null) {
        target.text = e.text;
      } else if (e.text.trim().isNotEmpty) {
        kept.add(e..role = null);
      }
    }
    s.elements
      ..clear()
      ..addAll([...fresh, ...kept]);
    s.layout = layout;
  }

  /// Fits every element into a slide of [to] from one of [from] (slide size
  /// change): positions and sizes scale, text keeps its size unless the
  /// slide got smaller.
  static void resize(Deck deck, Size to) {
    final from = deck.size;
    final sx = to.width / from.width, sy = to.height / from.height;
    final k = math.min(sx, sy);
    for (final s in deck.slides) {
      for (final e in s.elements) {
        e.frame = Rect.fromLTWH(e.frame.left * sx, e.frame.top * sy, e.frame.width * sx, e.frame.height * sy);
        if (k < 1) e.fontSize = (e.fontSize * k).clamp(6, 400).toDouble();
      }
    }
    deck
      ..width = to.width
      ..height = to.height;
  }

  // ------------------------------------------------------------ selection

  /// [ids] plus every element grouped with one of them.
  static Set<String> withGroups(Slide s, Iterable<String> ids) {
    final set = ids.toSet();
    final groups = {
      for (final e in s.elements)
        if (set.contains(e.id) && e.group != null) e.group!,
    };
    return {
      for (final e in s.elements)
        if (set.contains(e.id) || (e.group != null && groups.contains(e.group))) e.id,
    };
  }

  static List<SlideEl> pick(Slide s, Set<String> ids) => [
    for (final e in s.elements)
      if (ids.contains(e.id)) e,
  ];

  static Rect? bounds(Iterable<SlideEl> els) {
    Rect? r;
    for (final e in els) {
      final b = e.visualBounds;
      r = r == null ? b : r.expandToInclude(b);
    }
    return r;
  }

  /// Top-most element under [p], or null.
  static SlideEl? hit(Slide s, Offset p, {double slop = 6}) {
    for (final e in s.elements.reversed) {
      if (e.hits(p, slop: slop)) return e;
    }
    return null;
  }

  static void translate(Iterable<SlideEl> els, Offset d) {
    for (final e in els) {
      e.frame = e.frame.shift(d);
    }
  }

  /// Maps [els] from the box [from] to the box [to] (group resize).
  static void scaleInto(Iterable<SlideEl> els, Rect from, Rect to) {
    final sx = from.width == 0 ? 1.0 : to.width / from.width;
    final sy = from.height == 0 ? 1.0 : to.height / from.height;
    for (final e in els) {
      final f = e.frame;
      e.frame = Rect.fromLTWH(
        to.left + (f.left - from.left) * sx,
        to.top + (f.top - from.top) * sy,
        math.max(2, f.width * sx),
        math.max(2, f.height * sy),
      );
    }
  }

  // ------------------------------------------------------------ layers

  /// Moves the selection one step or to the end of the stacking order.
  /// Grouped elements move as a block.
  static void zMove(Slide s, Set<String> ids, ZMove move) {
    final sel = withGroups(s, ids);
    if (sel.isEmpty) return;
    final list = s.elements;
    switch (move) {
      case ZMove.front || ZMove.back:
        final picked = [
          for (final e in list)
            if (sel.contains(e.id)) e,
        ];
        list.removeWhere((e) => sel.contains(e.id));
        move == ZMove.front ? list.addAll(picked) : list.insertAll(0, picked);
      case ZMove.forward:
        // Jump over the next unselected element (or its whole group).
        final last = list.lastIndexWhere((e) => sel.contains(e.id));
        if (last == list.length - 1) return;
        final next = list[last + 1];
        final over = next.group == null ? {next.id} : withGroups(s, [next.id]);
        final picked = [
          for (final e in list)
            if (sel.contains(e.id)) e,
        ];
        list.removeWhere((e) => sel.contains(e.id));
        final at = list.lastIndexWhere((e) => over.contains(e.id)) + 1;
        list.insertAll(at, picked);
      case ZMove.backward:
        final first = list.indexWhere((e) => sel.contains(e.id));
        if (first <= 0) return;
        final prev = list[first - 1];
        final under = prev.group == null ? {prev.id} : withGroups(s, [prev.id]);
        final picked = [
          for (final e in list)
            if (sel.contains(e.id)) e,
        ];
        list.removeWhere((e) => sel.contains(e.id));
        final at = list.indexWhere((e) => under.contains(e.id));
        list.insertAll(at, picked);
    }
  }

  // ------------------------------------------------------------ groups

  /// Groups the selection (two or more elements). Grouped elements are kept
  /// together in the stacking order, at the top-most member's place.
  static String? group(Slide s, Set<String> ids, String Function() newId) {
    final sel = withGroups(s, ids);
    if (sel.length < 2) return null;
    final g = newId();
    final list = s.elements;
    final top = list.lastIndexWhere((e) => sel.contains(e.id));
    final picked = [
      for (final e in list)
        if (sel.contains(e.id)) e..group = g,
    ];
    final after = list.length - 1 - top;
    list.removeWhere((e) => sel.contains(e.id));
    list.insertAll(list.length - after, picked);
    return g;
  }

  static void ungroup(Slide s, Set<String> ids) {
    for (final e in pick(s, withGroups(s, ids))) {
      e.group = null;
    }
  }

  // ------------------------------------------------------------ align

  /// Units that align and distribute as one: each group, each loose element.
  static List<List<SlideEl>> units(Slide s, Set<String> ids) {
    final out = <List<SlideEl>>[];
    final byGroup = <String, List<SlideEl>>{};
    for (final e in pick(s, withGroups(s, ids))) {
      if (e.group == null) {
        out.add([e]);
      } else {
        (byGroup[e.group!] ??= []).add(e);
      }
    }
    return [...out, ...byGroup.values];
  }

  /// Aligns the selection: a single unit to the slide, several to the box
  /// around them.
  static void align(Slide s, Set<String> ids, AlignOp op, Size slide) {
    final us = units(s, ids);
    if (us.isEmpty) return;
    final ref = us.length == 1 ? Offset.zero & slide : bounds(us.expand((u) => u))!;
    for (final u in us) {
      final b = bounds(u)!;
      final d = switch (op) {
        AlignOp.left => Offset(ref.left - b.left, 0),
        AlignOp.hCenter => Offset(ref.center.dx - b.center.dx, 0),
        AlignOp.right => Offset(ref.right - b.right, 0),
        AlignOp.top => Offset(0, ref.top - b.top),
        AlignOp.vMiddle => Offset(0, ref.center.dy - b.center.dy),
        AlignOp.bottom => Offset(0, ref.bottom - b.bottom),
      };
      translate(u, d);
    }
  }

  /// Spreads three or more units evenly between the outer two.
  static bool distribute(Slide s, Set<String> ids, {required bool horizontal}) {
    final us = units(s, ids);
    if (us.length < 3) return false;
    double start(Rect r) => horizontal ? r.left : r.top;
    double len(Rect r) => horizontal ? r.width : r.height;
    final boxes = [for (final u in us) (u, bounds(u)!)]..sort((a, b) => start(a.$2).compareTo(start(b.$2)));
    final first = boxes.first.$2, last = boxes.last.$2;
    final span = start(last) + len(last) - start(first);
    final used = boxes.fold<double>(0, (a, b) => a + len(b.$2));
    final gap = (span - used) / (boxes.length - 1);
    var pos = start(first);
    for (final (u, b) in boxes) {
      final d = pos - start(b);
      translate(u, horizontal ? Offset(d, 0) : Offset(0, d));
      pos += len(b) + gap;
    }
    return true;
  }

  // ------------------------------------------------------------ copy

  /// Copies of [ids] placed above the originals, shifted by [shift]. Groups
  /// get new ids. Returns the new element ids.
  static Set<String> duplicate(
    Slide s,
    Set<String> ids,
    String Function() newId, {
    Offset shift = const Offset(14, 14),
  }) {
    final picked = pick(s, withGroups(s, ids));
    final groups = <String, String>{};
    final out = <String>{};
    for (final e in picked) {
      final c = e.copy(id: newId())
        ..frame = e.frame.shift(shift)
        ..role = null;
      if (e.group != null) c.group = groups[e.group!] ??= newId();
      s.elements.add(c);
      out.add(c.id);
    }
    return out;
  }

  /// A deep copy of [s] with new ids.
  static Slide copySlide(Slide s, String Function() newId) {
    final c = Slide.fromMap(s.toMap(), id: newId());
    final groups = <String, String>{};
    final els = [
      for (final e in c.elements) e.copy(id: newId())..group = e.group == null ? null : (groups[e.group!] ??= newId()),
    ];
    c.elements
      ..clear()
      ..addAll(els);
    return c;
  }
}
