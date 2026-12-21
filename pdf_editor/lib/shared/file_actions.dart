import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/pdf/pdf_input.dart';
import '../core/pdf/pdf_page_service.dart';
import '../core/storage/library_repository.dart';
import '../features/viewer/viewer_screen.dart';
import '../l10n/gen/app_localizations.dart';
import 'dialogs.dart';
import 'pdf_access.dart';

/// Share / print / save / open helpers used across screens.
class FileActions {
  static Future<void> share(List<String> paths, {String? text}) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [for (final p0 in paths) XFile(p0, mimeType: _mime(p0))],
        text: text,
      ),
    );
  }

  static String _mime(String path) => switch (p.extension(path).toLowerCase()) {
    '.pdf' => 'application/pdf',
    '.png' => 'image/png',
    '.jpg' || '.jpeg' => 'image/jpeg',
    '.txt' => 'text/plain',
    '.html' => 'text/html',
    '.docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    '.zip' => 'application/zip',
    '.xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    '.pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    '.webp' => 'image/webp',
    _ => 'application/octet-stream',
  };

  /// Sends the PDF to Android's print framework (works with any installed
  /// print service: HP, Canon, Epson, Brother, Mopria…).
  static Future<void> printPdf(BuildContext context, String path) async {
    final input = await PdfAccess.resolve(context, path);
    if (input == null) return;
    Uint8List bytes = await File(path).readAsBytes();
    if (input.password != null) {
      // Print services cannot open encrypted files: print an unlocked copy.
      bytes = await _unlockedBytes(input.path, input.password!);
    }
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: p.basenameWithoutExtension(path));
  }

  static Future<Uint8List> _unlockedBytes(String path, String password) =>
      PdfPageService.unlock(PdfInput(path, password: password));

  /// Lets the user pick a destination (Downloads, Drive…) through the
  /// Storage Access Framework and writes a copy there.
  static Future<bool> saveToDevice(BuildContext context, String path) async {
    final bytes = await File(path).readAsBytes();
    final uri = await FilePicker.saveFile(fileName: p.basename(path), bytes: bytes, mimeType: _mime(path));
    if (uri != null && context.mounted) {
      showSnack(context, AppLocalizations.of(context).savedTo(p.basename(path)));
    }
    return uri != null;
  }

  static Future<void> openInViewer(BuildContext context, LibraryItem item) async {
    final repo = context.read<LibraryRepository>();
    await repo.touch(item);
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ViewerScreen(item: item)));
  }

  /// Shows the "done" snackbar for a tool result with an Open action.
  static void showResult(BuildContext context, LibraryItem item) {
    final l = AppLocalizations.of(context);
    showSnack(
      context,
      l.savedTo(item.name),
      action: SnackBarAction(label: l.openResult, onPressed: () => openInViewer(context, item)),
    );
  }
}
