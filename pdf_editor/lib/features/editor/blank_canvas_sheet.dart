import 'package:material_ui/material_ui.dart';

import '../../l10n/gen/app_localizations.dart';
import '../../shared/color_palette.dart';

enum CanvasUnit { mm, px, pt }

/// Size, orientation, background and page count of a blank canvas.
class BlankCanvasSpec {
  const BlankCanvasSpec({required this.size, this.background = const Color(0xFFFFFFFF), this.pages = 1});

  /// Page size in points.
  final Size size;
  final Color background;
  final int pages;
}

/// Converts a length in [unit] to points (px are CSS pixels, 96 per inch).
double toPoints(double v, CanvasUnit unit) => switch (unit) {
  CanvasUnit.mm => v * 72 / 25.4,
  CanvasUnit.px => v * 0.75,
  CanvasUnit.pt => v,
};

double fromPoints(double pt, CanvasUnit unit) => switch (unit) {
  CanvasUnit.mm => pt * 25.4 / 72,
  CanvasUnit.px => pt / 0.75,
  CanvasUnit.pt => pt,
};

/// Preset sizes in points (portrait).
List<(String, String, Size)> canvasPresets(AppLocalizations l) => [
  ('a4', 'A4', const Size(595.28, 841.89)),
  ('a5', 'A5', const Size(419.53, 595.28)),
  ('a3', 'A3', const Size(841.89, 1190.55)),
  ('letter', 'Letter', const Size(612, 792)),
  ('legal', 'Legal', const Size(612, 1008)),
  ('square', l.canvasSquare, const Size(600, 600)),
  ('story', l.canvasStory, const Size(405, 720)),
  ('slide', l.canvasSlide, const Size(405, 720)), // shown landscape
];

/// Asks for a blank canvas. [initial] preselects a custom size (points),
/// e.g. the current page's; [allowPages] shows the page count.
Future<BlankCanvasSpec?> showBlankCanvasSheet(
  BuildContext context, {
  Size? initial,
  bool allowPages = true,
  String? actionLabel,
  EyedropperSource? eyedropper,
}) {
  return showModalBottomSheet<BlankCanvasSpec>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) =>
        _BlankCanvasSheet(initial: initial, allowPages: allowPages, actionLabel: actionLabel, eyedropper: eyedropper),
  );
}

class _BlankCanvasSheet extends StatefulWidget {
  const _BlankCanvasSheet({this.initial, required this.allowPages, this.actionLabel, this.eyedropper});
  final Size? initial;
  final bool allowPages;
  final String? actionLabel;
  final EyedropperSource? eyedropper;

  @override
  State<_BlankCanvasSheet> createState() => _BlankCanvasSheetState();
}

class _BlankCanvasSheetState extends State<_BlankCanvasSheet> {
  late String _preset = widget.initial == null ? 'a4' : 'custom';
  late bool _landscape = widget.initial != null && widget.initial!.width > widget.initial!.height;
  CanvasUnit _unit = CanvasUnit.mm;
  late final _w = TextEditingController();
  late final _h = TextEditingController();
  Color _background = const Color(0xFFFFFFFF);
  int _pages = 1;

  @override
  void initState() {
    super.initState();
    _setFields(widget.initial ?? const Size(595.28, 841.89));
  }

  @override
  void dispose() {
    _w.dispose();
    _h.dispose();
    super.dispose();
  }

  String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  void _setFields(Size pt) {
    _w.text = _fmt(fromPoints(pt.width, _unit));
    _h.text = _fmt(fromPoints(pt.height, _unit));
  }

