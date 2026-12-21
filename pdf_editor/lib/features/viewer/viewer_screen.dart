import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:provider/provider.dart';

import '../../core/storage/library_repository.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/file_actions.dart';
import '../../shared/pdf_access.dart';
import '../editor/editor_screen.dart';
import '../forms/form_fill_screen.dart';
import '../office/edit_text.dart';
import '../tools/pages/organize_pages_screen.dart';

/// Smooth, zoomable viewer for large PDFs (PDFium rendering with tiling and
/// progressive page loading).
class ViewerScreen extends StatefulWidget {
  const ViewerScreen({super.key, required this.item});
  final LibraryItem item;

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen> {
  final _controller = PdfViewerController();
  int? _page;
  int _count = 0;
  Key _viewerKey = UniqueKey();

  void _reload() => setState(() => _viewerKey = UniqueKey());

  Future<void> _push(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final item = widget.item;
    return Scaffold(
      appBar: AppBar(
        title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: l.editTextDirectly,
            icon: const Icon(Icons.text_fields),
            onPressed: () => editTextDirectly(context, item),
          ),
          IconButton(
            tooltip: l.actionEdit,
            icon: const Icon(Icons.edit_note),
            onPressed: () => _push(EditorScreen(item: item)),
          ),
          IconButton(
            tooltip: l.actionShare,
            icon: const Icon(Icons.share_outlined),
            onPressed: () => FileActions.share([item.path]),
          ),
          IconButton(
            tooltip: l.actionPrint,
            icon: const Icon(Icons.print_outlined),
            onPressed: () => FileActions.printPdf(context, item.path),
          ),
          PopupMenuButton<int>(
            onSelected: (v) async {
              switch (v) {
                case 0:
                  await _push(FormFillScreen(item: item));
                case 1:
                  await _push(OrganizePagesScreen(initialPath: item.path));
                case 2:
                  await FileActions.saveToDevice(context, item.path);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 0, child: Text(l.actionFillForm)),
              PopupMenuItem(value: 1, child: Text(l.toolOrganize)),
              PopupMenuItem(value: 2, child: Text(l.actionSaveToDevice)),
            ],
          ),
        ],
      ),
      body: Stack(
        children: [
          PdfViewer.file(
            item.path,
            key: _viewerKey,
            controller: _controller,
            passwordProvider: PdfAccess.provider(context, item.path),
            params: PdfViewerParams(
              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              onViewerReady: (doc, controller) {
                setState(() {
                  _count = doc.pages.length;
                  _page = controller.pageNumber ?? 1;
                });
                final repo = context.read<LibraryRepository>();
                if (item.coverPath == null || item.pageCount != doc.pages.length) {
                  repo.refreshCover(item, password: PdfAccess.knownPassword(item.path));
                }
              },
              onPageChanged: (n) => setState(() => _page = n),
            ),
          ),
          if (_count > 0 && _page != null)
            PositionedDirectional(
              bottom: 16,
              end: 16,
              child: Material(
                color: Theme.of(context).colorScheme.inverseSurface.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(20),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Text(
                    l.pageOf(_page!, _count),
                    style: TextStyle(color: Theme.of(context).colorScheme.onInverseSurface),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
