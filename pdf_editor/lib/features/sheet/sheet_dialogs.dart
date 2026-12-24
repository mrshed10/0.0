part of 'sheet_editor_screen.dart';

/// Ribbon actions that need a dialog or touch rows and columns.
extension _SheetActions on _SheetEditorScreenState {
  AppLocalizations get _l => AppLocalizations.of(context);

  String get _defaultCurrency => _arabic ? NumFormat.currencies.first : r'$';

  // ------------------------------------------------------------ format

  void _setFormat(NumFormat f) => _style((c) => c.copyWith(format: f));

  void _decimals(int delta) {
    _commitEdit();
    _mutate(() {
      for (final ref in _sel.cells) {
        final st = _s.style(ref.row, ref.col);
        final f = st.format;
        if (f.isDateLike || f.kind == NumKind.text) continue;
        final v = _calc.valueAt(_si, ref.row, ref.col);
        if (f.kind == NumKind.general && v is! double) continue;
        var current = f.decimals;
        if (f.kind == NumKind.general) {
          final t = SheetValues.generalNumber(v as double);
          final dot = t.indexOf('.');
          current = dot < 0 ? 0 : t.length - dot - 1;
        }
        final next = (current + delta).clamp(0, 10);
        _s.setStyle(
          ref.row,
          ref.col,
          st.copyWith(
            format: f.kind == NumKind.general
                ? NumFormat(kind: NumKind.number, decimals: next)
                : f.copyWith(decimals: next),
          ),
        );
      }
    });
  }

  void _toggleMerge() {
    _commitEdit();
    final merged = _s.merges.any((m) => m.intersects(_sel));
    _mutate(() {
      if (merged) {
        SheetOps.unmerge(_s, _sel);
      } else {
        SheetOps.mergeCenter(_s, _sel);
        _cur = _sel.start;
      }
    });
  }

