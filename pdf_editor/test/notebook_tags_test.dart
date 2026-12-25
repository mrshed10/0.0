import 'dart:math' as math;

import 'package:arabic_pdf_editor/core/arabic/fallback_text_engine.dart';
import 'package:arabic_pdf_editor/core/arabic/text_engine.dart';
import 'package:arabic_pdf_editor/core/arabic/text_spec.dart';
import 'package:arabic_pdf_editor/core/notebook/note_layout.dart';
import 'package:arabic_pdf_editor/core/notebook/note_pdf.dart';
import 'package:arabic_pdf_editor/core/notebook/note_tags.dart';
import 'package:arabic_pdf_editor/core/notebook/notebook_model.dart';
import 'package:arabic_pdf_editor/core/notebook/paper.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'notebook_fixtures.dart';

void main() {
  NoteTag todo(int p) => NoteTag(paragraph: p, todo: true);
  NoteTag flag(int p, NoteFlag f) => NoteTag(paragraph: p, flag: f);

  /// Tagged paragraphs after an edit, as (index, its text, what tag).
  List<(int, String, String)> after(String before, String now, List<NoteTag> tags) {
    final out = NoteTags.remap(before, now, tags);
    final parts = now.split('\n');
    return [for (final t in out) (t.paragraph, parts[t.paragraph], t.todo ? 'todo' : t.flag!.name)];
  }

  group('tags follow their paragraphs', () {
    const text = 'أولًا\nمهمة ثانية\nسؤال ثالث\nرابعًا';
    List<NoteTag> tags() => [todo(1), flag(2, NoteFlag.question)];

    test('typing inside a paragraph changes nothing', () {
      expect(after(text, text.replaceFirst('ثانية', 'ثانية جدًا'), tags()), [
        (1, 'مهمة ثانية جدًا', 'todo'),
        (2, 'سؤال ثالث', 'question'),
      ]);
    });

    test('a line break typed in a paragraph keeps the tag on its first part', () {
      expect(after(text, text.replaceFirst('مهمة ثانية', 'مهمة\nثانية'), tags()), [
        (1, 'مهمة', 'todo'),
        (3, 'سؤال ثالث', 'question'),
      ]);
    });

    test('a line break at the start of a paragraph pushes it down', () {
      final now = text.replaceFirst('مهمة ثانية', '\nمهمة ثانية');
      expect(after(text, now, tags()), [(2, 'مهمة ثانية', 'todo'), (3, 'سؤال ثالث', 'question')]);
      // Several lines pasted above a paragraph.
      final pasted = text.replaceFirst('مهمة ثانية', 'سطر أ\nسطر ب\nمهمة ثانية');
      expect(after(text, pasted, tags()), [(3, 'مهمة ثانية', 'todo'), (4, 'سؤال ثالث', 'question')]);
    });

    test('joining two paragraphs keeps the first one\'s tag only', () {
      final now = text.replaceFirst('ثانية\nسؤال', 'ثانية سؤال');
      expect(after(text, now, tags()), [(1, 'مهمة ثانية سؤال ثالث', 'todo')]);
      // Joining into an untagged paragraph drops the tag.
      final up = text.replaceFirst('أولًا\nمهمة', 'أولًا مهمة');
      expect(after(text, up, tags()), [(1, 'سؤال ثالث', 'question')]);
    });

    test('deleting a whole paragraph drops its tag; later ones move up', () {
      final now = text.replaceFirst('مهمة ثانية\n', '');
      expect(after(text, now, tags()), [(1, 'سؤال ثالث', 'question')]);
    });

    test('a selection across paragraphs, replaced, keeps the first one\'s tag', () {
      final now = text.replaceFirst('ثانية\nسؤال ثالث', 'جديدة');
      expect(after(text, now, tags()), [(1, 'مهمة جديدة', 'todo')]);
    });

    test('everything deleted, or nothing changed', () {
      expect(after(text, '', tags()), isEmpty);
      expect(identical(NoteTags.remap(text, text, tags()), tags()), isFalse);
      expect(after(text, text, tags()), [(1, 'مهمة ثانية', 'todo'), (2, 'سؤال ثالث', 'question')]);
    });

    test('random edits never move a tag off a paragraph they did not touch', () {
      final rnd = math.Random(7);
      for (var run = 0; run < 2000; run++) {
        final n = 3 + rnd.nextInt(8);
        // Unique paragraphs, some empty.
        final paras = [for (var i = 0; i < n; i++) rnd.nextInt(5) == 0 ? '' : 'فقرة $i ${'ب' * rnd.nextInt(4)}'];
        final before = paras.join('\n');
        final tags = [
          for (var i = 0; i < n; i++)
            if (rnd.nextBool()) NoteTag(paragraph: i, todo: rnd.nextBool(), flag: NoteFlag.important),
        ];
        final a = rnd.nextInt(before.length + 1);
        final b = math.min(before.length, a + rnd.nextInt(12));
        final inserted = ['', 'س', '\n', 'ص\n', '\nع', 'x\ny\n'][rnd.nextInt(6)];
        final now = before.replaceRange(a, b, inserted);
        final kept = NoteTags.remap(before, now, [for (final t in tags) t.copy()]);
        final nowParas = now.split('\n');

        // Invariants: in range, one per paragraph, in order.
        for (final t in kept) {
          expect(t.paragraph, inInclusiveRange(0, nowParas.length - 1), reason: '$before → $now');
        }
        expect(kept.map((t) => t.paragraph).toSet().length, kept.length);
        expect([...kept.map((t) => t.paragraph)]..sort(), kept.map((t) => t.paragraph).toList());

        // A tagged, non-empty paragraph whose text and both line breaks
        // around it are outside the edit keeps its tag, on its own text.
        var start = 0;
        for (var i = 0; i < n; i++) {
          final end = start + paras[i].length;
          final untouched = (b < start - 1 || a > end + 1 || (a == b && (a < start || a > end))) && paras[i].isNotEmpty;
          if (untouched && tags.any((t) => t.paragraph == i)) {
            final moved = kept.where((t) => nowParas[t.paragraph] == paras[i]);
            expect(moved, isNotEmpty, reason: 'paragraph $i "${paras[i]}" lost its tag: $before → $now');
          }
          start = end + 1;
        }
      }
    });
  });

  group('tagging', () {
    test('a checkbox on several paragraphs, toggled', () {
      var tags = NoteTags.toggleTodo([], [1, 2]);
      expect(tags.map((t) => (t.paragraph, t.todo)), [(1, true), (2, true)]);
      // Some already have one: all get it.
      tags = NoteTags.toggleTodo(tags, [2, 3]);
      expect(tags.map((t) => t.paragraph), [1, 2, 3]);
      // All have it: removed (and the empty tags go).
      tags = NoteTags.toggleTodo(tags, [1, 2, 3]);
      expect(tags, isEmpty);
    });

    test('one flag per paragraph, beside a checkbox', () {
      var tags = NoteTags.toggleTodo([], [0]);
      tags = NoteTags.toggleFlag(tags, [0], NoteFlag.important);
      expect((tags.single.todo, tags.single.flag), (true, NoteFlag.important));
      tags = NoteTags.toggleFlag(tags, [0], NoteFlag.later);
      expect(tags.single.flag, NoteFlag.later);
      tags = NoteTags.toggleFlag(tags, [0], NoteFlag.later);
      expect((tags.single.todo, tags.single.flag), (true, null));
      tags = NoteTags.setDone(tags, 0, true);
      expect(tags.single.done, isTrue);
      expect(tags.single.doneAt, isNotNull);
      // Removing the checkbox resets it.
      tags = NoteTags.toggleFlag(tags, [0], NoteFlag.question);
      tags = NoteTags.toggleTodo(tags, [0]);
      expect((tags.single.todo, tags.single.done, tags.single.flag), (false, false, NoteFlag.question));
      expect(NoteTags.clear(tags, [0]), isEmpty);
    });

    test('paragraphs of a selection', () {
      const t = 'أ\nبب\nججج';
      expect(NoteTags.paragraphAt(t, 0), 0);
      expect(NoteTags.paragraphAt(t, 2), 1);
      expect(NoteTags.paragraphAt(t, t.length), 2);
      expect(NoteTags.paragraphsIn(t, 3, 6), [1, 2]);
      expect(NoteTags.paragraphsIn(t, 6, 3), [1, 2]);
      expect(NoteTags.paragraphText(t, 1), 'بب');
    });

    test('tags round trip with the page; pages without tags still load', () {
      final page = NotePage(
        id: 'p',
        created: DateTime(2026),
        updated: DateTime(2026),
        text: 'أ\nب',
        tags: [
          NoteTag(paragraph: 0, todo: true, done: true, doneAt: DateTime(2026, 2)),
          NoteTag(paragraph: 1, flag: NoteFlag.question),
        ],
      );
      final back = NotePage.fromMap(page.toMap());
      expect(back.toMap(), page.toMap());
      expect(back.doneTodos, {0});
      final old = page.toMap()..remove('tags');
      expect(NotePage.fromMap(old).tags, isEmpty);
    });
  });

  group('icons', () {
    test('in the reading-start margin, beside the first line, not overlapping', () {
      final p = PaperSpec();
      final c = NoteLayout.contentRect(p);
      final tag = NoteTag(paragraph: 0, todo: true, flag: NoteFlag.important);
      final rtl = TagGlyphs.boxes(p, tag, 2, 14, true);
      expect(rtl, hasLength(2));
      expect(rtl[0].$2, isTrue); // the checkbox nearest the text
      for (final (b, _) in rtl) {
        expect(b.left, greaterThan(NotePdf.marginLine(p, true)!.$1.dx)); // past the margin line
        expect(b.right, lessThanOrEqualTo(p.size.width));
        expect(b.top, greaterThanOrEqualTo(NoteLayout.slotTop(p, 2)));
        expect(b.bottom, lessThanOrEqualTo(NoteLayout.slotTop(p, 3)));
      }
      expect(rtl[0].$1.overlaps(rtl[1].$1), isFalse);
      expect(rtl[1].$1.left, greaterThan(rtl[0].$1.left));

      final ltr = TagGlyphs.boxes(p, tag, 2, 14, false);
      for (final (b, _) in ltr) {
        expect(b.right, lessThan(c.left));
        expect(b.left, greaterThanOrEqualTo(0));
      }
      expect(ltr[1].$1.left, lessThan(ltr[0].$1.left));
      // Every paper spacing leaves room for both icons.
      for (final sp in [PaperSpacing.metric5, PaperSpacing.narrow, PaperSpacing.college, PaperSpacing.wide]) {
        final q = PaperSpec()..spacingPt = sp.points;
        final bs = TagGlyphs.boxes(q, tag, 2, sp.points * 0.7, true);
        expect(bs.last.$1.right, lessThanOrEqualTo(q.size.width - 2));
      }
    });

    test('every tag has a distinct, filled-in icon', () {
      final box = const Rect.fromLTWH(0, 0, 12, 12);
      final open = TagGlyphs.shapes(NoteTag(paragraph: 0, todo: true), true, box);
      final done = TagGlyphs.shapes(NoteTag(paragraph: 0, todo: true, done: true), true, box);
      expect(open, hasLength(1));
      expect(done.length, greaterThan(open.length)); // filled, with a tick
      for (final f in NoteFlag.values) {
        final shapes = TagGlyphs.shapes(NoteTag(paragraph: 0, flag: f), false, box);
        expect(shapes, isNotEmpty);
        for (final s in shapes) {
          for (final pt in s.points) {
            expect(box.inflate(0.01).contains(pt), isTrue, reason: '$f');
          }
        }
      }
    });
  });

  group('pdf', () {
    setUpAll(loadNotebookFonts);

    NotePage page({List<NoteTag>? tags}) => NotePage(
      id: 'p',
      created: DateTime(2026, 12, 25, 9, 30),
      updated: DateTime(2026, 12, 25),
      title: 'Lecture notes',
      text: longArabicText(paragraphs: 40).replaceFirst('\n', ' OneNote PDF Tasks\n'),
      tags: tags,
    );

    test('icons beside each tagged paragraph\'s first line, on its sheet', () async {
      final plain = page();
      final r = NoteLayout.paginate(plain, notebookFamily);
      // A paragraph on the second sheet.
      final far = r.sheets[1][3].paragraph;
      final tags = [
        NoteTag(paragraph: 0, todo: true),
        NoteTag(paragraph: 1, flag: NoteFlag.question),
        NoteTag(paragraph: far, todo: true, done: true, flag: NoteFlag.important),
      ];
      final drawn = <(int, int, Rect, bool)>[];
      await NotePdf.render(page(tags: tags), onTag: (s, p, b, todo) => drawn.add((s, p, b, todo)));
      expect(drawn.map((d) => (d.$1, d.$2, d.$4)), [(0, 0, true), (0, 1, false), (1, far, true), (1, far, false)]);
      // Level with the paragraph's first line.
      final firsts = r.firstLines;
      for (final (s, p, box, _) in drawn) {
        final (sheet, slot) = NoteLayout.placeOf(plain.paper, firsts[p]!);
        expect(sheet, s);
        final top = NoteLayout.slotTop(plain.paper, slot);
        expect(box.center.dy, inInclusiveRange(top, top + plain.paper.spacingPt));
      }
    });

    test('every text is prepared in one batch (each font embedded once)', () async {
      final engine = _RecordingEngine();
      final tags = [NoteTag(paragraph: 0, todo: true, done: true), NoteTag(paragraph: 2, todo: true)];
      await NotePdf.render(page(tags: tags), engine: engine);
      expect(engine.batches, 1);
      expect(engine.drawn, isNotEmpty);
      // Nothing is laid out on its own after the batch.
      expect(engine.drawn.where((k) => !engine.prepared.contains(k)), isEmpty);
      expect(engine.measured.where((k) => !engine.prepared.contains(k)), isEmpty);
    });

    test('tags change nothing in the text: same lines, same text layer', () async {
      final text = <(int, String, Rect)>[];
      final tagged = <(int, String, Rect)>[];
      final plainBytes = await NotePdf.render(page(), onDraw: (s, t, b, _) => text.add((s, t, b)));
      final taggedPage = page(
        tags: [
          NoteTag(paragraph: 0, todo: true, done: true),
          NoteTag(paragraph: 2, flag: NoteFlag.later),
          NoteTag(paragraph: 3, todo: true, flag: NoteFlag.important),
        ],
      );
      final taggedBytes = await NotePdf.render(taggedPage, onDraw: (s, t, b, _) => tagged.add((s, t, b)));
      expect(tagged, text);

      String extract(List<int> bytes) {
        final d = sf.PdfDocument(inputBytes: bytes);
        try {
          return sf.PdfTextExtractor(d).extractText();
        } finally {
          d.dispose();
        }
      }

      final a = extract(plainBytes), b = extract(taggedBytes);
      expect(b, a);
      expect(b, contains('OneNote PDF Tasks'));
      expect(b, contains('Lecture notes'));
    });
  });
}

/// Wraps the fallback engine and records what is prepared and drawn.
class _RecordingEngine implements TextEngine {
  final _inner = FallbackTextEngine();
  var batches = 0;
  final prepared = <String>{};
  final drawn = <String>[];
  final measured = <String>[];

  static String _key(TextSpec s) =>
      '${s.text}|${s.fontPath}|${s.fontSize}|${s.bold}|${s.color.toARGB32()}|${s.direction}|${s.align}';

  @override
  String get id => 'recording';

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<void> prepare(List<TextSpec> specs, StampSession session) async {
    batches++;
    prepared.addAll(specs.map(_key));
    await _inner.prepare(specs, session);
  }

  @override
  Future<Size> measure(TextSpec spec, StampSession session) {
    measured.add(_key(spec));
    return _inner.measure(spec, session);
  }

  @override
  Future<Size> draw(sf.PdfGraphics graphics, TextSpec spec, Offset topLeft, StampSession session) {
    drawn.add(_key(spec));
    return _inner.draw(graphics, spec, topLeft, session);
  }
}
