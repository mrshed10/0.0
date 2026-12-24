import 'package:material_ui/material_ui.dart';

import '../../core/document/doc_model.dart';

/// A [TextEditingController] that keeps a [RunStyle] for every character
/// and renders them as styled spans, so one text field can show bold,
/// italic, colored and mixed-font Arabic/English text.
///
/// Every block's text starts with an invisible [sentinel] (U+200B, ignored
/// by BiDi and shaping). When the user deletes it with backspace at the
/// start of the block, [onMergeBackward] fires so the editor can join the
/// block with the previous one. Typing a newline fires [onNewline].
class RichTextController extends TextEditingController {
  RichTextController({List<TextRun> runs = const [], required this.styleOf})
    : super(text: sentinel + runs.map((r) => r.text).join()) {
    _styles = [RunStyle.plain, for (final r in runs) ...List.filled(r.text.length, r.style)];
    value = value.copyWith(selection: TextSelection.collapsed(offset: text.length));
  }

  static const sentinel = '\u200B';

  /// Converts a run style into a Flutter style (block defaults + view scale).
  TextStyle Function(RunStyle style) styleOf;

  VoidCallback? onMergeBackward;
  void Function(int offset)? onNewline;

  late List<RunStyle> _styles;

  /// Style for the next typed characters when the selection is collapsed.
  RunStyle? typingStyle;

  bool _suppress = false;

  // ------------------------------------------------------------------ edits

  @override
  set value(TextEditingValue newValue) {
    if (_suppress) {
      super.value = newValue;
      return;
    }
    final old = super.value;
    if (newValue.text == old.text) {
      if (newValue.selection != old.selection) typingStyle = null;
      super.value = _clampSelection(newValue);
      return;
    }

    final o = old.text, n = newValue.text;
    // Sentinel removed by backspace at the start → join with previous block.
    if (!n.startsWith(sentinel) && o.startsWith(sentinel) && n == o.substring(1) && onMergeBackward != null) {
      final cb = onMergeBackward!;
      // Keep our own state consistent until the editor merges.
      super.value = old.copyWith(selection: const TextSelection.collapsed(offset: 1));
      Future.microtask(cb);
      return;
    }

    // Common prefix, limited by the caret so repeated letters get the right style.
    var limit = n.length;
    if (old.selection.isValid) limit = old.selection.start;
    if (newValue.selection.isValid && newValue.selection.end < limit) limit = newValue.selection.end;
    var pre = 0;
    while (pre < o.length && pre < n.length && pre < limit && o.codeUnitAt(pre) == n.codeUnitAt(pre)) {
      pre++;
    }
    var suf = 0;
    while (suf < o.length - pre &&
        suf < n.length - pre &&
        o.codeUnitAt(o.length - 1 - suf) == n.codeUnitAt(n.length - 1 - suf)) {
      suf++;
    }
    final inserted = n.length - pre - suf;
    final insertStyle = typingStyle ?? _styleBefore(pre).forTyping;
    _styles = [..._styles.sublist(0, pre), ...List.filled(inserted, insertStyle), ..._styles.sublist(o.length - suf)];

    var v = newValue;
    // Text typed before the sentinel: move the sentinel back to the start.
    if (!v.text.startsWith(sentinel) || v.text.indexOf(sentinel, 1) != -1) {
      v = _normalizeSentinel(v);
    }
    super.value = _clampSelection(v);

    final nl = text.indexOf('\n');
    if (nl != -1 && onNewline != null) {
      final cb = onNewline!;
      Future.microtask(() => cb(nl));
    }
  }

  RunStyle _styleBefore(int index) {
    if (index > 1 && index - 1 < _styles.length) return _styles[index - 1];
    if (_styles.length > 1) return _styles[1];
    return RunStyle.plain;
  }

