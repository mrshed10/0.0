import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/image/image_compressor.dart';
import '../../core/storage/app_paths.dart';
import '../../core/utils/format.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import '../../shared/file_actions.dart';
import '../../shared/error_text.dart';
import '../../core/utils/safe_io.dart';

/// Reduces the file size of a photo (JPG / PNG / WebP) for upload limits,
/// with a before / after comparison. Runs on the device only.
class ImageCompressorScreen extends StatefulWidget {
  const ImageCompressorScreen({super.key});

  @override
  State<ImageCompressorScreen> createState() => _ImageCompressorScreenState();
}

class _ImageCompressorScreenState extends State<ImageCompressorScreen> {
  ImageCompressor? _c;
  String _name = 'image';
  (int, int)? _dims;
  ImgFormat _format = ImgFormat.jpg;

  /// Target size in bytes, or null for manual quality.
  int? _target = kImageSizePresets[1];
  double _quality = 80;
  double _scale = 100;
  CompressResult? _result;
  bool _busy = false;
  int _run = 0;

  @override
  void dispose() {
    _c?.release();
    super.dispose();
  }

  Future<void> _pick() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, requestFullMetadata: false);
    if (x == null || !mounted) return;
    final bytes = await x.readAsBytes();
    final dims = ImageCompressor.dimensions(bytes);
    if (!mounted) return;
    if (dims == null) {
      showSnack(context, AppLocalizations.of(context).imgCompressNotImage);
      return;
    }
    await _c?.release();
    setState(() {
      _c = ImageCompressor(bytes);
      _dims = dims;
      _name = p.basenameWithoutExtension(x.name);
      final f = ImgFormat.ofPath(x.name);
      if (f != null && (f != ImgFormat.webp || ImageCompressor.webpSupported)) _format = f;
      _result = null;
    });
    await _compress();
  }

  Future<void> _compress() async {
    final c = _c;
    if (c == null) return;
    final run = ++_run;
    setState(() => _busy = true);
    try {
      final r = _target != null
          ? await c.toTarget(_format, _target!)
          : await c.encode(
              _format,
              quality: _format == ImgFormat.png ? (_quality >= 95 ? 100 : 80) : _quality.round(),
              maxSide: (c.fullSide * _scale / 100).round().clamp(16, c.fullSide),
            );
      if (mounted && run == _run) setState(() => _result = r);
    } catch (e) {
      if (mounted && run == _run) showSnack(context, friendlyErrorMessage(AppLocalizations.of(context), e));
    } finally {
      if (mounted && run == _run) setState(() => _busy = false);
    }
  }

  Future<File> _write() async {
    final r = _result!;
    final out = File(
      p.join(AppPaths.instance.work.path, '${sanitizeFileName(_name)}-${r.width}x${r.height}.${r.format.ext}'),
    );
    await out.parent.create(recursive: true);
    await writeFileAtomic(out, r.bytes);
    return out;
  }

  String _presetLabel(int b) => b >= 1024 * 1024 ? '${b ~/ (1024 * 1024)} MB' : '${b ~/ 1024} KB';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final c = _c;
    final r = _result;
    return Scaffold(
      appBar: AppBar(title: Text(l.toolImageCompress)),
      body: c == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.photo_size_select_large_outlined, size: 80, color: t.colorScheme.primary),
                    const SizedBox(height: 12),
                    Text(l.toolImageCompressDesc, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _pick,
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: Text(l.imgCompressPick),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SizedBox(
                  height: 220,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: ColoredBox(
                      color: t.colorScheme.surfaceContainerHighest,
                      child: Image.memory(r?.bytes ?? c.source, fit: BoxFit.contain, gaplessPlayback: true),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _SizeCard(title: l.imgCompressBefore, size: c.source.length, dims: _dims!),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _busy || r == null
                          ? const Card(
                              child: SizedBox(height: 92, child: Center(child: CircularProgressIndicator())),
                            )
                          : _SizeCard(
                              title: l.imgCompressAfter,
                              size: r.length,
                              dims: (r.width, r.height),
                              saved: 1 - r.length / c.source.length,
                              highlight: true,
                            ),
                    ),
                  ],
                ),
                if (r != null && !r.fits && !_busy)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(l.imgCompressTooSmall, style: TextStyle(color: t.colorScheme.error)),
                  ),
                const SizedBox(height: 16),
                Text(l.imgCompressFormat, style: t.textTheme.labelLarge),
                const SizedBox(height: 6),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: SegmentedButton<ImgFormat>(
                    segments: [
                      for (final f in ImgFormat.values)
                        ButtonSegment(
                          value: f,
                          label: Text(f.label),
                          enabled: f != ImgFormat.webp || ImageCompressor.webpSupported,
                        ),
                    ],
                    selected: {_format},
                    onSelectionChanged: (s) {
                      setState(() => _format = s.first);
                      _compress();
                    },
                  ),
                ),
                if (_format == ImgFormat.png)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(l.imgCompressPngNote, style: t.textTheme.bodySmall),
                  ),
                const SizedBox(height: 16),
                Text(l.imgCompressTarget, style: t.textTheme.labelLarge),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final b in kImageSizePresets)
                      ChoiceChip(
                        label: Text('\u2066${_presetLabel(b)}\u2069'),
                        selected: _target == b,
                        onSelected: (_) {
                          setState(() => _target = b);
                          _compress();
                        },
                      ),
                    ChoiceChip(
                      label: Text(l.imgCompressManual),
                      selected: _target == null,
                      onSelected: (_) {
                        setState(() => _target = null);
                        _compress();
                      },
                    ),
                  ],
                ),
                if (_target == null) ...[
                  const SizedBox(height: 8),
                  Text('${l.imgCompressQuality}: ${_quality.round()}%'),
                  Slider(
                    value: _quality,
                    min: 10,
                    max: 100,
                    divisions: 18,
                    onChanged: (v) => setState(() => _quality = v),
                    onChangeEnd: (_) => _compress(),
                  ),
                  Text('${l.imgCompressDimensions}: ${_scale.round()}%'),
                  Slider(
                    value: _scale,
                    min: 10,
                    max: 100,
                    divisions: 18,
                    onChanged: (v) => setState(() => _scale = v),
                    onChangeEnd: (_) => _compress(),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: r == null || _busy
                            ? null
                            : () async {
                                final f = await _write();
                                if (context.mounted) await FileActions.saveToDevice(context, f.path);
                              },
                        icon: const Icon(Icons.save_alt),
                        label: Text(l.actionSaveToDevice),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: r == null || _busy
                            ? null
                            : () async {
                                final f = await _write();
                                await FileActions.share([f.path]);
                              },
                        icon: const Icon(Icons.share_outlined),
                        label: Text(l.actionShare),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: _busy ? null : _pick,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(l.imgCompressOther),
                ),
              ],
            ),
    );
  }
}

class _SizeCard extends StatelessWidget {
  const _SizeCard({required this.title, required this.size, required this.dims, this.saved, this.highlight = false});
  final String title;
  final int size;
  final (int, int) dims;
  final double? saved;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final l = AppLocalizations.of(context);
    return Card(
      color: highlight ? t.colorScheme.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: t.textTheme.labelMedium),
            Text('\u2066${formatBytes(size)}\u2069', style: t.textTheme.titleLarge),
            Text('\u2066${dims.$1} × ${dims.$2}\u2069', style: t.textTheme.bodySmall),
            if (saved != null)
              Text(
                saved! > 0 ? l.imgCompressSaved('${(saved! * 100).round()}') : l.imgCompressNoGain,
                style: t.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
              ),
          ],
        ),
      ),
    );
  }
}
