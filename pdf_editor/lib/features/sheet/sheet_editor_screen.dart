import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../app/settings_controller.dart';
import '../../core/arabic/bidi.dart';
import '../../core/arabic/text_spec.dart';
import '../../core/sheet/formula.dart';
import '../../core/sheet/sheet_engine.dart';
import '../../core/sheet/sheet_model.dart';
import '../../core/sheet/sheet_pdf.dart';
import '../../core/sheet/sheet_repository.dart';
import '../../core/sheet/sheet_xlsx.dart';
import '../../core/storage/app_paths.dart';
import '../../core/utils/format.dart';
import '../../core/utils/safe_io.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/color/color_editor.dart';
import '../../shared/dialogs.dart';
import '../../shared/file_result_sheet.dart';
import '../../shared/reveal_selected.dart';
import '../document/doc_preview_screen.dart';

part 'sheet_grid.dart';
part 'sheet_ribbon.dart';
part 'sheet_dialogs.dart';

/// Spreadsheet editor: a cell grid with a formula bar, sheet tabs and a
/// ribbon (Home, Insert, Formulas, Data, View, File).
class SheetEditorScreen extends StatefulWidget {
  const SheetEditorScreen({super.key, required this.bookId});
  final String bookId;

  @override
  State<SheetEditorScreen> createState() => _SheetEditorScreenState();
}

class _SheetEditorScreenState extends State<SheetEditorScreen> {
  late final SheetRepository _repo = context.read<SheetRepository>();
  late Workbook _book;
  late Calc _calc;

  /// The selected block and the active cell inside it.
  CellRange _sel = CellRange(0, 0, 0, 0);
  CellRef _cur = const CellRef(0, 0);

  final _edit = TextEditingController();
  final _focus = FocusNode();

  /// Cell being edited, or null.
  CellRef? _editing;

  /// The reference last put into a formula by tapping a cell, so the next
  /// tap replaces it.
  TextRange? _refRange;

  final _undo = <Map<String, Object?>>[];
  final _redo = <Map<String, Object?>>[];
  ClipBlock? _clip;
  String? _clipText;
  Timer? _saveTimer;
  bool _dirty = false;

  SheetTab _tab = SheetTab.home;
  double _zoom = 1;
  bool _showFormulas = false;

  /// Bumped on every change so the grid repaints and drops its text cache.
  int _rev = 0;
  final _gridKey = GlobalKey<_SheetGridState>();

