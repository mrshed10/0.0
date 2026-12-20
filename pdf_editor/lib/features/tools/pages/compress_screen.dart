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
  bool _strong = false;
  double _quality = 60;
  double _dpi = 110;

  Future<void> _run() async {
    final l = AppLocalizations.of(context);
    final pdf = _pdf!;
    final before = fileSize(pdf.input.path);
    final bytes = await runWithProgress<Uint8List>(
      context,
      () async => _strong
          ? await PdfStampService.compressStrong(pdf.input, dpi: _dpi, quality: _quality.round())
          : PdfStampService.compressLossless(pdf.input),
    );
    if (bytes == null || !mounted) return;
    await saveToolOutput(context, bytes, '${pdf.baseName} (compressed).pdf');
    if (mounted) {
      showSnack(context, '${l.toolCompress}: ${l.sizeBeforeAfter(formatBytes(before), formatBytes(bytes.length))}');
    }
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
        RadioGroup<bool>(
          groupValue: _strong,
          onChanged: (v) => setState(() => _strong = v!),
          child: Column(
            children: [
              RadioListTile(value: false, title: Text(l.compressLossless)),
              RadioListTile(value: true, title: Text(l.compressStrong)),
            ],
          ),
        ),
        if (_strong) ...[
          SectionTitle('${l.imageQuality}: ${_quality.round()}'),
          Slider(value: _quality, min: 20, max: 95, divisions: 15, onChanged: (v) => setState(() => _quality = v)),
          SectionTitle('${l.resolution}: ${_dpi.round()}'),
          Slider(value: _dpi, min: 72, max: 200, divisions: 8, onChanged: (v) => setState(() => _dpi = v)),
        ],
      ],
    );
  }
}
