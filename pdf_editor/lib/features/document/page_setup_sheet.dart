import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/document/doc_model.dart';
import '../../core/storage/hive_store.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/color_palette.dart';
import '../tools/tool_widgets.dart';

/// Page settings in five tabs: paper (size and orientation), margins, text
/// defaults, design (paper color, border, watermark) and header/footer
/// (running text and page numbers). Every change applies at once.
Future<void> showPageSetupSheet(
  BuildContext context,
  PageSetup s, {
  required VoidCallback onChanged,
  EyedropperSource? eyedropper,
  int initialTab = 0,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (ctx) => SizedBox(
      height: MediaQuery.sizeOf(ctx).height * 0.82,
      child: PageSetupPanel(setup: s, onChanged: onChanged, eyedropper: eyedropper, initialTab: initialTab),
    ),
  );
}

/// Remembered custom page size (millimetres and unit), shared by all
/// documents on this device.
class CustomPageMemory {
  static const _key = 'customPageSize';

  static (double, double, PageUnit)? load() {
    try {
      final m = HiveStore.settings.get(_key);
      if (m is! Map) return null;
      return (
        (m['w'] as num).toDouble(),
        (m['h'] as num).toDouble(),
        PageUnit.values.asNameMap()[m['unit']] ?? PageUnit.mm,
      );
    } catch (_) {
      return null; // Storage not open (tests) or bad value.
    }
  }

  static void save(double wMm, double hMm, PageUnit unit) {
    try {
      HiveStore.settings.put(_key, {'w': wMm, 'h': hMm, 'unit': unit.name});
    } catch (_) {}
  }
}

class PageSetupPanel extends StatefulWidget {
  const PageSetupPanel({super.key, required this.setup, required this.onChanged, this.eyedropper, this.initialTab = 0});
  final PageSetup setup;
  final VoidCallback onChanged;
  final EyedropperSource? eyedropper;

  /// 0 paper, 1 margins, 2 text, 3 design, 4 header & footer.
  final int initialTab;

  @override
  State<PageSetupPanel> createState() => _PageSetupPanelState();
}

class _PageSetupPanelState extends State<PageSetupPanel> {
  PageSetup get s => widget.setup;
  late final _w = TextEditingController();
  late final _h = TextEditingController();
  late final _header = TextEditingController(text: s.header);
  late final _footer = TextEditingController(text: s.footer);
  late final _watermark = TextEditingController(text: s.watermark);
  bool _fitted = false;
  String? _sizeError;

  @override
  void initState() {
    super.initState();
    if (!s.isCustomSize) {
      final mem = CustomPageMemory.load();
      if (mem != null) {
        s.customWidthMm = mem.$1;
        s.customHeightMm = mem.$2;
      }
    }
    _fillCustom();
  }

