import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ocr/ocr_packs.dart';
import '../../core/utils/format.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/error_text.dart';

/// Makes sure the language data for [langCodes] (e.g. `ara+eng`) is on the
/// device, offering a one-time download with progress. Returns true when
/// OCR can run.
Future<bool> ensureOcrPacks(BuildContext context, String langCodes) async {
  final missing = OcrPacks.instance.missing(langCodes);
  if (missing.isEmpty) return true;
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => OcrPacksDialog(required: missing),
  );
  return ok ?? false;
}

/// Download / import / remove OCR language packs. With [required] it is the
/// first-use prompt and closes itself once those packs are installed.
class OcrPacksDialog extends StatefulWidget {
  const OcrPacksDialog({super.key, this.required});
  final List<OcrPack>? required;

  @override
  State<OcrPacksDialog> createState() => _OcrPacksDialogState();
}

class _OcrPacksDialogState extends State<OcrPacksDialog> {
  final _packs = OcrPacks.instance;
  OcrPack? _busy;
  int _received = 0, _total = 1;
  String? _error;
  bool _cancelled = false;

  List<OcrPack> get _shown => widget.required ?? OcrPacks.all;

  String _name(AppLocalizations l, OcrPack pk) => pk.code == 'ara' ? l.ocrLangArabic : l.ocrLangEnglish;

  Future<void> _download(List<OcrPack> packs) async {
    final l = AppLocalizations.of(context);
    _cancelled = false;
    setState(() => _error = null);
    for (final pk in packs) {
      if (_packs.isInstalled(pk)) continue;
      setState(() {
        _busy = pk;
        _received = 0;
        _total = pk.bytes;
      });
      try {
        await _packs.download(
          pk,
          onProgress: (r, t) {
            if (mounted) {
              setState(() {
                _received = r;
                _total = t;
              });
            }
          },
        );
      } catch (e) {
        if (mounted) {
          setState(() {
            _busy = null;
            _error = _cancelled
                ? null
                : friendlyErrorKind(e) == ErrorKind.offline
                ? l.errorOffline
                : l.ocrPackError('$e');
          });
        }
        return;
      }
    }
    if (!mounted) return;
    setState(() => _busy = null);
    _closeIfReady();
  }

  Future<void> _import() async {
    final l = AppLocalizations.of(context);
    final r = await FilePicker.pickFiles(type: FileType.any);
    final path = r.isEmpty ? null : r.first.path;
    if (path == null || !mounted) return;
    try {
      await _packs.import(path);
      setState(() => _error = null);
      _closeIfReady();
    } on OcrPackException {
      setState(() => _error = l.ocrPackImportInvalid);
    }
  }

  void _closeIfReady() {
    final req = widget.required;
    if (req != null && req.every(_packs.isInstalled)) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tt = Theme.of(context).textTheme;
    final missing = _shown.where((pk) => !_packs.isInstalled(pk)).toList();
    final needBytes = missing.fold<int>(0, (a, pk) => a + pk.bytes);
    final busy = _busy;
    return AlertDialog(
      icon: const Icon(Icons.translate),
      title: Text(widget.required == null ? l.ocrPacksTitle : l.ocrPacksFirstUse),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.ocrPacksExplain, style: tt.bodyMedium),
            const SizedBox(height: 12),
            for (final pk in _shown)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  _packs.isInstalled(pk) ? Icons.check_circle : Icons.cloud_download_outlined,
                  color: _packs.isInstalled(pk) ? Colors.green : null,
                ),
                title: Text(_name(l, pk)),
                subtitle: Text(
                  _packs.isInstalled(pk)
                      ? '${l.ocrPackInstalled} • ${formatBytes(_packs.file(pk).lengthSync())}'
                      : formatBytes(pk.bytes),
                ),
                trailing: widget.required == null && busy == null
                    ? (_packs.isInstalled(pk)
                          ? IconButton(
                              tooltip: l.actionDelete,
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () async {
                                await _packs.delete(pk);
                                setState(() {});
                              },
                            )
                          : IconButton(
                              tooltip: l.ocrPackDownload,
                              icon: const Icon(Icons.download),
                              onPressed: () => _download([pk]),
                            ))
                    : null,
              ),
            if (busy != null) ...[
              const SizedBox(height: 8),
              Text('${l.ocrPackDownloading} ${_name(l, busy)}', style: tt.labelLarge),
              const SizedBox(height: 6),
              LinearProgressIndicator(value: (_received / _total).clamp(0, 1)),
              const SizedBox(height: 4),
              Text('${formatBytes(_received)} / ${formatBytes(_total)}', style: tt.bodySmall),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: tt.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        if (busy != null)
          TextButton(
            onPressed: () {
              _cancelled = true;
              _packs.cancel();
            },
            child: Text(l.actionCancel),
          )
        else ...[
          TextButton(onPressed: _import, child: Text(l.ocrPackImport)),
          TextButton(
            onPressed: () => Navigator.pop(context, widget.required == null ? true : false),
            child: Text(widget.required == null ? l.actionClose : l.actionCancel),
          ),
          if (missing.isNotEmpty)
            FilledButton.icon(
              onPressed: () => _download(missing),
              icon: const Icon(Icons.download),
              label: Text('${l.ocrPackDownload} (${formatBytes(needBytes)})'),
            ),
        ],
      ],
    );
  }
}
