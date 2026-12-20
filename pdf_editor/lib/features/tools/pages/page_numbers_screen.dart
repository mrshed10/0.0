import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/settings_controller.dart';
import '../../../core/pdf/pdf_stamp_service.dart';
import '../../../core/utils/format.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../shared/color_palette.dart';
import '../../../shared/dialogs.dart';
import '../tool_widgets.dart';

class PageNumbersScreen extends StatefulWidget {
  const PageNumbersScreen({super.key});

  @override
  State<PageNumbersScreen> createState() => _PageNumbersScreenState();
}

class _PageNumbersScreenState extends State<PageNumbersScreen> {
  SelectedPdf? _pdf;
  StampPosition _position = StampPosition.bottomCenter;
  late String _fontId = context.read<SettingsController>().defaultFontId;
  double _size = 11;
  Color _color = const Color(0xFF424242);
  String _pattern = '{n}';
  int _start = 1;
  bool _arabicDigits = false;
  double _margin = 24;
  bool _skipFirst = false;

  static const _patterns = ['{n}', '{n} / {total}', '- {n} -', 'صفحة {n} من {total}', 'Page {n} of {total}'];

  Future<void> _run() async {
    final pdf = _pdf!;
    final opts = PageNumberOptions(
      position: _position,
      fontId: _fontId,
      fontSize: _size,
      color: _color,
      pattern: _pattern,
      startAt: _start,
      arabicDigits: _arabicDigits,
      margin: _margin,
      skipFirst: _skipFirst,
    );
    final bytes = await runWithProgress(context, () => PdfStampService.addPageNumbers(pdf.input, opts));
    if (bytes != null && mounted) await saveToolOutput(context, bytes, '${pdf.baseName} (numbered).pdf');
  }

  String _preview(String pattern) {
    final s = pattern.replaceAll('{n}', '$_start').replaceAll('{total}', '${_pdf?.pageCount ?? 10}');
    return _arabicDigits ? toArabicIndicDigits(s) : s;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ToolPage(
      title: l.toolPageNumbers,
      actionLabel: l.run,
      onAction: _pdf == null ? null : _run,
      children: [
        PdfSourceCard(
          selected: _pdf,
          onPick: () async {
            final s = await choosePdf(context);
            if (s != null) setState(() => _pdf = s);
          },
        ),
        SectionTitle(l.position),
        PositionSelector(
          value: _position,
          options: const [
            StampPosition.topLeft,
            StampPosition.topCenter,
            StampPosition.topRight,
            StampPosition.bottomLeft,
            StampPosition.bottomCenter,
            StampPosition.bottomRight,
          ],
          onChanged: (p) => setState(() => _position = p),
        ),
        SectionTitle(l.numberFormat),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in _patterns)
              ChoiceChip(
                label: Text(_preview(p)),
                selected: _pattern == p,
                onSelected: (_) => setState(() => _pattern = p),
              ),
          ],
        ),
        const SizedBox(height: 16),
        FontDropdown(value: _fontId, onChanged: (v) => setState(() => _fontId = v)),
        SectionTitle('${l.fontSize}: ${_size.round()}'),
        Slider(value: _size, min: 6, max: 36, divisions: 30, onChanged: (v) => setState(() => _size = v)),
        SectionTitle('${l.margin}: ${_margin.round()}'),
        Slider(value: _margin, min: 6, max: 72, onChanged: (v) => setState(() => _margin = v)),
        SectionTitle(l.color),
        ColorPalette(selected: _color, onSelected: (c) => setState(() => _color = c)),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(l.startNumber),
            const Spacer(),
            IconButton(onPressed: _start > 0 ? () => setState(() => _start--) : null, icon: const Icon(Icons.remove)),
            Text('$_start', style: Theme.of(context).textTheme.titleMedium),
            IconButton(onPressed: () => setState(() => _start++), icon: const Icon(Icons.add)),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _arabicDigits,
          onChanged: (v) => setState(() => _arabicDigits = v),
          title: Text(l.arabicDigits),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _skipFirst,
          onChanged: (v) => setState(() => _skipFirst = v),
          title: Text(l.skipFirstPage),
        ),
      ],
    );
  }
}
