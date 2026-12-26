import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../app/settings_controller.dart';
import '../../core/document/doc_model.dart';
import '../../core/document/doc_repository.dart';
import '../../core/office/ooxml.dart';
import '../../core/office/office_text.dart';
import '../../core/storage/app_paths.dart';
import '../../core/storage/library_repository.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import '../../shared/pdf_access.dart';
import '../document/doc_editor_screen.dart';
import '../../shared/error_text.dart';

const _uuid = Uuid();

/// Saves an embedded picture into the app's asset folder.
Future<String> saveOfficeImage(String name, Uint8List bytes) async {
  final f = File(p.join(AppPaths.instance.assets.path, '${_uuid.v4()}${p.extension(name).toLowerCase()}'));
  await f.writeAsBytes(bytes);
  return f.path;
}

OfficeText officeTextFor(BuildContext context) => OfficeText(
  newId: () => _uuid.v4(),
  saveImage: saveOfficeImage,
  fontId: context.read<SettingsController>().defaultFontId,
);

/// Opens [content] as a new A4 document in the document editor, where it can
/// be edited and saved / exported (PDF, DOCX, TXT, HTML, XLSX, PPTX).
Future<void> openTextInEditor(BuildContext context, String title, OfficeTextContent content) async {
  final repo = context.read<DocRepository>();
  final doc = RichDoc(
    id: repo.newId(),
    title: title,
    updated: DateTime.now(),
    setup: PageSetup(
      rtl: content.rtl,
      fontId: context.read<SettingsController>().defaultFontId,
      fontSize: content.fontSize,
      landscape: content.landscape,
    ),
    blocks: content.blocks.isEmpty ? [DocBlock(id: repo.newId())] : content.blocks,
    notes: Map.of(content.notes),
  );
  await repo.save(doc);
  if (!context.mounted) return;
  await Navigator.push(context, MaterialPageRoute(builder: (_) => DocEditorScreen(docId: doc.id)));
}

/// "Edit text directly" for any library file (PDF, DOCX, XLSX, PPTX).
Future<void> editTextDirectly(BuildContext context, LibraryItem item) async {
  final l = AppLocalizations.of(context);
  String? password;
  if (item.isPdf) {
    final input = await PdfAccess.resolve(context, item.path);
    if (input == null || !context.mounted) return;
    password = input.password;
  }
  final reader = officeTextFor(context);
  Object? failure;
  final content = await runWithProgress<OfficeTextContent?>(context, () async {
    try {
      return await reader.fromBytes(
        item.kind,
        item.isPdf ? Uint8List(0) : await OoxmlPackage.readFile(item.path),
        pdfPath: item.path,
        password: password,
      );
    } catch (e) {
      failure = e;
      return null;
    }
  }, message: l.officeReading);
  if (!context.mounted) return;
  if (content == null) {
    showSnack(
      context,
      failure is OfficeFormatException
          ? ((failure as OfficeFormatException).tooLarge ? l.officeTooLarge : l.officeInvalid)
          : friendlyErrorKind(failure!) == ErrorKind.other
          ? l.officeError('$failure')
          : friendlyErrorMessage(l, failure!),
    );
    return;
  }
  if (content.blocks.every((b) => b.type.isText && b.plainText.trim().isEmpty)) {
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.document_scanner_outlined),
        title: Text(l.exportTextEmpty),
        content: Text(l.exportTextEmptyHint),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: Text(l.actionOk))],
      ),
    );
    return;
  }
  await context.read<LibraryRepository>().touch(item);
  if (!context.mounted) return;
  await openTextInEditor(context, p.basenameWithoutExtension(item.name), content);
}
