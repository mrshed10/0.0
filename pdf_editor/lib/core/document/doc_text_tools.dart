import '../arabic/text_spec.dart';
import '../utils/format.dart';
import 'doc_model.dart';

/// Text utilities of the document editor: change case, find (Arabic-aware),
/// word count, table of contents and footnote numbering. Pure functions.

enum CaseMode { upper, lower, title, sentence, toggle }

class DocText {
  /// Changes the case of English letters only; Arabic is untouched. Every
  /// character keeps its length (ß, ŉ… stay), so styles stay aligned.
  static String changeCase(String text, CaseMode mode) {
    String one(String c, bool upper) {
      final r = upper ? c.toUpperCase() : c.toLowerCase();
      return r.length == c.length ? r : c;
    }

    final out = StringBuffer();
    var wordStart = true, sentenceStart = true;
    for (final c in text.split('')) {
      final letter = c.toUpperCase() != c.toLowerCase();
      switch (mode) {
        case CaseMode.upper:
          out.write(one(c, true));
        case CaseMode.lower:
          out.write(one(c, false));
        case CaseMode.toggle:
          out.write(c == c.toUpperCase() ? one(c, false) : one(c, true));
        case CaseMode.title:
          out.write(letter ? one(c, wordStart) : c);
        case CaseMode.sentence:
          out.write(letter ? one(c, sentenceStart) : c);
      }
      if (letter) {
        wordStart = false;
        sentenceStart = false;
      } else if (RegExp(r"[\s\-/(\[{«]").hasMatch(c)) {
        wordStart = true;
      }
      if (RegExp(r'[.!?؟\n]').hasMatch(c)) sentenceStart = true;
    }
    return out.toString();
  }

  // ------------------------------------------------------------- search

  static bool _diacritic(int u) =>
      (u >= 0x064B && u <= 0x065F) || u == 0x0670 || u == 0x0640 || (u >= 0x06D6 && u <= 0x06ED);

  /// Letter forms that searches treat as equal (أ إ آ ٱ → ا, ى → ي, ة → ه).
  static int _fold(int u, bool matchCase) {
    switch (u) {
      case 0x0623 || 0x0625 || 0x0622 || 0x0671:
        return 0x0627;
      case 0x0649:
        return 0x064A;
      case 0x0629:
        return 0x0647;
    }
    if (!matchCase && u < 0x250) {
      final s = String.fromCharCode(u).toLowerCase();
      if (s.length == 1) return s.codeUnitAt(0);
    }
    return u;
  }

  /// Ranges of [query] in [text] (offsets in [text]). Arabic diacritics
  /// and tatweel are ignored and alef/yaa/taa-marbuta forms match each
  /// other unless [exact].
  static List<(int, int)> find(
    String text,
    String query, {
    bool matchCase = false,
    bool wholeWord = false,
    bool exact = false,
  }) {
    if (query.isEmpty) return const [];
    final hay = <int>[], pos = <int>[];
    for (var i = 0; i < text.length; i++) {
      final u = text.codeUnitAt(i);
      if (!exact && _diacritic(u)) continue;
      hay.add(exact ? (matchCase ? u : _fold(u, false)) : _fold(u, matchCase));
      pos.add(i);
    }
    final needle = <int>[
      for (final u in query.codeUnits)
        if (exact || !_diacritic(u)) exact ? (matchCase ? u : _fold(u, false)) : _fold(u, matchCase),
    ];
    if (needle.isEmpty) return const [];
    bool isWord(int i) {
      if (i < 0 || i >= text.length) return false;
      return RegExp(r'[\p{L}\p{N}_]', unicode: true).hasMatch(text[i]);
    }

    final out = <(int, int)>[];
    var i = 0;
    while (i <= hay.length - needle.length) {
      var j = 0;
      while (j < needle.length && hay[i + j] == needle[j]) {
        j++;
      }
      if (j == needle.length) {
        final start = pos[i];
        var end = pos[i + needle.length - 1] + 1;
        // Marks after the last letter belong to the match.
        while (end < text.length && !exact && _diacritic(text.codeUnitAt(end))) {
          end++;
        }
        if (!wholeWord || (!isWord(start - 1) && !isWord(end))) {
          out.add((start, end));
          i += needle.length;
          continue;
        }
      }
      i++;
    }
    return out;
  }

  // -------------------------------------------------------------- counts

  static final _word = RegExp(r'[\p{L}\p{N}][\p{L}\p{M}\p{N}_\u0640\u200C\u200D\x27’-]*', unicode: true);

  static int words(String text) => _word.allMatches(text).length;

  static DocStats stats(RichDoc doc) {
    var words = 0, chars = 0, noSpaces = 0, paragraphs = 0;
    void add(String t) {
      words += DocText.words(t);
      chars += t.runes.length;
      noSpaces += t.runes.where((r) => String.fromCharCode(r).trim().isNotEmpty).length;
    }

    for (final b in doc.blocks) {
      final t = b.searchText.replaceAll('\u200B', '');
      if (b.type.isText || b.type == BlockType.table) {
        if (t.trim().isNotEmpty && b.type.isText) paragraphs++;
        add(t);
      }
    }
    final notes = noteOrder(doc).where(doc.notes.containsKey).length;
    for (final id in noteOrder(doc)) {
      add(doc.notes[id] ?? '');
    }
    return DocStats(
      words: words,
      characters: chars,
      charactersNoSpaces: noSpaces,
      paragraphs: paragraphs,
      footnotes: notes,
      tables: doc.blocks.where((b) => b.type == BlockType.table).length,
      images: doc.blocks.where((b) => b.type == BlockType.image).length,
    );
  }

  // ---------------------------------------------------------------- TOC

  /// Headings 1–3 with text, in order.
  static List<TocEntry> toc(RichDoc doc) => [
    for (final b in doc.blocks)
      if (b.type.outlineLevel > 0 && b.plainText.trim().isNotEmpty)
        TocEntry(level: b.type.outlineLevel, text: b.plainText.trim().replaceAll('\n', ' '), blockId: b.id),
  ];

  // ----------------------------------------------------------- footnotes

  /// Footnote ids in reading order (each counted once).
  static List<String> noteOrder(RichDoc doc) {
    final out = <String>[];
    for (final b in doc.blocks) {
      for (final r in b.runs) {
        final id = r.style.note;
        if (id != null && !out.contains(id)) out.add(id);
      }
    }
    return out;
  }

  /// The mark printed for footnote [n]: "3" or "٣".
  static String noteMark(int n, {required bool arabicDigits}) => arabicDigits ? toArabicIndicDigits('$n') : '$n';

  /// Drops footnote texts nobody refers to any more.
  static void pruneNotes(RichDoc doc) {
    final used = noteOrder(doc).toSet();
    doc.notes.removeWhere((k, _) => !used.contains(k));
  }

  /// Whether text in this direction prints Arabic-Indic digits.
  static bool arabicDigitsFor(TextDir dir, PageSetup s) => dir == TextDir.rtl && s.arabicDigits;
}

class DocStats {
  const DocStats({
    required this.words,
    required this.characters,
    required this.charactersNoSpaces,
    required this.paragraphs,
    required this.footnotes,
    required this.tables,
    required this.images,
  });

  final int words;
  final int characters;
  final int charactersNoSpaces;
  final int paragraphs;
  final int footnotes;
  final int tables;
  final int images;
}

class TocEntry {
  const TocEntry({required this.level, required this.text, required this.blockId});
  final int level;
  final String text;
  final String blockId;
}