  Future<void> _numberFormat() async {
    _commitEdit();
    final l = _l;
    final value = _calc.valueAt(_si, _cur.row, _cur.col);
    final sample = value is double ? value : 1234.5678;
    var f = _curStyle.format;
    final kinds = [
      (NumKind.general, l.sheetFormatGeneral),
      (NumKind.number, l.sheetFormatNumber),
      (NumKind.currency, l.sheetFormatCurrency),
      (NumKind.percent, l.sheetFormatPercent),
      (NumKind.date, l.sheetFormatDate),
      (NumKind.time, l.sheetFormatTime),
      (NumKind.dateTime, l.sheetFormatDateTime),
      (NumKind.text, l.sheetFormatText),
    ];
    final picked = await showModalBottomSheet<NumFormat>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final preview = f.kind == NumKind.text
              ? '$sample'
              : SheetValues.format(f.isDateLike && value is! double ? 46023.5 : sample, f, arabicNames: _arabic);
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(l.sheetNumberFormat, style: Theme.of(ctx).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final (k, name) in kinds)
                          ChoiceChip(
                            key: ValueKey('fmt-${k.name}'),
                            label: Text(name),
                            selected: f.kind == k,
                            onSelected: (_) => set(() {
                              f = NumFormat(
                                kind: k,
                                decimals: k == NumKind.percent ? 0 : 2,
                                symbol: k == NumKind.currency ? _defaultCurrency : '',
                              );
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        preview,
                        key: const ValueKey('fmt-preview'),
                        textAlign: TextAlign.center,
                        style: Theme.of(ctx).textTheme.titleLarge,
                      ),
                    ),
                    if (const [NumKind.number, NumKind.currency, NumKind.percent].contains(f.kind)) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: Text(l.sheetDecimalPlaces)),
                          IconButton(
                            onPressed: f.decimals > 0
                                ? () => set(() => f = f.copyWith(decimals: f.decimals - 1))
                                : null,
                            icon: const Icon(Icons.remove),
                          ),
                          Text('${f.decimals}'),
                          IconButton(
                            onPressed: f.decimals < 10
                                ? () => set(() => f = f.copyWith(decimals: f.decimals + 1))
                                : null,
                            icon: const Icon(Icons.add),
                          ),
                        ],
                      ),
                      if (f.kind != NumKind.percent)
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(l.sheetThousands),
                          value: f.grouping,
                          onChanged: (v) => set(() => f = f.copyWith(grouping: v)),
                        ),
                    ],
                    if (f.kind == NumKind.currency)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final c in NumFormat.currencies)
                            ChoiceChip(
                              label: Text(c),
                              selected: f.symbol == c,
                              onSelected: (_) => set(() => f = f.copyWith(symbol: c)),
                            ),
                        ],
                      ),
                    if (f.isDateLike)
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final pt in [
                            if (f.kind != NumKind.time) ...NumFormat.datePatterns,
                            if (f.kind == NumKind.time) ...NumFormat.timePatterns,
                            if (f.kind == NumKind.dateTime) ...[
                              for (final t in NumFormat.timePatterns.take(2)) '${NumFormat.datePatterns.first} $t',
                            ],
                          ])
                            ChoiceChip(
                              label: Text(
                                SheetValues.format(46023.5, f.copyWith(pattern: pt), arabicNames: _arabic),
                                textDirection: TextDirection.ltr,
                              ),
                              selected: f.effectivePattern == pt,
                              onSelected: (_) => set(() => f = f.copyWith(pattern: pt)),
                            ),
                        ],
                      ),
                    const SizedBox(height: 12),
                    FilledButton(
                      key: const ValueKey('fmt-apply'),
                      onPressed: () => Navigator.pop(ctx, f),
                      child: Text(l.actionApply),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (picked != null) _setFormat(picked);
  }

  // ---------------------------------------------------- rows & columns

  void _insertRows({required bool below}) {
    _commitEdit();
    final g = _sel;
    final n = math.min(g.rows, 500);
    final at = below ? g.bottom + 1 : g.top;
    if (_s.lastRow + n >= SheetXlsx.maxRows) {
      showSnack(context, _l.officeTruncated(SheetXlsx.maxRows, SheetXlsx.maxCols));
      return;
    }
    _mutate(() {
      SheetOps.insertRows(_book, _si, at, n);
      _cur = CellRef(at, _cur.col);
      _sel = CellRange(at, g.left, at + n - 1, g.right);
    });
  }

  void _insertCols({required bool after}) {
    _commitEdit();
    final g = _sel;
    final n = math.min(g.cols, 50);
    final at = after ? g.right + 1 : g.left;
    if (_s.lastCol + n >= SheetXlsx.maxCols) {
      showSnack(context, _l.officeTruncated(SheetXlsx.maxRows, SheetXlsx.maxCols));
      return;
    }
    _mutate(() {
      SheetOps.insertCols(_book, _si, at, n);
      _cur = CellRef(_cur.row, at);
      _sel = CellRange(g.top, at, g.bottom, at + n - 1);
    });
  }

  void _deleteRows() {
    _commitEdit();
    final g = _sel;
    _mutate(() {
      SheetOps.deleteRows(_book, _si, g.top, g.rows);
      _cur = CellRef(g.top, _cur.col);
      _sel = CellRange(g.top, _cur.col, g.top, _cur.col);
    });
  }

  void _deleteCols() {
    _commitEdit();
    final g = _sel;
    _mutate(() {
      SheetOps.deleteCols(_book, _si, g.left, g.cols);
      _cur = CellRef(_cur.row, g.left);
      _sel = CellRange(_cur.row, g.left, _cur.row, g.left);
    });
  }

  Future<double?> _askSize(String title, double current) async {
    final l = _l;
    final ctrl = TextEditingController(text: SheetValues.generalNumber(current));
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          key: const ValueKey('size-field'),
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(suffixText: l.sheetPoints, helperText: l.sheetSizeRange),
          onSubmitted: (t) => Navigator.pop(ctx, SheetValues.parseNumber(t)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.actionCancel)),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, SheetValues.parseNumber(ctrl.text)),
            child: Text(l.actionApply),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (v == null) return null;
    return v.clamp(Sheet.minSize, 600.0).toDouble();
  }

  Future<void> _columnWidth() async {
    _commitEdit();
    final v = await _askSize(_l.sheetColumnWidth, _s.colWidth(_cur.col));
    if (v == null) return;
    _mutate(() {
      for (var c = _sel.left; c <= _sel.right; c++) {
        _s.colWidths[c] = v;
      }
    });
  }

  Future<void> _rowHeight() async {
    _commitEdit();
    final v = await _askSize(_l.sheetRowHeight, _s.rowHeight(_cur.row));
    if (v == null) return;
    _mutate(() {
      for (var r = _sel.top; r <= math.min(_sel.bottom, math.max(_s.lastRow, _sel.top)); r++) {
        _s.rowHeights[r] = v;
      }
    });
  }

  /// Column widths that fit the widest value (wrapped cells excluded).
  void _autoFit() {
    _commitEdit();
    final family = Theme.of(context).textTheme.bodyMedium?.fontFamily;
    _mutate(() {
      for (var c = _sel.left; c <= _sel.right; c++) {
        var widest = 0.0;
        for (var r = 0; r <= _s.lastRow; r++) {
          final cell = _s.cell(r, c);
          if (cell == null || cell.raw.isEmpty || cell.style.wrap || _s.mergeAt(r, c) != null) continue;
          final st = cell.style;
          final tp = TextPainter(
            text: TextSpan(
              text: _calc.display(_si, r, c, arabicNames: _arabic),
              style: TextStyle(
                fontFamily: family,
                fontSize: st.size,
                fontWeight: st.bold ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            textDirection: TextDirection.ltr,
            maxLines: 1,
          )..layout();
          widest = math.max(widest, tp.width);
          tp.dispose();
        }
        if (widest > 0) _s.colWidths[c] = (widest + 2 * SheetPdf.pad + 6).clamp(24.0, 400.0).roundToDouble();
      }
    });
  }

  // ---------------------------------------------------------- functions

  String _functionHelp(String f) {
    final l = _l;
    return switch (f) {
      'SUM' => l.fnSum,
      'AVERAGE' => l.fnAverage,
      'COUNT' => l.fnCount,
      'COUNTA' => l.fnCounta,
      'MIN' => l.fnMin,
      'MAX' => l.fnMax,
      'IF' => l.fnIf,
      'ROUND' => l.fnRound,
      'SUMIF' => l.fnSumif,
      'COUNTIF' => l.fnCountif,
      'AVERAGEIF' => l.fnAverageif,
      'IFERROR' => l.fnIferror,
      'ABS' => l.fnAbs,
      'AND' => l.fnAnd,
      'OR' => l.fnOr,
      'NOT' => l.fnNot,
      'CONCATENATE' || 'CONCAT' => l.fnConcat,
      'TODAY' => l.fnToday,
      _ => f,
    };
  }

  static const _syntax = {
    'SUM': 'SUM(A1:A10)',
    'AVERAGE': 'AVERAGE(A1:A10)',
    'COUNT': 'COUNT(A1:A10)',
    'COUNTA': 'COUNTA(A1:A10)',
    'MIN': 'MIN(A1:A10)',
    'MAX': 'MAX(A1:A10)',
    'IF': 'IF(A1>50,"✓","✗")',
    'ROUND': 'ROUND(A1,2)',
    'SUMIF': 'SUMIF(B1:B10,"x",C1:C10)',
    'COUNTIF': 'COUNTIF(A1:A10,">5")',
    'AVERAGEIF': 'AVERAGEIF(A1:A10,">0")',
    'IFERROR': 'IFERROR(A1/B1,0)',
    'ABS': 'ABS(A1)',
    'AND': 'AND(A1>0,B1>0)',
    'OR': 'OR(A1>0,B1>0)',
    'NOT': 'NOT(A1)',
    'CONCATENATE': 'CONCATENATE(A1," ",B1)',
    'CONCAT': 'CONCAT(A1,B1)',
    'TODAY': 'TODAY()',
  };

  Future<void> _functionList() async {
    final l = _l;
    final f = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        builder: (ctx, scroll) => ListView(
          controller: scroll,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(l.sheetFunctionsHelp, style: Theme.of(ctx).textTheme.bodyMedium),
            ),
            for (final fn in Formula.functions)
              ListTile(
                title: Text('=${_syntax[fn] ?? '$fn()'}', textDirection: TextDirection.ltr, textAlign: TextAlign.start),
                subtitle: Text(_functionHelp(fn)),
                onTap: () => Navigator.pop(ctx, fn),
              ),
          ],
        ),
      ),
    );
    if (f != null) _insertFunction(f);
  }

  // -------------------------------------------------------------- data

  bool get _hasHeader => _s.freezeRow || _s.filterOn;

  void _sort(bool ascending) {
    _commitEdit();
    final before = _book.toMap();
    final ok = SheetOps.sort(_book, _si, _calc, _cur.col, ascending: ascending, header: _hasHeader);
    if (!ok) {
      showSnack(context, _l.sheetSortMerged);
      return;
    }
    _undo.add(before);
    _redo.clear();
    _changed();
  }

  void _toggleFilter() {
    _commitEdit();
    _mutate(() {
      _s.filterOn = !_s.filterOn;
      if (!_s.filterOn) _s.filters.clear();
      if (_s.filterOn) _s.freezeRow = true;
    });
    if (_s.filterOn) showSnack(context, _l.sheetFilterHint);
  }

  void _clearFilters() => _mutate(() => _s.filters.clear());

  Future<void> _filterColumn(int col) async {
    final l = _l;
    final values = SheetOps.columnValues(_s, _calc, _si, col);
    final hidden = {...?_s.filters[col]};
    var query = '';
    final head = _calc.display(_si, 0, col);
    final result = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final shown = [
            for (final k in values.keys)
              if (query.isEmpty || k.toLowerCase().contains(query.toLowerCase())) k,
          ];
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.sizeOf(ctx).height * 0.7,
              child: Padding(
                padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
                child: Column(
                  children: [
                    ListTile(title: Text(l.sheetFilterTitle(head.isEmpty ? CellRef.colName(col) : head))),
                    Row(
                      children: [
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => Navigator.pop(ctx, 'asc'),
                            icon: const Icon(Icons.arrow_upward),
                            label: Text(l.sheetSortAsc),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => Navigator.pop(ctx, 'desc'),
                            icon: const Icon(Icons.arrow_downward),
                            label: Text(l.sheetSortDesc),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                      child: TextField(
                        decoration: InputDecoration(
                          isDense: true,
                          prefixIcon: const Icon(Icons.search),
                          hintText: l.searchHint,
                          border: const OutlineInputBorder(),
                        ),
                        onChanged: (t) => set(() => query = t),
                      ),
                    ),
                    CheckboxListTile(
                      title: Text(l.selectAll),
                      value: hidden.isEmpty ? true : (hidden.length == values.length ? false : null),
                      tristate: true,
                      onChanged: (_) => set(() {
                        if (hidden.isEmpty) {
                          hidden.addAll(values.keys);
                        } else {
                          hidden.clear();
                        }
                      }),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: ListView(
                        children: [
                          for (final k in shown)
                            CheckboxListTile(
                              dense: true,
                              title: Text(k.isEmpty ? l.sheetBlanks : k),
                              secondary: Text('${values[k]}'),
                              value: !hidden.contains(k),
                              onChanged: (v) => set(() => v == true ? hidden.remove(k) : hidden.add(k)),
                            ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.actionCancel)),
                          const Spacer(),
                          FilledButton(
                            key: const ValueKey('filter-apply'),
                            onPressed: () => Navigator.pop(ctx, hidden),
                            child: Text(l.actionApply),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (result == null || !mounted) return;
    if (result is String) {
      _cur = CellRef(_cur.row, col);
      _sort(result == 'asc');
      return;
    }
    _mutate(() {
      if (hidden.isEmpty) {
        _s.filters.remove(col);
      } else {
        _s.filters[col] = hidden;
      }
    });
  }

  Future<void> _removeDuplicates() async {
    _commitEdit();
    final l = _l;
    final last = _s.lastCol;
    if (last < 0 || _s.lastRow < 1) {
      showSnack(context, l.sheetDuplicatesRemoved(0));
      return;
    }
    var header = _hasHeader;
    final cols = <int>{for (var c = _sel.left; c <= math.min(_sel.right, last); c++) c};
    if (_sel.isSingle) {
      cols
        ..clear()
        ..addAll([for (var c = 0; c <= last; c++) c]);
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(l.sheetRemoveDuplicates),
          content: SizedBox(
            width: 320,
            child: ListView(
              shrinkWrap: true,
              children: [
                Text(l.sheetDuplicatesHelp),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l.sheetHasHeader),
                  value: header,
                  onChanged: (v) => set(() => header = v),
                ),
                for (var c = 0; c <= last; c++)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      header && _calc.display(_si, 0, c).isNotEmpty
                          ? '${CellRef.colName(c)} · ${_calc.display(_si, 0, c)}'
                          : l.sheetColumnN(CellRef.colName(c)),
                    ),
                    value: cols.contains(c),
                    onChanged: (v) => set(() => v == true ? cols.add(c) : cols.remove(c)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.actionCancel)),
            FilledButton(
              key: const ValueKey('dedupe-apply'),
              onPressed: cols.isEmpty ? null : () => Navigator.pop(ctx, true),
              child: Text(l.actionApply),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final before = _book.toMap();
    final n = SheetOps.removeDuplicates(_book, _si, _calc, cols, header: header);
    if (n > 0) {
      _undo.add(before);
      _redo.clear();
      _changed();
    }
    showSnack(context, l.sheetDuplicatesRemoved(n));
  }

  Future<void> _validation() async {
    _commitEdit();
    final l = _l;
    final g = _sel;
    final existing = _s.validationAt(_cur.row, _cur.col);
    final ctrl = TextEditingController(text: existing?.options.join('\n') ?? '');
    final result = await showDialog<List<String>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.sheetValidation),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.sheetValidationHelp(g.a1)),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('validation-field'),
                controller: ctrl,
                autofocus: true,
                minLines: 4,
                maxLines: 8,
                decoration: InputDecoration(border: const OutlineInputBorder(), hintText: l.sheetValidationHint),
              ),
            ],
          ),
        ),
        actions: [
          if (existing != null)
            TextButton(onPressed: () => Navigator.pop(ctx, <String>[]), child: Text(l.actionDelete)),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.actionCancel)),
          FilledButton(
            key: const ValueKey('validation-apply'),
            onPressed: () {
              final lines = ctrl.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
              final opts = lines.length == 1
                  ? lines.first.split(RegExp('[,،؛;]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList()
                  : lines;
              Navigator.pop(ctx, opts.toSet().toList());
            },
            child: Text(l.actionApply),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result == null || !mounted) return;
    _mutate(() {
      if (result.isEmpty && existing != null) _s.validations.remove(existing);
      SheetOps.setValidation(_s, g, result);
    });
  }

  // -------------------------------------------------------- page setup

  Future<void> _pageSetup() async {
    _commitEdit();
    final l = _l;
    final before = _book.toMap();
    final pr = _s.print;
    final start = pr.toMap();
    const papers = ['a4', 'a3', 'a5', 'letter', 'legal'];
    final preview = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final lay = SheetPdf.layout(_book, _si, _calc);
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l.pageSetup, style: Theme.of(ctx).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    '${l.pages(lay.pages.length)} · ${l.sheetScale((lay.scale * 100).round())}',
                    key: const ValueKey('page-count'),
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final pp in papers)
                        ChoiceChip(
                          label: Text(pp == 'letter' ? 'Letter' : (pp == 'legal' ? 'Legal' : pp.toUpperCase())),
                          selected: pr.paper == pp,
                          onSelected: (_) => set(() => pr.paper = pp),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(value: false, label: Text(l.portrait), icon: const Icon(Icons.crop_portrait)),
                      ButtonSegment(value: true, label: Text(l.landscape), icon: const Icon(Icons.crop_landscape)),
                    ],
                    selected: {pr.landscape},
                    onSelectionChanged: (v) => set(() => pr.landscape = v.first),
                  ),
                  SwitchListTile(
                    key: const ValueKey('fit-width'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.sheetFitWidth),
                    subtitle: Text(l.sheetFitWidthHelp),
                    value: pr.fitWidth,
                    onChanged: (v) => set(() => pr.fitWidth = v),
                  ),
                  SwitchListTile(
                    key: const ValueKey('repeat-header'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.sheetRepeatHeader),
                    subtitle: Text(l.sheetRepeatHeaderHelp),
                    value: pr.repeatHeader,
                    onChanged: (v) => set(() => pr.repeatHeader = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.sheetPrintGridlines),
                    value: pr.gridlines,
                    onChanged: (v) => set(() => pr.gridlines = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.sheetPageNumbers),
                    value: pr.pageNumbers,
                    onChanged: (v) => set(() => pr.pageNumbers = v),
                  ),
                  Row(
                    children: [
                      Text(l.margins),
                      Expanded(
                        child: Slider(
                          min: 0,
                          max: 72,
                          divisions: 18,
                          value: pr.margin.clamp(0, 72),
                          label: '${pr.margin.round()}',
                          onChanged: (v) => set(() => pr.margin = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.actionDone)),
                      const Spacer(),
                      FilledButton.icon(
                        onPressed: () => Navigator.pop(ctx, true),
                        icon: const Icon(Icons.visibility_outlined),
                        label: Text(l.preview),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (!mounted) return;
    if (pr.toMap().toString() != start.toString()) {
      _undo.add(before);
      _redo.clear();
      _changed();
    }
    if (preview == true) await _exportPdf();
  }
}
