part of 'doc_editor_screen.dart';

/// Ribbon tabs, as in Word; [object] is the contextual tab of the selected
/// table, picture, shape, text box or table of contents.
enum RibbonTab { file, home, insert, design, layout, references, view, object }

/// The editor's ribbon: a strip of tabs over one scrollable row of tools,
/// kept above the keyboard.
class _Ribbon extends StatelessWidget {
  const _Ribbon({required this.state});
  final _DocEditorScreenState state;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final s = state;
    final b = s._active;
    final objectLabel = switch (b?.type) {
      BlockType.table => l.tabTable,
      BlockType.image => l.tabPicture,
      BlockType.shape => l.tabShape,
      BlockType.textBox => l.tabTextBox,
      BlockType.toc => l.tabToc,
      _ => null,
    };
    final tabs = s._readOnly
        ? [(RibbonTab.view, l.tabView)]
        : [
            (RibbonTab.file, l.tabFile),
            (RibbonTab.home, l.tabHome),
            (RibbonTab.insert, l.tabInsert),
            (RibbonTab.design, l.tabDesign),
            (RibbonTab.layout, l.tabLayout),
            (RibbonTab.references, l.tabReferences),
            (RibbonTab.view, l.tabView),
            if (objectLabel != null) (RibbonTab.object, objectLabel),
          ];
    var tab = s._tab;
    if (!tabs.any((e) => e.$1 == tab)) tab = s._readOnly ? RibbonTab.view : RibbonTab.home;
    final tools = _RibbonTools(state: s, context: context).build(tab);

