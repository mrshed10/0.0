import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;
import 'package:uuid/uuid.dart';

import '../document/doc_model.dart';
import '../document/doc_render_service.dart';
import '../office/docx_import.dart';
import '../pdf/pdf_render_service.dart';
import '../storage/app_paths.dart';
import '../utils/safe_io.dart';

/// What a design template is stored as. Word files are laid out once at
/// import and kept as PDF.
enum UserTemplateKind { pdf, image }

/// Source formats accepted by [UserTemplateRepository.import].
enum TemplateSource { pdf, docx, image }

class TemplateImportException implements Exception {
  const TemplateImportException(this.reason);

  /// 'unsupported', 'encrypted', 'empty'.
  final String reason;

  @override
  String toString() => 'TemplateImportException($reason)';
}

/// A design template the user imported. Files live in
/// documents/design-templates (included in backups).
class UserTemplate {
  UserTemplate({
    required this.id,
    required this.name,
    required this.kind,
    required this.file,
    required this.created,
    this.pages = 1,
    this.width = 0,
    this.height = 0,
    this.thumb,
  });

  final String id;
  String name;
  final UserTemplateKind kind;

  /// File name inside the templates folder.
  final String file;
  final DateTime created;
  final int pages;

  /// Image size in pixels (image templates).
  final int width;
  final int height;

  /// Cover file name inside the covers folder.
  String? thumb;

  String get path => p.join(AppPaths.instance.designTemplates.path, file);

  /// The picture to show in the list: the image itself or the PDF cover.
  String? get thumbPath => kind == UserTemplateKind.image
      ? path
      : thumb == null
      ? null
      : p.join(AppPaths.instance.covers.path, thumb!);

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'kind': kind.name,
    'file': file,
    'created': created.millisecondsSinceEpoch,
    'pages': pages,
    'w': width,
    'h': height,
    if (thumb != null) 'thumb': thumb,
  };

  factory UserTemplate.fromMap(Map m) => UserTemplate(
    id: m['id'] as String,
    name: m['name'] as String? ?? '',
    kind: UserTemplateKind.values.asNameMap()[m['kind']] ?? UserTemplateKind.pdf,
    file: m['file'] as String,
    created: DateTime.fromMillisecondsSinceEpoch(m['created'] as int? ?? 0),
    pages: m['pages'] as int? ?? 1,
    width: m['w'] as int? ?? 0,
    height: m['h'] as int? ?? 0,
    thumb: m['thumb'] as String?,
  );
}

/// The user's design templates (index.json + files). Everything is local.
class UserTemplateRepository extends ChangeNotifier {
  UserTemplateRepository() {
    _load();
  }

  static const _uuid = Uuid();
  final List<UserTemplate> _items = [];

  List<UserTemplate> get items => List.unmodifiable(_items);

  Directory get _dir => AppPaths.instance.designTemplates;
  File get _index => File(p.join(_dir.path, 'index.json'));

  void _load() {
    _items.clear();
    try {
      if (!_index.existsSync()) return;
      final list = jsonDecode(_index.readAsStringSync()) as List;
      for (final m in list) {
        final t = UserTemplate.fromMap(m as Map);
        if (File(t.path).existsSync()) _items.add(t);
      }
    } catch (_) {
      // A damaged index only hides the list; files stay on disk.
    }
  }

  /// Reloads from disk (after a restore).
  void reload() {
    _load();
    notifyListeners();
  }

  Future<void> _persist() async {
    await _dir.create(recursive: true);
    final tmp = File('${_index.path}.part');
    await tmp.writeAsString(jsonEncode([for (final t in _items) t.toMap()]), flush: true);
    await tmp.rename(_index.path);
    notifyListeners();
  }

  /// Detects the format from the bytes (and the name as a hint).
  static TemplateSource? detect(Uint8List bytes, String name) {
    if (bytes.length >= 5 && ascii.decode(bytes.sublist(0, 5), allowInvalid: true) == '%PDF-') {
      return TemplateSource.pdf;
    }
    if (bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
      // Zip: accept Word documents only.
      final latin = latin1.decode(bytes.length > 200000 ? bytes.sublist(0, 200000) : bytes);
      if (latin.contains('word/') || name.toLowerCase().endsWith('.docx')) return TemplateSource.docx;
      return null;
    }
    if (img.findFormatForData(bytes) != img.ImageFormat.invalid) return TemplateSource.image;
    return null;
  }

