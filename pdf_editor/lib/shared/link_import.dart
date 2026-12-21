import 'package:material_ui/material_ui.dart';

import '../core/net/link_download.dart';
import '../l10n/gen/app_localizations.dart';
import 'dialogs.dart';

/// Asks for an https link and downloads the file it points to. Only runs
/// when the user taps "import from link"; the app stays offline otherwise.
Future<LinkFile?> downloadFromLink(BuildContext context, {required String title}) async {
  final l = AppLocalizations.of(context);
  final text = await showTextInputDialog(context, title: title, hint: 'https://…', textDirection: TextDirection.ltr);
  if (text == null || text.trim().isEmpty || !context.mounted) return null;
  final uri = LinkDownload.parse(text);
  if (uri == null) {
    showSnack(context, l.linkInvalid);
    return null;
  }
  String? error;
  final file = await runWithProgress<LinkFile?>(context, () async {
    try {
      return await LinkDownload.fetch(uri);
    } on LinkDownloadException catch (e) {
      error = switch (e.reason) {
        'tooLarge' => l.linkTooLarge,
        'network' => l.linkNetwork,
        _ => l.linkFailed(e.reason.replaceFirst('status:', '')),
      };
      return null;
    }
  }, message: l.linkDownloading);
  if (error != null && context.mounted) showSnack(context, error!);
  return file;
}
