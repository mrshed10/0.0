import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/pdf/pdf_stamp_service.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../shared/dialogs.dart';
import '../tool_widgets.dart';

class ImagesToPdfScreen extends StatefulWidget {
  const ImagesToPdfScreen({super.key});

  @override
  State<ImagesToPdfScreen> createState() => _ImagesToPdfScreenState();
}

class _ImagesToPdfScreenState extends State<ImagesToPdfScreen> {
  final List<String> _images = [];
  ImagePageSize _size = ImagePageSize.a4;
  final _name = TextEditingController(text: 'images');

  Future<void> _pick() async {
    // imageQuality forces re-encoding to JPEG, which also normalizes HEIC.
    final files = await ImagePicker().pickMultiImage(imageQuality: 92, maxWidth: 3000, maxHeight: 3000);
    setState(() => _images.addAll(files.map((f) => f.path)));
  }

  Future<void> _camera() async {
    final f = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 92, maxWidth: 3000);
    if (f != null) setState(() => _images.add(f.path));
  }

  Future<void> _run() async {
    final bytes = await runWithProgress(context, () async {
      final data = <Uint8List>[for (final p in _images) await File(p).readAsBytes()];
      return PdfStampService.imagesToPdf(data, pageSize: _size);
    });
    if (bytes != null && mounted) await saveToolOutput(context, bytes, '${_name.text.trim()}.pdf');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ToolPage(
      title: l.toolImagesToPdf,
      actionLabel: l.run,
      onAction: _images.isEmpty ? null : _run,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _pick,
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(l.actionPickImages),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(onPressed: _camera, icon: const Icon(Icons.photo_camera_outlined)),
          ],
        ),
        const SizedBox(height: 12),
        if (_images.isNotEmpty)
          SizedBox(
            height: 160,
            child: ReorderableListView(
              scrollDirection: Axis.horizontal,
              onReorderItem: (a, b) => setState(() {
                _images.insert(b, _images.removeAt(a));
              }),
              children: [
                for (var i = 0; i < _images.length; i++)
                  Padding(
                    key: ValueKey('$i-${_images[i]}'),
                    padding: const EdgeInsets.all(4),
                    child: Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.file(
                            File(_images[i]),
                            width: 110,
                            height: 150,
                            fit: BoxFit.cover,
                            cacheWidth: 240,
                          ),
                        ),
                        PositionedDirectional(
                          top: 0,
                          end: 0,
                          child: IconButton.filled(
                            iconSize: 16,
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setState(() => _images.removeAt(i)),
                            icon: const Icon(Icons.close),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        SectionTitle(l.pageSize),
        SegmentedButton<ImagePageSize>(
          segments: [
            const ButtonSegment(value: ImagePageSize.a4, label: Text('A4')),
            const ButtonSegment(value: ImagePageSize.letter, label: Text('Letter')),
            ButtonSegment(value: ImagePageSize.fit, label: Text(l.pageSizeFit)),
          ],
          selected: {_size},
          onSelectionChanged: (s) => setState(() => _size = s.first),
        ),
        SectionTitle(l.outputName),
        TextField(
          controller: _name,
          decoration: const InputDecoration(suffixText: '.pdf'),
        ),
      ],
    );
  }
}