  /// Saves a template from [bytes]. Throws [TemplateImportException].
  Future<UserTemplate> import(Uint8List bytes, String fileName) async {
    final source = detect(bytes, fileName);
    if (source == null) throw const TemplateImportException('unsupported');
    await _dir.create(recursive: true);
    final id = _uuid.v4();
    var name = p.basenameWithoutExtension(fileName).trim();
    if (name.isEmpty) name = 'Template';
    late UserTemplate t;
    switch (source) {
      case TemplateSource.image:
        final decoded = img.decodeImage(bytes);
        if (decoded == null) throw const TemplateImportException('unsupported');
        final im = img.bakeOrientation(decoded);
        // Store as PNG (keeps transparency) unless it is already a JPEG.
        final isJpg = img.findFormatForData(bytes) == img.ImageFormat.jpg;
        final file = '$id.${isJpg ? 'jpg' : 'png'}';
        final upright = (decoded.exif.imageIfd.orientation ?? 1) == 1;
        await writeFileAtomic(File(p.join(_dir.path, file)), isJpg && upright ? bytes : _encode(im, isJpg));
        t = UserTemplate(
          id: id,
          name: name,
          kind: UserTemplateKind.image,
          file: file,
          created: DateTime.now(),
          width: im.width,
          height: im.height,
        );
      case TemplateSource.pdf:
      case TemplateSource.docx:
        final pdf = source == TemplateSource.pdf ? bytes : await _docxToPdf(bytes);
        final pages = _pageCount(pdf);
        final file = '$id.pdf';
        await writeFileAtomic(File(p.join(_dir.path, file)), pdf);
        t = UserTemplate(
          id: id,
          name: name,
          kind: UserTemplateKind.pdf,
          file: file,
          created: DateTime.now(),
          pages: pages,
        );
        try {
          final cover = await PdfRenderService.generateCover(t.path, 'tpl-$id', width: 360);
          if (cover.coverPath != null) t.thumb = p.basename(cover.coverPath!);
        } catch (_) {}
    }
    _items.insert(0, t);
    await _persist();
    return t;
  }

  static Uint8List _encode(img.Image im, bool jpg) =>
      jpg ? img.encodeJpg(im, quality: 92) : img.encodePng(im, level: 6);

  static int _pageCount(Uint8List pdf) {
    sf.PdfDocument? doc;
    try {
      doc = sf.PdfDocument(inputBytes: pdf);
      final n = doc.pages.count;
      if (n == 0) throw const TemplateImportException('empty');
      return n;
    } on TemplateImportException {
      rethrow;
    } catch (e) {
      final msg = '$e'.toLowerCase();
      throw TemplateImportException(msg.contains('password') || msg.contains('encrypt') ? 'encrypted' : 'unsupported');
    } finally {
      doc?.dispose();
    }
  }

  static Future<Uint8List> _docxToPdf(Uint8List bytes) async {
    var n = 0;
    final content = await DocxImporter(
      newId: () => 'tpl-${n++}',
      saveImage: (name, data) async {
        final path = p.join(AppPaths.instance.assets.path, 'tpl-${_uuid.v4()}${p.extension(name)}');
        await File(path).writeAsBytes(data, flush: true);
        return path;
      },
    ).parse(bytes);
    if (content.blocks.isEmpty) throw const TemplateImportException('empty');
    return DocRenderService.render(
      RichDoc(
        id: 'tpl',
        title: 'Template',
        updated: DateTime.now(),
        setup: PageSetup(rtl: content.rtl, fontSize: content.fontSize, landscape: content.landscape),
        blocks: content.blocks,
      ),
    );
  }

  Future<void> rename(UserTemplate t, String name) async {
    t.name = name.trim();
    await _persist();
  }

  Future<void> delete(UserTemplate t) async {
    _items.removeWhere((e) => e.id == t.id);
    for (final f in [t.path, if (t.kind == UserTemplateKind.pdf) t.thumbPath]) {
      if (f == null) continue;
      try {
        await File(f).delete();
      } catch (_) {}
    }
    await _persist();
  }
}
