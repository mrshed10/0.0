import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/office/ooxml.dart';
import '../../core/slides/deck_repository.dart';
import '../../core/slides/slide_model.dart';
import '../../core/slides/slide_pptx.dart';
import '../../core/storage/library_repository.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import '../../shared/error_text.dart';
import 'deck_editor_screen.dart';
import 'slide_view.dart';

/// Presentations made or opened in the app.
class DecksScreen extends StatelessWidget {
  const DecksScreen({super.key});

  static Future<void> create(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final repo = context.read<DeckRepository>();
    final d = repo.create(title: l.untitledDeck, rtl: Directionality.of(context) == TextDirection.rtl);
    await open(context, d);
  }

  static Future<void> open(BuildContext context, Deck d) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => DeckEditorScreen(deckId: d.id)));

  /// Reads a .pptx file into a new editable presentation and opens it.
  static Future<void> openPptx(BuildContext context, String path, String name) async {
    final l = AppLocalizations.of(context);
    final repo = context.read<DeckRepository>();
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
    Object? failure;
    final deck = await runWithProgress<Deck?>(context, () async {
      try {
        final bytes = await OoxmlPackage.readFile(path);
        final title = name.replaceFirst(RegExp(r'\.pptx$', caseSensitive: false), '');
        final d = await DeckPptx.read(
          bytes,
          id: saved?.id ?? repo.newId(),
          title: title,
          newId: repo.newId,
          saveImage: repo.saveImage,
        );
        d.source = path;
        await repo.save(d);
        return d;
      } catch (e) {
        failure = e;
        return null;
      }
    });
    if (!context.mounted) return;
    if (deck == null) {
      showSnack(
        context,
        failure is OfficeFormatException
            ? ((failure as OfficeFormatException).tooLarge ? l.officeTooLarge : l.officeLegacy)
            : friendlyErrorMessage(l, failure ?? StateError('')),
      );
      return;
    }
    await open(context, deck);
  }

  Future<void> _import(BuildContext context) async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['pptx']);
    if (files.isEmpty || files.first.path == null || !context.mounted) return;
    final item = await context.read<LibraryRepository>().add(files.first.path!, displayName: files.first.name);
    if (context.mounted) await openPptx(context, item.path, item.name);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final repo = context.watch<DeckRepository>();
    final decks = repo.all;
    final date = DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag()).add_Hm();
    return Scaffold(
      appBar: AppBar(
        title: Text(l.toolPresentations),
        actions: [
          IconButton(
            tooltip: l.openPptx,
            icon: const Icon(Icons.file_open_outlined),
            onPressed: () => _import(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('new-deck'),
        onPressed: () => create(context),
        icon: const Icon(Icons.add),
        label: Text(l.newPresentation),
      ),
      body: decks.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.slideshow_outlined,
                      size: 72,
                      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 16),
                    Text(l.decksEmpty, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: () => _import(context),
                      icon: const Icon(Icons.file_open_outlined),
                      label: Text(l.openPptx),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
              itemCount: decks.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final d = decks[i];
                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => open(context, d),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 112,
                            child: DecoratedBox(
                              decoration: BoxDecoration(border: Border.all(color: Colors.black12)),
                              child: d.slides.isEmpty
                                  ? const AspectRatio(aspectRatio: 16 / 9)
                                  : IgnorePointer(
                                      child: SlideThumb(deck: d, slide: d.slides.first),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  d.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                Text(
                                  [date.format(d.updated), l.deckSlides(d.slides.length)].join(' · '),
                                  maxLines: 2,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (v) async {
                              switch (v) {
                                case 'rename':
                                  final t = await showTextInputDialog(context, title: l.actionRename, initial: d.title);
                                  if (t != null && t.trim().isNotEmpty) {
                                    d.title = t.trim();
                                    await repo.save(d);
                                  }
                                case 'duplicate':
                                  await repo.duplicate(d, '${d.title} (2)');
                                case 'delete':
                                  if (await confirmDialog(
                                    context,
                                    title: l.deleteDeckConfirm,
                                    confirmLabel: l.actionDelete,
                                  )) {
                                    await repo.delete(d);
                                  }
                              }
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(value: 'rename', child: Text(l.actionRename)),
                              PopupMenuItem(value: 'duplicate', child: Text(l.duplicate)),
                              PopupMenuItem(value: 'delete', child: Text(l.actionDelete)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