  TextEditingValue _normalizeSentinel(TextEditingValue v) {
    final chars = <int>[];
    final styles = <RunStyle>[];
    int map(int offset) {
      var removed = 0;
      for (var i = 0; i < offset && i < v.text.length; i++) {
        if (v.text.codeUnitAt(i) == 0x200B) removed++;
      }
      return offset - removed + 1;
    }

    for (var i = 0; i < v.text.length; i++) {
      if (v.text.codeUnitAt(i) == 0x200B) continue;
      chars.add(v.text.codeUnitAt(i));
      styles.add(i < _styles.length ? _styles[i] : RunStyle.plain);
    }
    _styles = [RunStyle.plain, ...styles];
    final sel = v.selection.isValid
        ? TextSelection(baseOffset: map(v.selection.baseOffset), extentOffset: map(v.selection.extentOffset))
        : const TextSelection.collapsed(offset: 1);
    return TextEditingValue(text: sentinel + String.fromCharCodes(chars), selection: sel);
  }

  TextEditingValue _clampSelection(TextEditingValue v) {
    final s = v.selection;
    if (!s.isValid) return v;
    final b = s.baseOffset < 1 ? 1 : s.baseOffset;
    final e = s.extentOffset < 1 ? 1 : s.extentOffset;
    if (b == s.baseOffset && e == s.extentOffset) return v;
    return v.copyWith(
      selection: TextSelection(baseOffset: b, extentOffset: e),
    );
  }

