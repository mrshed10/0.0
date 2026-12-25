import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/document/page_size.dart';
import '../../core/fonts/font_manager.dart';
import '../../core/notebook/note_layout.dart';
import '../../core/notebook/note_pdf.dart';
import '../../core/notebook/notebook_model.dart';
import '../../core/notebook/notebook_repository.dart';
import '../../core/notebook/paper.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/color/color_editor.dart';
import '../document/doc_preview_screen.dart';
import 'paper_painter.dart';

/// One notebook page: a title, its date and the text, written on the paper
/// as it will print. The text runs on continuously; a dashed rule shows
/// where each new sheet of the PDF begins.
class NotePageScreen extends StatefulWidget {
  const NotePageScreen({super.key, required this.pageId});
  final String pageId;

  @override
  State<NotePageScreen> createState() => _NotePageScreenState();
}

class _NotePageScreenState extends State<NotePageScreen> {
  /// What a text field keeps beside its text for the caret
  /// (cursor width + gap): the field is this much wider than the text.
  static const caretMargin = 3.0;

  late NotePage _page;
  late final TextEditingController _title;
  late final TextEditingController _body;
  NotePagination? _layout;
  Timer? _save;
  Timer? _relayout;
  bool _dirty = false;

  NotebookRepository get _repo => context.read<NotebookRepository>();
  String get _family => FontManager.instance.byId(_page.fontId).family;

  @override
  void initState() {
    super.initState();
    _page = context.read<NotebookRepository>().page(widget.pageId)!;
    _title = TextEditingController(text: _page.title)..addListener(_onTitle);
    _body = TextEditingController(text: _page.text)..addListener(_onBody);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _layout ??= _paginate();
  }