  /// Current size in points, or null when the custom fields are invalid.
  Size? _size(AppLocalizations l) {
    if (_preset != 'custom') {
      final base = canvasPresets(l).firstWhere((p) => p.$1 == _preset).$3;
      final land = _preset == 'slide' ? !_landscape : _landscape;
      return land ? Size(base.height, base.width) : base;
    }
    final w = double.tryParse(_w.text.trim().replaceAll(',', '.'));
    final h = double.tryParse(_h.text.trim().replaceAll(',', '.'));
    if (w == null || h == null) return null;
    final s = Size(toPoints(w, _unit), toPoints(h, _unit));
    // PDF pages: 1 inch .. 200 inches.
    if (s.width < 72 || s.height < 72 || s.width > 14400 || s.height > 14400) return null;
    return s;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final size = _size(l);
    String describe(Size s) {
      final mm = '${_fmt(fromPoints(s.width, CanvasUnit.mm))} × ${_fmt(fromPoints(s.height, CanvasUnit.mm))} mm';
      final px = '${_fmt(fromPoints(s.width, CanvasUnit.px))} × ${_fmt(fromPoints(s.height, CanvasUnit.px))} px';
      return '\u2066$mm · $px\u2069';
    }

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.blankCanvas, style: t.textTheme.titleLarge),
              Text(l.blankCanvasHint, style: t.textTheme.bodySmall),
              const SizedBox(height: 12),
              Text(l.canvasSize, style: t.textTheme.labelLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (id, label, _) in canvasPresets(l))
                    ChoiceChip(
                      label: Text(label),
                      selected: _preset == id,
                      onSelected: (_) => setState(() => _preset = id),
                    ),
                  ChoiceChip(
                    label: Text(l.canvasCustom),
                    selected: _preset == 'custom',
                    onSelected: (_) => setState(() {
                      if (size != null) _setFields(size);
                      _preset = 'custom';
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_preset == 'custom')
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _w,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: l.ratioWidth, border: const OutlineInputBorder()),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Text('×')),
                    Expanded(
                      child: TextField(
                        controller: _h,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: l.ratioHeight, border: const OutlineInputBorder()),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 8),
                    DropdownButton<CanvasUnit>(
                      value: _unit,
                      items: [
                        DropdownMenuItem(value: CanvasUnit.mm, child: Text(l.unitMm)),
                        DropdownMenuItem(value: CanvasUnit.px, child: Text(l.unitPx)),
                        DropdownMenuItem(value: CanvasUnit.pt, child: Text(l.unitPt)),
                      ],
                      onChanged: (u) => setState(() {
                        // Convert the typed values to the new unit.
                        final cur = size;
                        _unit = u!;
                        if (cur != null) _setFields(cur);
                      }),
                    ),
                  ],
                )
              else
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: false, icon: const Icon(Icons.crop_portrait), label: Text(l.portrait)),
                    ButtonSegment(value: true, icon: const Icon(Icons.crop_landscape), label: Text(l.landscape)),
                  ],
                  selected: {_preset == 'slide' ? !_landscape : _landscape},
                  onSelectionChanged: (v) => setState(() => _landscape = _preset == 'slide' ? !v.first : v.first),
                ),
              const SizedBox(height: 6),
              Text(size == null ? '—' : describe(size), style: t.textTheme.bodySmall, textAlign: TextAlign.center),
              const Divider(height: 24),
              Row(
                children: [
                  Text(l.backgroundColor, style: t.textTheme.labelLarge),
                  const SizedBox(width: 12),
                  InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () async {
                      final c = await showColorPicker(context, _background, eyedropper: widget.eyedropper);
                      if (c != null) setState(() => _background = c);
                    },
                    child: SwatchDot(color: _background, size: 34),
                  ),
                  const Spacer(),
                  if (widget.allowPages) ...[
                    Text(l.pagesCount, style: t.textTheme.labelLarge),
                    IconButton(
                      onPressed: _pages > 1 ? () => setState(() => _pages--) : null,
                      icon: const Icon(Icons.remove),
                    ),
                    Text('$_pages'),
                    IconButton(
                      onPressed: _pages < 50 ? () => setState(() => _pages++) : null,
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: size == null
                    ? null
                    : () => Navigator.pop(context, BlankCanvasSpec(size: size, background: _background, pages: _pages)),
                icon: const Icon(Icons.design_services_outlined),
                label: Text(widget.actionLabel ?? l.createCanvas),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
