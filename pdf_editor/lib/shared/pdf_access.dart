import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart' as rx;

import '../core/pdf/pdf_input.dart';
import 'dialogs.dart';

/// Opens PDFs on behalf of the UI, asking for the password when needed and
/// remembering it for the rest of the session (never persisted).
class PdfAccess {
  static final Map<String, String> _passwords = {};

  static String? knownPassword(String path) => _passwords[path];

  static void remember(String path, String password) => _passwords[path] = password;

  /// Returns a [PdfInput] carrying the password, or null if the user cancelled.
  static Future<PdfInput?> resolve(BuildContext context, String path) async {
    final known = _passwords[path];
    var attempts = 0;
    String? last;
    try {
      final doc = await rx.PdfDocument.openFile(
        path,
        useProgressiveLoading: true,
        firstAttemptByEmptyPassword: known == null,
        passwordProvider: () async {
          if (attempts == 0 && known != null) {
            attempts++;
            return last = known;
          }
          if (!context.mounted) return null;
          final pw = await showPasswordDialog(context, wrong: attempts > (known == null ? 0 : 1));
          attempts++;
          return last = pw;
        },
      );
      final encrypted = doc.isEncrypted;
      await doc.dispose();
      if (encrypted && last != null) {
        _passwords[path] = last!;
        return PdfInput(path, password: last);
      }
      return PdfInput(path);
    } on rx.PdfPasswordException {
      return null;
    }
  }

  /// Password provider for viewer widgets.
  static rx.PdfPasswordProvider provider(BuildContext context, String path) {
    var attempts = 0;
    return () async {
      final known = _passwords[path];
      if (attempts == 0 && known != null) {
        attempts++;
        return known;
      }
      if (!context.mounted) return null;
      final pw = await showPasswordDialog(context, wrong: attempts > 0);
      attempts++;
      if (pw != null) _passwords[path] = pw;
      return pw;
    };
  }
}
