import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../shared/color_palette.dart';
import '../../core/arabic/bidi.dart';
import '../../core/arabic/text_spec.dart';
import '../../core/fonts/font_manager.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/image_cutout_screen.dart';
import '../../shared/ink_path.dart';
import 'signature_repository.dart';

/// Draw a signature with the finger/stylus or type it in any installed font.
/// Returns the saved [SignatureEntry].
class SignaturePadScreen extends StatefulWidget {
  const SignaturePadScreen({super.key});

  @override
  State<SignaturePadScreen> createState() => _SignaturePadScreenState();
}

class _SignaturePadScreenState extends State<SignaturePadScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this)..addListener(() => setState(() {}));
  final List<List<Offset>> _strokes = [];
  Color _color = const Color(0xFF0D2A6B);
  double _width = 3;
  final _nameController = TextEditingController();
  String _fontId = 'amiri';

  static const _colors = [Color(0xFF0D2A6B), Color(0xFF000000), Color(0xFF1565C0), Color(0xFFB71C1C)];

  @override
  void dispose() {
    _tabs.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _importImage() async {
    final l = AppLocalizations.of(context);
    final png = await pickImageCutout(context, title: l.importSignatureImage);
    if (png == null || !mounted) return;
    final entry = await context.read<SignatureRepository>().add(png);
    if (mounted) Navigator.pop(context, entry);
  }

  Future<void> _save() async {
    if (_tabs.index == 2) return _importImage();
    final png = _tabs.index == 0 ? await _renderDrawn() : await _renderTyped();
    if (png == null || !mounted) return;
    final entry = await context.read<SignatureRepository>().add(png);
    if (mounted) Navigator.pop(context, entry);
  }

  Future<Uint8List?> _renderDrawn() async {
    final pts = _strokes.expand((s) => s).toList();
    if (pts.isEmpty) return null;
    var bounds = Rect.fromPoints(pts.first, pts.first);
    for (final p in pts) {
      bounds = bounds.expandToInclude(Rect.fromPoints(p, p));
    }
    bounds = bounds.inflate(_width * 2 + 4);
    const scale = 3.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(scale);
    canvas.translate(-bounds.left, -bounds.top);
    for (final s in _strokes) {
      canvas.drawPath(smoothPath(s), strokePaint(_color, _width));
    }
    final image = await recorder.endRecording().toImage((bounds.width * scale).ceil(), (bounds.height * scale).ceil());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  }

  Future<Uint8List?> _renderTyped() async {
    final text = _nameController.text.trim();
    if (text.isEmpty) return null;
    final font = FontManager.instance.byId(_fontId);
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontFamily: font.family, fontSize: 96, color: _color),
      ),
      textDirection: Bidi.toFlutter(TextDir.auto, text),
    )..layout();
    const pad = 16.0;
    final w = painter.width + pad * 2, h = painter.height + pad * 2;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    painter.paint(canvas, const Offset(pad, pad));
    final image = await recorder.endRecording().toImage(w.ceil(), h.ceil());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final fonts = context.watch<FontManager>().all;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.newSignature),
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: l.drawSignature),
            Tab(text: l.typeSignature),
            Tab(text: l.importSignatureTab),
          ],
        ),
        actions: [
          FilledButton(onPressed: _save, child: Text(l.actionSave)),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: TabBarView(
              controller: _tabs,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                _DrawPad(strokes: _strokes, color: _color, width: _width, onChanged: () => setState(() {})),
                ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    TextField(
                      controller: _nameController,
                      decoration: InputDecoration(labelText: l.signatureName),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 16),
                    RadioGroup<String>(
                      groupValue: _fontId,
                      onChanged: (v) => setState(() => _fontId = v!),
                      child: Column(
                        children: [
                          for (final f in fonts)
                            RadioListTile<String>(
                              value: f.id,
                              title: Text(
                                _nameController.text.isEmpty ? l.signHere : _nameController.text,
                                style: TextStyle(fontFamily: f.family, fontSize: 30, color: _color),
                              ),
                              subtitle: Text(f.displayName),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.photo_library_outlined, size: 72, color: Theme.of(context).colorScheme.primary),
                        const SizedBox(height: 12),
                        Text(l.importSignatureHint, textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: _importImage,
                          icon: const Icon(Icons.add_photo_alternate_outlined),
                          label: Text(l.importSignatureImage),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_tabs.index != 2)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    for (final c in _colors)
                      GestureDetector(
                        onTap: () => setState(() => _color = c),
                        child: CircleAvatar(
                          radius: 16,
                          backgroundColor: c,
                          child: _color == c ? const Icon(Icons.check, color: Colors.white, size: 18) : null,
                        ),
                      ),
                    if (!_colors.contains(_color)) CircleAvatar(radius: 16, backgroundColor: _color),
                    CustomColorButton(size: 32, color: _color, onSelected: (c) => setState(() => _color = c)),
                    SizedBox(
                      width: 160,
                      child: Slider(value: _width, min: 1, max: 8, onChanged: (v) => setState(() => _width = v)),
                    ),
                    IconButton(
                      tooltip: l.actionUndo,
                      icon: const Icon(Icons.undo),
                      onPressed: _strokes.isEmpty ? null : () => setState(() => _strokes.removeLast()),
                    ),
                    IconButton(
                      tooltip: l.actionClear,
                      icon: const Icon(Icons.delete_sweep_outlined),
                      onPressed: () => setState(() {
                        _strokes.clear();
                        _nameController.clear();
                      }),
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

class _DrawPad extends StatelessWidget {
  const _DrawPad({required this.strokes, required this.color, required this.width, required this.onChanged});
  final List<List<Offset>> strokes;
  final Color color;
  final double width;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Container(
          color: Colors.white,
          child: GestureDetector(
            onPanStart: (d) {
              strokes.add([d.localPosition]);
              onChanged();
            },
            onPanUpdate: (d) {
              strokes.last.add(d.localPosition);
              onChanged();
            },
            child: CustomPaint(
              painter: _PadPainter(strokes, color, width),
              child: Center(
                child: strokes.isEmpty
                    ? Text(l.signHere, style: TextStyle(color: Colors.grey.shade400, fontSize: 28))
                    : const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PadPainter extends CustomPainter {
  _PadPainter(this.strokes, this.color, this.width);
  final List<List<Offset>> strokes;
  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final guide = Paint()
      ..color = Colors.grey.shade300
      ..strokeWidth = 1;
    final y = size.height * 0.7;
    canvas.drawLine(Offset(24, y), Offset(math.max(24, size.width - 24), y), guide);
    for (final s in strokes) {
      canvas.drawPath(smoothPath(s), strokePaint(color, width));
    }
  }

  @override
  bool shouldRepaint(covariant _PadPainter old) => true;
}
