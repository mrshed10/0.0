import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../notebook/notebooks_screen.dart';
import '../../core/pdf/pdf_page_service.dart';
import '../../core/storage/hive_store.dart';
import '../../core/storage/library_repository.dart';
import '../../core/utils/format.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import '../../shared/file_actions.dart';
import '../editor/blank_canvas_sheet.dart';
import '../editor/editor_screen.dart';
import '../document/documents_screen.dart';
import '../sheet/sheets_screen.dart';
import '../slides/decks_screen.dart';
import '../forms/form_fill_screen.dart';
import '../office/edit_text.dart';
import '../office/office_import_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  bool _searching = false;

  Future<void> _openPdf() async {
    final l = AppLocalizations.of(context);
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'docx', 'xlsx', 'pptx', 'doc', 'xls', 'ppt'],
    );
    if (files.isEmpty || !mounted) return;
    final repo = context.read<LibraryRepository>();
    LibraryItem? last;
    var legacy = false;
    for (final f in files) {
      if (f.path == null) continue;
      if (FileKind.of(f.path!) == null) {
        legacy = legacy || FileKind.isLegacyOffice(f.path!);
        continue;
      }
      last = await repo.add(f.path!, displayName: f.name);
    }
    if (!mounted) return;
    if (legacy) {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          icon: const Icon(Icons.info_outline),
          content: Text(l.officeLegacy),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: Text(l.actionOk))],
        ),
      );
    }
    if (last != null && mounted && files.length == 1) await openLibraryItem(context, last);
  }

  /// Blank canvas mode: a new PDF of empty pages, opened in the editor.
  Future<void> _newCanvas() async {
    final l = AppLocalizations.of(context);
    final spec = await showBlankCanvasSheet(context);
    if (spec == null || !mounted) return;
    final repo = context.read<LibraryRepository>();
    final bytes = PdfPageService.blankDocument(List.filled(spec.pages, spec.size), background: spec.background);
    final stamp = DateTime.now().toIso8601String().substring(0, 16).replaceAll(':', '-').replaceAll('T', ' ');
    final item = await repo.addBytes(bytes, '${l.canvasFileName} $stamp.pdf');
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => EditorScreen(item: item)));
  }

  PopupMenuItem<String> _createItem(String value, IconData icon, String label) => PopupMenuItem(
    key: ValueKey('create-$value'),
    value: value,
    child: ListTile(leading: Icon(icon), title: Text(label), contentPadding: EdgeInsets.zero),
  );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final repo = context.watch<LibraryRepository>();
    final items = repo.libraryItems;
    final counts = repo.kindCounts;

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                autofocus: true,
                decoration: InputDecoration(hintText: l.searchFiles, border: InputBorder.none),
                onChanged: repo.setQuery,
              )
            // Shrinks rather than cuts the name when the actions leave
            // little room (small phones, large text).
            : FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(l.appTitle)),
        actions: [
          // One menu for everything the app creates keeps the title readable
          // on phones.
          PopupMenuButton<String>(
            key: const ValueKey('library-create'),
            tooltip: l.libraryCreate,
            icon: const Icon(Icons.add_box_outlined),
            onSelected: (v) {
              final Widget? screen = switch (v) {
                'document' => const DocumentsScreen(),
                'sheets' => const SheetsScreen(),
                'decks' => const DecksScreen(),
                'notebook' => const NotebooksScreen(),
                _ => null,
              };
              if (screen == null) {
                _newCanvas();
              } else {
                Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
              }
            },
            itemBuilder: (_) => [
              _createItem('document', Icons.edit_document, l.toolCreateDocument),
              _createItem('sheets', Icons.table_chart_outlined, l.toolSpreadsheets),
              _createItem('decks', Icons.slideshow_outlined, l.toolPresentations),
              _createItem('notebook', Icons.menu_book_outlined, l.toolNotebooks),
              _createItem('canvas', Icons.design_services_outlined, l.blankCanvas),
            ],
          ),
          IconButton(
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () {
              setState(() => _searching = !_searching);
              if (!_searching) repo.setQuery('');
            },
          ),
          PopupMenuButton<LibrarySort>(
            icon: const Icon(Icons.sort),
            initialValue: repo.sort,
            onSelected: repo.setSort,
            itemBuilder: (_) => [
              PopupMenuItem(value: LibrarySort.recent, child: Text(l.sortRecent)),
              PopupMenuItem(value: LibrarySort.name, child: Text(l.sortName)),
            ],
          ),
        ],
      ),
      floatingActionButton: counts.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _openPdf,
              icon: const Icon(Icons.file_open_outlined),
              label: Text(l.openFile),
            ),
      body: counts.isEmpty
          ? _EmptyLibrary(onOpen: _openPdf, onCanvas: _newCanvas)
          : CustomScrollView(
              slivers: [
                const SliverToBoxAdapter(child: _FormatsBanner()),
                SliverToBoxAdapter(child: _KindFilter(counts: counts)),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                  sliver: SliverGrid.builder(
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 190,
                      childAspectRatio: 0.6,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                    ),
                    itemCount: items.length,
                    itemBuilder: (_, i) => _LibraryCard(item: items[i]),
                  ),
                ),
              ],
            ),
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary({required this.onOpen, required this.onCanvas});
  final VoidCallback onOpen;
  final VoidCallback onCanvas;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    // Scrollable so it never overflows on short landscape phones or with a
    // large system text size.
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_stories_outlined, size: 96, color: t.colorScheme.primary.withValues(alpha: 0.6)),
            const SizedBox(height: 16),
            Text(l.libraryEmptyTitle, style: t.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(l.libraryEmptyBody, textAlign: TextAlign.center, style: t.textTheme.bodyMedium),
            const SizedBox(height: 24),
            FilledButton.icon(onPressed: onOpen, icon: const Icon(Icons.file_open_outlined), label: Text(l.openFile)),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onCanvas,
              icon: const Icon(Icons.design_services_outlined),
              label: Text(l.blankCanvas),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens a library file: PDFs in the reader, Office files in the Office
/// screen (preview, edit text, open in the studio).
Future<void> openLibraryItem(BuildContext context, LibraryItem item) async {
  if (item.isPdf) return FileActions.openInViewer(context, item);
  await context.read<LibraryRepository>().touch(item);
  if (!context.mounted) return;
  // Excel files open in the spreadsheet editor.
  if (item.kind == FileKind.xlsx) return SheetsScreen.openXlsx(context, item.path, item.name);
  // PowerPoint files open in the presentation editor.
  if (item.kind == FileKind.pptx) return DecksScreen.openPptx(context, item.path, item.name);
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => OfficeImportScreen(initialPath: item.path)));
}

