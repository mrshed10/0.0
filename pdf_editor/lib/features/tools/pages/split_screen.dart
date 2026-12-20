import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/pdf/pdf_page_service.dart';
import '../../../core/storage/library_repository.dart';
import '../../../core/utils/page_ranges.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../shared/dialogs.dart';
import '../tool_widgets.dart';

enum _SplitMode { extract, ranges, every }

class SplitScreen extends StatefulWidget {
  const SplitScreen({super.key});

  @override
  State<SplitScreen> createState() => _SplitScreenState();
}

class _SplitScreenState extends State<SplitScreen> {
  SelectedPdf? _pdf;
  _SplitMode _mode = _SplitMode.extract;
  final _ranges = TextEditingController();
  int _every = 1;

  Future<void> _run() async {
    final l = AppLocalizations.of(context);
    final pdf = _pdf!;
    List<List<int>> groups;
    if (_mode == _SplitMode.every) {
      groups = [];
      for (var start = 1; start <= pdf.pageCount; start += _every) {
        groups.add([for (var n = start; n < start + _every && n <= pdf.pageCount; n++) n]);
      }
    } else {
      final parsed = parsePageRanges(_ranges.text, pdf.pageCount);
      if (parsed == null) {
        showSnack(context, l.invalidRanges);
        return;
      }
      groups = _mode == _SplitMode.extract ? [parsed.expand((g) => g).toList()] : parsed;
    }
    final outputs = await runWithProgress<List<Uint8List>>(
      context,
      () => PdfPageService.extractGroups(pdf.input, groups),
    );
    if (outputs == null || !mounted) return;
    final repo = context.read<LibraryRepository>();
    if (outputs.length == 1) {
      await saveToolOutput(context, outputs.first, '${pdf.baseName} (pages).pdf');
      return;
    }
    for (var i = 0; i < outputs.length; i++) {
      final g = groups[i];
      final label = g.length == 1 ? '${g.first}' : '${g.first}-${g.last}';
      await repo.addBytes(outputs[i], '${pdf.baseName} ($label).pdf');
    }
    if (mounted) showSnack(context, l.filesCreated(outputs.length));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ToolPage(
      title: l.toolSplit,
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
        SectionTitle(l.splitMode),
        RadioGroup<_SplitMode>(
          groupValue: _mode,
          onChanged: (v) => setState(() => _mode = v!),
          child: Column(
            children: [
              RadioListTile(value: _SplitMode.extract, title: Text(l.splitModeExtract)),
              RadioListTile(value: _SplitMode.ranges, title: Text(l.splitModeRanges)),
              RadioListTile(value: _SplitMode.every, title: Text(l.splitModeEvery)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (_mode != _SplitMode.every)
          TextField(
            controller: _ranges,
            keyboardType: TextInputType.text,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: l.pageRanges),
          )
        else
          Row(
            children: [
              Text(l.everyN),
              const Spacer(),
              IconButton(onPressed: _every > 1 ? () => setState(() => _every--) : null, icon: const Icon(Icons.remove)),
              Text('$_every', style: Theme.of(context).textTheme.titleMedium),
              IconButton(onPressed: () => setState(() => _every++), icon: const Icon(Icons.add)),
            ],
          ),
      ],
    );
  }
}
