import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/pdf/pdf_stamp_service.dart';
import '../../../core/utils/format.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../shared/dialogs.dart';
import '../tool_widgets.dart';

class CompressScreen extends StatefulWidget {
  const CompressScreen({super.key});

  @override
  State<CompressScreen> createState() => _CompressScreenState();
}

class _CompressScreenState extends State<CompressScreen> {
  SelectedPdf? _pdf;

  /// 0 = lossless, 1 = strong (manual), 2 = assignment upload preset.
  int _mode = 0;
  int _targetMb = 5;
  double _quality = 60;
  double _dpi = 110;

  Future<void> _run() async {
    final l = AppLocalizations.of(context);
    final pdf = _pdf!;
    final before = fileSize(pdf.input.path);
    double? usedDpi;
    final bytes = await runWithProgress<Uint8List>(context, () async {
      switch (_mode) {
        case 1:
          return PdfStampService.compressStrong(pdf.input, dpi: _dpi, quality: _quality.round());
        case 2:
          final r = await PdfStampService.compressForUpload(pdf.input, targetBytes: _targetMb * 1024 * 1024);
          usedDpi = r.dpi;
          return r.bytes;
        default:
          return PdfStampService.compressLossless(pdf.input);
      }
    });
    if (bytes == null || !mounted) return;
    final suffix = _mode == 2 ? l.compressUploadSuffix : 'compressed';
    await saveToolOutput(context, bytes, '${pdf.baseName} ($suffix).pdf');
    if (!mounted) return;
    final sizes = l.sizeBeforeAfter(formatBytes(before), formatBytes(bytes.length));
    if (_mode != 2) {
      showSnack(context, '${l.toolCompress}: $sizes');
      return;
    }
    final fits = bytes.length <= _targetMb * 1024 * 1024;
    final how = usedDpi == null ? l.compressUploadKeptText : l.compressUploadRaster(usedDpi!.round());
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        icon: Icon(fits ? Icons.task_alt : Icons.warning_amber_rounded),
        title: Text(fits ? l.compressUploadFits('$_targetMb') : l.compressUploadTooBig('$_targetMb')),
        content: Text('$sizes\n\n$how'),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: Text(l.actionOk))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ToolPage(
      title: l.toolCompress,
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
        SectionTitle(l.compressLevel),
        RadioGroup<int>(
          groupValue: _mode,
          onChanged: (v) => setState(() => _mode = v!),
          child: Column(
            children: [
              RadioListTile(
                value: 2,
                secondary: const Icon(Icons.school_outlined),
                title: Text(l.compressUpload),
                subtitle: Text(l.compressUploadDesc),
              ),
              RadioListTile(value: 0, title: Text(l.compressLossless)),
              RadioListTile(value: 1, title: Text(l.compressStrong)),
            ],
          ),
        ),
        if (_mode == 2) ...[
          SectionTitle(l.compressUploadTarget),
          Wrap(
            spacing: 8,
            children: [
              for (final mb in const [2, 5, 10, 20])
                ChoiceChip(
                  label: Text('$mb MB'),
                  selected: _targetMb == mb,
                  onSelected: (_) => setState(() => _targetMb = mb),
                ),
            ],
          ),
        ],
        if (_mode == 1) ...[
          SectionTitle('${l.imageQuality}: ${_quality.round()}'),
          Slider(value: _quality, min: 20, max: 95, divisions: 15, onChanged: (v) => setState(() => _quality = v)),
          SectionTitle('${l.resolution}: ${_dpi.round()}'),
          Slider(value: _dpi, min: 72, max: 200, divisions: 8, onChanged: (v) => setState(() => _dpi = v)),
        ],
      ],
    );
  }
}