  @override
  void dispose() {
    _save?.cancel();
    _relayout?.cancel();
    if (_dirty) _repo.savePage(_page);
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  NotePagination _paginate() => NoteLayout.paginate(_page, _family, locale: Localizations.maybeLocaleOf(context));

  void _changed() {
    _dirty = true;
    _save?.cancel();
    _save = Timer(const Duration(milliseconds: 600), () {
      _dirty = false;
      _repo.savePage(_page);
    });
  }

  void _onTitle() {
    if (_title.text == _page.title) return;
    setState(() => _page.title = _title.text);
    _changed();
  }

  void _onBody() {
    if (_body.text == _page.text) return;
    _page.text = _body.text;
    _changed();
    // Re-spreading long text over sheets takes a few milliseconds: not on
    // every keystroke.
    _relayout?.cancel();
    _relayout = Timer(const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _layout = _paginate());
    });
  }

  /// Applies a paper or direction change.
  void _update(VoidCallback fn) {
    setState(() {
      fn();
      _layout = _paginate();
    });
    _changed();
  }

  Future<void> _preview() async {
    final l = AppLocalizations.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    _save?.cancel();
    _dirty = false;
    await _repo.savePage(_page);
    if (!mounted) return;
    final page = NotePage.fromMap(_page.toMap());
    final sheets = _paginate().sheetCount;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DocPreviewScreen.custom(
          title: page.title.trim().isEmpty ? l.untitledPage : page.title,
          id: '${page.id}-${page.updated.millisecondsSinceEpoch}',
          render: () => NotePdf.render(page, locale: locale),
          details: l.noteSheets(sheets),
          pageSize: page.paper.size,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final p = _page.paper;
    final layout = _layout!;
    final content = NoteLayout.contentRect(p);
    final dir = _page.rtl ? TextDirection.rtl : TextDirection.ltr;
    final first = NoteLayout.firstSheetLines(p), per = NoteLayout.linesPerSheet(p);
    final total = layout.lines.length;
    final breaks = [for (var b = first; b < total; b += per) NoteLayout.headerLines + b];
    final ink = NoteLayout.textColor(p);
    final k = NoteLayout.layoutScale(p);
    final titleStyle = NoteLayout.textStyle(p, _family, NoteLayout.titleSize(p), ink, bold: true);
    final bodyStyle = NoteLayout.bodyStyle(p, _family);
    // Room for the text plus a few empty lines, and never less than a sheet.
    final slots = (NoteLayout.headerLines + total + 6).clamp(per, 1 << 20);
    final height = content.top + slots * p.spacingPt + NoteLayout.bottomMargin;

    final paper = SizedBox(
      key: const ValueKey('note-paper-sheet'),
      width: p.size.width,
      height: height,
      child: CustomPaint(
        painter: NotePaperPainter(
          paper: p,
          rtl: _page.rtl,
          baseline: layout.baseline,
          breaks: breaks,
          labels: [for (var i = 0; i < breaks.length; i++) l.noteSheetN(i + 2)],
          labelStyle: TextStyle(fontSize: 7, color: ink.withValues(alpha: 0.55)),
        ),
        child: Padding(
          padding: EdgeInsets.only(
            top: content.top,
            left: content.left,
            right: p.size.width - content.right - caretMargin / k,
          ),
          child: Directionality(
            textDirection: dir,
            // Each text is laid out in layout units and scaled back to points
            // (see NoteLayout.layoutScale); the caret's margin stays outside
            // the writing area at any scale.
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _InLayoutUnits(
                  scale: k,
                  child: SizedBox(
                    height: p.spacingPt * k,
                    child: TextField(
                      key: const ValueKey('note-title'),
                      controller: _title,
                      textDirection: dir,
                      cursorWidth: 2,
                      style: titleStyle,
                      strutStyle: NoteLayout.strut(p, _family, NoteLayout.titleSize(p)),
                      decoration: InputDecoration.collapsed(
                        hintText: l.noteTitleHint,
                        hintStyle: titleStyle.copyWith(color: ink.withValues(alpha: 0.35)),
                      ),
                    ),
                  ),
                ),
                _InLayoutUnits(
                  scale: k,
                  child: SizedBox(
                    height: p.spacingPt * k,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(end: caretMargin),
                      child: Text(
                        NotePdf.dateLabel(_page),
                        style: NoteLayout.textStyle(p, _family, NoteLayout.dateSize(p), ink.withValues(alpha: 0.6)),
                        strutStyle: NoteLayout.strut(p, _family, NoteLayout.dateSize(p)),
                      ),
                    ),
                  ),
                ),
                _InLayoutUnits(
                  scale: k,
                  child: TextField(
                    key: const ValueKey('note-body'),
                    controller: _body,
                    textDirection: dir,
                    cursorWidth: 2,
                    maxLines: null,
                    minLines: first,
                    keyboardType: TextInputType.multiline,
                    style: bodyStyle,
                    strutStyle: NoteLayout.bodyStrut(p, _family),
                    decoration: InputDecoration.collapsed(
                      hintText: l.noteBodyHint,
                      hintStyle: bodyStyle.copyWith(color: ink.withValues(alpha: 0.35)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Scaffold(
      backgroundColor: t.colorScheme.surfaceContainerHighest,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _page.title.trim().isEmpty ? l.untitledPage : _page.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              l.noteSheets(layout.sheetCount),
              key: const ValueKey('note-sheet-count'),
              style: t.textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          IconButton(
            key: const ValueKey('note-paper'),
            tooltip: l.pageTabPaper,
            icon: const Icon(Icons.grid_on_outlined),
            onPressed: () => _paperSheet(context),
          ),
          IconButton(
            key: const ValueKey('note-pdf'),
            tooltip: l.exportPdf,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: _preview,
          ),
        ],
      ),
      body: SingleChildScrollView(
        key: const ValueKey('note-scroll'),
        padding: const EdgeInsets.symmetric(vertical: 8),
        // The paper is laid out in points and scaled to the screen's width,
        // so lines break exactly where they will in the PDF.
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
          child: FittedBox(
            fit: BoxFit.fitWidth,
            child: Material(elevation: 2, color: p.pageColor, child: paper),
          ),
        ),
      ),
    );
  }

  static const _pageColors = [
    Color(0xFFFFFFFF),
    Color(0xFFFFF8E1),
    Color(0xFFFFF9C4),
    Color(0xFFE3F2FD),
    Color(0xFFE8F5E9),
    Color(0xFFFCE4EC),
    Color(0xFFECEFF1),
    Color(0xFF263238),
  ];

  String _spacingName(AppLocalizations l, PaperSpacing s) => switch (s.id) {
    'wide' => l.spacingWide,
    'college' => l.spacingCollege,
    'narrow' => l.spacingNarrow,
    '5mm' => l.spacing5mm,
    _ => l.spacingQuarterIn,
  };

  Future<void> _paperSheet(BuildContext context) async {
    final l = AppLocalizations.of(context);
    var custom = _page.paper.sizeId == PageSizePreset.customId;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) {
          final p = _page.paper;
          void apply(VoidCallback fn) {
            _update(fn);
            set(() {});
          }

          final spacings = PaperSpacing.forStyle(p.style);
          return SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(c).viewInsets.bottom),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.pageSize, style: Theme.of(c).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final id in Paper.sizeIds)
                        ChoiceChip(
                          key: ValueKey('paper-size-$id'),
                          label: Text(PageSizePreset.byId(id)!.label),
                          selected: !custom && p.sizeId == id,
                          onSelected: (_) {
                            custom = false;
                            apply(() => p.setPreset(id));
                          },
                        ),
                      ChoiceChip(
                        key: const ValueKey('paper-size-custom'),
                        label: Text(l.paperCustom),
                        selected: custom,
                        onSelected: (_) => set(() => custom = true),
                      ),
                    ],
                  ),
                  if (custom) ...[
                    const SizedBox(height: 8),
                    _CustomSize(
                      size: p.size,
                      onApply: (w, h, unit) {
                        double clamp(double v) =>
                            unit.fromMm(unit.toMm(v).clamp(PageSizePreset.customMinMm, PageSizePreset.customMaxMm));
                        apply(() => p.setCustom(clamp(w), clamp(h), unit));
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(l.pageOrientation, style: Theme.of(c).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(l.portrait, key: const ValueKey('paper-portrait')),
                        icon: const Icon(Icons.crop_portrait),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text(l.landscape, key: const ValueKey('paper-landscape')),
                        icon: const Icon(Icons.crop_landscape),
                      ),
                    ],
                    selected: {p.landscape},
                    onSelectionChanged: (v) => apply(() => p.landscape = v.first),
                  ),
                  const SizedBox(height: 12),
                  Text(l.paperStyle, style: Theme.of(c).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final (s, label, icon) in [
                        (PaperStyle.ruled, l.paperRuled, Icons.notes),
                        (PaperStyle.grid, l.paperGrid, Icons.grid_4x4),
                        (PaperStyle.dots, l.paperDots, Icons.more_horiz),
                        (PaperStyle.blank, l.paperBlank, Icons.crop_square),
                      ])
                        ChoiceChip(
                          key: ValueKey('paper-style-${s.name}'),
                          avatar: Icon(icon, size: 18),
                          label: Text(label),
                          selected: p.style == s,
                          onSelected: (_) => apply(() {
                            p.style = s;
                            final ok = PaperSpacing.forStyle(s);
                            if (!ok.any((e) => (e.points - p.spacingPt).abs() < 0.01)) p.spacingPt = ok.first.points;
                          }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(l.lineSpacing, style: Theme.of(c).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final s in spacings)
                        ChoiceChip(
                          key: ValueKey('paper-spacing-${s.id}'),
                          label: Text(_spacingName(l, s)),
                          selected: (p.spacingPt - s.points).abs() < 0.01,
                          onSelected: (_) => apply(() => p.spacingPt = s.points),
                        ),
                    ],
                  ),
                  if (p.style == PaperStyle.ruled)
                    SwitchListTile(
                      key: const ValueKey('paper-margin'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(l.marginLine),
                      value: p.marginLine,
                      onChanged: (v) => apply(() => p.marginLine = v),
                    ),
                  const SizedBox(height: 8),
                  Text(l.pageColor, style: Theme.of(c).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (i, col) in _pageColors.indexed)
                        InkWell(
                          key: ValueKey('paper-color-$i'),
                          customBorder: const CircleBorder(),
                          onTap: () => apply(() => p.pageColor = col),
                          child: _Swatch(color: col, selected: p.pageColor.toARGB32() == col.toARGB32()),
                        ),
                      InkWell(
                        key: const ValueKey('paper-color-custom'),
                        customBorder: const CircleBorder(),
                        onTap: () async {
                          final col = await showColorEditor(c, initial: p.pageColor, allowAlpha: false);
                          if (col != null) apply(() => p.pageColor = col);
                        },
                        child: Tooltip(
                          message: l.customColor,
                          child: const CircleAvatar(radius: 16, child: Icon(Icons.colorize, size: 18)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(l.pageDirection, style: Theme.of(c).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(value: true, label: Text(l.deckDirRtl, key: const ValueKey('page-rtl'))),
                      ButtonSegment(value: false, label: Text(l.deckDirLtr, key: const ValueKey('page-ltr'))),
                    ],
                    selected: {_page.rtl},
                    onSelectionChanged: (v) => apply(() => _page.rtl = v.first),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Lays [child] out [scale] times as wide as the space it is given, then
/// scales it down to fit: text inside is laid out in layout units and shown
/// in points.
class _InLayoutUnits extends StatelessWidget {
  const _InLayoutUnits({required this.scale, required this.child});
  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (scale == 1) return child;
    return LayoutBuilder(
      builder: (context, c) => FittedBox(
        fit: BoxFit.fitWidth,
        alignment: AlignmentDirectional.topStart,
        child: SizedBox(width: c.maxWidth * scale, child: child),
      ),
    );
  }
}

/// Width and height of a custom paper, in a unit of the user's choice.
/// Owns its fields, so they live exactly as long as the sheet shows them.
class _CustomSize extends StatefulWidget {
  const _CustomSize({required this.size, required this.onApply});

  /// The paper's current size, in points.
  final Size size;
  final void Function(double w, double h, PageUnit unit) onApply;

  @override
  State<_CustomSize> createState() => _CustomSizeState();
}

class _CustomSizeState extends State<_CustomSize> {
  var _unit = PageUnit.mm;
  final _w = TextEditingController(), _h = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fill();
  }

  void _fill() {
    _w.text = _unit.format(Paper.ptToMm(widget.size.width));
    _h.text = _unit.format(Paper.ptToMm(widget.size.height));
  }

  @override
  void dispose() {
    _w.dispose();
    _h.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Row(
      children: [
        Expanded(
          child: TextField(
            key: const ValueKey('paper-custom-w'),
            controller: _w,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: l.paperWidth, isDense: true),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            key: const ValueKey('paper-custom-h'),
            controller: _h,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: l.paperHeight, isDense: true),
          ),
        ),
        const SizedBox(width: 8),
        DropdownButton<PageUnit>(
          key: const ValueKey('paper-custom-unit'),
          value: _unit,
          items: [for (final u in PageUnit.values) DropdownMenuItem(value: u, child: Text(u.symbol))],
          onChanged: (u) => setState(() {
            _unit = u!;
            _fill();
          }),
        ),
        IconButton(
          key: const ValueKey('paper-custom-apply'),
          tooltip: l.actionApply,
          icon: const Icon(Icons.check),
          onPressed: () {
            final a = double.tryParse(_w.text.trim()), b = double.tryParse(_h.text.trim());
            if (a != null && b != null && a > 0 && b > 0) widget.onApply(a, b, _unit);
          },
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.selected});
  final Color color;
  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 32,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(
        color: selected ? Theme.of(context).colorScheme.primary : Colors.black26,
        width: selected ? 3 : 1,
      ),
    ),
  );
}
