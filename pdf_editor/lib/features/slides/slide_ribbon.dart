part of 'deck_editor_screen.dart';

enum DeckTab { file, home, insert, format, arrange, design }

/// The presentation ribbon: tabs over one scrollable row of tools.
class _DeckRibbon extends StatelessWidget {
  const _DeckRibbon({required this.state});
  final _DeckEditorScreenState state;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final s = state;
    final tabs = [
      (DeckTab.file, l.tabFile),
      (DeckTab.home, l.tabHome),
      (DeckTab.insert, l.tabInsert),
      (DeckTab.format, l.deckTabFormat),
      (DeckTab.arrange, l.deckTabArrange),
      (DeckTab.design, l.tabDesign),
    ];
    final tools = _DeckTools(s, context).build(s._tab);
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
                key: const ValueKey('deck-ribbon-tabs'),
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
                              key: ValueKey('deck-tab-${id.name}'),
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
              height: 58,
              child: ListView(
                key: ValueKey('deck-ribbon-${s._tab.name}'),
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

class _DeckTools {
  _DeckTools(this.s, this.context);
  final _DeckEditorScreenState s;
  final BuildContext context;

  AppLocalizations get l => AppLocalizations.of(context);
  List<SlideEl> get sel => s._selEls;
  SlideEl? get first => s._first;
  SlideEl? get firstText => s._textEls.firstOrNull;

  List<Widget> build(DeckTab tab) => switch (tab) {
    DeckTab.file => _file(),
    DeckTab.home => _home(),
    DeckTab.insert => _insert(),
    DeckTab.format => _format(),
    DeckTab.arrange => _arrange(),
    DeckTab.design => _design(),
  };

  Widget labeled(
    IconData icon,
    String label,
    VoidCallback? onTap, {
    bool active = false,
    Key? key,
    Widget? iconWidget,
  }) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: Material(
        color: active ? c.secondaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 54, maxWidth: 100),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  iconWidget ?? Icon(icon, size: 22, color: onTap == null ? c.onSurface.withValues(alpha: 0.38) : null),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall
                        ?.copyWith(color: onTap == null ? c.onSurface.withValues(alpha: 0.38) : null),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget btn(IconData icon, String tip, VoidCallback? onTap, {bool active = false, Key? key}) => IconButton(
    key: key,
    tooltip: tip,
    isSelected: active,
    visualDensity: VisualDensity.compact,
    icon: Icon(icon),
    onPressed: onTap,
  );

  Widget get sep => const SizedBox(height: 32, child: VerticalDivider(width: 12));

  // ------------------------------------------------------------ tabs

  List<Widget> _file() => [
    labeled(
      Icons.play_circle_outline,
      l.deckPresent,
      () => s._present(fromStart: true),
      key: const ValueKey('present'),
    ),
    labeled(Icons.picture_as_pdf_outlined, l.exportPdf, s._exportPdf, key: const ValueKey('export-pdf')),
    labeled(Icons.slideshow_outlined, 'PowerPoint', s._exportPptx, key: const ValueKey('export-pptx')),
    sep,
    labeled(Icons.aspect_ratio, l.deckSlideSize, s._sizeSheet, key: const ValueKey('slide-size')),
    labeled(Icons.drive_file_rename_outline, l.actionRename, s._rename),
  ];

  List<Widget> _home() {
    final txt = firstText;
    final on = txt != null;
    void style(void Function(SlideEl e) fn) => s._style(fn, textOnly: true);
    return [
      labeled(Icons.add_box_outlined, l.deckNewSlide, s._addSlide, key: const ValueKey('new-slide')),
      labeled(Icons.dashboard_outlined, l.deckChangeLayout, s._changeLayout, key: const ValueKey('slide-layout')),
      labeled(Icons.copy_all_outlined, l.deckDuplicateSlide, s._duplicateSlide, key: const ValueKey('dup-slide')),
      labeled(Icons.delete_outline, l.deckDeleteSlide, s._deleteSlide, key: const ValueKey('del-slide')),
      sep,
      labeled(
        Icons.font_download_outlined,
        txt == null
            ? l.font
            : (txt.fontId == null
                  ? l.deckThemeFont
                  : FontManager.instance.byId(txt.fontId).displayName.split(' —').first),
        on ? s._fontSheet : null,
        key: const ValueKey('font'),
      ),
      btn(
        Icons.text_decrease,
        l.fontSize,
        on ? () => style((e) => e.fontSize = math.max(6, e.fontSize - 2)) : null,
        key: const ValueKey('size-down'),
      ),
      InkWell(
        key: const ValueKey('font-size'),
        onTap: on ? s._fontSizeDialog : null,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          constraints: const BoxConstraints(minWidth: 40),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(txt == null ? '–' : _num(txt.fontSize), textAlign: TextAlign.center),
        ),
      ),
      btn(
        Icons.text_increase,
        l.fontSize,
        on ? () => style((e) => e.fontSize = math.min(400, e.fontSize + 2)) : null,
        key: const ValueKey('size-up'),
      ),
      btn(
        Icons.format_bold,
        l.bold,
        on ? () => style((e) => e.bold = !txt.bold) : null,
        active: txt?.bold ?? false,
        key: const ValueKey('bold'),
      ),
      IconButton(
        key: const ValueKey('text-color'),
        tooltip: l.textColor,
        visualDensity: VisualDensity.compact,
        onPressed: on
            ? () async {
                final c = await s._pickColor(l.textColor, txt.color);
                if (c?.$1 != null) style((e) => e.color = c!.$1!);
              }
            : null,
        icon: Icon(Icons.format_color_text, color: txt?.color.resolve(s._deck.theme)),
      ),
      sep,
      for (final (a, icon, tip) in [
        (TextAlignX.start, s._deck.rtl ? Icons.format_align_right : Icons.format_align_left, l.alignStart),
        (TextAlignX.center, Icons.format_align_center, l.alignCenter),
        (TextAlignX.end, s._deck.rtl ? Icons.format_align_left : Icons.format_align_right, l.alignEnd),
      ])
        btn(
          icon,
          tip,
          on ? () => style((e) => e.align = a) : null,
          active: txt?.align == a,
          key: ValueKey('align-${a.name}'),
        ),
      PopupMenuButton<VAlign>(
        key: const ValueKey('valign'),
        enabled: on,
        tooltip: l.sheetVAlign,
        icon: Icon(switch (txt?.vAlign ?? VAlign.top) {
          VAlign.top => Icons.vertical_align_top,
          VAlign.middle => Icons.vertical_align_center,
          VAlign.bottom => Icons.vertical_align_bottom,
        }),
        onSelected: (v) => style((e) => e.vAlign = v),
        itemBuilder: (_) => [
          for (final (v, icon, label) in [
            (VAlign.top, Icons.vertical_align_top, l.sheetAlignTop),
            (VAlign.middle, Icons.vertical_align_center, l.sheetAlignMiddle),
            (VAlign.bottom, Icons.vertical_align_bottom, l.sheetAlignBottom),
          ])
            PopupMenuItem(
              value: v,
              child: ListTile(leading: Icon(icon), title: Text(label)),
            ),
        ],
      ),
      btn(
        Icons.format_list_bulleted,
        l.deckBullets,
        on ? () => style((e) => e.bullets = !txt.bullets) : null,
        active: txt?.bullets ?? false,
        key: const ValueKey('bullets'),
      ),
      PopupMenuButton<TextDir>(
        key: const ValueKey('text-dir'),
        enabled: on,
        tooltip: l.textDirection,
        icon: const Icon(Icons.swap_horiz),
        onSelected: (v) => style((e) => e.dir = v),
        itemBuilder: (_) => [
          for (final (v, label) in [
            (TextDir.auto, l.deckDirAuto),
            (TextDir.rtl, l.deckDirRtl),
            (TextDir.ltr, l.deckDirLtr),
          ])
            CheckedPopupMenuItem(value: v, checked: txt?.dir == v, child: Text(label)),
        ],
      ),
      PopupMenuButton<double>(
        enabled: on,
        tooltip: l.lineSpacing,
        icon: const Icon(Icons.format_line_spacing),
        onSelected: (v) => style((e) => e.lineHeight = v),
        itemBuilder: (_) => [
          for (final v in [0.9, 1.0, 1.15, 1.5, 2.0])
            CheckedPopupMenuItem(
              value: v,
              checked: txt != null && (txt.lineHeight - v).abs() < 0.01,
              child: Text(_num(v)),
            ),
        ],
      ),
    ];
  }

  List<Widget> _insert() => [
    labeled(Icons.title, l.deckTextBox, s._insertText, key: const ValueKey('insert-text')),
    labeled(Icons.image_outlined, l.deckPicture, s._insertPicture, key: const ValueKey('insert-picture')),
    sep,
    for (final (type, icon, label) in [
      (ShapeType.rect, Icons.crop_square, l.shapeRect),
      (ShapeType.roundRect, Icons.rounded_corner, l.shapeRoundRect),
      (ShapeType.ellipse, Icons.circle_outlined, l.shapeEllipse),
      (ShapeType.triangle, Icons.change_history, l.shapeTriangle),
      (ShapeType.diamond, Icons.diamond_outlined, l.shapeDiamond),
      (ShapeType.line, Icons.horizontal_rule, l.shapeLine),
      (ShapeType.arrow, Icons.arrow_right_alt, l.shapeArrow),
    ])
      labeled(icon, label, () => s._insertShape(type), key: ValueKey('insert-${type.name}')),
  ];

  List<Widget> _format() {
    final e = first;
    final on = e != null;
    final theme = s._deck.theme;
    Widget swatch(Color? c, IconData icon) => Stack(
      alignment: Alignment.bottomCenter,
      children: [
        Icon(icon, size: 22),
        Container(
          width: 20,
          height: 4,
          decoration: BoxDecoration(
            color: c ?? Colors.transparent,
            border: c == null ? Border.all(color: Colors.grey) : null,
          ),
        ),
      ],
    );
    return [
      labeled(
        Icons.format_color_fill,
        l.fill,
        on && !e.isLinear
            ? () async {
                final c = await s._pickColor(l.fillColor, e.fill, allowNone: true);
                if (c != null) s._style((x) => x.isLinear ? null : x.fill = c.$1);
              }
            : null,
        key: const ValueKey('fill'),
        iconWidget: swatch(e?.fill?.resolve(theme), Icons.format_color_fill),
      ),
      labeled(
        Icons.border_color_outlined,
        l.deckBorderColor,
        on
            ? () async {
                final c = await s._pickColor(l.deckBorderColor, e.stroke, allowNone: !e.isLinear);
                if (c == null) return;
                s._style((x) {
                  x.stroke = c.$1;
                  if (c.$1 != null && x.strokeWidth == 0) x.strokeWidth = x.isLinear ? 3 : 1.5;
                });
              }
            : null,
        key: const ValueKey('border'),
        iconWidget: swatch(e?.stroke?.resolve(theme), Icons.border_color_outlined),
      ),
      labeled(Icons.line_weight, l.borderWidth, on ? s._borderWidthSheet : null, key: const ValueKey('border-width')),
      labeled(Icons.opacity, l.opacity, on ? s._opacitySheet : null, key: const ValueKey('opacity')),
      if (e?.kind == ElKind.image) labeled(Icons.flip_camera_ios_outlined, l.deckReplacePicture, s._replacePicture),
      sep,
      labeled(Icons.content_copy, l.duplicate, on ? s._duplicateSelection : null, key: const ValueKey('dup-el')),
      labeled(Icons.delete_outline, l.actionDelete, on ? s._deleteSelection : null, key: const ValueKey('del-el')),
    ];
  }

  List<Widget> _arrange() {
    final on = sel.isNotEmpty;
    final grouped = sel.any((e) => e.group != null);
    return [
      labeled(
        Icons.select_all,
        l.deckMultiSelect,
        () {
          s._commitEdit();
          s._set(() => s._multi = !s._multi);
          if (s._multi) showSnack(context, l.deckMultiHint);
        },
        active: s._multi,
        key: const ValueKey('multi'),
      ),
      labeled(Icons.done_all, l.selectAll, () {
        s._commitEdit();
        s._select({for (final e in s._s.elements) e.id});
      }, key: const ValueKey('select-all')),
      sep,
      labeled(
        Icons.flip_to_front,
        l.bringToFront,
        on ? () => s._zMove(ZMove.front) : null,
        key: const ValueKey('z-front'),
      ),
      labeled(
        Icons.arrow_upward,
        l.deckBringForward,
        on ? () => s._zMove(ZMove.forward) : null,
        key: const ValueKey('z-forward'),
      ),
      labeled(
        Icons.arrow_downward,
        l.deckSendBackward,
        on ? () => s._zMove(ZMove.backward) : null,
        key: const ValueKey('z-backward'),
      ),
      labeled(Icons.flip_to_back, l.sendToBack, on ? () => s._zMove(ZMove.back) : null, key: const ValueKey('z-back')),
      sep,
      labeled(Icons.group_work_outlined, l.deckGroup, on ? s._group : null, key: const ValueKey('group')),
      labeled(Icons.workspaces_outline, l.deckUngroup, grouped ? s._ungroup : null, key: const ValueKey('ungroup')),
      sep,
      for (final (op, icon, label) in [
        (AlignOp.left, Icons.align_horizontal_left, l.deckAlignLeft),
        (AlignOp.hCenter, Icons.align_horizontal_center, l.deckAlignHCenter),
        (AlignOp.right, Icons.align_horizontal_right, l.deckAlignRight),
        (AlignOp.top, Icons.align_vertical_top, l.deckAlignTop),
        (AlignOp.vMiddle, Icons.align_vertical_center, l.deckAlignVMiddle),
        (AlignOp.bottom, Icons.align_vertical_bottom, l.deckAlignBottom),
      ])
        btn(icon, label, on ? () => s._align(op) : null, key: ValueKey('align-${op.name}')),
      btn(
        Icons.horizontal_distribute,
        l.deckDistributeH,
        on ? () => s._distribute(true) : null,
        key: const ValueKey('dist-h'),
      ),
      btn(
        Icons.vertical_distribute,
        l.deckDistributeV,
        on ? () => s._distribute(false) : null,
        key: const ValueKey('dist-v'),
      ),
      sep,
      labeled(
        Icons.rotate_90_degrees_cw_outlined,
        l.deckRotate90,
        on ? () => s._rotate(90) : null,
        key: const ValueKey('rotate90'),
      ),
      labeled(Icons.crop_rotate, l.deckResetRotation, on ? () => s._rotate(null) : null),
      labeled(Icons.content_copy, l.duplicate, on ? s._duplicateSelection : null),
      labeled(Icons.delete_outline, l.actionDelete, on ? s._deleteSelection : null),
    ];
  }

  List<Widget> _design() {
    final t = s._deck.theme;
    return [
      labeled(
        Icons.palette_outlined,
        l.deckTheme,
        s._themeSheet,
        key: const ValueKey('theme'),
        iconWidget: SizedBox(
          width: 28,
          height: 22,
          child: Row(
            children: [
              for (final slot in [ThemeSlots.bg, ThemeSlots.accent1, ThemeSlots.accent2])
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.all(1),
                    decoration: BoxDecoration(
                      color: t.color(slot),
                      border: Border.all(color: Colors.black26, width: 0.5),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      labeled(Icons.wallpaper_outlined, l.deckBackground, s._backgroundSheet, key: const ValueKey('background')),
      labeled(Icons.aspect_ratio, l.deckSlideSize, s._sizeSheet),
      labeled(Icons.dashboard_outlined, l.deckChangeLayout, s._changeLayout),
    ];
  }
}

String _num(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