    // Taps on the ribbon count as taps inside the text field, so the
    // keyboard stays open while formatting.
    return TextFieldTapRegion(
      child: Material(
        color: t.colorScheme.surfaceContainer,
        elevation: 4,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 36,
                child: ListView(
                  key: const ValueKey('ribbon-tabs'),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  children: [
                    for (final (id, label) in tabs)
                      RevealWhenSelected(
                        selected: id == tab,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
                          child: _TabChip(
                            label: label,
                            selected: id == tab,
                            contextual: id == RibbonTab.object,
                            onTap: () => s._set(() => s._tab = id),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              SizedBox(
                height: 52,
                child: ListView(
                  key: ValueKey('ribbon-${tab.name}'),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  children: [for (final w in tools) Center(child: w)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabChip extends StatelessWidget {
  const _TabChip({required this.label, required this.selected, required this.onTap, this.contextual = false});
  final String label;
  final bool selected;
  final bool contextual;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = selected ? cs.onPrimary : (contextual ? cs.tertiary : cs.onSurfaceVariant);
    return Material(
      color: selected ? (contextual ? cs.tertiary : cs.primary) : Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Center(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(color: fg, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ),
    );
  }
}

/// Builds the tools of one ribbon tab.
class _RibbonTools {
  _RibbonTools({required this.state, required this.context});
  final _DocEditorScreenState state;
  final BuildContext context;

  AppLocalizations get l => AppLocalizations.of(context);
  _DocEditorScreenState get s => state;
  DocBlock? get b => s._active;
  RichTextController? get c => s._activeCtrl;
  bool get text => b != null && b!.type.isText && c != null;
  bool get rtl => b != null ? s._dir(b!) == TextDir.rtl : s._doc.setup.rtl;

  List<Widget> build(RibbonTab tab) => switch (tab) {
    RibbonTab.file => _file(),
    RibbonTab.home => _home(),
    RibbonTab.insert => _insert(),
    RibbonTab.design => _design(),
    RibbonTab.layout => _layout(),
    RibbonTab.references => _references(),
    RibbonTab.view => _viewTools(),
    RibbonTab.object => _object(),
  };

  // -------------------------------------------------------------- widgets

  Widget btn(IconData icon, String tip, VoidCallback? onTap, {bool active = false, Key? key}) => IconButton(
    key: key,
    tooltip: tip,
    isSelected: active,
    visualDensity: VisualDensity.compact,
    icon: Icon(icon),
    onPressed: onTap,
  );

  /// Icon above a short caption, for the less familiar tools.
  Widget labeled(IconData icon, String label, VoidCallback? onTap, {bool active = false, Key? key}) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Material(
        color: active ? cs.secondaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 52, maxWidth: 92),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 22, color: onTap == null ? cs.onSurface.withValues(alpha: 0.38) : null),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: onTap == null ? cs.onSurface.withValues(alpha: 0.38) : null),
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

  void needText() => showSnack(context, l.tapInTextFirst);

  // ----------------------------------------------------------------- File

  List<Widget> _file() => [
    labeled(Icons.save_outlined, l.actionSave, () async {
      s._syncAll();
      DocText.pruneNotes(s._doc);
      await s._repo.save(s._doc);
      if (context.mounted) showSnack(context, l.docSaved);
    }),
    labeled(Icons.drive_file_rename_outline, l.actionRename, s._rename),
    labeled(Icons.visibility_outlined, l.preview, s._preview),
    labeled(Icons.print_outlined, l.actionPrint, s._preview),
    labeled(Icons.ios_share, l.exportAs, s._export),
    labeled(Icons.tune, l.pageSetup, s._pageSetup),
    labeled(Icons.info_outline, l.wordCount, s._showWordCount),
  ];

  // ----------------------------------------------------------------- Home

  List<Widget> _home() {
    final out = <Widget>[
      // Clipboard
      btn(Icons.content_cut, l.cut, text ? () => s._copy(cut: true) : null),
      btn(Icons.content_copy, l.actionCopy, text ? () => s._copy() : null),
      btn(Icons.content_paste, l.paste, text ? s._paste : null),
      btn(
        s._painter == null ? Icons.format_paint_outlined : Icons.format_paint,
        s._painter == null ? l.formatPainter : l.formatPainterApply,
        text ? s._formatPainter : null,
        active: s._painter != null,
        key: const ValueKey('tool-painter'),
      ),
      sep(),
    ];
    if (!text) {
      out.addAll([
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(l.tapInTextFirst, style: Theme.of(context).textTheme.bodySmall),
        ),
        sep(),
        btn(Icons.manage_search, l.findReplace, () => s._toggleFind(true)),
      ]);
      return out;
    }
    final b = this.b!;
    final c = this.c!;
    final st = c.currentStyle;
    final bs = BlockStyle.of(b.type, s._doc.setup);
    final fm = context.watch<FontManager>();
    final t = Theme.of(context);

    // Styles
    final styles = [
      (BlockType.paragraph, l.styleNormal),
      (BlockType.title, l.styleTitle),
      (BlockType.heading1, l.heading1),
      (BlockType.heading2, l.heading2),
      (BlockType.heading3, l.heading3),
      (BlockType.quote, l.quote),
    ];
    final typeLabel = switch (b.type) {
      BlockType.title => l.styleTitle,
      BlockType.heading1 => l.heading1,
      BlockType.heading2 => l.heading2,
      BlockType.heading3 => l.heading3,
      BlockType.quote => l.quote,
      BlockType.bullet => l.bulletList,
      BlockType.numbered => l.numberedList,
      BlockType.textBox => l.tabTextBox,
      _ => l.styleNormal,
    };
    out.addAll([
      PopupMenuButton<BlockType>(
        key: const ValueKey('tool-style'),
        tooltip: l.blockStyle,
        onSelected: (v) => s._setType(v),
        enabled: b.type != BlockType.textBox,
        itemBuilder: (_) => [
          for (final (type, label) in styles)
            CheckedPopupMenuItem(
              value: type,
              checked: b.type == type,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: switch (type) {
                    BlockType.title => 22,
                    BlockType.heading1 => 20,
                    BlockType.heading2 => 18,
                    BlockType.heading3 => 16,
                    _ => 14,
                  },
                  fontWeight: type == BlockType.paragraph || type == BlockType.quote
                      ? FontWeight.w400
                      : FontWeight.w700,
                ),
              ),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(typeLabel, style: t.textTheme.labelLarge),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
      ),
      sep(),
      // Font
      PopupMenuButton<String>(
        tooltip: l.font,
        onSelected: (id) => id.isEmpty ? s._openFonts() : s._style((x) => x.copyWith(fontId: id)),
        itemBuilder: (_) => [
          for (final f in fm.all)
            CheckedPopupMenuItem(
              value: f.id,
              checked: f.id == (st.fontId ?? s._doc.setup.fontId),
              child: Text(f.displayName, style: TextStyle(fontFamily: f.family, fontSize: 18)),
            ),
          const PopupMenuDivider(),
          PopupMenuItem(
            value: '',
            child: ListTile(leading: const Icon(Icons.add), title: Text(l.addFonts)),
          ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 96),
                child: Text(
                  fm.byId(st.fontId ?? s._doc.setup.fontId).displayName,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: fm.byId(st.fontId ?? s._doc.setup.fontId).family),
                ),
              ),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
      ),
      btn(
        Icons.text_decrease,
        l.fontSize,
        () => s._style((x) => x.copyWith(size: math.max(6, (x.size ?? bs.size) - 1))),
      ),
      PopupMenuButton<double>(
        tooltip: l.fontSize,
        initialValue: (st.size ?? bs.size).roundToDouble(),
        onSelected: (v) => s._style((x) => x.copyWith(size: v)),
        itemBuilder: (_) => [
          for (final v in const [
            8.0,
            9.0,
            10.0,
            11.0,
            12.0,
            14.0,
            16.0,
            18.0,
            20.0,
            24.0,
            28.0,
            32.0,
            36.0,
            48.0,
            72.0,
          ])
            PopupMenuItem(value: v, child: Text('${v.round()}')),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            border: Border.all(color: t.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text('${(st.size ?? bs.size).round()}', style: t.textTheme.labelLarge),
        ),
      ),
      btn(
        Icons.text_increase,
        l.fontSize,
        () => s._style((x) => x.copyWith(size: math.min(96, (x.size ?? bs.size) + 1))),
      ),
      sep(),
      btn(Icons.format_bold, l.bold, () => s._toggle((x) => x.bold, (x, v) => x.copyWith(bold: v)), active: st.bold),
      btn(
        Icons.format_italic,
        l.italic,
        () => s._toggle((x) => x.italic, (x, v) => x.copyWith(italic: v)),
        active: st.italic,
      ),
      btn(
        Icons.format_underlined,
        l.toolUnderline,
        () => s._toggle((x) => x.underline, (x, v) => x.copyWith(underline: v)),
        active: st.underline,
      ),
      btn(
        Icons.format_strikethrough,
        l.toolStrike,
        () => s._toggle((x) => x.strike, (x, v) => x.copyWith(strike: v)),
        active: st.strike,
      ),
      btn(
        Icons.superscript,
        l.superscript,
        () => s._toggle(
          (x) => x.script == TextScript.sup,
          (x, v) => x.copyWith(script: v ? TextScript.sup : TextScript.normal),
        ),
        active: st.script == TextScript.sup,
        key: const ValueKey('tool-sup'),
      ),
      btn(
        Icons.subscript,
        l.subscript,
        () => s._toggle(
          (x) => x.script == TextScript.sub,
          (x, v) => x.copyWith(script: v ? TextScript.sub : TextScript.normal),
        ),
        active: st.script == TextScript.sub,
      ),
      IconButton(
        tooltip: l.textColor,
        visualDensity: VisualDensity.compact,
        onPressed: () async {
          final col = await showColorEditor(context, initial: st.color ?? bs.color, eyedropper: s._eyedropper);
          if (col != null) s._style((x) => x.copyWith(color: col));
        },
        icon: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.format_color_text, size: 20),
            Container(width: 20, height: 4, color: st.color ?? bs.color),
          ],
        ),
      ),
      PopupMenuButton<int>(
        tooltip: l.highlightColor,
        icon: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.border_color_outlined, size: 20),
            Container(width: 20, height: 4, color: st.highlight ?? Colors.transparent),
          ],
        ),
        onSelected: (v) async {
          if (v == 0) {
            s._style((x) => x.copyWith(clearHighlight: true));
            return;
          }
          if (v == 2) {
            s._style((x) => x.copyWith(highlight: const Color(0xFFFFF176)));
            return;
          }
          final col = await showColorEditor(
            context,
            initial: st.highlight ?? const Color(0xFFFFF176),
            eyedropper: s._eyedropper,
          );
          if (col != null) s._style((x) => x.copyWith(highlight: col));
        },
        itemBuilder: (_) => [
          PopupMenuItem(value: 2, child: Text(l.highlightYellow)),
          PopupMenuItem(value: 1, child: Text(l.chooseColor)),
          PopupMenuItem(value: 0, enabled: st.highlight != null, child: Text(l.removeHighlight)),
        ],
      ),
      menu<CaseMode>(
        tip: l.changeCase,
        key: const ValueKey('tool-case'),
        onSelected: s._changeCase,
        items: [
          for (final (m, label) in [
            (CaseMode.sentence, l.caseSentence),
            (CaseMode.lower, l.caseLower),
            (CaseMode.upper, l.caseUpper),
            (CaseMode.title, l.caseTitle),
            (CaseMode.toggle, l.caseToggle),
          ])
            PopupMenuItem(value: m, child: Text(label)),
        ],
        child: const Padding(
          padding: EdgeInsets.all(8),
          child: Text('Aa', style: TextStyle(fontSize: 18)),
        ),
      ),
      btn(Icons.format_clear, l.clearFormatting, () {
        s._style(
          (x) => RunStyle.plain.copyWith(link: x.link, note: x.note, script: x.note != null ? TextScript.sup : null),
        );
      }),
      sep(),
    ]);
    out.addAll(_paragraph());
    out.addAll([sep(), btn(Icons.manage_search, l.findReplace, () => s._toggleFind(true))]);
    return out;
  }

  /// Lists, alignment, direction, spacing, shading and borders.
  List<Widget> _paragraph() {
    final b = this.b;
    if (b == null) return const [];
    final out = <Widget>[];
    if (b.type.isText) {
      out.addAll([
        btn(
          Icons.format_list_bulleted,
          l.bulletList,
          b.type == BlockType.textBox ? null : () => s._setType(BlockType.bullet),
          active: b.type == BlockType.bullet,
        ),
        btn(
          Icons.format_list_numbered,
          l.numberedList,
          b.type == BlockType.textBox ? null : () => s._setType(BlockType.numbered),
          active: b.type == BlockType.numbered,
        ),
      ]);
    }
    final aligns = [
      (BlockAlign.start, rtl ? Icons.format_align_right : Icons.format_align_left, l.alignStart),
      (BlockAlign.center, Icons.format_align_center, l.alignCenter),
      (BlockAlign.end, rtl ? Icons.format_align_left : Icons.format_align_right, l.alignEnd),
      if (b.type.isText) (BlockAlign.justify, Icons.format_align_justify, l.alignJustify),
    ];
    for (final (a, icon, tip) in aligns) {
      out.add(
        btn(icon, tip, () {
          b.align = a;
          s._changed();
        }, active: b.align == a),
      );
    }
    if (!b.type.isText) return out;
    out.add(
      Tooltip(
        message: rtl ? l.switchToLtr : l.switchToRtl,
        child: ActionChip(
          key: const ValueKey('tool-direction'),
          visualDensity: VisualDensity.compact,
          avatar: Icon(rtl ? Icons.format_textdirection_r_to_l : Icons.format_textdirection_l_to_r, size: 18),
          label: Text(rtl ? 'ع RTL' : 'EN LTR', textDirection: TextDirection.ltr),
          onPressed: s._toggleDirection,
        ),
      ),
    );
    out.addAll(_spacingTools(b));
    return out;
  }

  List<Widget> _spacingTools(DocBlock b) {
    final docLh = s._doc.setup.lineHeight;
    String f(double v) => v.toStringAsFixed(v == v.roundToDouble() ? 1 : 2);
    return [
      menu<double>(
        tip: l.lineSpacing,
        key: const ValueKey('tool-line-spacing'),
        onSelected: (v) {
          b.lineHeight = v <= 0 ? null : v;
          s._changed();
        },
        items: [
          CheckedPopupMenuItem(value: 0, checked: b.lineHeight == null, child: Text(l.spacingDefault(f(docLh)))),
          for (final v in const [1.0, 1.15, 1.5, 2.0, 2.5, 3.0])
            CheckedPopupMenuItem(value: v, checked: b.lineHeight == v, child: Text(f(v))),
        ],
        child: menuLabel(Icons.format_line_spacing, l.lineSpacing),
      ),
      menu<String>(
        tip: l.paragraphSpacing,
        onSelected: (v) {
          final parts = v.split(':');
          final value = double.parse(parts[1]);
          if (parts[0] == 'b') b.spaceBefore = value < 0 ? null : value;
          if (parts[0] == 'a') b.spaceAfter = value < 0 ? null : value;
          s._changed();
        },
        items: [
          PopupMenuItem(enabled: false, child: Text(l.spaceBefore)),
          for (final v in const [-1.0, 0.0, 6.0, 12.0, 18.0, 24.0])
            CheckedPopupMenuItem(
              value: 'b:$v',
              checked: (b.spaceBefore ?? -1) == v,
              child: Text(v < 0 ? l.spacingAuto : l.points(v.round())),
            ),
          const PopupMenuDivider(),
          PopupMenuItem(enabled: false, child: Text(l.spaceAfter)),
          for (final v in const [-1.0, 0.0, 6.0, 12.0, 18.0, 24.0])
            CheckedPopupMenuItem(
              value: 'a:$v',
              checked: (b.spaceAfter ?? -1) == v,
              child: Text(v < 0 ? l.spacingAuto : l.points(v.round())),
            ),
        ],
        child: menuLabel(Icons.height, l.paragraphSpacing),
      ),
      menu<int>(
        tip: l.shading,
        onSelected: (v) async {
          if (v == 0) {
            b.shade = null;
          } else {
            final col = await showColorEditor(
              context,
              initial: b.shade ?? const Color(0xFFE3F2FD),
              eyedropper: s._eyedropper,
            );
            if (col == null) return;
            b.shade = col;
          }
          s._changed();
        },
        items: [
          PopupMenuItem(value: 1, child: Text(l.chooseColor)),
          PopupMenuItem(value: 0, enabled: b.shade != null, child: Text(l.noShading)),
        ],
        child: IgnorePointer(child: labeled(Icons.format_color_fill, l.shading, () {}, active: b.shade != null)),
      ),
      menu<int>(
        tip: l.paragraphBorder,
        onSelected: (v) async {
          if (v == 0) {
            b.boxBorder = null;
          } else {
            final col = await showColorEditor(
              context,
              initial: b.boxBorder ?? const Color(0xFF546E7A),
              eyedropper: s._eyedropper,
            );
            if (col == null) return;
            b.boxBorder = col;
          }
          s._changed();
        },
        items: [
          PopupMenuItem(value: 1, child: Text(l.chooseColor)),
          PopupMenuItem(value: 0, enabled: b.boxBorder != null, child: Text(l.noBorder)),
        ],
        child: IgnorePointer(child: labeled(Icons.border_outer, l.paragraphBorder, () {}, active: b.boxBorder != null)),
      ),
    ];
  }

  // --------------------------------------------------------------- Insert

  List<Widget> _insert() {
    final link = c?.currentStyle.link;
    return [
      labeled(
        Icons.insert_page_break_outlined,
        l.pageBreak,
        () => s._insertAfterActive(DocBlock(id: s._repo.newId(), type: BlockType.pageBreak)),
        key: const ValueKey('tool-page-break'),
      ),
      labeled(Icons.table_chart_outlined, l.insertTable, s._insertTable, key: const ValueKey('tool-table')),
      labeled(Icons.image_outlined, l.toolImage, s._insertImage),
      menu<DocShapeKind>(
        tip: l.insertShape,
        key: const ValueKey('tool-shape'),
        onSelected: s._insertShape,
        items: [
          for (final (k, icon, label) in [
            (DocShapeKind.rectangle, Icons.crop_square, l.shapeRectangle),
            (DocShapeKind.rounded, Icons.rounded_corner, l.shapeRounded),
            (DocShapeKind.ellipse, Icons.circle_outlined, l.shapeEllipse),
            (DocShapeKind.triangle, Icons.change_history, l.shapeTriangle),
            (DocShapeKind.diamond, Icons.diamond_outlined, l.shapeDiamond),
            (DocShapeKind.star, Icons.star_border, l.shapeStar),
            (DocShapeKind.line, Icons.horizontal_rule, l.shapeLine),
            (DocShapeKind.arrow, Icons.arrow_right_alt, l.shapeArrow),
          ])
            PopupMenuItem(
              value: k,
              child: ListTile(leading: Icon(icon), title: Text(label)),
            ),
        ],
        child: menuLabel(Icons.category_outlined, l.insertShape),
      ),
      labeled(
        link == null ? Icons.link : Icons.edit_note,
        link == null ? l.insertLink : l.editLink,
        s._editLink,
        key: const ValueKey('tool-link'),
      ),
      if (link != null) labeled(Icons.open_in_new, l.openLink, s._openLink),
      labeled(Icons.text_fields, l.insertTextBox, s._insertTextBox, key: const ValueKey('tool-textbox')),
      labeled(Icons.emoji_symbols, l.insertSymbol, s._insertSymbol, key: const ValueKey('tool-symbol')),
      labeled(Icons.draw_outlined, l.insertSignature, s._insertSignature),
      labeled(
        Icons.horizontal_rule,
        l.divider,
        () => s._insertAfterActive(DocBlock(id: s._repo.newId(), type: BlockType.divider)),
      ),
    ];
  }

  // --------------------------------------------------------------- Design

  List<Widget> _design() {
    final setup = s._doc.setup;
    final fm = context.watch<FontManager>();
    return [
      labeled(Icons.title, l.headingColor, () async {
        final col = await showColorEditor(
          context,
          initial: setup.headingColor ?? const Color(0xFF1F3A5F),
          eyedropper: s._eyedropper,
        );
        if (col == null) return;
        setup.headingColor = col;
        s._changed();
      }, active: setup.headingColor != null),
      if (setup.headingColor != null)
        btn(Icons.format_color_reset, l.headingColorReset, () {
          setup.headingColor = null;
          s._changed();
        }),
      menu<String>(
        tip: l.documentFont,
        onSelected: (id) {
          setup.fontId = id;
          s._changed();
        },
        items: [
          for (final f in fm.all)
            CheckedPopupMenuItem(
              value: f.id,
              checked: f.id == setup.fontId,
              child: Text(f.displayName, style: TextStyle(fontFamily: f.family, fontSize: 18)),
            ),
        ],
        child: menuLabel(Icons.font_download_outlined, l.documentFont),
      ),
      menu<double>(
        tip: l.paragraphSpacingPreset,
        onSelected: (v) {
          setup.lineHeight = v;
          s._changed();
        },
        items: [
          for (final (v, label) in [(1.15, l.spacingCompact), (1.4, l.spacingNormal), (1.8, l.spacingRelaxed)])
            CheckedPopupMenuItem(value: v, checked: setup.lineHeight == v, child: Text(label)),
        ],
        child: menuLabel(Icons.density_medium, l.paragraphSpacingPreset),
      ),
      sep(),
      labeled(Icons.format_color_fill, l.pageColor, () => s._pageSetup(tab: 3)),
      labeled(Icons.crop_din, l.pageBorder, () => s._pageSetup(tab: 3)),
      labeled(Icons.water_drop_outlined, l.toolWatermark, () => s._pageSetup(tab: 3)),
      labeled(Icons.vertical_split_outlined, l.pageTabHeaderFooter, () => s._pageSetup(tab: 4)),
    ];
  }

  // --------------------------------------------------------------- Layout

  List<Widget> _layout() {
    final setup = s._doc.setup;
    final b = this.b;
    return [
      labeled(Icons.border_style, l.pageTabMargins, () => s._pageSetup(tab: 1)),
      labeled(
        setup.landscape ? Icons.crop_landscape : Icons.crop_portrait,
        setup.landscape ? l.landscape : l.portrait,
        () {
          setup.landscape = !setup.landscape;
          setup.fitMargins();
          s._changed();
        },
        key: const ValueKey('tool-orientation'),
      ),
      labeled(Icons.description_outlined, setup.sizeLabel ?? l.paperCustom, () => s._pageSetup(tab: 0)),
      labeled(
        setup.rtl ? Icons.format_textdirection_r_to_l : Icons.format_textdirection_l_to_r,
        setup.rtl ? l.docDirectionRtl : l.docDirectionLtr,
        () {
          setup.rtl = !setup.rtl;
          s._changed();
        },
      ),
      labeled(
        Icons.insert_page_break_outlined,
        l.pageBreak,
        () => s._insertAfterActive(DocBlock(id: s._repo.newId(), type: BlockType.pageBreak)),
      ),
      if (b != null && b.type.isText) ...[sep(), ..._spacingTools(b)],
    ];
  }

  // ----------------------------------------------------------- References

  List<Widget> _references() {
    final hasToc = s._doc.blocks.any((x) => x.type == BlockType.toc);
    return [
      labeled(
        Icons.toc,
        hasToc ? l.updateToc : l.insertToc,
        hasToc
            ? () {
                s._scheduleCount(immediate: true);
                showSnack(context, l.tocUpdated);
              }
            : s._insertToc,
        key: const ValueKey('tool-toc'),
      ),
      labeled(
        Icons.format_list_numbered_rtl,
        l.insertFootnote,
        s._insertFootnote,
        key: const ValueKey('tool-footnote'),
      ),
      labeled(Icons.spellcheck, l.wordCount, s._showWordCount, key: const ValueKey('tool-wordcount')),
      labeled(Icons.manage_search, l.findReplace, () => s._toggleFind(true)),
    ];
  }

  // ----------------------------------------------------------------- View

  List<Widget> _viewTools() {
    final view = s._view ?? DocView.web;
    return [
      labeled(
        Icons.article_outlined,
        l.printLayout,
        () => s._set(() => s._view = DocView.print),
        active: view == DocView.print,
        key: const ValueKey('view-print'),
      ),
      labeled(Icons.phone_android, l.webLayout, () => s._set(() => s._view = DocView.web), active: view == DocView.web),
      labeled(
        Icons.chrome_reader_mode_outlined,
        l.readMode,
        () {
          FocusScope.of(context).unfocus();
          s._set(() {
            s._view = view == DocView.read ? DocView.web : DocView.read;
            s._tab = RibbonTab.view;
          });
        },
        active: view == DocView.read,
        key: const ValueKey('view-read'),
      ),
      sep(),
      labeled(
        Icons.grid_4x4,
        l.gridlines,
        () => s._set(() => s._grid = !s._grid),
        active: s._grid,
        key: const ValueKey('view-grid'),
      ),
      labeled(
        Icons.account_tree_outlined,
        l.navigationPane,
        () => s._scaffoldKey.currentState?.openDrawer(),
        key: const ValueKey('view-nav'),
      ),
      sep(),
      btn(Icons.zoom_out, l.zoomOut, s._zoom > 0.5 ? () => s._set(() => s._zoom = math.max(0.5, s._zoom - 0.1)) : null),
      TextButton(
        key: const ValueKey('view-zoom'),
        onPressed: () => s._set(() => s._zoom = 1),
        child: Text('${(s._zoom * 100).round()}%'),
      ),
      btn(Icons.zoom_in, l.zoomIn, s._zoom < 3 ? () => s._set(() => s._zoom = math.min(3, s._zoom + 0.1)) : null),
    ];
  }

  // --------------------------------------------------------------- Object

  List<Widget> _object() {
    final b = this.b;
    if (b == null) return const [];
    final out = <Widget>[];
    switch (b.type) {
      case BlockType.table:
        final t = b.table ?? TableData.empty(2, 2);
        final (r, col) = s._cell;
        out.addAll([
          labeled(Icons.border_top, l.rowAbove, () => s._tableEdit(b, (t) => t.insertRow(r))),
          labeled(
            Icons.border_bottom,
            l.rowBelow,
            () => s._tableEdit(b, (t) => t.insertRow(r + 1)),
            key: const ValueKey('tool-row-below'),
          ),
          labeled(Icons.border_right, l.columnBefore, () => s._tableEdit(b, (t) => t.insertColumn(col))),
          labeled(
            Icons.border_left,
            l.columnAfter,
            () => s._tableEdit(b, (t) => t.insertColumn(col + 1)),
            key: const ValueKey('tool-col-after'),
          ),
          labeled(Icons.remove, l.deleteRow, t.rows.length > 1 ? () => s._tableEdit(b, (t) => t.removeRow(r)) : null),
          labeled(
            Icons.view_column_outlined,
            l.deleteColumn,
            t.columns > 1 ? () => s._tableEdit(b, (t) => t.removeColumn(col)) : null,
          ),
          labeled(
            Icons.table_rows_outlined,
            l.tableHeaderRow,
            () => s._tableEdit(b, (t) => t.header = !t.header),
            active: t.header,
          ),
          labeled(Icons.border_all, l.borderColor, () async {
            final c = await showColorEditor(context, initial: t.borderColor, eyedropper: s._eyedropper);
            if (c != null) s._tableEdit(b, (t) => t.borderColor = c);
          }),
          labeled(Icons.format_color_fill, l.headerShade, () async {
            final c = await showColorEditor(context, initial: t.headerShade, eyedropper: s._eyedropper);
            if (c != null) s._tableEdit(b, (t) => t.headerShade = c);
          }),
        ]);
      case BlockType.shape:
        final sh = b.shape ??= ShapeData();
        out.addAll([
          menu<DocShapeKind>(
            tip: l.insertShape,
            onSelected: (k) {
              sh.kind = k;
              s._changed();
            },
            items: [
              for (final k in DocShapeKind.values)
                CheckedPopupMenuItem(value: k, checked: sh.kind == k, child: Text(_shapeName(k))),
            ],
            child: menuLabel(Icons.category_outlined, _shapeName(sh.kind)),
          ),
          if (!sh.isLine)
            labeled(Icons.format_color_fill, l.fillColor, () async {
              final c = await showColorEditor(context, initial: sh.fill ?? Colors.white, eyedropper: s._eyedropper);
              if (c == null) return;
              sh.fill = c;
              s._changed();
            }),
          if (!sh.isLine && sh.fill != null)
            btn(Icons.format_color_reset, l.noFill, () {
              sh.fill = null;
              s._changed();
            }),
          labeled(Icons.border_color, l.lineColor, () async {
            final c = await showColorEditor(context, initial: sh.stroke, eyedropper: s._eyedropper);
            if (c == null) return;
            sh.stroke = c;
            s._changed();
          }),
          btn(Icons.line_weight, l.thinner, () {
            sh.strokeWidth = math.max(0.5, sh.strokeWidth - 0.5);
            s._changed();
          }),
          btn(Icons.line_weight, l.thicker, () {
            sh.strokeWidth = math.min(12, sh.strokeWidth + 0.5);
            s._changed();
          }),
          ..._sizeTools(b),
          if (!sh.isLine) ...[
            btn(Icons.unfold_less, l.shorter, () {
              sh.height = math.max(16, sh.height - 10);
              s._changed();
            }),
            btn(Icons.unfold_more, l.taller, () {
              sh.height = math.min(600, sh.height + 10);
              s._changed();
            }),
          ],
          sep(),
          ..._paragraph(),
        ]);
      case BlockType.textBox:
        out.addAll([
          ..._sizeTools(b),
          menu<ImageWrap>(
            tip: l.textWrap,
            onSelected: (w) {
              b.wrap = w;
              s._changed();
            },
            items: [
              CheckedPopupMenuItem(value: ImageWrap.none, checked: b.wrap == ImageWrap.none, child: Text(l.wrapInline)),
              CheckedPopupMenuItem(
                value: ImageWrap.textRight,
                checked: b.wrap == ImageWrap.textRight,
                child: Text(l.textRightOfImage),
              ),
              CheckedPopupMenuItem(
                value: ImageWrap.textLeft,
                checked: b.wrap == ImageWrap.textLeft,
                child: Text(l.textLeftOfImage),
              ),
            ],
            child: menuLabel(Icons.wrap_text, l.textWrap),
          ),
          labeled(Icons.format_color_fill, l.fillColor, () async {
            final c = await showColorEditor(context, initial: b.shade ?? Colors.white, eyedropper: s._eyedropper);
            if (c == null) return;
            b.shade = c;
            s._changed();
          }),
          labeled(Icons.border_color, l.lineColor, () async {
            final c = await showColorEditor(
              context,
              initial: b.boxBorder ?? const Color(0xFF546E7A),
              eyedropper: s._eyedropper,
            );
            if (c == null) return;
            b.boxBorder = c;
            s._changed();
          }),
          if (b.boxBorder != null)
            btn(Icons.border_clear, l.noBorder, () {
              b.boxBorder = null;
              s._changed();
            }),
          sep(),
          ..._paragraph(),
        ]);
      case BlockType.image:
        out.addAll([
          btn(Icons.crop_rotate, l.editImage, () => s._editImageBlock(b)),
          PopupMenuButton<String>(
            tooltip: l.textWrap,
            icon: Icon(switch (b.wrap) {
              ImageWrap.textRight => Icons.format_textdirection_l_to_r,
              ImageWrap.textLeft => Icons.format_textdirection_r_to_l,
              ImageWrap.none => Icons.wrap_text,
            }),
            onSelected: (v) => s._setTextPosition(b, v),
            itemBuilder: (_) => [
              for (final (v, icon, label) in [
                ('above', Icons.vertical_align_top, l.textAboveImage),
                ('below', Icons.vertical_align_bottom, l.textBelowImage),
                ('right', Icons.format_textdirection_l_to_r, l.textRightOfImage),
                ('left', Icons.format_textdirection_r_to_l, l.textLeftOfImage),
              ])
                PopupMenuItem(
                  value: v,
                  child: ListTile(leading: Icon(icon), title: Text(label)),
                ),
            ],
          ),
          ..._sizeTools(b),
          sep(),
          ..._paragraph(),
        ]);
      case BlockType.toc:
        out.addAll([
          labeled(Icons.refresh, l.updateToc, () {
            s._scheduleCount(immediate: true);
            showSnack(context, l.tocUpdated);
          }),
          labeled(Icons.edit_outlined, l.tocTitleLabel, () => s._renameToc(b)),
        ]);
      default:
        break;
    }
    out.addAll([
      sep(),
      btn(Icons.arrow_upward, l.moveUp, () => s._moveActive(-1)),
      btn(Icons.arrow_downward, l.moveDown, () => s._moveActive(1)),
      btn(Icons.delete_outline, l.deleteBlock, s._deleteActive, key: const ValueKey('tool-delete-block')),
    ]);
    return out;
  }

  List<Widget> _sizeTools(DocBlock b) => [
    btn(Icons.photo_size_select_small, l.smaller, () {
      b.imageWidth = math.max(0.15, b.imageWidth - 0.1);
      s._changed();
    }),
    Text('${(b.imageWidth * 100).round()}%', style: Theme.of(context).textTheme.labelLarge),
    btn(Icons.photo_size_select_large, l.larger, () {
      b.imageWidth = math.min(1, b.imageWidth + 0.1);
      s._changed();
    }),
  ];

  String _shapeName(DocShapeKind k) => switch (k) {
    DocShapeKind.rectangle => l.shapeRectangle,
    DocShapeKind.rounded => l.shapeRounded,
    DocShapeKind.ellipse => l.shapeEllipse,
    DocShapeKind.triangle => l.shapeTriangle,
    DocShapeKind.diamond => l.shapeDiamond,
    DocShapeKind.star => l.shapeStar,
    DocShapeKind.line => l.shapeLine,
    DocShapeKind.arrow => l.shapeArrow,
  };
}