  @override
  void dispose() {
    for (final c in [_w, _h, _header, _footer, _watermark]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fillCustom() {
    _w.text = s.unit.format(s.customWidthMm);
    _h.text = s.unit.format(s.customHeightMm);
  }

  void change(VoidCallback f) {
    setState(f);
    widget.onChanged();
  }

  // ------------------------------------------------------------ widgets

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    String Function(double) fmt,
    ValueChanged<double> set,
  ) {
    return Row(
      children: [
        SizedBox(width: 118, child: Text(label)),
        Expanded(
          child: Slider(
            value: value.clamp(min, max).toDouble(),
            min: min,
            max: max,
            onChanged: (v) => change(() => set(v)),
          ),
        ),
        SizedBox(width: 64, child: Text(fmt(value), textAlign: TextAlign.end)),
      ],
    );
  }

  Widget _title(String t) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 6),
    child: Text(t, style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _alignButtons(BlockAlign value, ValueChanged<BlockAlign> set) {
    final l = AppLocalizations.of(context);
    return SegmentedButton<BlockAlign>(
      showSelectedIcon: false,
      segments: [
        ButtonSegment(value: BlockAlign.start, label: Text(l.alignStart)),
        ButtonSegment(value: BlockAlign.center, label: Text(l.alignCenter)),
        ButtonSegment(value: BlockAlign.end, label: Text(l.alignEnd)),
      ],
      selected: {value == BlockAlign.justify ? BlockAlign.center : value},
      onSelectionChanged: (v) => change(() => set(v.first)),
    );
  }

  /// Isolated so numbers and units keep their order inside Arabic text.
  String _len(double mm) => '\u2066${s.unit.format(mm)} ${s.unit.symbol}\u2069';
  String _pt(double pt) => _len(pt / PageSetup.mm);

  // -------------------------------------------------------------- paper

  String _groupLabel(AppLocalizations l, PaperGroup g) => switch (g) {
    PaperGroup.isoA => l.paperGroupIsoA,
    PaperGroup.isoB => l.paperGroupIsoB,
    PaperGroup.isoC => l.paperGroupIsoC,
    PaperGroup.ansi => l.paperGroupAnsi,
    PaperGroup.photo => l.paperGroupPhoto,
    PaperGroup.arch => l.paperGroupArch,
    PaperGroup.custom => l.paperGroupCustom,
  };

  void _select(String id) => change(() {
    final before = (s.marginTop, s.marginBottom, s.marginSide);
    s.selectSize(id);
    _fitted = before != (s.marginTop, s.marginBottom, s.marginSide);
    _sizeError = null;
    _fillCustom();
  });

  void _applyCustom() {
    final l = AppLocalizations.of(context);
    double? parse(String t) => double.tryParse(t.trim().replaceAll(',', '.').replaceAll('٫', '.'));
    final w = parse(_w.text), h = parse(_h.text);
    const min = PageSizePreset.customMinMm, max = PageSizePreset.customMaxMm;
    final wMm = w == null ? null : s.unit.toMm(w), hMm = h == null ? null : s.unit.toMm(h);
    if (wMm == null || hMm == null || wMm < min - 0.01 || hMm < min - 0.01 || wMm > max + 0.01 || hMm > max + 0.01) {
      setState(() => _sizeError = l.paperCustomRange(_len(min), _len(max)));
      return;
    }
    change(() {
      s.customWidthMm = wMm;
      s.customHeightMm = hMm;
      s.sizeId = PageSizePreset.customId;
      s.landscape = wMm > hMm;
      final before = (s.marginTop, s.marginBottom, s.marginSide);
      s.fitMargins();
      _fitted = before != (s.marginTop, s.marginBottom, s.marginSide);
      _sizeError = null;
    });
    CustomPageMemory.save(wMm, hMm, s.unit);
    FocusScope.of(context).unfocus();
  }

  Widget _paperTab(AppLocalizations l) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Text(l.pageOrientation),
        const SizedBox(height: 6),
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: false, label: Text(l.portrait), icon: const Icon(Icons.crop_portrait)),
            ButtonSegment(value: true, label: Text(l.landscape), icon: const Icon(Icons.crop_landscape)),
          ],
          selected: {s.landscape},
          onSelectionChanged: (v) => change(() {
            s.landscape = v.first;
            _fitted = s.fitMargins();
          }),
        ),
        if (_fitted)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(l.marginsFitted, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.tertiary)),
          ),
        for (final g in PaperGroup.values.where((g) => g != PaperGroup.custom)) ...[
          _title(_groupLabel(l, g)),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final p in PageSizePreset.inGroup(g))
                Tooltip(
                  message: p.dimensions,
                  child: ChoiceChip(label: Text(p.label), selected: s.sizeId == p.id, onSelected: (_) => _select(p.id)),
                ),
            ],
          ),
        ],
        _title(l.paperGroupCustom),
        SegmentedButton<PageUnit>(
          segments: [for (final u in PageUnit.values) ButtonSegment(value: u, label: Text(u.symbol))],
          selected: {s.unit},
          onSelectionChanged: (v) => change(() {
            s.unit = v.first;
            _fillCustom();
          }),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _numberField(_w, l.paperWidth)),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('×')),
            Expanded(child: _numberField(_h, l.paperHeight)),
            const SizedBox(width: 8),
            FilledButton.tonal(onPressed: _applyCustom, child: Text(l.paperApply)),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          _sizeError ?? l.paperCustomRange(_len(PageSizePreset.customMinMm), _len(PageSizePreset.customMaxMm)),
          style: theme.textTheme.bodySmall?.copyWith(color: _sizeError != null ? theme.colorScheme.error : null),
        ),
        if (s.isCustomSize)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Chip(avatar: const Icon(Icons.check, size: 18), label: Text(l.paperCustom)),
          ),
      ],
    );
  }

  Widget _numberField(TextEditingController c, String label) => TextField(
    controller: c,
    textDirection: TextDirection.ltr,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,٠-٩٫]'))],
    decoration: InputDecoration(labelText: '$label (${s.unit.symbol})', isDense: true),
    onSubmitted: (_) => _applyCustom(),
  );

  // ------------------------------------------------------------ margins

  bool _isPreset(double mm) {
    bool near(double pt) => (pt / PageSetup.mm - mm).abs() < 0.5;
    return near(s.marginTop) && near(s.marginBottom) && near(s.marginSide);
  }

  Widget _marginsTab(AppLocalizations l) {
    const minPt = 3 * PageSetup.mm;
    final maxV = math.max(minPt + 1, math.min(50 * PageSetup.mm, s.maxMarginFor(true)));
    final maxH = math.max(minPt + 1, math.min(50 * PageSetup.mm, s.maxMarginFor(false)));
    double snap(double v) => (v / PageSetup.mm).roundToDouble() * PageSetup.mm;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final (mmValue, label) in [
              (PageSetup.marginPresetsMm[0], l.marginNarrow),
              (PageSetup.marginPresetsMm[1], l.marginNormal),
              (PageSetup.marginPresetsMm[2], l.marginWide),
            ])
              ChoiceChip(
                label: Text('$label · ${_len(mmValue)}'),
                selected: _isPreset(mmValue),
                onSelected: (_) => change(() {
                  s.marginTop = s.marginBottom = s.marginSide = mmValue * PageSetup.mm;
                  _fitted = s.fitMargins();
                }),
              ),
            if (!PageSetup.marginPresetsMm.any(_isPreset))
              ChoiceChip(label: Text(l.marginCustom), selected: true, onSelected: (_) {}),
          ],
        ),
        const SizedBox(height: 8),
        _slider(l.bandTop, s.marginTop, minPt, maxV, _pt, (v) => s.marginTop = snap(v)),
        _slider(l.bandBottom, s.marginBottom, minPt, maxV, _pt, (v) => s.marginBottom = snap(v)),
        _slider(l.marginSides, s.marginSide, minPt, maxH, _pt, (v) => s.marginSide = snap(v)),
        const SizedBox(height: 8),
        _MarginPreview(setup: s),
      ],
    );
  }

  // --------------------------------------------------------------- text

  Widget _textTab(AppLocalizations l) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
    children: [
      FontDropdown(value: s.fontId, onChanged: (v) => change(() => s.fontId = v)),
      const SizedBox(height: 8),
      _slider(
        l.fontSize,
        s.fontSize,
        8,
        28,
        (v) => '\u2066${v.round()} pt\u2069',
        (v) => s.fontSize = v.roundToDouble(),
      ),
      _slider(
        l.lineSpacing,
        s.lineHeight,
        1,
        2.6,
        (v) => v.toStringAsFixed(1),
        (v) => s.lineHeight = (v * 10).round() / 10,
      ),
      const SizedBox(height: 8),
      Text(l.defaultDirection),
      const SizedBox(height: 6),
      SegmentedButton<bool>(
        segments: [
          ButtonSegment(value: true, label: Text(l.dirRtl), icon: const Icon(Icons.format_textdirection_r_to_l)),
          ButtonSegment(value: false, label: Text(l.dirLtr), icon: const Icon(Icons.format_textdirection_l_to_r)),
        ],
        selected: {s.rtl},
        onSelectionChanged: (v) => change(() => s.rtl = v.first),
      ),
    ],
  );

  // ------------------------------------------------------------- design

  static const _paperColors = <Color>[
    Color(0xFFFFFFFF),
    Color(0xFFFFF8E1),
    Color(0xFFFFFDE7),
    Color(0xFFF1F8E9),
    Color(0xFFE3F2FD),
    Color(0xFFFCE4EC),
    Color(0xFFF3E5F5),
    Color(0xFFECEFF1),
  ];

  Widget _designTab(AppLocalizations l) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        _title(l.pageColor),
        ColorPalette(
          colors: _paperColors,
          selected: s.pageColor ?? Colors.white,
          eyedropper: widget.eyedropper,
          onSelected: (c) => change(() => s.pageColor = c.toARGB32() == 0xFFFFFFFF ? null : c.withValues(alpha: 1)),
        ),
        _title(l.pageBorder),
        SegmentedButton<PageBorderStyle>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: PageBorderStyle.none, label: Text(l.borderNone)),
            ButtonSegment(value: PageBorderStyle.single, label: Text(l.borderSingle)),
            ButtonSegment(value: PageBorderStyle.double, label: Text(l.borderDouble)),
            ButtonSegment(value: PageBorderStyle.dashed, label: Text(l.borderDashed)),
          ],
          selected: {s.borderStyle},
          onSelectionChanged: (v) => change(() => s.borderStyle = v.first),
        ),
        if (s.hasBorder) ...[
          const SizedBox(height: 10),
          ColorPalette(
            selected: s.borderColor,
            eyedropper: widget.eyedropper,
            onSelected: (c) => change(() => s.borderColor = c.withValues(alpha: 1)),
          ),
          _slider(l.borderWidth, s.borderWidth, 0.5, 6, (v) => '\u2066${v.toStringAsFixed(1)} pt\u2069', (v) {
            s.borderWidth = (v * 2).round() / 2;
          }),
          _slider(
            l.borderInset,
            s.borderInsetMm,
            2,
            math.max(3, math.min(30, s.paperMm.shortestSide / 4)),
            _len,
            (v) => s.borderInsetMm = v.roundToDouble(),
          ),
        ],
        _title(l.toolWatermark),
        TextField(
          controller: _watermark,
          decoration: InputDecoration(labelText: l.watermarkText, helperText: l.watermarkNoneHint, isDense: true),
          onChanged: (v) => change(() => s.watermark = v),
        ),
        if (s.hasWatermark) ...[
          const SizedBox(height: 10),
          ColorPalette(
            selected: s.watermarkColor,
            eyedropper: widget.eyedropper,
            onSelected: (c) => change(() => s.watermarkColor = c.withValues(alpha: 1)),
          ),
          _slider(l.opacity, s.watermarkOpacity, 0.05, 0.6, (v) => '${(v * 100).round()}%', (v) {
            s.watermarkOpacity = (v * 100).round() / 100;
          }),
          _slider(l.fontSize, s.watermarkSize, 20, 200, (v) => '\u2066${v.round()} pt\u2069', (v) {
            s.watermarkSize = v.roundToDouble();
          }),
          _slider(l.watermarkAngle, s.watermarkAngle, -90, 90, (v) => '\u2066${v.round()}°\u2069', (v) {
            s.watermarkAngle = (v / 5).round() * 5.0;
          }),
        ],
      ],
    );
  }

  // ------------------------------------------------------ header/footer

  void _insert(TextEditingController c, String token, void Function(String) set) {
    final sel = c.selection;
    final text = c.text;
    final at = sel.isValid ? sel.end : text.length;
    final next = '${text.substring(0, at)}$token${text.substring(at)}';
    c.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: at + token.length),
    );
    change(() => set(next));
  }

  Widget _decorField(AppLocalizations l, TextEditingController c, String label, void Function(String) set) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: c,
        decoration: InputDecoration(labelText: label, isDense: true),
        onChanged: (v) => change(() => set(v)),
      ),
      Wrap(
        spacing: 6,
        children: [
          ActionChip(label: Text(l.insertPageNumber), onPressed: () => _insert(c, '{page}', set)),
          ActionChip(label: Text(l.insertPageCount), onPressed: () => _insert(c, '{pages}', set)),
        ],
      ),
    ],
  );

  Widget _headerFooterTab(AppLocalizations l) {
    final theme = Theme.of(context);
    final top = s.numberPosition.top;
    final align = s.numberPosition.align;
    NumberPosition pos(bool top, BlockAlign a) => switch ((top, a)) {
      (true, BlockAlign.start) => NumberPosition.topStart,
      (true, BlockAlign.end) => NumberPosition.topEnd,
      (true, _) => NumberPosition.topCenter,
      (false, BlockAlign.start) => NumberPosition.bottomStart,
      (false, BlockAlign.end) => NumberPosition.bottomEnd,
      (false, _) => NumberPosition.bottomCenter,
    };
    String digits(String t) => s.arabicDigits
        ? t.replaceAllMapped(RegExp('[0-9]'), (m) {
            return String.fromCharCode(0x0660 + int.parse(m[0]!));
          })
        : t;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        _title(l.headerText),
        _decorField(l, _header, l.headerText, (v) => s.header = v),
        const SizedBox(height: 6),
        _alignButtons(s.headerAlign, (a) => s.headerAlign = a),
        _title(l.footerText),
        _decorField(l, _footer, l.footerText, (v) => s.footer = v),
        const SizedBox(height: 6),
        _alignButtons(s.footerAlign, (a) => s.footerAlign = a),
        const SizedBox(height: 6),
        Text(l.decorTokensHint('{page}', '{pages}'), style: theme.textTheme.bodySmall),
        const Divider(height: 28),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l.toolPageNumbers),
          value: s.pageNumbers,
          onChanged: (v) => change(() => s.pageNumbers = v),
        ),
        if (s.pageNumbers) ...[
          Text(l.numberFormat),
          const SizedBox(height: 6),
          SegmentedButton<PageNumberFormat>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: PageNumberFormat.plain, label: Text(digits('3'))),
              ButtonSegment(value: PageNumberFormat.slashTotal, label: Text('\u2066${digits('3 / 10')}\u2069')),
              ButtonSegment(
                value: PageNumberFormat.pageOfTotal,
                label: Text(digits(s.rtl ? 'صفحة 3 من 10' : 'Page 3 of 10')),
              ),
            ],
            selected: {s.numberFormat},
            onSelectionChanged: (v) => change(() => s.numberFormat = v.first),
          ),
          const SizedBox(height: 10),
          Text(l.position),
          const SizedBox(height: 6),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: true, label: Text(l.bandTop), icon: const Icon(Icons.vertical_align_top)),
              ButtonSegment(value: false, label: Text(l.bandBottom), icon: const Icon(Icons.vertical_align_bottom)),
            ],
            selected: {top},
            onSelectionChanged: (v) => change(() => s.numberPosition = pos(v.first, align)),
          ),
          const SizedBox(height: 6),
          _alignButtons(align, (a) => s.numberPosition = pos(top, a)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.arabicDigits),
            value: s.arabicDigits,
            onChanged: (v) => change(() => s.arabicDigits = v),
          ),
        ],
        const Divider(height: 20),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l.skipFirstPage),
          value: s.skipFirstPage,
          onChanged: (v) => change(() => s.skipFirstPage = v),
        ),
        _title(l.decorColor),
        ColorPalette(
          selected: s.decorColor,
          eyedropper: widget.eyedropper,
          onSelected: (c) => change(() => s.decorColor = c.withValues(alpha: 1)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return DefaultTabController(
      length: 5,
      initialIndex: widget.initialTab.clamp(0, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(l.pageSetup, style: theme.textTheme.titleLarge),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 2, 20, 4),
            child: Text(pageDetailsText(l, s), style: theme.textTheme.bodySmall),
          ),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(icon: const Icon(Icons.description_outlined, size: 20), text: l.pageTabPaper),
              Tab(icon: const Icon(Icons.border_outer, size: 20), text: l.pageTabMargins),
              Tab(icon: const Icon(Icons.text_fields, size: 20), text: l.pageTabText),
              Tab(icon: const Icon(Icons.palette_outlined, size: 20), text: l.pageTabDesign),
              Tab(icon: const Icon(Icons.vertical_split_outlined, size: 20), text: l.pageTabHeaderFooter),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [_paperTab(l), _marginsTab(l), _textTab(l), _designTab(l), _headerFooterTab(l)],
            ),
          ),
        ],
      ),
    );
  }
}

