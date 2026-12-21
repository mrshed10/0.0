import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/pdf/pdf_page_service.dart';
import '../../core/storage/library_repository.dart';
import '../../core/utils/format.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import '../../shared/file_actions.dart';
import '../editor/blank_canvas_sheet.dart';
import '../editor/editor_screen.dart';
import '../document/documents_screen.dart';
import '../forms/form_fill_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  bool _searching = false;

  Future<void> _openPdf() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    if (files.isEmpty || !mounted) return;
    final repo = context.read<LibraryRepository>();
    LibraryItem? last;
    for (final f in files) {
      if (f.path == null) continue;
      last = await repo.add(f.path!, displayName: f.name);
    }
    if (last != null && mounted && files.length == 1) {
      await FileActions.openInViewer(context, last);
    }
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

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final repo = context.watch<LibraryRepository>();
    final items = repo.items;

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                autofocus: true,
                decoration: InputDecoration(hintText: l.searchFiles, border: InputBorder.none),
                onChanged: repo.setQuery,
              )
            : Text(l.appTitle),
        actions: [
          IconButton(
            tooltip: l.toolCreateDocument,
            icon: const Icon(Icons.edit_document),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DocumentsScreen())),
          ),
          IconButton(tooltip: l.blankCanvas, icon: const Icon(Icons.design_services_outlined), onPressed: _newCanvas),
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
      floatingActionButton: items.isEmpty && repo.query.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _openPdf,
              icon: const Icon(Icons.file_open_outlined),
              label: Text(l.openPdf),
            ),
      body: items.isEmpty
          ? _EmptyLibrary(onOpen: _openPdf, onCanvas: _newCanvas)
          : GridView.builder(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 190,
                childAspectRatio: 0.6,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: items.length,
              itemBuilder: (_, i) => _LibraryCard(item: items[i]),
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
    return Center(
      child: Padding(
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
            FilledButton.icon(onPressed: onOpen, icon: const Icon(Icons.file_open_outlined), label: Text(l.openPdf)),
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

enum _Action { open, edit, form, cover, resetCover, share, print, save, rename, remove, delete }

class _LibraryCard extends StatelessWidget {
  const _LibraryCard({required this.item});
  final LibraryItem item;

  Future<void> _onAction(BuildContext context, _Action a) async {
    final l = AppLocalizations.of(context);
    final repo = context.read<LibraryRepository>();
    switch (a) {
      case _Action.open:
        await FileActions.openInViewer(context, item);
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
          initial: item.name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), ''),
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
        onLongPress: () => _onAction(context, _Action.edit),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Container(
                color: t.colorScheme.surfaceContainerHighest,
                child: cover != null && File(cover).existsSync()
                    ? Image.file(File(cover), fit: BoxFit.cover, alignment: Alignment.topCenter, cacheWidth: 400)
                    : Icon(
                        item.encrypted ? Icons.lock_outline : Icons.picture_as_pdf_outlined,
                        size: 48,
                        color: t.colorScheme.primary,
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
                      _menu(_Action.edit, Icons.edit_note, l.actionEdit),
                      _menu(_Action.form, Icons.list_alt, l.actionFillForm),
                      const PopupMenuDivider(),
                      _menu(_Action.cover, Icons.image_outlined, l.actionChangeCover),
                      if (item.customCover) _menu(_Action.resetCover, Icons.restore, l.actionResetCover),
                      const PopupMenuDivider(),
                      _menu(_Action.share, Icons.share_outlined, l.actionShare),
                      _menu(_Action.print, Icons.print_outlined, l.actionPrint),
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