IconData kindIcon(FileKind k) => switch (k) {
  FileKind.pdf => Icons.picture_as_pdf_outlined,
  FileKind.docx => Icons.description_outlined,
  FileKind.xlsx => Icons.table_chart_outlined,
  FileKind.pptx => Icons.slideshow_outlined,
};

Color kindColor(FileKind k) => switch (k) {
  FileKind.pdf => const Color(0xFFD32F2F),
  FileKind.docx => const Color(0xFF1565C0),
  FileKind.xlsx => const Color(0xFF2E7D32),
  FileKind.pptx => const Color(0xFFE65100),
};

/// Explains what can be opened and edited; can be hidden.
class _FormatsBanner extends StatefulWidget {
  const _FormatsBanner();

  @override
  State<_FormatsBanner> createState() => _FormatsBannerState();
}

class _FormatsBannerState extends State<_FormatsBanner> {
  bool _hidden = HiveStore.settings.get('formatsBannerHidden', defaultValue: false) as bool;

  @override
  Widget build(BuildContext context) {
    if (_hidden) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      color: t.colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 4, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline, color: t.colorScheme.onSecondaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.formatsTitle, style: t.textTheme.titleSmall),
                  const SizedBox(height: 4),
                  Text(l.formatsBody, style: t.textTheme.bodySmall),
                ],
              ),
            ),
            IconButton(
              tooltip: l.actionClose,
              icon: const Icon(Icons.close, size: 20),
              onPressed: () {
                HiveStore.settings.put('formatsBannerHidden', true);
                setState(() => _hidden = true);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _KindFilter extends StatelessWidget {
  const _KindFilter({required this.counts});
  final Map<FileKind, int> counts;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final repo = context.watch<LibraryRepository>();
    final total = counts.values.fold(0, (a, b) => a + b);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: [
          ChoiceChip(
            label: Text('${l.filterAll} ($total)'),
            selected: repo.kindFilter == null,
            onSelected: (_) => repo.setKindFilter(null),
          ),
          for (final k in FileKind.values)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 8),
              child: ChoiceChip(
                avatar: Icon(kindIcon(k), size: 18, color: kindColor(k)),
                label: Text('${k.name.toUpperCase()} (${counts[k] ?? 0})'),
                selected: repo.kindFilter == k,
                onSelected: (_) => repo.setKindFilter(repo.kindFilter == k ? null : k),
              ),
            ),
        ],
      ),
    );
  }
}

