part of 'deck_editor_screen.dart';

extension _DeckSheets on _DeckEditorScreenState {
  String _themeName(AppLocalizations l, String id) => switch (id) {
    'office' => l.deckThemeOffice,
    'desert' => l.deckThemeDesert,
    'ocean' => l.deckThemeOcean,
    'forest' => l.deckThemeForest,
    'night' => l.deckThemeNight,
    'royal' => l.deckThemeRoyal,
    'mint' => l.deckThemeMint,
    'coral' => l.deckThemeCoral,
    _ => l.deckThemeCustom,
  };

  String _slotName(AppLocalizations l, String slot) => switch (slot) {
    ThemeSlots.bg => l.deckSlotBg,
    ThemeSlots.bg2 => l.deckSlotBg2,
    ThemeSlots.text => l.deckSlotText,
    ThemeSlots.text2 => l.deckSlotText2,
    ThemeSlots.accent1 => l.deckSlotAccent(1),
    ThemeSlots.accent2 => l.deckSlotAccent(2),
    ThemeSlots.accent3 => l.deckSlotAccent(3),
    _ => l.deckSlotAccent(4),
  };

  // ------------------------------------------------------------ layout

  Future<SlideLayout?> _pickLayout(SlideLayout current) {
    final l = AppLocalizations.of(context);
    final names = {
      SlideLayout.title: l.layoutTitle,
      SlideLayout.titleContent: l.layoutTitleContent,
      SlideLayout.comparison: l.layoutComparison,
      SlideLayout.blank: l.layoutBlank,
    };
    return showModalBottomSheet<SlideLayout>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.deckChooseLayout, style: Theme.of(c).textTheme.titleMedium),
              const SizedBox(height: 12),
              GridView.count(
                shrinkWrap: true,
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: _deck.width / _deck.height * 0.85,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (final layout in SlideLayout.values)
                    InkWell(
                      key: ValueKey('layout-${layout.name}'),
                      onTap: () => Navigator.pop(c, layout),
                      child: Column(
                        children: [
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: layout == current
                                      ? Theme.of(c).colorScheme.primary
                                      : Theme.of(c).colorScheme.outlineVariant,
                                  width: layout == current ? 2.5 : 1,
                                ),
                              ),
                              child: IgnorePointer(
                                child: SlideThumb(
                                  deck: _deck,
                                  slide: Slide(
                                    id: 'p',
                                    background: _s.background,
                                    elements: SlideOps.placeholders(layout, _deck.size, _deck.rtl, _repo.newId),
                                  ),
                                  hints: (r) => _hint(l, r),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(names[layout]!),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ colour

  /// Theme colours, none (when allowed) or any colour. Returns null when
  /// cancelled, (null,) for none.
  Future<(SlideColor?,)?> _pickColor(String title, SlideColor? current, {bool allowNone = false}) async {
    final l = AppLocalizations.of(context);
    final t = _deck.theme;
    final picked = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(c).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(l.deckThemeColors, style: Theme.of(c).textTheme.labelMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final slot in ThemeSlots.all)
                    Tooltip(
                      message: _slotName(l, slot),
                      child: InkWell(
                        key: ValueKey('swatch-$slot'),
                        customBorder: const CircleBorder(),
                        onTap: () => Navigator.pop(c, SlideColor.slot(slot)),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: t.color(slot),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: current?.slot == slot ? Theme.of(c).colorScheme.primary : Colors.black26,
                              width: current?.slot == slot ? 3 : 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (allowNone)
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const ValueKey('color-none'),
                        onPressed: () => Navigator.pop(c, 'none'),
                        icon: const Icon(Icons.format_color_reset_outlined),
                        label: Text(l.deckNoColor),
                      ),
                    ),
                  if (allowNone) const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      key: const ValueKey('color-custom'),
                      onPressed: () => Navigator.pop(c, 'custom'),
                      icon: const Icon(Icons.colorize_outlined),
                      label: Text(l.customColor),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return null;
    if (picked == 'none') return (null,);
    if (picked is SlideColor) return (picked,);
    final col = await showColorEditor(context, initial: current?.resolve(t) ?? t.color(ThemeSlots.accent1));
    return col == null ? null : (SlideColor.fixed(col),);
  }

  // ------------------------------------------------------------ text

  Future<void> _fontSheet() async {
    final l = AppLocalizations.of(context);
    final txt = _textEls.firstOrNull;
    if (txt == null) return;
    final fm = FontManager.instance;
    final picked = await showModalBottomSheet<(String?,)>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.7),
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(
                leading: const Icon(Icons.palette_outlined),
                title: Text(l.deckThemeFont),
                subtitle: Text(fm.byId(txt.fontFor(_deck.theme)).displayName),
                selected: txt.fontId == null,
                onTap: () => Navigator.pop(c, (null,)),
              ),
              const Divider(height: 1),
              for (final f in fm.all)
                ListTile(
                  title: Text(f.displayName, style: TextStyle(fontFamily: f.family, fontSize: 18)),
                  selected: txt.fontId == f.id,
                  onTap: () => Navigator.pop(c, (f.id,)),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null) return;
    _style((e) => e.fontId = picked.$1, textOnly: true);
  }

  Future<void> _fontSizeDialog() async {
    final l = AppLocalizations.of(context);
    final txt = _textEls.firstOrNull;
    if (txt == null) return;
    final v = await showTextInputDialog(context, title: l.fontSize, initial: _num(txt.fontSize));
    final n = double.tryParse((v ?? '').replaceAll(',', '.').trim());
    if (n == null || n <= 0) return;
    _style((e) => e.fontSize = n.clamp(4, 400).toDouble(), textOnly: true);
  }

  // ------------------------------------------------------------ format

  Future<void> _borderWidthSheet() async {
    final l = AppLocalizations.of(context);
    final e = _first;
    if (e == null) return;
    final v = await showModalBottomSheet<double>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!e.isLinear)
              ListTile(
                title: Text(l.noBorder),
                selected: e.strokeWidth == 0 || e.stroke == null,
                onTap: () => Navigator.pop(c, 0.0),
              ),
            for (final w in [0.75, 1.5, 2.25, 3.0, 4.5, 6.0])
              ListTile(
                key: ValueKey('bw-$w'),
                leading: SizedBox(
                  width: 48,
                  child: Center(
                    child: Container(height: w, color: Theme.of(c).colorScheme.onSurface),
                  ),
                ),
                title: Text('${_num(w)} pt'),
                selected: e.strokeWidth == w && e.stroke != null,
                onTap: () => Navigator.pop(c, w),
              ),
          ],
        ),
      ),
    );
    if (v == null) return;
    _style((x) {
      x.strokeWidth = v;
      if (v > 0 && x.stroke == null) x.stroke = const SlideColor.slot(ThemeSlots.text);
      if (v == 0 && !x.isLinear) x.stroke = null;
    });
  }

  Future<void> _opacitySheet() async {
    final l = AppLocalizations.of(context);
    if (_sel.isEmpty) return;
    _snapshot();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) {
          final v = _first?.opacity ?? 1;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                children: [
                  Text(l.opacity),
                  Expanded(
                    child: Slider(
                      value: v,
                      min: 0.05,
                      max: 1,
                      divisions: 19,
                      label: '${(v * 100).round()}%',
                      onChanged: (x) {
                        for (final e in _selEls) {
                          e.opacity = x;
                        }
                        setSheet(() {});
                        _changed();
                      },
                    ),
                  ),
                  Text('${(v * 100).round()}%'),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ------------------------------------------------------------ design

  Future<void> _themeSheet() async {
    final l = AppLocalizations.of(context);
    _commitEdit();
    _snapshot();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) {
          final t = _deck.theme;
          final fm = FontManager.instance;
          void update(VoidCallback fn) {
            fn();
            setSheet(() {});
            _changed();
          }

          Widget fontRow(String label, String id, void Function(String) set) => ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(label),
            trailing: DropdownButton<String>(
              value: fm.all.any((f) => f.id == id) ? id : fm.byId(id).id,
              onChanged: (v) {
                if (v != null) update(() => set(v));
              },
              items: [
                for (final f in fm.all)
                  DropdownMenuItem(
                    value: f.id,
                    child: Text(f.displayName.split(' —').first, style: TextStyle(fontFamily: f.family)),
                  ),
              ],
            ),
          );

          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.85),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  Text(l.deckTheme, style: Theme.of(c).textTheme.titleMedium),
                  Text(l.deckThemeHint, style: Theme.of(c).textTheme.bodySmall),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 96,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final p in DeckTheme.presets)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 10),
                            child: InkWell(
                              key: ValueKey('theme-${p.id}'),
                              onTap: () => update(() => _deck.theme = p.copy()),
                              child: Column(
                                children: [
                                  Container(
                                    width: 104,
                                    height: 64,
                                    foregroundDecoration: BoxDecoration(
                                      border: Border.all(
                                        color: t.id == p.id ? Theme.of(c).colorScheme.primary : Colors.black26,
                                        width: t.id == p.id ? 3 : 1,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(6)),
                                    // The theme's own background, gradient included, drawn
                                    // exactly as on a slide.
                                    child: Stack(
                                      key: ValueKey('theme-preview-${p.id}'),
                                      children: [
                                        Positioned.fill(
                                          child: SlideBackgroundView(
                                            deck: Deck(id: '', title: '', updated: DateTime(2000), theme: p),
                                            background: SlideBackground(),
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.all(6),
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Aa أب',
                                                style: TextStyle(
                                                  fontFamily: fm.byId(p.titleFont).family,
                                                  color: p.color(ThemeSlots.text),
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              const Spacer(),
                                              Row(
                                                children: [
                                                  for (final s in [
                                                    ThemeSlots.accent1,
                                                    ThemeSlots.accent2,
                                                    ThemeSlots.accent3,
                                                    ThemeSlots.accent4,
                                                  ])
                                                    Expanded(child: Container(height: 6, color: p.color(s))),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(_themeName(l, p.id), style: Theme.of(c).textTheme.labelMedium),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Divider(),
                  Text(l.deckThemeColors, style: Theme.of(c).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final slot in ThemeSlots.all)
                        InkWell(
                          onTap: () async {
                            final col = await showColorEditor(c, initial: t.color(slot), allowAlpha: false);
                            if (col == null) return;
                            update(() {
                              _deck.theme = DeckTheme(
                                id: 'custom',
                                colors: {...t.colors, slot: col},
                                titleFont: t.titleFont,
                                bodyFont: t.bodyFont,
                                gradient: t.gradient,
                              );
                            });
                          },
                          child: SizedBox(
                            width: 72,
                            child: Column(
                              children: [
                                Container(
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: t.color(slot),
                                    border: Border.all(color: Colors.black26),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                                Text(_slotName(l, slot), style: Theme.of(c).textTheme.labelSmall, maxLines: 1),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.deckBgGradient),
                    value: t.gradient,
                    onChanged: (v) => update(() => t.gradient = v),
                  ),
                  fontRow(l.tplHeadingFont, t.titleFont, (v) => t.titleFont = v),
                  fontRow(l.tplBodyFont, t.bodyFont, (v) => t.bodyFont = v),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _backgroundSheet() async {
    final l = AppLocalizations.of(context);
    _commitEdit();
    _snapshot();
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) {
          final bg = _s.background;
          final t = _deck.theme;
          void update(VoidCallback fn) {
            fn();
            setSheet(() {});
            _changed();
          }

          Widget colorTile(String label, SlideColor col, void Function(SlideColor) set) => ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(label),
            trailing: Container(
              width: 44,
              height: 28,
              decoration: BoxDecoration(
                color: col.resolve(t),
                border: Border.all(color: Colors.black26),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            onTap: () async {
              final picked = await _pickColor(label, col);
              if (picked?.$1 != null) update(() => set(picked!.$1!));
            },
          );

          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.85),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  Text(l.deckBackground, style: Theme.of(c).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  SegmentedButton<BgKind>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(value: BgKind.theme, label: Text(l.deckBgTheme)),
                      ButtonSegment(value: BgKind.solid, label: Text(l.deckBgSolid)),
                      ButtonSegment(value: BgKind.gradient, label: Text(l.deckBgGradient)),
                      ButtonSegment(value: BgKind.image, label: Text(l.deckBgImage)),
                    ],
                    selected: {bg.kind},
                    onSelectionChanged: (v) async {
                      final kind = v.first;
                      if (kind == BgKind.image && bg.imagePath == null) {
                        final path = await _pickImage();
                        if (path == null) return;
                        update(() => bg.imagePath = path);
                      }
                      update(() => bg.kind = kind);
                    },
                  ),
                  const SizedBox(height: 8),
                  if (bg.kind == BgKind.solid) colorTile(l.deckBgSolid, bg.color, (v) => bg.color = v),
                  if (bg.kind == BgKind.gradient) ...[
                    colorTile(l.deckColor1, bg.color, (v) => bg.color = v),
                    colorTile(l.deckColor2, bg.color2, (v) => bg.color2 = v),
                    Row(
                      children: [
                        Text(l.deckGradientAngle),
                        Expanded(
                          child: Slider(
                            value: bg.angle % 360,
                            max: 345,
                            divisions: 23,
                            label: '${bg.angle.round()}°',
                            onChanged: (v) => update(() => bg.angle = v),
                          ),
                        ),
                        Text('${bg.angle.round()}°'),
                      ],
                    ),
                  ],
                  if (bg.kind == BgKind.image) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.image_outlined),
                      title: Text(l.chooseImage),
                      onTap: () async {
                        final path = await _pickImage();
                        if (path != null) update(() => bg.imagePath = path);
                      },
                    ),
                    Row(
                      children: [
                        Text(l.deckBgDim),
                        Expanded(
                          child: Slider(
                            value: bg.dim,
                            max: 0.8,
                            divisions: 16,
                            label: '${(bg.dim * 100).round()}%',
                            onChanged: (v) => update(() => bg.dim = v),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const ValueKey('bg-apply-all'),
                    onPressed: () {
                      update(() {
                        for (final s in _deck.slides) {
                          s.background = bg.copy();
                        }
                      });
                      Navigator.pop(c);
                    },
                    icon: const Icon(Icons.select_all),
                    label: Text(l.deckApplyAll),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _sizeSheet() async {
    final l = AppLocalizations.of(context);
    _commitEdit();
    const cm = 72 / 2.54;
    var ratio = _deck.ratio;
    final w = TextEditingController(text: (_deck.width / cm).toStringAsFixed(2));
    final h = TextEditingController(text: (_deck.height / cm).toStringAsFixed(2));
    final picked = await showModalBottomSheet<Size>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(
        builder: (c, setSheet) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(c).bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l.deckSlideSize, style: Theme.of(c).textTheme.titleMedium),
                RadioGroup<SlideRatio>(
                  groupValue: ratio,
                  onChanged: (v) => setSheet(() => ratio = v!),
                  child: Column(
                    children: [
                      for (final (r, label) in [
                        (SlideRatio.wide, l.deckRatioWide),
                        (SlideRatio.standard, l.deckRatioStandard),
                        (SlideRatio.custom, l.deckRatioCustom),
                      ])
                        RadioListTile<SlideRatio>(
                          key: ValueKey('ratio-${r.name}'),
                          contentPadding: EdgeInsets.zero,
                          value: r,
                          title: Text(label),
                        ),
                    ],
                  ),
                ),
                if (ratio == SlideRatio.custom)
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: w,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(labelText: l.deckWidthCm),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: h,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(labelText: l.deckHeightCm),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 16),
                FilledButton(
                  key: const ValueKey('size-apply'),
                  onPressed: () {
                    Size? size;
                    switch (ratio) {
                      case SlideRatio.wide:
                        size = Deck.wideSize;
                      case SlideRatio.standard:
                        size = Deck.standardSize;
                      case SlideRatio.custom:
                        final ww = double.tryParse(w.text.replaceAll(',', '.'));
                        final hh = double.tryParse(h.text.replaceAll(',', '.'));
                        if (ww == null || hh == null || ww < 2 || hh < 2 || ww > 140 || hh > 140) return;
                        size = Size(ww * cm, hh * cm);
                    }
                    Navigator.pop(c, size);
                  },
                  child: Text(l.actionDone),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    w.dispose();
    h.dispose();
    if (picked == null || picked == _deck.size) return;
    _mutate(() => SlideOps.resize(_deck, picked));
  }
}
