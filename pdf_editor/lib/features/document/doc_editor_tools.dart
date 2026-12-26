part of 'doc_editor_screen.dart';

/// Print layout, web layout (reflowed for phones) or read mode.
enum DocView { print, web, read }

/// One find match: block, then plain-text offsets (no sentinel).
class _Hit {
  const _Hit(this.blockId, this.start, this.end);
  final String blockId;
  final int start;
  final int end;
}

/// Editing tools of the document editor (find & replace, clipboard, format
/// painter, footnotes, links, symbols, tables, contents, navigation).
extension _DocTools on _DocEditorScreenState {
  AppLocalizations get _l => AppLocalizations.of(context);

  // ----------------------------------------------------------- find

  void _toggleFind(bool on) {
    _set(() {
      _finding = on;
      if (!on) {
        _hits = const [];
        _hit = -1;
      }
    });
    if (on) {
      _refreshHits();
    } else {
      _applyHits();
    }
  }

  void _refreshHits({bool keepCurrent = false}) {
    final q = _findCtrl.text;
    final out = <_Hit>[];
    if (q.isNotEmpty) {
      for (final b in _doc.blocks) {
        if (!b.type.isText) continue;
        final text = _ctrls[b.id]?.plainText ?? b.plainText;
        for (final (s, e) in DocText.find(text, q, matchCase: _matchCase, wholeWord: _wholeWord)) {
          out.add(_Hit(b.id, s, e));
        }
      }
    }
    _hits = out;
    _hit = out.isEmpty ? -1 : (keepCurrent ? _hit.clamp(0, out.length - 1) : 0);
    _applyHits();
  }

  /// Shows the matches in the text fields without counting as an edit.
  void _applyHits() {
    _quiet(() {
      for (final e in _ctrls.entries) {
        final mine = <(int, int)>[];
        var current = -1;
        for (final (i, h) in _hits.indexed) {
          if (h.blockId != e.key) continue;
          if (i == _hit) current = mine.length;
          mine.add((h.start, h.end));
        }
        if (mine.isEmpty && e.value.searchHits.isEmpty) continue;
        e.value.setHits(mine, current);
      }
    });
    if (mounted) _set(() {});
  }

  void _stepHit(int delta) {
    if (_hits.isEmpty) return;
    _hit = (_hit + delta) % _hits.length;
    if (_hit < 0) _hit += _hits.length;
    _applyHits();
    _goToBlock(_hits[_hit].blockId);
  }

  void _replaceCurrent() {
    if (_hit < 0 || _hit >= _hits.length) return;
    final h = _hits[_hit];
    final c = _ctrls[h.blockId];
    if (c == null) return;
    c.replaceRange(h.start + 1, h.end + 1, [
      if (_replaceCtrl.text.isNotEmpty) TextRun(_replaceCtrl.text, c.styleAt(h.start + 1).forTyping),
    ]);
    _changed();
    _refreshHits(keepCurrent: true);
  }

  void _replaceAll() {
    final q = _findCtrl.text;
    if (q.isEmpty) return;
    var count = 0;
    for (final b in _doc.blocks) {
      if (b.type.isText) {
        final c = _ctrls[b.id];
        if (c == null) continue;
        final found = DocText.find(c.plainText, q, matchCase: _matchCase, wholeWord: _wholeWord);
        for (final (s, e) in found.reversed) {
          c.replaceRange(s + 1, e + 1, [
            if (_replaceCtrl.text.isNotEmpty) TextRun(_replaceCtrl.text, c.styleAt(s + 1).forTyping),
          ]);
        }
        count += found.length;
      } else if (b.table != null) {
        for (final row in b.table!.rows) {
          for (var i = 0; i < row.length; i++) {
            final found = DocText.find(row[i], q, matchCase: _matchCase, wholeWord: _wholeWord);
            for (final (s, e) in found.reversed) {
              row[i] = row[i].replaceRange(s, e, _replaceCtrl.text);
            }
            count += found.length;
          }
        }
        _resetCells(b);
      }
    }
    _changed();
    _refreshHits();
    showSnack(context, _l.replacedCount(count));
  }

