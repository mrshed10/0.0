import 'package:material_ui/material_ui.dart';

import '../../core/document/doc_model.dart';
import '../../l10n/gen/app_localizations.dart';
import '../tools/tool_widgets.dart';

/// A4 page settings: orientation, margins (presets or custom), base font, size, line spacing, direction and
/// page numbers.
Future<void> showPageSetupSheet(BuildContext context, PageSetup s, {required VoidCallback onChanged}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 600),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final l = AppLocalizations.of(ctx);
        void change(VoidCallback f) {
          setState(f);
          onChanged();
        }

        Widget slider(
          String label,
          double value,
          double min,
          double max,
          String Function(double) fmt,
          ValueChanged<double> set,
        ) => Row(
          children: [
            SizedBox(width: 120, child: Text(label)),
            Expanded(
              child: Slider(value: value.clamp(min, max), min: min, max: max, onChanged: (v) => change(() => set(v))),
            ),
            SizedBox(width: 56, child: Text(fmt(value), textAlign: TextAlign.end)),
          ],
        );
        // Isolated so numbers and units keep their order inside Arabic text.
        String mm(double pt) => '\u2066${(pt / PageSetup.mm).round()} mm\u2069';

        return ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text(l.pageSetup, style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(a4DetailsText(l, s), style: Theme.of(ctx).textTheme.bodySmall),
            const SizedBox(height: 12),
            Text(l.pageOrientation),
            const SizedBox(height: 6),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, label: Text(l.portrait), icon: const Icon(Icons.crop_portrait)),
                ButtonSegment(value: true, label: Text(l.landscape), icon: const Icon(Icons.crop_landscape)),
              ],
              selected: {s.landscape},
              onSelectionChanged: (v) => change(() => s.landscape = v.first),
            ),
            const SizedBox(height: 16),
            Text(l.margins),
            const SizedBox(height: 6),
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
                    label: Text('$label · \u2066${mmValue.round()} mm\u2069'),
                    selected: _isPreset(s, mmValue),
                    onSelected: (_) => change(() {
                      s.marginTop = s.marginBottom = s.marginSide = mmValue * PageSetup.mm;
                    }),
                  ),
                if (!PageSetup.marginPresetsMm.any((m) => _isPreset(s, m)))
                  ChoiceChip(label: Text(l.marginCustom), selected: true, onSelected: (_) {}),
              ],
            ),
            const SizedBox(height: 4),
            slider(l.marginTopBottom, s.marginTop, 10 * PageSetup.mm, 50 * PageSetup.mm, mm, (v) {
              s.marginTop = (v / PageSetup.mm).roundToDouble() * PageSetup.mm;
              s.marginBottom = s.marginTop;
            }),
            slider(
              l.marginSides,
              s.marginSide,
              10 * PageSetup.mm,
              50 * PageSetup.mm,
              mm,
              (v) => s.marginSide = (v / PageSetup.mm).roundToDouble() * PageSetup.mm,
            ),
            const SizedBox(height: 8),
            FontDropdown(value: s.fontId, onChanged: (v) => change(() => s.fontId = v)),
            const SizedBox(height: 8),
            slider(
              l.fontSize,
              s.fontSize,
              8,
              20,
              (v) => '\u2066${v.round()} pt\u2069',
              (v) => s.fontSize = v.roundToDouble(),
            ),
            slider(
              l.lineSpacing,
              s.lineHeight,
              1,
              2.2,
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
            const Divider(height: 28),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.toolPageNumbers),
              value: s.pageNumbers,
              onChanged: (v) => change(() => s.pageNumbers = v),
            ),
            if (s.pageNumbers) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.arabicDigits),
                value: s.arabicDigits,
                onChanged: (v) => change(() => s.arabicDigits = v),
              ),
              SegmentedButton<NumberPosition>(
                segments: [
                  ButtonSegment(value: NumberPosition.bottomStart, label: Text(l.alignStart)),
                  ButtonSegment(value: NumberPosition.bottomCenter, label: Text(l.alignCenter)),
                  ButtonSegment(value: NumberPosition.bottomEnd, label: Text(l.alignEnd)),
                ],
                selected: {s.numberPosition},
                onSelectionChanged: (v) => change(() => s.numberPosition = v.first),
              ),
            ],
          ],
        );
      },
    ),
  );
}

bool _isPreset(PageSetup s, double mm) {
  bool near(double pt) => (pt / PageSetup.mm - mm).abs() < 0.5;
  return near(s.marginTop) && near(s.marginBottom) && near(s.marginSide);
}

/// "A4 · 210 × 297 mm · 595 × 842 pt" for the current orientation, with
/// the number pairs isolated so they read correctly in Arabic.
String a4DetailsText(AppLocalizations l, PageSetup s) {
  String iso(String t) => '\u2066$t\u2069';
  return l.a4Details(iso(s.landscape ? '297 × 210' : '210 × 297'), iso(s.landscape ? '842 × 595' : '595 × 842'));
}