/// Small drawing of the page with its margins (safe area) and border.
class _MarginPreview extends StatelessWidget {
  const _MarginPreview({required this.setup});
  final PageSetup setup;

  @override
  Widget build(BuildContext context) {
    final page = setup.pageSize;
    const maxSide = 150.0;
    final k = maxSide / math.max(page.width, page.height);
    return Center(
      child: Container(
        width: page.width * k,
        height: page.height * k,
        decoration: BoxDecoration(
          color: setup.pageColor ?? Colors.white,
          border: Border.all(color: Colors.black26),
          boxShadow: const [BoxShadow(blurRadius: 4, color: Color(0x22000000))],
        ),
        padding: EdgeInsets.fromLTRB(
          setup.marginSide * k,
          setup.marginTop * k,
          setup.marginSide * k,
          setup.marginBottom * k,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.6)),
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.06),
          ),
        ),
      ),
    );
  }
}

/// "A4 · 210 × 297 mm · 595 × 842 pt" for the current size and
/// orientation, with the number pairs isolated so they read correctly in
/// Arabic.
String pageDetailsText(AppLocalizations l, PageSetup s) {
  String iso(String t) => '\u2066$t\u2069';
  final page = s.pageSize;
  final u = s.unit;
  final mmW = page.width / PageSetup.mm, mmH = page.height / PageSetup.mm;
  return l.pageDetails(
    s.sizeLabel ?? l.paperCustom,
    iso('${u.format(mmW)} × ${u.format(mmH)} ${u.symbol}'),
    iso('${page.width.round()} × ${page.height.round()}'),
  );
}