  // ------------------------------------------------------ navigation

  void _goToBlock(String id) {
    final ctx = _blockKeys[id]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300), alignment: 0.2);
    }
    _set(() => _activeId = id);
  }

  // ------------------------------------------------------- clipboard

  Future<void> _copy({bool cut = false}) async {
    final c = _activeCtrl;
    if (c == null || c.selectedText.isEmpty) {
      showSnack(context, _l.selectTextFirst);
      return;
    }
    _clipRuns = c.selectedRuns;
    _clipText = c.selectedText;
    await Clipboard.setData(ClipboardData(text: _clipText!));
    if (cut) {
      final s = c.selection;
      c.replaceRange(s.start, s.end, const []);
      _changed();
    }
  }

  Future<void> _paste() async {
    final c = _activeCtrl;
    if (c == null) return;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final t = data?.text;
    if (t == null || t.isEmpty) return;
    // Our own copy keeps its formatting.
    final runs = t == _clipText && _clipRuns != null
        ? [for (final r in _clipRuns!) TextRun(r.text, r.style.forTyping)]
        : [TextRun(t.replaceAll('\r\n', '\n'), c.currentStyle.forTyping)];
    c.insertRuns(runs);
    _changed();
  }

  /// Picks up the style at the caret; the next "apply" pastes it.
  void _formatPainter() {
    final c = _activeCtrl;
    if (_painter != null) {
      if (c == null) return;
      final p = _painter!;
      final (a, b) = c.selectionOrWord();
      c.applyRange(a, b, (x) => p.copyWith(link: x.link, clearLink: x.link == null, note: x.note));
      _set(() => _painter = null);
      _changed();
      return;
    }
    if (c == null) return;
    _set(() => _painter = c.currentStyle.copyWith(clearLink: true, clearNote: true));
    showSnack(context, _l.formatPainterHint);
  }

  void _changeCase(CaseMode mode) {
    final c = _activeCtrl;
    if (c == null) return;
    final (a, b) = c.selectionOrWord();
    if (a >= b) return;
    final runs = c.runsIn(a, b);
    c.replaceRange(a, b, [for (final r in runs) TextRun(DocText.changeCase(r.text, mode), r.style)], select: true);
    _changed();
  }

  void _insertText(String text) {
    final c = _activeCtrl;
    if (c == null) {
      showSnack(context, _l.tapInTextFirst);
      return;
    }
    c.insertRuns([TextRun(text, c.currentStyle.forTyping)]);
    _changed();
    _focus[_activeId]?.requestFocus();
  }

  // ------------------------------------------------------- footnotes

  /// Writes the footnote numbers in reading order (after edits).
  void _renumberNotes() {
    if (_doc.notes.isEmpty || _quietDepth > 0) return;
    final order = <String>[];
    for (final b in _doc.blocks) {
      final c = _ctrls[b.id];
      for (final r in c?.runs ?? b.runs) {
        final id = r.style.note;
        if (id != null && _doc.notes.containsKey(id) && !order.contains(id)) order.add(id);
      }
    }
    final digits = _doc.setup.rtl && _doc.setup.arabicDigits;
    final marks = {for (final (i, id) in order.indexed) id: DocText.noteMark(i + 1, arabicDigits: digits)};
    _quiet(() {
      for (final b in _doc.blocks) {
        final c = _ctrls[b.id];
        if (c == null) continue;
        var offset = 1;
        final fixes = <(int, int, TextRun)>[];
        for (final r in c.runs) {
          final id = r.style.note;
          final want = id == null ? null : marks[id];
          if (want != null && r.text != want) fixes.add((offset, offset + r.text.length, TextRun(want, r.style)));
          offset += r.text.length;
        }
        if (fixes.isEmpty) continue;
        final sel = c.selection;
        for (final (s, e, run) in fixes.reversed) {
          c.replaceRange(s, e, [run]);
        }
        if (sel.isValid) {
          c.selection = TextSelection.collapsed(offset: sel.extentOffset.clamp(1, c.text.length));
        }
      }
    });
  }

  Future<void> _insertFootnote() async {
    final b = _active;
    final c = _activeCtrl;
    if (b == null || c == null || !b.type.isText || b.type == BlockType.textBox) {
      showSnack(context, _l.tapInTextFirst);
      return;
    }
    final sel = c.selection;
    final text = await showTextInputDialog(context, title: _l.footnoteText, maxLines: 4);
    if (text == null || text.trim().isEmpty || !mounted) return;
    final id = _repo.newId();
    _doc.notes[id] = text.trim();
    final at = sel.isValid ? sel.end : c.text.length;
    c.selection = TextSelection.collapsed(offset: at);
    final base = c.styleAt(at - 1).forTyping;
    c.insertRuns([TextRun('0', base.copyWith(note: id, script: TextScript.sup))]);
    c.typingStyle = base;
    _changed();
  }

  Future<void> _editFootnote(String id) async {
    final l = _l;
    final ctrl = TextEditingController(text: _doc.notes[id] ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.footnoteText),
        content: TextField(controller: ctrl, maxLines: 4, minLines: 2, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, '\u0000delete'), child: Text(l.actionDelete)),
          TextButton(onPressed: () => Navigator.pop(c), child: Text(l.actionCancel)),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: Text(l.actionSave)),
        ],
      ),
    );
    ctrl.dispose();
    if (result == null || !mounted) return;
    if (result == '\u0000delete') {
      // Remove the reference number from the text too.
      for (final b in _doc.blocks) {
        final c = _ctrls[b.id];
        if (c == null) continue;
        var offset = 1;
        final cuts = <(int, int)>[];
        for (final r in c.runs) {
          if (r.style.note == id) cuts.add((offset, offset + r.text.length));
          offset += r.text.length;
        }
        for (final (s, e) in cuts.reversed) {
          c.replaceRange(s, e, const []);
        }
      }
      _doc.notes.remove(id);
    } else if (result.trim().isNotEmpty) {
      _doc.notes[id] = result.trim();
    }
    _changed();
  }

  /// The footnotes, listed under the text (the PDF puts each at the bottom
  /// of its page).
  List<Widget> _buildNotes() {
    final order = <String>[];
    for (final b in _doc.blocks) {
      for (final r in _ctrls[b.id]?.runs ?? b.runs) {
        final id = r.style.note;
        if (id != null && _doc.notes.containsKey(id) && !order.contains(id)) order.add(id);
      }
    }
    if (order.isEmpty) return const [];
    final digits = _doc.setup.rtl && _doc.setup.arabicDigits;
    final style = TextStyle(
      fontFamily: FontManager.instance.byId(_doc.setup.fontId).family,
      fontSize: math.max(7, _doc.setup.fontSize * 0.8) * _scale,
      color: const Color(0xFF212121),
    );
    return [
      SizedBox(height: 12 * _scale),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(width: 80 * _scale, height: 0.8, color: Colors.black38),
      ),
      SizedBox(height: 4 * _scale),
      for (final (i, id) in order.indexed)
        InkWell(
          onTap: _readOnly ? null : () => _editFootnote(id),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 2 * _scale),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${DocText.noteMark(i + 1, arabicDigits: digits)} ',
                    style: style.copyWith(color: DocRenderService.linkColor, fontSize: style.fontSize! * 0.8),
                  ),
                  TextSpan(text: _doc.notes[id], style: style),
                ],
              ),
            ),
          ),
        ),
    ];
  }

  // ----------------------------------------------------------- links

  Future<void> _editLink() async {
    final c = _activeCtrl;
    if (c == null) {
      showSnack(context, _l.tapInTextFirst);
      return;
    }
    final l = _l;
    final sel = c.selection;
    final selected = c.selectedText;
    final current = c.currentStyle.link;
    final textCtrl = TextEditingController(text: selected);
    final urlCtrl = TextEditingController(text: current ?? '');
    final ok = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.insertLink),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected.isEmpty)
              TextField(
                controller: textCtrl,
                decoration: InputDecoration(labelText: l.linkText),
              ),
            TextField(
              controller: urlCtrl,
              autofocus: true,
              keyboardType: TextInputType.url,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: l.linkAddress, hintText: 'example.com'),
            ),
          ],
        ),
        actions: [
          if (current != null)
            TextButton(onPressed: () => Navigator.pop(ctx, '\u0000remove'), child: Text(l.removeLink)),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.actionCancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, urlCtrl.text.trim()), child: Text(l.actionSave)),
        ],
      ),
    );
    final text = textCtrl.text.trim();
    textCtrl.dispose();
    urlCtrl.dispose();
    if (ok == null || !mounted) return;
    if (ok == '\u0000remove') {
      final (a, b) = _linkRange(c);
      c.applyRange(a, b, (x) => x.copyWith(clearLink: true));
      _changed();
      return;
    }
    if (ok.isEmpty) return;
    if (selected.isNotEmpty) {
      c.selection = sel;
      c.apply((x) => x.copyWith(link: ok));
    } else if (current != null) {
      final (a, b) = _linkRange(c);
      c.applyRange(a, b, (x) => x.copyWith(link: ok));
    } else {
      final base = c.currentStyle.forTyping.copyWith(clearLink: true);
      c.insertRuns([TextRun(text.isEmpty ? ok : text, base.copyWith(link: ok))]);
      c.typingStyle = base;
    }
    _changed();
  }

  /// The whole link around the caret (sentinel-inclusive).
  (int, int) _linkRange(RichTextController c) {
    final at = c.selection.isValid ? c.selection.start : c.text.length;
    final link = c.styleAt(at).link ?? c.styleAt(at - 1).link;
    var a = at, b = at;
    while (a > 1 && c.styleAt(a - 1).link == link) {
      a--;
    }
    while (b < c.text.length && c.styleAt(b).link == link) {
      b++;
    }
    return (a, b);
  }

  Future<void> _openLink() async {
    final link = _activeCtrl?.currentStyle.link;
    if (link == null) return;
    final target = DocRenderService.normalizeLink(link);
    final uri = target == null ? null : Uri.tryParse(target);
    if (uri == null) {
      showSnack(context, _l.linkBlocked);
      return;
    }
    // Plain http is not encrypted: say so before leaving the app.
    if (!DocRenderService.directLinkSchemes.contains(uri.scheme.toLowerCase())) {
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(_l.linkInsecureTitle),
          content: Text(_l.linkInsecureBody(target!)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(_l.actionCancel)),
            FilledButton(
              key: const ValueKey('link-insecure-open'),
              onPressed: () => Navigator.pop(c, true),
              child: Text(_l.openLink),
            ),
          ],
        ),
      );
      if (go != true || !mounted) return;
    }
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) showSnack(context, _l.linkOpenFailed);
  }

  // --------------------------------------------------------- symbols

  Future<void> _insertSymbol() async {
    final l = _l;
    final groups = [
      (l.symbolsCommon, '© ® ™ § ¶ † ‡ • · … – — ° ′ ″ ‰ ※ ¤'),
      (l.symbolsArabic, '﷽ ﷺ ﷻ ؟ ، ؛ « » ٪ ﴾ ﴿ ۝ ۞ ؉ ؊ ٭ ـ'),
      (l.symbolsMath, '± × ÷ ≠ ≈ ≤ ≥ ∞ √ ∑ ∏ ∫ π ∆ ∂ ½ ¼ ¾ ² ³ ¹ ∈ ∩ ∪ ⊂ ∴'),
      (l.symbolsArrows, '← → ↑ ↓ ↔ ↕ ⇐ ⇒ ⇔ ➜ ➤ ↩ ↪'),
      (l.symbolsCurrency, r'$ € £ ¥ ¢ ₹ ₺ ₪ ﷼ ₽ ₩ ฿'),
      (l.symbolsMarks, '✓ ✔ ✗ ✘ ★ ☆ ♥ ♦ ♣ ♠ ☐ ☑ ☒ ● ○ ■ □ ▲ △ ◆ ◇ ☎ ✉ ✎ ☀ ☾'),
    ];
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.55,
          child: DefaultTabController(
            length: groups.length,
            child: Column(
              children: [
                TabBar(isScrollable: true, tabs: [for (final g in groups) Tab(text: g.$1)]),
                Expanded(
                  child: TabBarView(
                    children: [
                      for (final g in groups)
                        GridView.extent(
                          maxCrossAxisExtent: 56,
                          padding: const EdgeInsets.all(12),
                          children: [
                            for (final sym in g.$2.split(' '))
                              InkWell(
                                key: ValueKey('sym-$sym'),
                                onTap: () => Navigator.pop(ctx, sym),
                                child: Center(child: Text(sym, style: const TextStyle(fontSize: 24))),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (picked != null && mounted) _insertText(picked);
  }

  // ---------------------------------------------------------- tables

  Future<void> _insertTable() async {
    final l = _l;
    var rows = 3, cols = 3;
    var header = true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          Widget stepper(String label, int v, int min, int max, ValueChanged<int> set) => Row(
            children: [
              Expanded(child: Text(label)),
              IconButton(onPressed: v > min ? () => setD(() => set(v - 1)) : null, icon: const Icon(Icons.remove)),
              SizedBox(width: 28, child: Text('$v', textAlign: TextAlign.center)),
              IconButton(onPressed: v < max ? () => setD(() => set(v + 1)) : null, icon: const Icon(Icons.add)),
            ],
          );
          return AlertDialog(
            title: Text(l.insertTable),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                stepper(l.tableRows, rows, 1, 40, (v) => rows = v),
                stepper(l.tableColumns, cols, 1, 8, (v) => cols = v),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: header,
                  onChanged: (v) => setD(() => header = v),
                  title: Text(l.tableHeaderRow),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.actionCancel)),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l.insert)),
            ],
          );
        },
      ),
    );
    if (ok != true || !mounted) return;
    final b = DocBlock(id: _repo.newId(), type: BlockType.table, table: TableData.empty(rows, cols)..header = header);
    _insertAfterActive(b);
    _set(() {
      _activeId = b.id;
      _cell = (0, 0);
      _tab = RibbonTab.object;
    });
  }

  void _resetCells(DocBlock b) {
    final keys = _cellCtrls.keys.where((k) => k.startsWith('${b.id}|')).toList();
    for (final k in keys) {
      final c = _cellCtrls.remove(k);
      final f = _cellFocus.remove(k);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        c?.dispose();
        f?.dispose();
      });
    }
  }

  void _tableEdit(DocBlock b, void Function(TableData t) change) {
    final t = b.table;
    if (t == null) return;
    _set(() => change(t));
    _resetCells(b);
    _changed();
  }

  Widget _buildTable(DocBlock b, TextDirection dir) {
    final t = b.table ??= TableData.empty(3, 3);
    t.normalize();
    final base = _textStyle(b, RunStyle.plain).copyWith(height: 1.25);
    Widget cell(int r, int c) {
      final key = '${b.id}|$r|$c';
      final ctrl = _cellCtrls.putIfAbsent(key, () => TextEditingController(text: t.rows[r][c]));
      final focus = _cellFocus.putIfAbsent(key, () {
        final f = FocusNode();
        f.addListener(() {
          if (f.hasFocus) {
            _set(() {
              _activeId = b.id;
              _cell = (r, c);
              _tab = RibbonTab.object;
            });
          }
        });
        return f;
      });
      final cellDir = Bidi.firstStrong(ctrl.text);
      return Padding(
        padding: EdgeInsets.all(4 * _scale),
        child: TextField(
          controller: ctrl,
          focusNode: focus,
          readOnly: _readOnly,
          maxLines: null,
          textDirection: cellDir == null ? null : (cellDir == TextDir.rtl ? TextDirection.rtl : TextDirection.ltr),
          style: t.header && r == 0 ? base.copyWith(fontWeight: FontWeight.w700) : base,
          decoration: const InputDecoration.collapsed(hintText: null),
          onChanged: (v) {
            t.rows[r][c] = v;
            _changed();
          },
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.symmetric(vertical: 4 * _scale),
      child: Directionality(
        textDirection: dir,
        child: Table(
          border: TableBorder.all(color: t.borderColor, width: math.max(0.5, 0.7 * _scale)),
          defaultVerticalAlignment: TableCellVerticalAlignment.top,
          children: [
            for (var r = 0; r < t.rows.length; r++)
              TableRow(
                decoration: t.header && r == 0 ? BoxDecoration(color: t.headerShade) : null,
                children: [for (var c = 0; c < t.columns; c++) cell(r, c)],
              ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------- table of contents

  void _insertToc() {
    final b = DocBlock(id: _repo.newId(), type: BlockType.toc, runs: [TextRun(_l.tocTitle)]);
    // At the top, after a title if there is one.
    final at = _doc.blocks.isNotEmpty && _doc.blocks.first.type == BlockType.title ? 1 : 0;
    _set(() {
      _doc.blocks.insert(at, b);
      _doc.blocks.insert(at + 1, DocBlock(id: _repo.newId(), type: BlockType.pageBreak));
      _activeId = b.id;
    });
    _changed();
    _scheduleCount(immediate: true);
    WidgetsBinding.instance.addPostFrameCallback((_) => _goToBlock(b.id));
  }

  Widget _buildToc(DocBlock b, TextDirection dir) {
    final entries = DocText.toc(_doc);
    final s = _doc.setup;
    final base = _textStyle(b, RunStyle.plain);
    final digits = dir == TextDirection.rtl && s.arabicDigits;
    final title = b.plainText.trim();
    return Directionality(
      textDirection: dir,
      child: Padding(
        padding: EdgeInsets.only(bottom: 6 * _scale),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(bottom: 8 * _scale),
                child: Text(
                  title,
                  style: base.copyWith(
                    fontSize: s.fontSize * 1.6 * _scale,
                    fontWeight: FontWeight.w700,
                    color: s.headingColor,
                  ),
                ),
              ),
            if (entries.isEmpty)
              Text(
                _l.tocEmpty,
                style: base.copyWith(color: Colors.black45, fontStyle: FontStyle.italic),
              ),
            for (final e in entries)
              InkWell(
                onTap: () => _goToBlock(e.blockId),
                child: Padding(
                  padding: EdgeInsetsDirectional.only(start: (e.level - 1) * s.fontSize * 1.5 * _scale, bottom: 3),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          e.text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: base.copyWith(fontWeight: e.level == 1 ? FontWeight.w700 : FontWeight.w400),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Text(
                            '.' * 200,
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            style: base.copyWith(color: Colors.black38),
                          ),
                        ),
                      ),
                      Text(
                        _headingPages[e.blockId] == null
                            ? '…'
                            : (digits
                                  ? toArabicIndicDigits('${_headingPages[e.blockId]}')
                                  : '${_headingPages[e.blockId]}'),
                        style: base,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _renameToc(DocBlock b) async {
    final t = await showTextInputDialog(context, title: _l.tocTitleLabel, initial: b.plainText);
    if (t == null || !mounted) return;
    _set(() => b.runs = [if (t.trim().isNotEmpty) TextRun(t.trim())]);
    _changed();
  }

  // ------------------------------------------------- shapes and boxes

  void _insertShape(DocShapeKind kind) {
    final b = DocBlock(
      id: _repo.newId(),
      type: BlockType.shape,
      align: BlockAlign.center,
      imageWidth: kind == DocShapeKind.line || kind == DocShapeKind.arrow ? 0.6 : 0.35,
      shape: ShapeData(kind: kind, height: kind == DocShapeKind.line || kind == DocShapeKind.arrow ? 12 : 90),
    );
    _insertAfterActive(b);
    _set(() {
      _activeId = b.id;
      _tab = RibbonTab.object;
    });
  }

  void _insertTextBox() {
    final b = DocBlock(
      id: _repo.newId(),
      type: BlockType.textBox,
      align: BlockAlign.center,
      imageWidth: 0.6,
      boxBorder: const Color(0xFF546E7A),
      shade: const Color(0xFFF5F7FA),
      dir: _doc.setup.rtl ? TextDir.rtl : TextDir.ltr,
    );
    _insertAfterActive(b);
    _focusBlock(b, caret: 1);
  }

  // ---------------------------------------------------- word count

  Future<void> _showWordCount() async {
    _syncAll();
    final l = _l;
    final st = DocText.stats(_doc);
    final sel = _activeCtrl?.selectedText ?? '';
    String n(int v) => formatCount(context, v);
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(l.wordCount),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (label, value) in [
              (l.statPages, _pages == null ? '…' : n(_pages!)),
              (l.statWords, n(st.words)),
              (l.statChars, n(st.characters)),
              (l.statCharsNoSpaces, n(st.charactersNoSpaces)),
              (l.statParagraphs, n(st.paragraphs)),
              if (st.footnotes > 0) (l.statFootnotes, n(st.footnotes)),
              if (st.tables > 0) (l.statTables, n(st.tables)),
              if (sel.isNotEmpty) (l.statSelection, n(DocText.words(sel))),
            ])
              ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text(label), trailing: Text(value)),
          ],
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: Text(l.actionClose))],
      ),
    );
  }
}

String formatCount(BuildContext context, int v) =>
    Directionality.of(context) == TextDirection.rtl ? toArabicIndicDigits('$v') : '$v';

// ---------------------------------------------------------------------------

/// Find & replace bar (above the page).
class _FindBar extends StatelessWidget {
  const _FindBar({required this.state});
  final _DocEditorScreenState state;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = state;
    final count = s._hits.isEmpty
        ? l.findNoMatches
        : l.findPosition(formatCount(context, s._hit + 1), formatCount(context, s._hits.length));
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('find-field'),
                    controller: s._findCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: l.findHint,
                      prefixIcon: const Icon(Icons.search, size: 20),
                      suffixText: s._findCtrl.text.isEmpty ? null : count,
                    ),
                    onChanged: (_) => s._refreshHits(),
                    onSubmitted: (_) => s._stepHit(1),
                  ),
                ),
                IconButton(
                  tooltip: l.findPrevious,
                  onPressed: () => s._stepHit(-1),
                  icon: const Icon(Icons.keyboard_arrow_up),
                ),
                IconButton(
                  tooltip: l.findNext,
                  onPressed: () => s._stepHit(1),
                  icon: const Icon(Icons.keyboard_arrow_down),
                ),
                IconButton(
                  tooltip: l.actionClose,
                  onPressed: () => s._toggleFind(false),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('replace-field'),
                    controller: s._replaceCtrl,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: l.replaceHint,
                      prefixIcon: const Icon(Icons.find_replace, size: 20),
                    ),
                  ),
                ),
                TextButton(onPressed: s._hits.isEmpty ? null : s._replaceCurrent, child: Text(l.replaceOne)),
                TextButton(onPressed: s._hits.isEmpty ? null : s._replaceAll, child: Text(l.replaceAll)),
              ],
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(l.matchCase),
                    selected: s._matchCase,
                    onSelected: (v) {
                      s._matchCase = v;
                      s._refreshHits();
                    },
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(l.wholeWord),
                    selected: s._wholeWord,
                    onSelected: (v) {
                      s._wholeWord = v;
                      s._refreshHits();
                    },
                  ),
                  const SizedBox(width: 8),
                  Text(l.findArabicHint, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Navigation pane: the document's headings; a tap jumps there.
class _NavigationPane extends StatelessWidget {
  const _NavigationPane({required this.state});
  final _DocEditorScreenState state;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = state;
    final entries = [
      for (final b in s._doc.blocks)
        if ((b.type.outlineLevel > 0 || b.type == BlockType.title) && b.plainText.trim().isNotEmpty) b,
    ];
    final theme = Theme.of(context);
    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(l.navigationPane, style: theme.textTheme.titleMedium),
            ),
            if (entries.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(l.navigationEmpty)),
            Expanded(
              child: ListView(
                children: [
                  for (final b in entries)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsetsDirectional.only(
                        start: 16.0 + (math.max(1, b.type.outlineLevel) - 1) * 18,
                        end: 16,
                      ),
                      title: Text(
                        b.plainText.trim().replaceAll('\n', ' '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: b.type.outlineLevel <= 1 ? FontWeight.w700 : FontWeight.w400),
                      ),
                      trailing: s._headingPages[b.id] == null
                          ? null
                          : Text(formatCount(context, s._headingPages[b.id]!), style: theme.textTheme.bodySmall),
                      selected: s._activeId == b.id,
                      onTap: () {
                        Navigator.pop(context);
                        s._goToBlock(b.id);
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Faint 5 mm grid over the page (View → Gridlines).
class _GridPainter extends CustomPainter {
  _GridPainter(this.step);
  final double step;

  @override
  void paint(Canvas canvas, Size size) {
    if (step < 2) return;
    final p = Paint()
      ..color = const Color(0x2290A4AE)
      ..strokeWidth = 0.6;
    for (var x = 0.0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (var y = 0.0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.step != step;
}

/// Same geometry as the PDF renderer.
class _ShapePainter extends CustomPainter {
  _ShapePainter(this.shape, this.scale, {required this.rtl});
  final ShapeData shape;
  final double scale;
  final bool rtl;

  static Path pathFor(DocShapeKind kind, Rect r, {required bool rtl}) {
    final p = Path();
    switch (kind) {
      case DocShapeKind.rounded:
        p.addRRect(RRect.fromRectAndRadius(r, Radius.circular(math.min(r.width, r.height) * 0.18)));
      case DocShapeKind.ellipse:
        p.addOval(r);
      case DocShapeKind.triangle:
        p.addPolygon([r.topCenter, r.bottomRight, r.bottomLeft], true);
      case DocShapeKind.diamond:
        p.addPolygon([r.topCenter, r.centerRight, r.bottomCenter, r.centerLeft], true);
      case DocShapeKind.star:
        p.addPolygon([
          for (var i = 0; i < 10; i++)
            Offset(
              r.center.dx + r.width / 2 * (i.isEven ? 1 : 0.42) * math.cos((-90 + i * 36) * math.pi / 180),
              r.center.dy + r.height / 2 * (i.isEven ? 1 : 0.42) * math.sin((-90 + i * 36) * math.pi / 180),
            ),
        ], true);
      case DocShapeKind.line || DocShapeKind.arrow:
        p.moveTo(rtl ? r.right : r.left, r.center.dy);
        p.lineTo(rtl ? r.left : r.right, r.center.dy);
      case DocShapeKind.rectangle:
        p.addRect(r);
    }
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final sw = shape.strokeWidth * scale;
    final r = (Offset.zero & size).deflate(sw / 2);
    final path = pathFor(shape.kind, r, rtl: rtl);
    if (shape.fill != null && !shape.isLine) canvas.drawPath(path, Paint()..color = shape.fill!);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = shape.stroke;
    canvas.drawPath(path, stroke);
    if (shape.kind == DocShapeKind.arrow) {
      final tip = rtl ? r.left : r.right;
      final back = rtl ? tip + sw * 4 + 6 * scale : tip - sw * 4 - 6 * scale;
      final half = sw * 2.5 + 4 * scale;
      canvas.drawPath(
        Path()..addPolygon([
          Offset(tip, r.center.dy),
          Offset(back, r.center.dy - half),
          Offset(back, r.center.dy + half),
        ], true),
        Paint()..color = shape.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(_ShapePainter old) => true;
}
