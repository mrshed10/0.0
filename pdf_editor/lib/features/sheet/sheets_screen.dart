import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/office/ooxml.dart';
import '../../core/sheet/sheet_model.dart';
import '../../core/sheet/sheet_repository.dart';
import '../../core/sheet/sheet_xlsx.dart';
import '../../core/storage/library_repository.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import '../../shared/error_text.dart';
import 'sheet_editor_screen.dart';

/// Spreadsheets made or opened in the app.
class SheetsScreen extends StatelessWidget {
  const SheetsScreen({super.key});

  static Future<void> create(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final repo = context.read<SheetRepository>();
    final b = repo.create(
      title: l.untitledSheet,
      sheetName: l.sheetDefaultName(1),
      rtl: Directionality.of(context) == TextDirection.rtl,
    );
    await open(context, b);
  }

  static Future<void> open(BuildContext context, Workbook b) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => SheetEditorScreen(bookId: b.id)));

  /// Reads an .xlsx file into a new editable workbook and opens it.
  static Future<void> openXlsx(BuildContext context, String path, String name) async {
    final l = AppLocalizations.of(context);
    final repo = context.read<SheetRepository>();
    final saved = repo.bySource(path);
    if (saved != null) {
      final reload = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(saved.title),
          content: Text(l.sheetOpenAgain),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l.sheetReloadFile)),
            FilledButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.sheetContinueEditing)),
          ],
        ),
      );
      if (reload == null || !context.mounted) return;
      if (!reload) return open(context, saved);
    }
    var cut = false;
    Object? failure;
    final book = await runWithProgress<Workbook?>(context, () async {
      try {
        final bytes = await OoxmlPackage.readFile(path);
        final title = name.replaceFirst(RegExp(r'\.xlsx$', caseSensitive: false), '');
        final b = SheetXlsx.read(bytes, id: saved?.id ?? repo.newId(), title: title, truncated: () => cut = true)
          ..source = path;
        await repo.save(b);
        return b;
      } catch (e) {
        failure = e;
        return null;
      }
    });
    if (!context.mounted) return;
    if (book == null) {
      showSnack(
        context,
        failure is OfficeFormatException
            ? ((failure as OfficeFormatException).tooLarge ? l.officeTooLarge : l.officeLegacy)
            : friendlyErrorMessage(l, failure ?? StateError('')),
      );
      return;
    }
    if (cut) showSnack(context, l.officeTruncated(SheetXlsx.maxRows, SheetXlsx.maxCols));
    await open(context, book);
  }

  Future<void> _import(BuildContext context) async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx']);
    if (files.isEmpty || files.first.path == null || !context.mounted) return;
    // Keep a copy in the library, next to the other files.
    final item = await context.read<LibraryRepository>().add(files.first.path!, displayName: files.first.name);
    if (context.mounted) await openXlsx(context, item.path, item.name);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final repo = context.watch<SheetRepository>();
    final books = repo.all;
    final date = DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag()).add_Hm();
    return Scaffold(
      appBar: AppBar(
        title: Text(l.toolSpreadsheets),
        actions: [
          IconButton(
            tooltip: l.openXlsx,
            icon: const Icon(Icons.file_open_outlined),
            onPressed: () => _import(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('new-sheet'),
        onPressed: () => create(context),
        icon: const Icon(Icons.add_chart_outlined),
        label: Text(l.newSpreadsheet),
      ),
      body: books.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.table_chart_outlined,
                      size: 72,
                      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 16),
                    Text(l.sheetsEmpty, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () => _import(context),
                      icon: const Icon(Icons.file_open_outlined),
                      label: Text(l.openXlsx),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
              itemCount: books.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final b = books[i];
                final cells = b.sheets.fold<int>(0, (n, s) => n + s.cells.values.fold<int>(0, (m, r) => m + r.length));
                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    leading: const Icon(Icons.table_chart_outlined, size: 36, color: Color(0xFF2E7D32)),
                    title: Text(b.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      [date.format(b.updated), l.sheetSummary(b.sheets.length, cells)].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => open(context, b),
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) async {
                        switch (v) {
                          case 'rename':
                            final t = await showTextInputDialog(context, title: l.actionRename, initial: b.title);
                            if (t != null && t.trim().isNotEmpty) {
                              b.title = t.trim();
                              await repo.save(b);
                            }
                          case 'duplicate':
                            await repo.duplicate(b, '${b.title} (2)');
                          case 'delete':
                            if (await confirmDialog(
                              context,
                              title: l.deleteSheetConfirm,
                              confirmLabel: l.actionDelete,
                            )) {
                              await repo.delete(b);
                            }
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'rename', child: Text(l.actionRename)),
                        PopupMenuItem(value: 'duplicate', child: Text(l.duplicate)),
                        PopupMenuItem(value: 'delete', child: Text(l.actionDelete)),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
