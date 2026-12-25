import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/fonts/font_manager.dart';
import '../../core/notebook/note_docx.dart';
import '../../core/notebook/note_layout.dart';
import '../../core/notebook/notebook_files.dart';
import '../../core/notebook/notebook_model.dart';
import '../../core/notebook/notebook_repository.dart';
import '../../core/storage/app_paths.dart';
import '../../core/utils/format.dart';
import '../../core/utils/safe_io.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import '../../shared/file_result_sheet.dart';

/// Word exports of notebook pages and whole notebooks.
class NoteExport {
  NoteExport._();

  static NoteDocxText words(AppLocalizations l) => NoteDocxText(
    notConverted: l.noteDocxNotConverted,
    ink: l.noteDocxInk,
    pdf: (name, pages) => l.noteDocxPdf(name, pages),
    turned: l.noteDocxTurned,
  );

  static String? _file(String name) {
    try {
      return NotebookFiles.file(name).path;
    } catch (_) {
      return null;
    }
  }

  static NotePagination _layout(NotePage page, Locale? locale) =>
      NoteLayout.paginate(page, FontManager.instance.byId(page.fontId).family, locale: locale);

  /// Word for [page], laid out as it is on the paper.
  static List<int> pageDocx(NotePage page, AppLocalizations l, {Locale? locale}) =>
      NoteDocx.page(page, _layout(page, locale), text: words(l), file: _file);

  static List<int> notebookDocx(Notebook nb, NotebookRepository repo, AppLocalizations l, {Locale? locale}) =>
      NoteDocx.notebook(
        nb,
        (id) {
          final page = repo.page(id);
          return page == null ? null : (page, _layout(page, locale));
        },
        text: words(l),
        file: _file,
      );

  /// Writes [bytes] as "[title].docx" and offers to share, save or keep it.
  static Future<void> share(BuildContext context, String title, List<int> Function() bytes) async {
    final l = AppLocalizations.of(context);
    final name = '${sanitizeFileName(title.trim().isEmpty ? l.untitledPage : title.trim())}.docx';
    final file = await runWithProgress<File>(context, () async {
      final out = File(p.join(AppPaths.instance.work.path, name));
      await writeFileAtomic(out, bytes());
      return out;
    });
    if (file == null || !context.mounted) return;
    await showFileResultSheet(context, file, onSaveToLibrary: true);
  }
}
