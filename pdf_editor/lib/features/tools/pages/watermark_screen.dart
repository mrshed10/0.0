import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../app/settings_controller.dart';
import '../../../core/arabic/bidi.dart';
import '../../../core/arabic/text_spec.dart';
import '../../../core/fonts/font_manager.dart';
import '../../../core/pdf/pdf_stamp_service.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../shared/color_palette.dart';
import '../../../shared/dialogs.dart';
import '../tool_widgets.dart';

class WatermarkScreen extends StatefulWidget {
  const WatermarkScreen({super.key});

  @override
  State<WatermarkScreen> createState() => _WatermarkScreenState();
}

class _WatermarkScreenState extends State<WatermarkScreen> {
  SelectedPdf? _pdf;
  bool _image = false;
  final _text = TextEditingController(text: 'سري — CONFIDENTIAL');
  String? _imagePath;
  late String _fontId = context.read<SettingsController>().defaultFontId;
  double _size = 48;
  Color _color = const Color(0xFFD32F2F);
  double _opacity = 0.25;
  double _rotation = -45;
  double _scale = 0.5;
  StampPosition _position = StampPosition.center;

  Future<void> _run() async {
    final pdf = _pdf!;
    Uint8List? imageBytes;
    if (_image) {
      if (_imagePath == null) return;
      imageBytes = await File(_imagePath!).readAsBytes();
    }
    final opts = WatermarkOptions(
      text: _image ? null : _text.text,
      imageBytes: imageBytes,
      fontId: _fontId,
      fontSize: _size,
      color: _color,
      opacity: _opacity,
      rotation: _rotation,
      position: _position,
      imageScale: _scale,
    );
    if (!mounted) return;
    final bytes = await runWithProgress(context, () => PdfStampService.addWatermark(pdf.input, opts));
    if (bytes != null && mounted) await saveToolOutput(context, bytes, '${pdf.baseName} (watermark).pdf');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final font = context.watch<FontManager>().byId(_fontId);
    final ready = _pdf != null && (_image ? _imagePath != null : _text.text.trim().isNotEmpty);
    return ToolPage(
      title: l.toolWatermark,
      actionLabel: l.run,
      onAction: ready ? _run : null,
      children: [
        PdfSourceCard(
          selected: _pdf,
          onPick: () async {
            final s = await choosePdf(context);
            if (s != null) setState(() => _pdf = s);
          },
        ),
        SectionTitle(l.watermarkType),
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: false, label: Text(l.typeText), icon: const Icon(Icons.text_fields)),
            ButtonSegment(value: true, label: Text(l.typeImage), icon: const Icon(Icons.image_outlined)),
          ],
          selected: {_image},
          onSelectionChanged: (s) => setState(() => _image = s.first),
        ),
        const SizedBox(height: 16),
        if (!_image) ...[
          TextField(
            controller: _text,
            decoration: InputDecoration(labelText: l.watermarkText),
            textDirection: Bidi.toFlutter(TextDir.auto, _text.text),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          FontDropdown(value: _fontId, onChanged: (v) => setState(() => _fontId = v)),
          SectionTitle('${l.fontSize}: ${_size.round()}'),
          Slider(value: _size, min: 12, max: 140, onChanged: (v) => setState(() => _size = v)),
          SectionTitle(l.color),
          ColorPalette(selected: _color, onSelected: (c) => setState(() => _color = c)),
        ] else ...[
          OutlinedButton.icon(
            icon: const Icon(Icons.image_outlined),
            label: Text(l.chooseImage),
            onPressed: () async {
              final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2000);
              if (x != null) setState(() => _imagePath = x.path);
            },
          ),
          if (_imagePath != null)
            Padding(padding: const EdgeInsets.only(top: 8), child: Image.file(File(_imagePath!), height: 120)),
          SectionTitle('${l.scale}: ${(_scale * 100).round()}%'),
          Slider(value: _scale, min: 0.1, max: 1, onChanged: (v) => setState(() => _scale = v)),
        ],
        SectionTitle('${l.opacity}: ${(_opacity * 100).round()}%'),
        Slider(value: _opacity, min: 0.05, max: 1, onChanged: (v) => setState(() => _opacity = v)),
        SectionTitle('${l.rotation}: ${_rotation.round()}°'),
        Slider(value: _rotation, min: -90, max: 90, divisions: 36, onChanged: (v) => setState(() => _rotation = v)),
        SectionTitle(l.position),
        PositionSelector(
          value: _position,
          options: StampPosition.values,
          onChanged: (p) => setState(() => _position = p),
        ),
        const SizedBox(height: 16),
        // Live preview of the watermark look.
        if (!_image)
          Container(
            height: 160,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: Colors.black12),
            ),
            child: Transform.rotate(
              angle: _rotation * 3.1415926 / 180,
              child: Opacity(
                opacity: _opacity,
                child: Text(
                  _text.text,
                  textDirection: Bidi.toFlutter(TextDir.auto, _text.text),
                  style: TextStyle(fontFamily: font.family, fontSize: _size * 0.5, color: _color),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