  @override
  void initState() {
    super.initState();
    _book = _repo.byId(widget.bookId)!;
    _calc = Calc(_book);
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    if (_dirty) _repo.save(_book);
    _edit.dispose();
    _focus.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------ state

  void _set(VoidCallback f) => setState(f);

  Sheet get _s => _book.sheet;
  int get _si => _book.active.clamp(0, _book.sheets.length - 1);
  bool get _arabic => Localizations.localeOf(context).languageCode == 'ar';
  bool get _editingFormula => _editing != null && _edit.text.startsWith('=');

  /// Rows that hold data, so whole-column picks stay within it.
  int get _usedRows => math.max(_s.lastRow, 0);
  int get _usedCols => math.max(_s.lastCol, 0);

  /// Runs [change] as one undoable step.
  void _mutate(void Function() change) {
    _undo.add(_book.toMap());
    if (_undo.length > 60) _undo.removeAt(0);
    _redo.clear();
    change();
    _changed();
  }

  void _changed() {
    _calc.invalidate();
    _rev++;
    _dirty = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 700), _save);
    setState(() {});
  }

  Future<void> _save() async {
    _saveTimer?.cancel();
    _dirty = false;
    await _repo.save(_book);
  }

  void _restore(Map<String, Object?> m) {
    final active = _book.active;
    _book = Workbook.fromMap(m)..active = active.clamp(0, (m['sheets'] as List).length - 1);
    _calc = Calc(_book);
    _clampSelection();
    _changed();
  }

  void _doUndo() {
    if (_undo.isEmpty) return;
    _cancelEdit();
    _redo.add(_book.toMap());
    _restore(_undo.removeLast());
  }

  void _doRedo() {
    if (_redo.isEmpty) return;
    _cancelEdit();
    _undo.add(_book.toMap());
    _restore(_redo.removeLast());
  }

  void _clampSelection() {
    final r = math.min(_cur.row, SheetXlsx.maxRows - 1), c = math.min(_cur.col, SheetXlsx.maxCols - 1);
    _cur = CellRef(r, c);
    _sel = CellRange(
      math.min(_sel.top, SheetXlsx.maxRows - 1),
      math.min(_sel.left, SheetXlsx.maxCols - 1),
      math.min(_sel.bottom, SheetXlsx.maxRows - 1),
      math.min(_sel.right, SheetXlsx.maxCols - 1),
    );
  }

  // -------------------------------------------------------- selection

  void _select(CellRef ref, {CellRange? range}) {
    final g = SheetOps.expand(_s, range ?? CellRange(ref.row, ref.col, ref.row, ref.col));
    setState(() {
      _cur = ref;
      _sel = g;
    });
    _gridKey.currentState?.reveal(ref);
  }

  void _selectColumns(int a, int b) {
    setState(() {
      _cur = CellRef(0, math.min(a, b));
      _sel = CellRange(0, a, _usedRows, b);
    });
  }

  void _selectRows(int a, int b) {
    setState(() {
      _cur = CellRef(math.min(a, b), 0);
      _sel = CellRange(a, 0, b, _usedCols);
    });
  }

  void _selectAll() {
    setState(() {
      _cur = const CellRef(0, 0);
      _sel = CellRange(0, 0, _usedRows, _usedCols);
    });
  }

  /// A tap on a cell: select it, edit it when it was already active, put
  /// its reference into a formula being typed, or open its drop-down list.
  void _tapCell(CellRef ref, {bool onArrow = false, bool onFilter = false}) {
    if (_editingFormula && _canInsertRef()) {
      _insertRef(CellRange(ref.row, ref.col, ref.row, ref.col));
      return;
    }
    if (onFilter) {
      _commitEdit();
      _filterColumn(ref.col);
      return;
    }
    final again =
        _editing == null && _sel.isSingle && _cur == ref ||
        _sel.contains(ref.row, ref.col) &&
            _sel == SheetOps.expand(_s, CellRange(ref.row, ref.col, ref.row, ref.col)) &&
            _cur == ref;
    if (_editing != null) {
      if (!_commitEdit()) return;
      _focus.unfocus();
    }
    final list = _s.validationAt(ref.row, ref.col);
    if (onArrow && list != null) {
      _select(ref);
      _pickFromList(ref, list);
      return;
    }
    if (again) {
      if (list != null) {
        _pickFromList(ref, list);
      } else {
        _beginEdit();
      }
      return;
    }
    _select(ref);
  }

  /// A long press dragged over cells.
  void _dragSelect(CellRef anchor, CellRef to) {
    final g = CellRange(anchor.row, anchor.col, to.row, to.col);
    if (_editingFormula && _canInsertRef(dragging: true)) {
      _insertRef(g);
      return;
    }
    setState(() {
      _cur = anchor;
      _sel = SheetOps.expand(_s, g);
    });
  }

  // ---------------------------------------------------------- editing

  void _beginEdit({String? text}) {
    final ref = _cur;
    _editing = ref;
    _refRange = null;
    final t = text ?? SheetOps.editText(_s, ref.row, ref.col);
    _edit.value = TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
    _focus.requestFocus();
    setState(() {});
  }

  /// Stores the edited text. Returns false (and keeps editing) when the
  /// cell's drop-down list does not allow it.
  bool _commitEdit() {
    final ref = _editing;
    if (ref == null) return true;
    final text = _edit.text;
    if (text == SheetOps.editText(_s, ref.row, ref.col)) {
      _editing = null;
      _refRange = null;
      setState(() {});
      return true;
    }
    final before = _book.toMap();
    final ok = SheetOps.setInput(_book, _si, ref.row, ref.col, _closeParens(text));
    if (!ok) {
      showSnack(context, AppLocalizations.of(context).sheetNotInList);
      return false;
    }
    _undo.add(before);
    _redo.clear();
    _editing = null;
    _refRange = null;
    _changed();
    return true;
  }

  /// "=SUM(A1:A3" is saved as "=SUM(A1:A3)".
  static String _closeParens(String t) {
    if (!t.startsWith('=')) return t;
    var depth = 0;
    var quoted = false;
    for (final ch in t.split('')) {
      if (ch == '"') quoted = !quoted;
      if (quoted) continue;
      if (ch == '(') depth++;
      if (ch == ')') depth--;
    }
    return depth > 0 && !quoted ? t + ')' * depth : t;
  }

  void _cancelEdit() {
    if (_editing == null) return;
    _editing = null;
    _refRange = null;
    _focus.unfocus();
    setState(() {});
  }

  /// Enter: store and go to the cell below, still typing.
  void _submit() {
    if (!_commitEdit()) {
      _focus.requestFocus();
      return;
    }
    final below = CellRef(math.min(_cur.row + 1, SheetXlsx.maxRows - 1), _cur.col);
    final m = _s.mergeAt(_cur.row, _cur.col);
    final next = m == null ? below : CellRef(math.min(m.bottom + 1, SheetXlsx.maxRows - 1), m.left);
    _select(next);
    _beginEdit();
  }

  bool _canInsertRef({bool dragging = false}) {
    final sel = _edit.selection;
    if (!sel.isValid) return false;
    final r = _refRange;
    if (r != null && sel.isCollapsed && sel.baseOffset == r.end) return true;
    if (dragging && r != null) return true;
    final before = _edit.text.substring(0, sel.start).trimRight();
    if (before.isEmpty) return false;
    return '=(,;+-*/^&<>:،؛'.contains(before[before.length - 1]);
  }

  void _insertRef(CellRange g) {
    final a1 = g.isSingle ? g.start.a1 : g.a1;
    final sel = _edit.selection;
    final r = _refRange;
    final start = r != null && (sel.baseOffset == r.end || !sel.isCollapsed) ? r.start : sel.start;
    final end = r != null && (sel.baseOffset == r.end || !sel.isCollapsed) ? r.end : sel.end;
    final t = _edit.text.replaceRange(start, end, a1);
    _edit.value = TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: start + a1.length),
    );
    _refRange = TextRange(start: start, end: start + a1.length);
    _focus.requestFocus();
    setState(() {});
  }

  /// Types [s] into the cell being edited (formula helper keys).
  void _type(String s) {
    if (_editing == null) _beginEdit(text: '');
    final v = _edit.value;
    final sel = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
    final t = v.text.replaceRange(sel.start, sel.end, s);
    _edit.value = TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: sel.start + s.length),
    );
    _refRange = null;
    setState(() {});
  }

  Future<void> _pickFromList(CellRef ref, DataValidation v) async {
    final l = AppLocalizations.of(context);
    final current = _s.raw(ref.row, ref.col);
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(l.sheetPickValue(ref.a1), style: Theme.of(ctx).textTheme.titleMedium),
            ),
            for (final o in v.options)
              ListTile(
                title: Text(o),
                trailing: o == current ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(ctx, o),
              ),
            ListTile(
              leading: const Icon(Icons.backspace_outlined),
              title: Text(l.sheetClearContents),
              onTap: () => Navigator.pop(ctx, ''),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    _mutate(() => SheetOps.setInput(_book, _si, ref.row, ref.col, choice));
  }

  // -------------------------------------------------------- clipboard

  Future<void> _copy({bool cut = false}) async {
    _commitEdit();
    _clip = SheetOps.copy(_s, _sel, cut: cut);
    _clipText = SheetOps.copyText(_calc, _si, _sel);
    await Clipboard.setData(ClipboardData(text: _clipText!));
    if (mounted) showSnack(context, AppLocalizations.of(context).sheetCopied(_sel.a1));
  }

  Future<void> _paste() async {
    _commitEdit();
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    final clip = _clip;
    if (clip != null && (text == null || text == _clipText)) {
      _mutate(() {
        final g = SheetOps.paste(_s, _cur, clip);
        if (clip.cut) {
          final from = CellRange(
            clip.origin.row,
            clip.origin.col,
            clip.origin.row + clip.rows - 1,
            clip.origin.col + clip.cols - 1,
          );
          for (final ref in from.cells) {
            if (!g.contains(ref.row, ref.col)) _s.put(ref.row, ref.col, null);
          }
          _clip = null;
        }
        _sel = g;
      });
      return;
    }
    if (text == null || text.isEmpty) return;
    _mutate(() => _sel = SheetOps.pasteText(_book, _si, _cur, text));
  }

  // -------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final editing = _editing != null && _focus.hasFocus;
    return PopScope(
      canPop: _editing == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancelEdit();
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          title: InkWell(
            onTap: _renameBook,
            child: Text(_book.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          actions: [
            IconButton(
              key: const ValueKey('sheet-undo'),
              tooltip: l.actionUndo,
              onPressed: _undo.isEmpty ? null : _doUndo,
              icon: const Icon(Icons.undo),
            ),
            IconButton(tooltip: l.actionRedo, onPressed: _redo.isEmpty ? null : _doRedo, icon: const Icon(Icons.redo)),
            IconButton(tooltip: l.exportPdf, onPressed: _exportPdf, icon: const Icon(Icons.picture_as_pdf_outlined)),
          ],
        ),
        body: Column(
          children: [
            _formulaBar(l),
            const Divider(height: 1),
            Expanded(
              child: TextFieldTapRegion(
                child: _SheetGrid(key: _gridKey, state: this),
              ),
            ),
            if (editing)
              _SymbolBar(state: this)
            else ...[
              if (!keyboard) _sheetTabs(l),
              if (!keyboard) _SheetRibbon(state: this),
            ],
          ],
        ),
      ),
    );
  }

  Widget _formulaBar(AppLocalizations l) {
    final t = Theme.of(context);
    final editing = _editing != null;
    return Material(
      color: t.colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Row(
          children: [
            InkWell(
              key: const ValueKey('name-box'),
              onTap: _goTo,
              borderRadius: BorderRadius.circular(6),
              child: Container(
                width: 76,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                decoration: BoxDecoration(
                  border: Border.all(color: t.colorScheme.outlineVariant),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  _sel.isSingle || _sel == SheetOps.expand(_s, CellRange(_cur.row, _cur.col, _cur.row, _cur.col))
                      ? _cur.a1
                      : _sel.a1,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.textTheme.labelLarge,
                ),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: l.sheetFunctions,
              onSelected: _insertFunction,
              itemBuilder: (_) => [
                for (final f in Formula.functions)
                  PopupMenuItem(
                    value: f,
                    child: Text(f, textDirection: TextDirection.ltr),
                  ),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  'fx',
                  style: t.textTheme.titleMedium?.copyWith(fontStyle: FontStyle.italic, color: t.colorScheme.primary),
                ),
              ),
            ),
            Expanded(
              child: TextField(
                key: const ValueKey('formula-field'),
                controller: _edit,
                focusNode: _focus,
                readOnly: false,
                maxLines: 1,
                textInputAction: TextInputAction.next,
                onTap: () {
                  if (_editing == null) _beginEdit();
                },
                onChanged: (_) {
                  _editing ??= _cur;
                  _refRange = null;
                  setState(() {});
                },
                onSubmitted: (_) => _submit(),
                textDirection: _edit.text.startsWith('=')
                    ? TextDirection.ltr
                    : (Bidi.firstStrong(_edit.text) == TextDir.ltr ? TextDirection.ltr : null),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: editing ? null : _cellPreview(),
                ),
              ),
            ),
            if (editing) ...[
              IconButton(
                tooltip: l.actionCancel,
                visualDensity: VisualDensity.compact,
                onPressed: _cancelEdit,
                icon: const Icon(Icons.close),
              ),
              IconButton(
                key: const ValueKey('commit-edit'),
                tooltip: l.actionDone,
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  if (_commitEdit()) _focus.unfocus();
                },
                icon: Icon(Icons.check, color: t.colorScheme.primary),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// What the formula bar shows for the active cell when not editing.
  String _cellPreview() => SheetOps.editText(_s, _cur.row, _cur.col);

  Widget _sheetTabs(AppLocalizations l) {
    final t = Theme.of(context);
    return Material(
      color: t.colorScheme.surfaceContainerLow,
      child: SizedBox(
        height: 40,
        child: Row(
          children: [
            IconButton(
              key: const ValueKey('add-sheet'),
              tooltip: l.sheetAdd,
              visualDensity: VisualDensity.compact,
              onPressed: _addSheet,
              icon: const Icon(Icons.add),
            ),
            Expanded(
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final (i, sh) in _book.sheets.indexed)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                      child: GestureDetector(
                        onLongPress: () => _sheetMenu(i),
                        child: ChoiceChip(
                          label: Text(sh.name),
                          selected: i == _si,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) {
                            if (i == _si) {
                              _sheetMenu(i);
                              return;
                            }
                            _commitEdit();
                            setState(() {
                              _book.active = i;
                              _cur = const CellRef(0, 0);
                              _sel = CellRange(0, 0, 0, 0);
                              _rev++;
                            });
                            _gridKey.currentState?.resetScroll();
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------ sheets

  Future<void> _addSheet() async {
    final l = AppLocalizations.of(context);
    _commitEdit();
    _mutate(() {
      _book.sheets.add(Sheet(name: _book.freeName(l.sheetNamePrefix), rtl: _s.rtl, freezeRow: true));
      _book.active = _book.sheets.length - 1;
      _cur = const CellRef(0, 0);
      _sel = CellRange(0, 0, 0, 0);
    });
    _gridKey.currentState?.resetScroll();
  }

  Future<void> _sheetMenu(int i) async {
    final l = AppLocalizations.of(context);
    final v = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: Text(l.actionRename),
              onTap: () => Navigator.pop(ctx, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.copy_all_outlined),
              title: Text(l.duplicate),
              onTap: () => Navigator.pop(ctx, 'dup'),
            ),
            ListTile(
              leading: const Icon(Icons.swap_horiz),
              title: Text(_book.sheets[i].rtl ? l.dirLtr : l.dirRtl),
              onTap: () => Navigator.pop(ctx, 'dir'),
            ),
            if (_book.sheets.length > 1)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text(l.actionDelete),
                onTap: () => Navigator.pop(ctx, 'delete'),
              ),
          ],
        ),
      ),
    );
    if (v == null || !mounted) return;
    switch (v) {
      case 'rename':
        final name = await showTextInputDialog(context, title: l.actionRename, initial: _book.sheets[i].name);
        final clean = name == null ? null : SheetXlsx.sheetName(name.trim());
        if (clean == null || clean.isEmpty || !mounted) return;
        final other = _book.indexOfSheet(clean);
        if (other >= 0 && other != i) {
          showSnack(context, l.sheetNameTaken);
          return;
        }
        _mutate(() => SheetOps.renameSheet(_book, i, clean));
      case 'dup':
        _mutate(() {
          final copy = _book.sheets[i].copy()..name = _book.freeName('${_book.sheets[i].name} ');
          _book.sheets.insert(i + 1, copy);
          _book.active = i + 1;
        });
      case 'dir':
        _mutate(() => _book.sheets[i].rtl = !_book.sheets[i].rtl);
      case 'delete':
        if (!await confirmDialog(
          context,
          title: l.sheetDeleteConfirm(_book.sheets[i].name),
          confirmLabel: l.actionDelete,
        )) {
          return;
        }
        _mutate(() {
          _book.sheets.removeAt(i);
          _book.active = math.min(_book.active, _book.sheets.length - 1);
          _cur = const CellRef(0, 0);
          _sel = CellRange(0, 0, 0, 0);
        });
        _gridKey.currentState?.resetScroll();
    }
  }

  Future<void> _renameBook() async {
    final l = AppLocalizations.of(context);
    final t = await showTextInputDialog(context, title: l.actionRename, initial: _book.title);
    if (t == null || t.trim().isEmpty) return;
    _book.title = t.trim();
    _changed();
  }

  Future<void> _goTo() async {
    final l = AppLocalizations.of(context);
    final t = await showTextInputDialog(context, title: l.sheetGoTo, initial: _sel.a1);
    if (t == null) return;
    final text = t.trim().toUpperCase();
    final g = CellRange.parse(text) ?? (CellRef.parse(text) == null ? null : CellRange.parse('$text:$text'));
    if (g == null || g.bottom >= SheetXlsx.maxRows || g.right >= SheetXlsx.maxCols) {
      if (mounted) showSnack(context, l.sheetBadReference);
      return;
    }
    _select(g.start, range: g);
  }

  // ----------------------------------------------------------- actions

  void _style(CellStyle Function(CellStyle) f) {
    _commitEdit();
    _mutate(() => SheetOps.applyStyle(_s, _sel, f));
  }

  CellStyle get _curStyle => _s.style(_cur.row, _cur.col);

  void _insertFunction(String f) {
    final g = _sel;
    final aggregate = const {'SUM', 'AVERAGE', 'COUNT', 'COUNTA', 'MIN', 'MAX'}.contains(f);
    if (aggregate && !g.isSingle && g != SheetOps.expand(_s, CellRange(_cur.row, _cur.col, _cur.row, _cur.col))) {
      // A picked range: the result goes right after it.
      final target = g.rows == 1 && g.cols > 1
          ? CellRef(g.top, math.min(g.right + 1, SheetXlsx.maxCols - 1))
          : CellRef(math.min(g.bottom + 1, SheetXlsx.maxRows - 1), g.left);
      _commitEdit();
      _select(target);
      _beginEdit(text: '=$f(${g.a1})');
      return;
    }
    if (_editing != null && _edit.text.startsWith('=')) {
      _type('$f(');
      return;
    }
    _commitEdit();
    _beginEdit(text: '=$f(');
  }

  void _autoSum() {
    _commitEdit();
    final g = _sel;
    if (!g.isSingle && g != SheetOps.expand(_s, CellRange(_cur.row, _cur.col, _cur.row, _cur.col))) {
      _insertFunction('SUM');
      return;
    }
    _beginEdit(text: SheetOps.autoSum(_s, _calc, _si, _cur));
  }

  Future<void> _exportXlsx() async {
    _commitEdit();
    final l = AppLocalizations.of(context);
    final name = '${sanitizeFileName(_book.title.trim()).ifEmpty('spreadsheet')}.xlsx';
    final file = await runWithProgress(context, () async {
      final f = File(p.join(AppPaths.instance.work.path, name));
      await writeFileAtomic(f, SheetXlsx.export(_book, calc: _calc));
      return f;
    }, message: l.sheetExporting);
    if (file == null || !mounted) return;
    await showFileResultSheet(context, file, onSaveToLibrary: true);
  }

  Future<void> _exportPdf({bool all = false}) async {
    _commitEdit();
    await _save();
    if (!mounted) return;
    final l = AppLocalizations.of(context);
    final fontId = context.read<SettingsController>().defaultFontId;
    final book = Workbook.fromMap(_book.toMap());
    final sheets = all ? [for (var i = 0; i < book.sheets.length; i++) i] : [_si];
    final setup = _s.print;
    final size = SheetPdf.pageSize(setup);
    final details = [
      setup.landscape ? l.landscape : l.portrait,
      setup.paper.toUpperCase(),
      if (setup.fitWidth) l.sheetFitWidth,
      if (setup.repeatHeader) l.sheetRepeatHeader,
    ].join(' · ');
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DocPreviewScreen.custom(
          title: all || book.sheets.length == 1 ? book.title : '${book.title} - ${book.sheet.name}',
          id: '${book.id}-$_rev-$all',
          render: () => SheetPdf.render(book, sheets: sheets, fontId: fontId, arabicNames: _arabic),
          details: details,
          pageSize: size,
        ),
      ),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// Keys that phone keyboards hide, shown while typing in a cell.
class _SymbolBar extends StatelessWidget {
  const _SymbolBar({required this.state});
  final _SheetEditorScreenState state;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    const keys = ['=', '(', ')', ',', ':', '+', '-', '*', '/', '%', '"', '>', '<', '&', r'$'];
    return TextFieldTapRegion(
      child: Material(
        color: t.colorScheme.surfaceContainer,
        child: SizedBox(
          height: 42,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              children: [
                for (final f in const ['SUM', 'AVERAGE', 'IF'])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
                    child: ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(f),
                      onPressed: () => state._insertFunction(f),
                    ),
                  ),
                for (final k in keys)
                  InkWell(
                    onTap: () => state._type(k),
                    child: SizedBox(
                      width: 38,
                      child: Center(child: Text(k, style: t.textTheme.titleMedium)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
