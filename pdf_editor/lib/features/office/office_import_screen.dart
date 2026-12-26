import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../app/settings_controller.dart';
import '../../core/document/doc_model.dart';
import '../../core/document/doc_repository.dart';
import '../../core/office/docx_import.dart';
import '../../core/office/ooxml.dart';
import '../../core/office/pptx_import.dart';
import '../../core/office/xlsx_import.dart';
import '../../core/storage/library_repository.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import '../document/doc_editor_screen.dart';
import '../editor/studio_project.dart';
import '../sheet/sheets_screen.dart';
import '../slides/decks_screen.dart';
import '../tools/tool_widgets.dart';
import 'edit_text.dart';
import '../../shared/error_text.dart';

/// Office kinds the importer understands (Office Open XML only).
enum OfficeKind { docx, xlsx, pptx }

OfficeKind? officeKindOf(String path) => switch (p.extension(path).toLowerCase()) {
  '.docx' => OfficeKind.docx,
  '.xlsx' => OfficeKind.xlsx,
  '.pptx' => OfficeKind.pptx,
  _ => null,
};

/// The parsed file, ready to preview and open.
sealed class _Parsed {}

class _ParsedDoc extends _Parsed {
  _ParsedDoc(this.content);
  final DocxContent content;
}

class _ParsedSheets extends _Parsed {
  _ParsedSheets(this.sheets, this.truncated);
  final List<SheetData> sheets;
  final bool truncated;
}

class _ParsedSlides extends _Parsed {
  _ParsedSlides(this.deck);
  final SlideDeck deck;
}

/// Opens Word, Excel and PowerPoint files on the device and turns them into
/// editable content: Word → A4 document editor, Excel / PowerPoint → studio.
/// Everything is parsed locally; nothing is uploaded.
class OfficeImportScreen extends StatefulWidget {
  const OfficeImportScreen({super.key, this.initialPath});

  /// Opens this file straight away (from the library).
  final String? initialPath;

  @override
  State<OfficeImportScreen> createState() => _OfficeImportScreenState();
}

class _OfficeImportScreenState extends State<OfficeImportScreen> {
  static const _uuid = Uuid();
  String? _name;
  String? _path;
  _Parsed? _parsed;

  String _newId() => _uuid.v4();

  Future<String> _saveImage(String name, Uint8List bytes) => saveOfficeImage(name, bytes);

  @override
  void initState() {
    super.initState();
    final path = widget.initialPath;
    if (path != null) WidgetsBinding.instance.addPostFrameCallback((_) => _load(path, p.basename(path)));
  }

