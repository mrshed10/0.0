import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../storage/app_paths.dart';
import '../storage/hive_store.dart';
import 'app_font.dart';
import 'font_name_reader.dart';
import '../utils/safe_io.dart';

class FontImportException implements Exception {
  FontImportException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Manages bundled fonts and fonts the user imports (from a file or a link).
///
/// Every font is a real file on disk so that both PDF engines can embed it,
/// and is also registered with Flutter so the editor previews it live.
class FontManager extends ChangeNotifier {
  FontManager._();
  static final instance = FontManager._();

  static const _builtins = [
    ('amiri', 'Amiri — أميري', 'Amiri', 'Amiri-Regular.ttf', 'Amiri-Bold.ttf'),
    ('naskh', 'Noto Naskh — نسخ', 'NotoNaskhArabic', 'NotoNaskhArabic-Regular.ttf', 'NotoNaskhArabic-Bold.ttf'),
    ('sans_ar', 'Noto Sans Arabic — كوفي حديث', 'NotoSansArabic', 'NotoSansArabic-Regular.ttf', null),
    ('cairo', 'Cairo — القاهرة', 'Cairo', 'Cairo-Regular.ttf', 'Cairo-Bold.ttf'),
    ('tajawal', 'Tajawal — تجوال', 'Tajawal', 'Tajawal-Regular.ttf', 'Tajawal-Bold.ttf'),
  ];

  static const defaultFontId = 'naskh';

  final List<AppFont> _builtinFonts = [];
  final List<AppFont> _userFonts = [];

  List<AppFont> get builtinFonts => List.unmodifiable(_builtinFonts);
  List<AppFont> get userFonts => List.unmodifiable(_userFonts);
  List<AppFont> get all => [..._builtinFonts, ..._userFonts];

  AppFont byId(String? id) =>
      all.firstWhere((f) => f.id == id, orElse: () => _builtinFonts.firstWhere((f) => f.id == defaultFontId));

  /// Path to embed for [font] with [bold]; the bool tells whether bold still
  /// needs to be synthesized by the engine.
  (String, bool) resolvePath(AppFont font, bool bold) {
    if (bold && font.boldPath != null) return (font.boldPath!, false);
    return (font.path, bold);
  }

  /// Test hook: registers fonts without touching the asset bundle or disk.
  @visibleForTesting
  void debugSetFonts(List<AppFont> builtins) {
    _builtinFonts
      ..clear()
      ..addAll(builtins);
    _userFonts.clear();
  }

  Future<void> init() async {
    _builtinFonts.clear();
    for (final (id, name, family, regular, bold) in _builtins) {
      final regularPath = await _extractAsset(regular);
      final boldPath = bold == null ? null : await _extractAsset(bold);
      _builtinFonts.add(
        AppFont(id: id, displayName: name, family: family, path: regularPath, boldPath: boldPath, builtin: true),
      );
    }
    _userFonts.clear();
    for (final m in HiveStore.fonts.values) {
      final f = AppFont.fromMap(m);
      if (!File(f.path).existsSync()) continue;
      try {
        await _register(f.family, File(f.path).readAsBytesSync());
        _userFonts.add(f);
      } catch (_) {
        // Skip fonts Flutter cannot load.
      }
    }
    notifyListeners();
  }

  Future<String> _extractAsset(String file) async {
    final target = File(p.join(AppPaths.instance.builtinFonts.path, file));
    final data = await rootBundle.load('assets/fonts/$file');
    // Re-extract when the bundled font changed with an app update.
    if (!target.existsSync() || target.lengthSync() != data.lengthInBytes) {
      await target.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), flush: true);
    }
    return target.path;
  }

  Future<void> _register(String family, Uint8List bytes) async {
    final loader = FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }

  /// Imports a font from raw bytes. Throws [FontImportException] if invalid.
  Future<AppFont> importBytes(Uint8List bytes, {required String suggestedName}) async {
    final kind = FontNameReader.kind(bytes);
    if (kind == FontFileKind.invalid) throw FontImportException('invalid');
    final id = const Uuid().v4();
    final ext = kind == FontFileKind.openTypeCff ? '.otf' : '.ttf';
    final file = File(p.join(AppPaths.instance.fonts.path, '$id$ext'));
    await writeFileAtomic(file, bytes);
    final name = FontNameReader.readName(bytes) ?? p.basenameWithoutExtension(suggestedName);
    final font = AppFont(
      id: id,
      displayName: name,
      family: 'user_$id',
      path: file.path,
      isCff: kind == FontFileKind.openTypeCff,
    );
    try {
      await _register(font.family, bytes);
    } catch (_) {
      await file.delete();
      throw FontImportException('invalid');
    }
    await HiveStore.fonts.put(id, font.toMap());
    _userFonts.add(font);
    notifyListeners();
    return font;
  }

  Future<AppFont> importFile(String path) async =>
      importBytes(await File(path).readAsBytes(), suggestedName: p.basename(path));

  /// Downloads a font from a direct https link (max 30 MB).
  Future<AppFont> importFromUrl(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.scheme != 'https') throw FontImportException('invalid');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.getUrl(uri);
      final res = await req.close().timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) throw FontImportException('HTTP ${res.statusCode}');
      final builder = BytesBuilder(copy: false);
      await for (final chunk in res) {
        builder.add(chunk);
        if (builder.length > 30 * 1024 * 1024) throw FontImportException('too large');
      }
      final name = uri.pathSegments.isEmpty ? 'font' : uri.pathSegments.last;
      return await importBytes(builder.takeBytes(), suggestedName: name);
    } on SocketException {
      throw FontImportException('offline');
    } on HandshakeException {
      throw FontImportException('offline');
    } on HttpException {
      throw FontImportException('offline');
    } on TimeoutException {
      throw FontImportException('offline');
    } finally {
      client.close(force: true);
    }
  }

  Future<void> remove(AppFont font) async {
    if (font.builtin) return;
    _userFonts.removeWhere((f) => f.id == font.id);
    await HiveStore.fonts.delete(font.id);
    try {
      await File(font.path).delete();
    } catch (_) {}
    notifyListeners();
  }
}
