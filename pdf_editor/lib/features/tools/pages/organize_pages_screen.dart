import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart' as rx;

import '../../../core/pdf/pdf_page_service.dart';
import '../../../core/pdf/pdf_render_service.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../shared/dialogs.dart';
import '../tool_widgets.dart';

/// Thumbnail grid to rotate, delete and reorder pages (lossless).
class OrganizePagesScreen extends StatefulWidget {
  const OrganizePagesScreen({super.key, this.initialPath});
  final String? initialPath;

  @override
  State<OrganizePagesScreen> createState() => _OrganizePagesScreenState();
}

class _OrganizePagesScreenState extends State<OrganizePagesScreen> {
  SelectedPdf? _pdf;
  rx.PdfDocument? _doc;
  List<PageEdit> _pages = [];
  final Set<int> _selected = {};

  @override
  void initState() {
    super.initState();
    if (widget.initialPath != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final s = await selectPath(context, widget.initialPath!);
        if (s != null) await _load(s);
      });
    }
  }

  Future<void> _pick() async {
    final s = await choosePdf(context);
    if (s != null) await _load(s);
  }

  Future<void> _load(SelectedPdf s) async {
    final doc = await PdfRenderService.open(s.input);
    final old = _doc;
    setState(() {
      _pdf = s;
      _doc = doc;
      _pages = [for (var i = 1; i <= doc.pages.length; i++) PageEdit(i)];
      _selected.clear();
    });
    await old?.dispose();
  }

  @override
  void dispose() {
    _doc?.dispose();
    super.dispose();
  }

  Iterable<int> get _targets => _selected.isEmpty ? List.generate(_pages.length, (i) => i) : _selected;

  void _rotate(int delta) => setState(() {
    for (final i in _targets) {
      _pages[i] = _pages[i].rotated(delta);
    }
  });

  void _delete() {
    final l = AppLocalizations.of(context);
    if (_selected.isEmpty) return;
    if (_selected.length >= _pages.length) {
      showSnack(context, l.cannotDeleteAll);
      return;
    }
    setState(() {
      final keep = [
        for (var i = 0; i < _pages.length; i++)
          if (!_selected.contains(i)) _pages[i],
      ];
      _pages = keep;
      _selected.clear();
    });
  }

  void _move(int from, int to) {
    if (from == to) return;
    setState(() {
      final p = _pages.removeAt(from);
      _pages.insert(to, p);
      _selected.clear();
    });
  }

  Future<void> _save() async {
    final pdf = _pdf!;
    final bytes = await runWithProgress(context, () => PdfPageService.reorganize(pdf.input, _pages));
    if (bytes != null && mounted) await saveToolOutput(context, bytes, '${pdf.baseName} (organized).pdf');
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.toolOrganize),
        actions: [
          if (_doc != null) ...[
            IconButton(tooltip: l.rotateLeft, icon: const Icon(Icons.rotate_left), onPressed: () => _rotate(3)),
            IconButton(tooltip: l.rotateRight, icon: const Icon(Icons.rotate_right), onPressed: () => _rotate(1)),
            IconButton(
              tooltip: l.actionDelete,
              icon: const Icon(Icons.delete_outline),
              onPressed: _selected.isEmpty ? null : _delete,
            ),
            IconButton(
              tooltip: l.selectAll,
              icon: const Icon(Icons.select_all),
              onPressed: () => setState(() {
                if (_selected.length == _pages.length) {
                  _selected.clear();
                } else {
                  _selected.addAll(List.generate(_pages.length, (i) => i));
                }
              }),
            ),
          ],
          IconButton(tooltip: l.actionPickFile, icon: const Icon(Icons.folder_open), onPressed: _pick),
        ],
      ),
      floatingActionButton: _doc == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _save,
              icon: const Icon(Icons.save_outlined),
              label: Text(l.actionSave),
            ),
      body: _doc == null
          ? Center(
              child: FilledButton.icon(
                onPressed: _pick,
                icon: const Icon(Icons.folder_open),
                label: Text(l.actionPickFile),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(l.organizeHint, textAlign: TextAlign.center),
                ),
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 150,
                      childAspectRatio: 0.7,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                    ),
                    itemCount: _pages.length,
                    itemBuilder: (context, i) {
                      final e = _pages[i];
                      final selected = _selected.contains(i);
                      final tile = Column(
                        children: [
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(
                                border: Border.all(color: selected ? cs.primary : Colors.transparent, width: 3),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              padding: const EdgeInsets.all(3),
                              child: RotatedBox(
                                quarterTurns: e.quarterTurns,
                                child: rx.PdfPageView(document: _doc, pageNumber: e.pageNumber, maximumDpi: 72),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text('${i + 1}', style: Theme.of(context).textTheme.labelMedium),
                        ],
                      );
                      return DragTarget<int>(
                        onWillAcceptWithDetails: (d) => d.data != i,
                        onAcceptWithDetails: (d) => _move(d.data, i),
                        builder: (context, candidates, _) => LongPressDraggable<int>(
                          data: i,
                          feedback: SizedBox(width: 100, height: 140, child: Opacity(opacity: 0.8, child: tile)),
                          childWhenDragging: Opacity(opacity: 0.3, child: tile),
                          child: GestureDetector(
                            onTap: () => setState(() => selected ? _selected.remove(i) : _selected.add(i)),
                            child: Container(
                              color: candidates.isNotEmpty ? cs.primaryContainer.withValues(alpha: 0.5) : null,
                              child: tile,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}
