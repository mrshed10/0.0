import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/image/background_remover.dart';
import '../l10n/gen/app_localizations.dart';

/// Picks a photo from the gallery and returns it as a transparent PNG
/// (optional white-background removal), or null if cancelled.
Future<Uint8List?> pickImageCutout(BuildContext context, {required String title}) async {
  final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 3000);
  if (x == null || !context.mounted) return null;
  return Navigator.of(context).push<Uint8List>(
    MaterialPageRoute(
      builder: (_) => ImageCutoutScreen(source: File(x.path), title: title),
    ),
  );
}

class ImageCutoutScreen extends StatefulWidget {
  const ImageCutoutScreen({super.key, required this.source, required this.title});
  final File source;
  final String title;

  @override
  State<ImageCutoutScreen> createState() => _ImageCutoutScreenState();
}

class _ImageCutoutScreenState extends State<ImageCutoutScreen> {
  late final Future<Uint8List> _bytes = widget.source.readAsBytes();
  bool _removeWhite = true;
  double _sensitivity = 0.5;
  Uint8List? _result;
  bool _busy = false;
  int _run = 0;

  @override
  void initState() {
    super.initState();
    _update();
  }

  Future<void> _update() async {
    final run = ++_run;
    setState(() => _busy = true);
    final bytes = await _bytes;
    final opts = (bytes, _removeWhite, _sensitivity);
    final out = await compute(_cut, opts);
    if (!mounted || run != _run) return;
    setState(() {
      _result = out;
      _busy = false;
    });
  }

  static Uint8List? _cut((Uint8List, bool, double) a) =>
      BackgroundRemover.cutout(a.$1, CutoutOptions(removeWhite: a.$2, sensitivity: a.$3));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FilledButton(
              onPressed: _result == null || _busy ? null : () => Navigator.pop(context, _result),
              child: Text(l.actionDone),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                border: Border.all(color: t.colorScheme.outlineVariant),
                borderRadius: BorderRadius.circular(8),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: CustomPaint(
                  // Checkerboard: shows what became transparent.
                  painter: _Checker(),
                  child: Center(
                    child: _result == null
                        ? const CircularProgressIndicator()
                        : Stack(
                            alignment: Alignment.center,
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Image.memory(_result!, gaplessPlayback: true),
                              ),
                              if (_busy) const CircularProgressIndicator(),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    title: Text(l.removeWhiteBg),
                    subtitle: Text(l.removeWhiteBgDesc),
                    value: _removeWhite,
                    onChanged: (v) {
                      _removeWhite = v;
                      _update();
                    },
                  ),
                  if (_removeWhite)
                    ListTile(
                      title: Text(l.bgSensitivity),
                      subtitle: Slider(
                        value: _sensitivity,
                        onChanged: (v) => setState(() => _sensitivity = v),
                        onChangeEnd: (_) => _update(),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Checker extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const s = 12.0;
    final a = Paint()..color = const Color(0xFFFFFFFF);
    final b = Paint()..color = const Color(0xFFE0E0E0);
    canvas.drawRect(Offset.zero & size, a);
    for (var y = 0.0; y < size.height; y += s) {
      for (var x = 0.0; x < size.width; x += s) {
        if (((x / s).floor() + (y / s).floor()).isOdd) canvas.drawRect(Rect.fromLTWH(x, y, s, s), b);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