enum _Action { open, editText, edit, form, cover, resetCover, share, print, save, rename, remove, delete }

class _LibraryCard extends StatelessWidget {
  const _LibraryCard({required this.item});
  final LibraryItem item;

  Future<void> _onAction(BuildContext context, _Action a) async {
    final l = AppLocalizations.of(context);
    final repo = context.read<LibraryRepository>();
    switch (a) {
      case _Action.open:
        await openLibraryItem(context, item);
      case _Action.editText:
        await editTextDirectly(context, item);
      case _Action.edit:
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => EditorScreen(item: item)));
      case _Action.form:
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => FormFillScreen(item: item)));
      case _Action.cover:
        final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1200, imageQuality: 90);
        if (x != null) {
          await repo.setCustomCover(item, x.path);
          if (context.mounted) showSnack(context, l.coverUpdated);
        }
      case _Action.resetCover:
        await repo.resetCover(item);
      case _Action.share:
        await FileActions.share([item.path]);
      case _Action.print:
        await FileActions.printPdf(context, item.path);
      case _Action.save:
        await FileActions.saveToDevice(context, item.path);
      case _Action.rename:
        final name = await showTextInputDialog(
          context,
          title: l.actionRename,
          initial: p.basenameWithoutExtension(item.name),
        );
        if (name != null && name.trim().isNotEmpty) await repo.rename(item, sanitizeFileName(name));
      case _Action.remove:
        await repo.remove(item);
      case _Action.delete:
        if (await confirmDialog(
          context,
          title: l.confirmDeleteTitle,
          body: l.confirmDeleteBody,
          confirmLabel: l.actionDelete,
        )) {
          await repo.remove(item, deleteFile: true);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final cover = item.coverPath;
    return Card(
      child: InkWell(
        onTap: () => _onAction(context, _Action.open),
        onLongPress: () => _onAction(context, item.isPdf ? _Action.edit : _Action.editText),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Container(
                color: t.colorScheme.surfaceContainerHighest,
                child: cover != null && File(cover).existsSync()
                    ? Image.file(File(cover), fit: BoxFit.cover, alignment: Alignment.topCenter, cacheWidth: 400)
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            item.encrypted ? Icons.lock_outline : kindIcon(item.kind),
                            size: 48,
                            color: item.isPdf ? t.colorScheme.primary : kindColor(item.kind),
                          ),
                          if (!item.isPdf) ...[
                            const SizedBox(height: 6),
                            Text(
                              item.kind.name.toUpperCase(),
                              style: t.textTheme.labelLarge?.copyWith(color: kindColor(item.kind)),
                            ),
                          ],
                        ],
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(10, 6, 0, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.textTheme.bodyMedium),
                        Text(
                          [
                            if (item.pageCount != null) l.pages(item.pageCount!),
                            formatBytes(item.sizeBytes),
                          ].join(' • '),
                          style: t.textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<_Action>(
                    onSelected: (a) => _onAction(context, a),
                    itemBuilder: (_) => [
                      _menu(_Action.open, Icons.visibility_outlined, l.actionOpen),
                      _menu(_Action.editText, Icons.text_fields, l.editTextDirectly),
                      if (item.isPdf) ...[
                        _menu(_Action.edit, Icons.edit_note, l.actionEdit),
                        _menu(_Action.form, Icons.list_alt, l.actionFillForm),
                        const PopupMenuDivider(),
                        _menu(_Action.cover, Icons.image_outlined, l.actionChangeCover),
                        if (item.customCover) _menu(_Action.resetCover, Icons.restore, l.actionResetCover),
                      ],
                      const PopupMenuDivider(),
                      _menu(_Action.share, Icons.share_outlined, l.actionShare),
                      if (item.isPdf) _menu(_Action.print, Icons.print_outlined, l.actionPrint),
                      _menu(_Action.save, Icons.download_outlined, l.actionSaveToDevice),
                      _menu(_Action.rename, Icons.drive_file_rename_outline, l.actionRename),
                      const PopupMenuDivider(),
                      _menu(_Action.remove, Icons.playlist_remove, l.actionRemove),
                      _menu(_Action.delete, Icons.delete_outline, l.actionDeleteFile),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<_Action> _menu(_Action a, IconData icon, String label) => PopupMenuItem(
    value: a,
    child: Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 12),
        Expanded(child: Text(label)),
      ],
    ),
  );
}