  Future<void> _pick() async {
    final l = AppLocalizations.of(context);
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['docx', 'xlsx', 'pptx', 'doc', 'xls', 'ppt'],
    );
    if (files.isEmpty || files.first.path == null || !mounted) return;
    if (officeKindOf(files.first.path!) == null) {
      await _error(l.officeLegacy);
      return;
    }
    // Keep a copy in the library, next to the PDFs.
    final item = await context.read<LibraryRepository>().add(files.first.path!, displayName: files.first.name);
    if (mounted) await _load(item.path, item.name);
  }

  Future<void> _load(String path, String name) async {
    final l = AppLocalizations.of(context);
    final kind = officeKindOf(path);
    if (kind == null) {
      await _error(l.officeLegacy);
      return;
    }
    final fontId = context.read<SettingsController>().defaultFontId;
    final accent = Theme.of(context).colorScheme.primary;
    Object? failure;
    final parsed = await runWithProgress<_Parsed?>(context, () async {
      try {
        final bytes = await OoxmlPackage.readFile(path);
        switch (kind) {
          case OfficeKind.docx:
            return _ParsedDoc(await DocxImporter(newId: _newId, saveImage: _saveImage).parse(bytes));
          case OfficeKind.xlsx:
            final x = XlsxImporter();
            final sheets = x.parse(bytes);
            return _ParsedSheets(sheets, x.truncated);
          case OfficeKind.pptx:
            final deck = await PptxImporter(newId: _newId, saveImage: _saveImage, fontId: fontId).parse(bytes);
            return _ParsedSlides(deck);
        }
      } catch (e) {
        failure = e;
        return null;
      }
    }, message: l.officeReading);
    if (!mounted) return;
    if (parsed == null) {
      await _error(
        failure is OfficeFormatException
            ? ((failure as OfficeFormatException).tooLarge ? l.officeTooLarge : l.officeInvalid)
            : friendlyErrorKind(failure!) == ErrorKind.other
            ? l.officeError('$failure')
            : friendlyErrorMessage(l, failure!),
      );
      return;
    }
    setState(() {
      _accent = accent;
      _name = name;
      _path = path;
      _parsed = parsed;
    });
  }

  Color _accent = const Color(0xFF1565C0);

  /// Sheets and slides as editable text in the document editor.
  Future<void> _editText() async {
    final reader = officeTextFor(context);
    final content = switch (_parsed) {
      _ParsedSheets(:final sheets) => reader.fromSheets(sheets),
      _ParsedSlides(:final deck) => reader.fromSlides(deck),
      _ => null,
    };
    if (content != null) await openTextInEditor(context, _title, content);
  }

  Future<void> _error(String message) => showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      icon: const Icon(Icons.error_outline),
      content: Text(message),
      actions: [FilledButton(onPressed: () => Navigator.pop(c), child: Text(AppLocalizations.of(c).actionOk))],
    ),
  );

  String get _title => p.basenameWithoutExtension(_name ?? 'office');

  Future<void> _open() async {
    if (_parsed is _ParsedSheets && _path != null) {
      await SheetsScreen.openXlsx(context, _path!, _name ?? p.basename(_path!));
      return;
    }
    if (_parsed is _ParsedSlides && _path != null) {
      await DecksScreen.openPptx(context, _path!, _name ?? p.basename(_path!));
      return;
    }
    await _openInStudio();
  }

  Future<void> _openInStudio() async {
    final l = AppLocalizations.of(context);
    final fontId = context.read<SettingsController>().defaultFontId;
    switch (_parsed) {
      case _ParsedDoc(:final content):
        final repo = context.read<DocRepository>();
        final doc = RichDoc(
          id: repo.newId(),
          title: _title,
          updated: DateTime.now(),
          setup: PageSetup(rtl: content.rtl, fontId: fontId, fontSize: content.fontSize, landscape: content.landscape),
          blocks: normalizeRunSizes(content.blocks, content.fontSize),
          notes: Map.of(content.notes),
        );
        await repo.save(doc);
        if (!mounted) return;
        await Navigator.push(context, MaterialPageRoute(builder: (_) => DocEditorScreen(docId: doc.id)));
      case _ParsedSheets(:final sheets, :final truncated):
        final layout = SheetLayout(fontId: fontId, accent: _accent, newId: _newId);
        for (final s in sheets) {
          layout.addSheet(s);
        }
        if (truncated) showSnack(context, l.officeTruncated(XlsxImporter.maxRows, XlsxImporter.maxCols));
        await openStudioProject(
          context,
          fileName: '$_title.pdf',
          pages: layout.pages,
          layers: [
            StudioLayer(l.officeLayerGrid, layout.background, locked: true),
            StudioLayer(l.officeLayerContent, layout.content),
          ],
        );
      case _ParsedSlides(:final deck):
        await openStudioProject(
          context,
          fileName: '$_title.pdf',
          pages: deck.pages,
          layers: [StudioLayer(l.officeLayerGrid, deck.background), StudioLayer(l.officeLayerContent, deck.content)],
        );
      case null:
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final parsed = _parsed;
    return ToolPage(
      title: l.toolOfficeImport,
      actionLabel: parsed is _ParsedDoc
          ? l.editTextDirectly
          : switch (parsed) {
              _ParsedSheets() => l.sheetEditSpreadsheet,
              _ParsedSlides() => l.deckEditPresentation,
              _ => l.officeOpenStudio,
            },
      onAction: parsed == null ? null : _open,
      children: [
        Card(
          child: ListTile(
            leading: Icon(switch (parsed) {
              _ParsedDoc() => Icons.description_outlined,
              _ParsedSheets() => Icons.table_chart_outlined,
              _ParsedSlides() => Icons.slideshow_outlined,
              null => Icons.upload_file,
            }, size: 36),
            title: Text(_name ?? l.officePick, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(l.officeFormats),
            trailing: FilledButton.tonal(onPressed: _pick, child: Text(l.officeChoose)),
            onTap: _pick,
          ),
        ),
        if (parsed is _ParsedSheets || parsed is _ParsedSlides) ...[
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: _openInStudio,
            icon: const Icon(Icons.design_services_outlined),
            label: Text(l.officeOpenStudio),
          ),
        ],
        if (parsed != null && parsed is! _ParsedDoc) ...[
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: _editText,
            icon: const Icon(Icons.edit_note),
            label: Text(l.editTextDirectly),
          ),
        ],
        if (parsed != null) ...[SectionTitle(l.officePreview), _Preview(parsed: parsed)],
        const SizedBox(height: 12),
        Text(l.officeLocalNote, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.parsed});
  final _Parsed parsed;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    switch (parsed) {
      case _ParsedDoc(:final content):
        final text = content.blocks.map((b) => b.plainText).where((t) => t.trim().isNotEmpty).take(12).join('\n');
        final images = content.blocks.where((b) => b.type == BlockType.image).length;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l.officeDocSummary(content.blocks.length, images), style: theme.textTheme.labelLarge),
                const Divider(),
                Directionality(
                  textDirection: content.rtl ? TextDirection.rtl : TextDirection.ltr,
                  child: Text(text, maxLines: 12, overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
          ),
        );
      case _ParsedSheets(:final sheets):
        return Column(
          children: [
            for (final s in sheets)
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.grid_on),
                      title: Text(s.name),
                      subtitle: Text(l.officeSheetSummary(s.rows.length, s.colWidths.length)),
                    ),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Directionality(
                        textDirection: s.rtl ? TextDirection.rtl : TextDirection.ltr,
                        child: DataTable(
                          headingRowHeight: 36,
                          dataRowMinHeight: 30,
                          dataRowMaxHeight: 36,
                          columns: [
                            for (var c = 0; c < s.colWidths.length.clamp(1, 8); c++)
                              DataColumn(
                                label: Text(_cell(s, 0, c), style: const TextStyle(fontWeight: FontWeight.bold)),
                              ),
                          ],
                          rows: [
                            for (var r = 1; r < s.rows.length.clamp(1, 8); r++)
                              DataRow(
                                cells: [
                                  for (var c = 0; c < s.colWidths.length.clamp(1, 8); c++)
                                    DataCell(Text(_cell(s, r, c))),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      case _ParsedSlides(:final deck):
        return Card(
          child: ListTile(
            leading: const Icon(Icons.slideshow_outlined),
            title: Text(l.officeSlideSummary(deck.pages.length)),
            subtitle: Text(l.officeSlideNote),
          ),
        );
    }
  }

  static String _cell(SheetData s, int r, int c) {
    if (r >= s.rows.length || c >= s.rows[r].length) return '';
    final t = s.rows[r][c];
    return t.length > 30 ? '${t.substring(0, 30)}…' : t;
  }
}
