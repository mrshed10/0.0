import '../arabic/bidi.dart';
import '../arabic/text_spec.dart';
import '../utils/format.dart';
import 'doc_model.dart';

/// Physical side of a header/footer line.
enum SlotSide { left, center, right }

/// One running line in the top or bottom margin: header, footer or page
/// number (merged with a header/footer sitting at the same place).
class DecorSlot {
  const DecorSlot({required this.text, required this.top, required this.side, required this.rtl});

  /// May contain `{page}` and `{pages}`.
  final String text;
  final bool top;
  final SlotSide side;
  final bool rtl;

  bool get needsTotal => text.contains('{pages}');

  /// The text for one page; on right-to-left lines the numbers can use
  /// Arabic-Indic digits.
  String forPage(int page, int pages, {bool arabicDigits = false}) {
    String n(int v) => arabicDigits && rtl ? toArabicIndicDigits('$v') : '$v';
    return text.replaceAll('{page}', n(page)).replaceAll('{pages}', n(pages));
  }

  Map<String, Object?> toMap() => {'text': text, 'top': top, 'side': side.name, 'rtl': rtl};
}

class PageDecor {
  /// The page-number text in the document's language.
  static String numberPattern(PageSetup s) => switch (s.numberFormat) {
    PageNumberFormat.plain => '{page}',
    PageNumberFormat.slashTotal => '{page} / {pages}',
    PageNumberFormat.pageOfTotal => s.rtl ? 'صفحة {page} من {pages}' : 'Page {page} of {pages}',
  };

  static SlotSide _side(BlockAlign a, bool rtl) => switch (a) {
    BlockAlign.center || BlockAlign.justify => SlotSide.center,
    BlockAlign.start => rtl ? SlotSide.right : SlotSide.left,
    BlockAlign.end => rtl ? SlotSide.left : SlotSide.right,
  };

  /// Header, footer and page number as positioned lines. Start/end follow
  /// the document's default direction (start = right in Arabic).
  static List<DecorSlot> slots(PageSetup s) {
    final out = <DecorSlot>[];
    final docRtl = s.rtl;
    bool dirOf(String t) {
      final d = Bidi.firstStrong(t.replaceAll(RegExp(r'\{pages?\}'), ''));
      return d == null ? docRtl : d == TextDir.rtl;
    }

    void add(String text, bool top, BlockAlign align) {
      final t = text.trim();
      if (t.isEmpty) return;
      out.add(DecorSlot(text: t, top: top, side: _side(align, docRtl), rtl: dirOf(t)));
    }

    add(s.header, true, s.headerAlign);
    add(s.footer, false, s.footerAlign);
    if (s.pageNumbers) {
      final top = s.numberPosition.top;
      final side = _side(s.numberPosition.align, docRtl);
      final pattern = numberPattern(s);
      final i = out.indexWhere((e) => e.top == top && e.side == side);
      if (i >= 0) {
        // Same place as the header/footer: one line, "Footer · 3".
        final e = out[i];
        out[i] = DecorSlot(text: '${e.text}  ·  $pattern', top: top, side: side, rtl: e.rtl);
      } else {
        out.add(DecorSlot(text: pattern, top: top, side: side, rtl: docRtl));
      }
    }
    return out;
  }

  /// Font size of header, footer and page numbers.
  static double size(PageSetup s) => (s.fontSize - 2).clamp(7.0, 14.0);

  /// Vertical centre of the header (top) or footer band: the middle of
  /// the margin, or of the room between a page border and the text.
  static double bandCenter(PageSetup s, bool top) {
    final margin = top ? s.marginTop : s.marginBottom;
    var edge = 0.0;
    if (s.hasBorder) {
      final inset = s.borderInsetMm * PageSetup.mm;
      final inner = inset + s.borderWidth / 2 + (s.borderStyle == PageBorderStyle.double ? s.borderWidth * 2.5 : 0);
      // Only when the border runs through the margin, not through the text.
      if (inner < margin - 4) edge = inner;
    }
    final fromEdge = (edge + margin) / 2;
    return top ? fromEdge : s.pageSize.height - fromEdge;
  }
}