  /// Replaces the whole content (used when blocks merge or split).
  void setRuns(List<TextRun> runs, {int? caret}) {
    _styles = [RunStyle.plain, for (final r in runs) ...List.filled(r.text.length, r.style)];
    final t = sentinel + runs.map((r) => r.text).join();
    _suppress = true;
    super.value = TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: (caret ?? t.length).clamp(1, t.length)),
    );
    _suppress = false;
  }

  /// Replaces characters [start, end) (sentinel-inclusive offsets) with
  /// [runs]; the caret goes after them. A newline in the runs splits the
  /// block through [onNewline].
  void replaceRange(int start, int end, List<TextRun> runs, {bool select = false}) {
    final t = text;
    start = start.clamp(1, t.length);
    end = end.clamp(start, t.length);
    final ins = runs.map((r) => r.text).join();
    _styles = [
      ..._styles.sublist(0, start),
      for (final r in runs) ...List.filled(r.text.length, r.style),
      ..._styles.sublist(end),
    ];
    _suppress = true;
    super.value = TextEditingValue(
      text: t.substring(0, start) + ins + t.substring(end),
      selection: select
          ? TextSelection(baseOffset: start, extentOffset: start + ins.length)
          : TextSelection.collapsed(offset: start + ins.length),
    );
    _suppress = false;
    final nl = text.indexOf('\n');
    if (nl != -1 && onNewline != null) {
      final cb = onNewline!;
      Future.microtask(() => cb(nl));
    }
  }

  /// Puts [runs] in place of the selection (or at the caret).
  void insertRuns(List<TextRun> runs) {
    final s = selection;
    final at = s.isValid ? s.start : text.length;
    final end = s.isValid ? s.end : text.length;
    replaceRange(at, end, runs);
  }

  /// Selected text and its runs (empty when collapsed).
  String get selectedText {
    final r = _range;
    return r == null ? '' : text.substring(r.$1, r.$2);
  }

  List<TextRun> get selectedRuns {
    final r = _range;
    return r == null ? const [] : runsIn(r.$1, r.$2);
  }

  /// Style of character [i] (sentinel-inclusive).
  RunStyle styleAt(int i) => i >= 0 && i < _styles.length ? _styles[i] : RunStyle.plain;

  /// The selection, or the word around the caret (sentinel-inclusive).
  (int, int) selectionOrWord() {
    final r = _range;
    if (r != null) return r;
    final t = text;
    var at = selection.isValid ? selection.start : t.length;
    at = at.clamp(1, t.length);
    bool word(int i) => i >= 1 && i < t.length && RegExp(r'[\p{L}\p{M}\p{N}_]', unicode: true).hasMatch(t[i]);
    var a = at, b = at;
    while (a > 1 && word(a - 1)) {
      a--;
    }
    while (b < t.length && word(b)) {
      b++;
    }
    return (a, b);
  }

  /// Applies [change] to characters [start, end) (sentinel-inclusive).
  void applyRange(int start, int end, RunStyle Function(RunStyle) change) {
    for (var i = start.clamp(1, _styles.length); i < end && i < _styles.length; i++) {
      _styles[i] = change(_styles[i]);
    }
    notifyListeners();
  }

  // Find: matches in plain-text offsets (no sentinel); [currentHit] is
  // drawn stronger.
  List<(int, int)> searchHits = const [];
  int currentHit = -1;

  void setHits(List<(int, int)> hits, int current) {
    searchHits = hits;
    currentHit = current;
    notifyListeners();
  }

  // ----------------------------------------------------------------- runs

  /// Text without the sentinel, as runs of equal style.
  List<TextRun> get runs => runsIn(1, text.length);

  /// Runs for the character range [start, end) (sentinel-inclusive offsets).
  List<TextRun> runsIn(int start, int end) {
    final out = <TextRun>[];
    final t = text;
    start = start.clamp(1, t.length);
    end = end.clamp(start, t.length);
    var i = start;
    while (i < end) {
      final st = _styles[i];
      var j = i + 1;
      while (j < end && _styles[j] == st) {
        j++;
      }
      out.add(TextRun(t.substring(i, j), st));
      i = j;
    }
    return out;
  }

  String get plainText => text.substring(1);

  // --------------------------------------------------------------- styling

  /// Selection range without the sentinel, or null when collapsed.
  (int, int)? get _range {
    final s = selection;
    if (!s.isValid || s.isCollapsed) return null;
    return (s.start < 1 ? 1 : s.start, s.end);
  }

  /// Style at the caret / the first selected character.
  RunStyle get currentStyle {
    final r = _range;
    if (r != null) return _styles[r.$1];
    return typingStyle ?? _styleBefore(selection.isValid ? selection.start : text.length);
  }

  /// True when every selected character satisfies [test] (or the typing
  /// style does, for a collapsed selection).
  bool all(bool Function(RunStyle) test) {
    final r = _range;
    if (r == null) return test(currentStyle);
    for (var i = r.$1; i < r.$2; i++) {
      if (!test(_styles[i])) return false;
    }
    return true;
  }

  /// Applies [change] to the selection, or to the typing style when the
  /// selection is collapsed.
  void apply(RunStyle Function(RunStyle) change) {
    final r = _range;
    if (r == null) {
      typingStyle = change(currentStyle);
    } else {
      for (var i = r.$1; i < r.$2; i++) {
        _styles[i] = change(_styles[i]);
      }
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------- render

  /// 0 = no match, 1 = a match, 2 = the current match.
  int _hitAt(int i) {
    if (searchHits.isEmpty) return 0;
    final p = i - 1;
    for (var k = 0; k < searchHits.length; k++) {
      final h = searchHits[k];
      if (p >= h.$1 && p < h.$2) return k == currentHit ? 2 : 1;
    }
    return 0;
  }

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final t = text;
    final composing = withComposing && value.isComposingRangeValid ? value.composing : TextRange.empty;
    final spans = <TextSpan>[];
    var i = 0;
    while (i < t.length) {
      final st = i < _styles.length ? _styles[i] : RunStyle.plain;
      final comp = composing.isValid && i >= composing.start && i < composing.end;
      var j = i + 1;
      while (j < t.length &&
          (j < _styles.length ? _styles[j] : RunStyle.plain) == st &&
          _hitAt(j) == _hitAt(i) &&
          (composing.isValid && j >= composing.start && j < composing.end) == comp) {
        j++;
      }
      var ts = styleOf(st);
      final hit = _hitAt(i);
      if (hit != 0) {
        ts = ts.copyWith(backgroundColor: hit == 2 ? const Color(0xFFFF9800) : const Color(0x66FFEB3B));
      }
      if (comp) {
        final deco = ts.decoration;
        ts = ts.copyWith(
          decoration: deco == null || deco == TextDecoration.none
              ? TextDecoration.underline
              : TextDecoration.combine([deco, TextDecoration.underline]),
        );
      }
      spans.add(TextSpan(text: t.substring(i, j), style: ts));
      i = j;
    }
    return TextSpan(style: style, children: spans);
  }
}
