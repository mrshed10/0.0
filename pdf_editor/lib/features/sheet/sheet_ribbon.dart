part of 'sheet_editor_screen.dart';

enum SheetTab { file, home, insert, formulas, data, view }

/// The spreadsheet ribbon: tabs over one scrollable row of tools.
class _SheetRibbon extends StatelessWidget {
  const _SheetRibbon({required this.state});
  final _SheetEditorScreenState state;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final s = state;
    final tabs = [
      (SheetTab.file, l.tabFile),
      (SheetTab.home, l.tabHome),
      (SheetTab.insert, l.tabInsert),
      (SheetTab.formulas, l.sheetTabFormulas),
      (SheetTab.data, l.sheetTabData),
      (SheetTab.view, l.tabView),
    ];
    final tools = _SheetTools(s, context).build(s._tab);
    return Material(
      color: t.colorScheme.surfaceContainer,
      elevation: 4,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 36,
              child: SingleChildScrollView(
                key: const ValueKey('sheet-ribbon-tabs'),
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    for (final (id, label) in tabs)
                      RevealWhenSelected(
                        selected: id == s._tab,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
                          child: Material(
                            color: id == s._tab ? t.colorScheme.primary : Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                            child: InkWell(
                              key: ValueKey('sheet-tab-${id.name}'),
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => s._set(() => s._tab = id),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                child: Center(
                                  child: Text(
                                    label,
                                    style: t.textTheme.labelLarge?.copyWith(
                                      color: id == s._tab ? t.colorScheme.onPrimary : t.colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            SizedBox(
              height: 54,
              child: ListView(
                key: ValueKey('sheet-ribbon-${s._tab.name}'),
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                children: [for (final w in tools) Center(child: w)],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetTools {
  _SheetTools(this.s, this.context);
  final _SheetEditorScreenState s;
  final BuildContext context;

  AppLocalizations get l => AppLocalizations.of(context);
  Sheet get sh => s._s;
  CellStyle get cs => s._curStyle;

  List<Widget> build(SheetTab tab) => switch (tab) {
    SheetTab.file => _file(),
    SheetTab.home => _home(),
    SheetTab.insert => _insert(),
    SheetTab.formulas => _formulas(),
    SheetTab.data => _data(),
    SheetTab.view => _view(),
  };

  // ------------------------------------------------------------ widgets

  Widget btn(IconData icon, String tip, VoidCallback? onTap, {bool active = false, Key? key}) => IconButton(
    key: key,
    tooltip: tip,
    isSelected: active,
    visualDensity: VisualDensity.compact,
    icon: Icon(icon),
    onPressed: onTap,
  );

  Widget labeled(IconData icon, String label, VoidCallback? onTap, {bool active = false, Key? key}) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Material(
        color: active ? c.secondaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 52, maxWidth: 96),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 22, color: onTap == null ? c.onSurface.withValues(alpha: 0.38) : null),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget sep() => const SizedBox(height: 28, child: VerticalDivider(width: 12));

  Widget menu<T>({
    required String tip,
    required Widget child,
    required List<PopupMenuEntry<T>> items,
    required ValueChanged<T> onSelected,
    Key? key,
  }) => PopupMenuButton<T>(key: key, tooltip: tip, onSelected: onSelected, itemBuilder: (_) => items, child: child);

  Widget menuLabel(IconData icon, String label, {Key? key}) =>
      IgnorePointer(child: labeled(icon, label, () {}, key: key));

  PopupMenuItem<T> item<T>(T value, IconData icon, String text, {bool checked = false}) => PopupMenuItem<T>(
    value: value,
    child: ListTile(
      dense: true,
      leading: Icon(icon),
      title: Text(text),
      trailing: checked ? const Icon(Icons.check, size: 18) : null,
    ),
  );

  // --------------------------------------------------------------- File

  List<Widget> _file() => [
    labeled(Icons.save_outlined, l.actionSave, () async {
      s._commitEdit();
      await s._save();
      if (context.mounted) showSnack(context, l.sheetSaved);
    }),
    labeled(Icons.drive_file_rename_outline, l.actionRename, s._renameBook),
    labeled(Icons.grid_on, l.sheetExportXlsx, s._exportXlsx, key: const ValueKey('export-xlsx')),
    labeled(Icons.picture_as_pdf_outlined, l.exportPdf, () => s._exportPdf(), key: const ValueKey('export-pdf')),
    if (s._book.sheets.length > 1)
      labeled(Icons.library_books_outlined, l.sheetPdfAllSheets, () => s._exportPdf(all: true)),
    labeled(Icons.print_outlined, l.actionPrint, () => s._exportPdf()),
    labeled(Icons.tune, l.pageSetup, () => s._pageSetup(), key: const ValueKey('sheet-page-setup')),
  ];

  // --------------------------------------------------------------- Home

  List<Widget> _home() {
    final st = cs;
    return [
      btn(Icons.content_cut, l.cut, () => s._copy(cut: true)),
      btn(Icons.content_copy, l.actionCopy, () => s._copy()),
      btn(Icons.content_paste, l.paste, s._paste),
      sep(),
      btn(
        Icons.format_bold,
        l.bold,
        () => s._style((c) => c.copyWith(bold: !st.bold)),
        active: st.bold,
        key: const ValueKey('sheet-bold'),
      ),
      btn(Icons.format_italic, l.italic, () => s._style((c) => c.copyWith(italic: !st.italic)), active: st.italic),
      btn(
        Icons.format_underlined,
        l.toolUnderline,
        () => s._style((c) => c.copyWith(underline: !st.underline)),
        active: st.underline,
      ),
      btn(
        Icons.strikethrough_s,
        l.toolStrike,
        () => s._style((c) => c.copyWith(strike: !st.strike)),
        active: st.strike,
      ),
      menu<double>(
        tip: l.fontSize,
        onSelected: (v) => s._style((c) => c.copyWith(fontSize: v)),
        items: [
          for (final v in const [8.0, 9.0, 10.0, 11.0, 12.0, 14.0, 16.0, 18.0, 20.0, 24.0, 28.0, 36.0])
            PopupMenuItem(value: v, child: Text(SheetValues.generalNumber(v))),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Chip(
            visualDensity: VisualDensity.compact,
            label: Text(SheetValues.generalNumber(st.size)),
            avatar: const Icon(Icons.format_size, size: 18),
          ),
        ),
      ),
      menu<String>(
        tip: l.textColor,
        onSelected: (v) async {
          if (v == 'auto') {
            s._style((c) => c.copyWith(clearColor: true));
            return;
          }
          final col = await showColorEditor(context, initial: st.color ?? Colors.black, allowAlpha: false);
          if (col != null) s._style((c) => c.copyWith(color: col));
        },
        items: [
          item('pick', Icons.palette_outlined, l.textColor),
          item('auto', Icons.format_color_reset_outlined, l.sheetAutomatic),
        ],
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(Icons.format_color_text, color: st.color),
        ),
      ),
      menu<String>(
        key: const ValueKey('sheet-fill'),
        tip: l.fillColor,
        onSelected: (v) async {
          if (v == 'none') {
            s._style((c) => c.copyWith(clearFill: true));
            return;
          }
          final col = await showColorEditor(context, initial: st.fill ?? const Color(0xFFFFF59D), allowAlpha: false);
          if (col != null) s._style((c) => c.copyWith(fill: col));
        },
        items: [
          item('pick', Icons.palette_outlined, l.fillColor),
          item('none', Icons.format_color_reset_outlined, l.sheetNoFill),
        ],
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(Icons.format_color_fill, color: st.fill),
        ),
      ),
      btn(Icons.border_all, l.sheetBorders, () => s._style((c) => c.copyWith(border: !st.border)), active: st.border),
      sep(),
      menu<HAlign>(
        tip: l.sheetHAlign,
        onSelected: (v) => s._style((c) => c.copyWith(hAlign: v)),
        items: [
          item(HAlign.general, Icons.auto_awesome_outlined, l.sheetAlignGeneral, checked: st.hAlign == HAlign.general),
          item(
            HAlign.left,
            sh.rtl ? Icons.format_align_right : Icons.format_align_left,
            l.alignStart,
            checked: st.hAlign == HAlign.left,
          ),
          item(HAlign.center, Icons.format_align_center, l.alignCenter, checked: st.hAlign == HAlign.center),
          item(
            HAlign.right,
            sh.rtl ? Icons.format_align_left : Icons.format_align_right,
            l.alignEnd,
            checked: st.hAlign == HAlign.right,
          ),
        ],
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(switch (st.hAlign) {
            HAlign.center => Icons.format_align_center,
            HAlign.right => sh.rtl ? Icons.format_align_left : Icons.format_align_right,
            _ => sh.rtl ? Icons.format_align_right : Icons.format_align_left,
          }),
        ),
      ),
      menu<VAlign>(
        tip: l.sheetVAlign,
        onSelected: (v) => s._style((c) => c.copyWith(vAlign: v)),
        items: [
          item(VAlign.top, Icons.vertical_align_top, l.sheetAlignTop, checked: st.vAlign == VAlign.top),
          item(VAlign.middle, Icons.vertical_align_center, l.sheetAlignMiddle, checked: st.vAlign == VAlign.middle),
          item(VAlign.bottom, Icons.vertical_align_bottom, l.sheetAlignBottom, checked: st.vAlign == VAlign.bottom),
        ],
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(switch (st.vAlign) {
            VAlign.top => Icons.vertical_align_top,
            VAlign.middle => Icons.vertical_align_center,
            VAlign.bottom => Icons.vertical_align_bottom,
          }),
        ),
      ),
      labeled(Icons.wrap_text, l.sheetWrap, () => s._style((c) => c.copyWith(wrap: !st.wrap)), active: st.wrap),
      labeled(
        Icons.merge_type,
        l.sheetMergeCenter,
        s._sel.isSingle && sh.mergeAt(s._cur.row, s._cur.col) == null ? null : s._toggleMerge,
        active: sh.mergeAt(s._cur.row, s._cur.col) != null,
        key: const ValueKey('sheet-merge'),
      ),
      sep(),
      labeled(Icons.pin_outlined, _formatName(st.format), s._numberFormat, key: const ValueKey('sheet-format')),
      btn(
        Icons.attach_money,
        l.sheetFormatCurrency,
        () => s._setFormat(NumFormat(kind: NumKind.currency, symbol: s._defaultCurrency)),
      ),
      btn(Icons.percent, l.sheetFormatPercent, () => s._setFormat(const NumFormat(kind: NumKind.percent, decimals: 0))),
      btn(Icons.exposure_plus_1, l.sheetMoreDecimals, () => s._decimals(1)),
      btn(Icons.exposure_neg_1, l.sheetFewerDecimals, () => s._decimals(-1)),
      sep(),
      menu<String>(
        key: const ValueKey('sheet-clear'),
        tip: l.sheetClear,
        onSelected: (v) {
          s._commitEdit();
          s._mutate(() => SheetOps.clear(sh, s._sel, contents: v != 'formats', formats: v != 'contents'));
        },
        items: [
          item('all', Icons.clear_all, l.sheetClearAll),
          item('contents', Icons.backspace_outlined, l.sheetClearContents),
          item('formats', Icons.format_clear, l.clearFormatting),
        ],
        child: menuLabel(Icons.cleaning_services_outlined, l.sheetClear),
      ),
    ];
  }

  String _formatName(NumFormat f) => switch (f.kind) {
    NumKind.general => l.sheetFormatGeneral,
    NumKind.number => l.sheetFormatNumber,
    NumKind.currency => l.sheetFormatCurrency,
    NumKind.percent => l.sheetFormatPercent,
    NumKind.date => l.sheetFormatDate,
    NumKind.time => l.sheetFormatTime,
    NumKind.dateTime => l.sheetFormatDateTime,
    NumKind.text => l.sheetFormatText,
  };

  // ------------------------------------------------------------- Insert

  List<Widget> _insert() => [
    labeled(
      Icons.table_rows_outlined,
      l.sheetInsertRowAbove,
      () => s._insertRows(below: false),
      key: const ValueKey('insert-row'),
    ),
    labeled(Icons.add_road, l.sheetInsertRowBelow, () => s._insertRows(below: true)),
    labeled(
      Icons.view_column_outlined,
      l.sheetInsertColBefore,
      () => s._insertCols(after: false),
      key: const ValueKey('insert-col'),
    ),
    labeled(Icons.add_box_outlined, l.sheetInsertColAfter, () => s._insertCols(after: true)),
    sep(),
    labeled(Icons.playlist_remove, l.sheetDeleteRows, s._deleteRows, key: const ValueKey('delete-rows')),
    labeled(Icons.remove_circle_outline, l.sheetDeleteCols, s._deleteCols),
    sep(),
    labeled(Icons.swap_horiz, l.sheetColumnWidth, s._columnWidth),
    labeled(Icons.swap_vert, l.sheetRowHeight, s._rowHeight),
    labeled(Icons.fit_screen_outlined, l.sheetAutoFit, s._autoFit),
  ];

  // ----------------------------------------------------------- Formulas

  List<Widget> _formulas() => [
    labeled(Icons.functions, l.sheetAutoSum, s._autoSum, key: const ValueKey('autosum')),
    sep(),
    for (final f in const ['SUM', 'AVERAGE', 'COUNT', 'MIN', 'MAX', 'IF', 'ROUND', 'SUMIF'])
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: ActionChip(
          key: ValueKey('fn-$f'),
          visualDensity: VisualDensity.compact,
          label: Text(f, textDirection: TextDirection.ltr),
          tooltip: s._functionHelp(f),
          onPressed: () => s._insertFunction(f),
        ),
      ),
    sep(),
    labeled(Icons.help_outline, l.sheetFunctions, s._functionList),
    labeled(
      Icons.code,
      l.sheetShowFormulas,
      () => s._set(() => s._showFormulas = !s._showFormulas),
      active: s._showFormulas,
    ),
  ];

  // --------------------------------------------------------------- Data

  List<Widget> _data() => [
    labeled(Icons.arrow_upward, l.sheetSortAsc, () => s._sort(true), key: const ValueKey('sort-asc')),
    labeled(Icons.arrow_downward, l.sheetSortDesc, () => s._sort(false)),
    sep(),
    labeled(
      Icons.filter_alt_outlined,
      l.filter,
      s._toggleFilter,
      active: sh.filterOn,
      key: const ValueKey('sheet-filter'),
    ),
    if (sh.filters.isNotEmpty) labeled(Icons.filter_alt_off_outlined, l.sheetClearFilters, s._clearFilters),
    labeled(Icons.layers_clear_outlined, l.sheetRemoveDuplicates, s._removeDuplicates, key: const ValueKey('dedupe')),
    labeled(Icons.arrow_drop_down_circle_outlined, l.sheetValidation, s._validation, key: const ValueKey('validation')),
    sep(),
    labeled(
      Icons.border_top,
      l.sheetFreezeRow,
      () => s._mutate(() => sh.freezeRow = !sh.freezeRow),
      active: sh.freezeRow,
      key: const ValueKey('freeze-row'),
    ),
    labeled(
      Icons.border_left,
      l.sheetFreezeCol,
      () => s._mutate(() => sh.freezeCol = !sh.freezeCol),
      active: sh.freezeCol,
    ),
  ];

  // --------------------------------------------------------------- View

  List<Widget> _view() => [
    labeled(Icons.grid_4x4, l.gridlines, () => s._mutate(() => sh.gridlines = !sh.gridlines), active: sh.gridlines),
    btn(Icons.zoom_out, l.zoomOut, () => s._set(() => s._zoom = (s._zoom - 0.1).clamp(0.5, 3.0))),
    TextButton(
      onPressed: () => s._set(() => s._zoom = 1),
      child: Text('${(s._zoom * 100).round()}%', textDirection: TextDirection.ltr),
    ),
    btn(Icons.zoom_in, l.zoomIn, () => s._set(() => s._zoom = (s._zoom + 0.1).clamp(0.5, 3.0))),
    sep(),
    labeled(
      sh.rtl ? Icons.format_textdirection_r_to_l : Icons.format_textdirection_l_to_r,
      sh.rtl ? l.dirRtl : l.dirLtr,
      () => s._mutate(() => sh.rtl = !sh.rtl),
      key: const ValueKey('sheet-direction'),
    ),
    labeled(
      Icons.code,
      l.sheetShowFormulas,
      () => s._set(() => s._showFormulas = !s._showFormulas),
      active: s._showFormulas,
    ),
  ];
}
