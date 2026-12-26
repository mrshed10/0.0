import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../storage/app_paths.dart';
import '../utils/safe_io.dart';

/// One Tesseract language model.
class OcrPack {
  const OcrPack(this.code, this.sha256, this.bytes);

  /// Tesseract language code (also the file name).
  final String code;

  /// Expected SHA-256 of the pinned file.
  final String sha256;
  final int bytes;

  /// Most a download may bring: each pack's size is known exactly, so a
  /// server that sends more is cut off at once instead of after the hash
  /// check, before it can fill the storage.
  int get maxDownloadBytes => bytes + 64 * 1024;

  String get fileName => '$code.traineddata';

  /// Pinned to a fixed commit of the official tessdata_fast repository, so
  /// the bytes never change under us; the hash is checked after download.
  Uri get url => Uri.parse(
    'https://raw.githubusercontent.com/tesseract-ocr/tessdata_fast/'
    '87416418657359cb625c412a48b6e1d6d41c29bd/$fileName',
  );
}

class OcrPackException implements Exception {
  const OcrPackException(this.message, {this.offline = false});
  final String message;

  /// The device could not reach the server (no internet).
  final bool offline;
  @override
  String toString() => message;
}

/// Language data for OCR is not shipped inside the app: each model is
/// downloaded once on first use (the only network access OCR ever makes —
/// no image or text is sent anywhere), verified, and then kept on the device
/// so recognition works offline from then on. A file can also be imported by
/// hand for devices that never go online.
class OcrPacks {
  OcrPacks._();
  static final instance = OcrPacks._();

  static const all = [
    OcrPack('ara', 'e3206d3dc87fd50c24a0fb9f01838615911d25168f4e64415244b67d2bb3e729', 1432056),
    OcrPack('eng', '7d4322bd2a7749724879683fc3912cb542f19906c83bcc1a52132556427170b2', 4113088),
  ];

  static OcrPack byCode(String code) => all.firstWhere((p) => p.code == code);

  /// The folder Tesseract is pointed at (it reads `<root>/tessdata/*.traineddata`).
  String get root => p.join(AppPaths.instance.support.path, 'ocr');
  Directory get _dir => Directory(p.join(root, 'tessdata'));
  File file(OcrPack pack) => File(p.join(_dir.path, pack.fileName));

  bool isInstalled(OcrPack pack) {
    final f = file(pack);
    return f.existsSync() && f.lengthSync() > 100 * 1024;
  }

  /// Packs a language selection (e.g. `ara+eng`) needs that are not on the device.
  List<OcrPack> missing(String langCodes) =>
      [for (final c in langCodes.split('+')) byCode(c)].where((pk) => !isInstalled(pk)).toList();

  int installedBytes() => [
    for (final pk in all)
      if (isInstalled(pk)) file(pk).lengthSync(),
  ].fold(0, (a, b) => a + b);

  HttpClient? _client;

  /// Tests point downloads at a local server.
  @visibleForTesting
  static Uri Function(OcrPack pack)? urlOverride;

  /// Downloads [pack], reporting `(received, total)`. Throws
  /// [OcrPackException] on network errors or a hash mismatch.
  Future<void> download(OcrPack pack, {void Function(int received, int total)? onProgress}) async {
    await _dir.create(recursive: true);
    final part = File('${file(pack).path}.part');
    final client = _client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.getUrl(urlOverride?.call(pack) ?? pack.url);
      final res = await req.close();
      if (res.statusCode != 200) throw OcrPackException('HTTP ${res.statusCode}');
      if (res.contentLength > pack.maxDownloadBytes) throw const OcrPackException('too large');
      final total = res.contentLength > 0 ? res.contentLength : pack.bytes;
      final sink = part.openWrite();
      final digest = _DigestSink();
      final hasher = sha256.startChunkedConversion(digest);
      var received = 0;
      try {
        await for (final chunk in res) {
          received += chunk.length;
          if (received > pack.maxDownloadBytes) throw const OcrPackException('too large');
          sink.add(chunk);
          hasher.add(chunk);
          onProgress?.call(received, total);
        }
      } finally {
        await sink.close();
        hasher.close();
      }
      if (digest.value.toString() != pack.sha256) {
        throw const OcrPackException('checksum mismatch');
      }
      await part.rename(file(pack).path);
    } on SocketException catch (e) {
      throw OcrPackException(e.message, offline: true);
    } on HandshakeException catch (e) {
      throw OcrPackException(e.message, offline: true);
    } on HttpException catch (e) {
      throw OcrPackException(e.message, offline: true);
    } on TimeoutException {
      throw const OcrPackException('timeout', offline: true);
    } finally {
      client.close(force: true);
      _client = null;
      if (part.existsSync()) await part.delete();
    }
  }

  /// Aborts a running download.
  void cancel() => _client?.close(force: true);

  /// Installs a `.traineddata` file the user picked (offline route). The
  /// language is taken from the file name (`ara…` / `eng…`). Returns the pack.
  Future<OcrPack> import(String path) async {
    final name = p.basename(path).toLowerCase();
    final pack = all.where((pk) => name.startsWith(pk.code) && name.endsWith('.traineddata')).firstOrNull;
    if (pack == null) throw const OcrPackException('name');
    final src = File(path);
    if (src.lengthSync() < 100 * 1024) throw const OcrPackException('size');
    await _dir.create(recursive: true);
    await copyFileAtomic(src, file(pack).path);
    return pack;
  }

  Future<void> delete(OcrPack pack) async {
    final f = file(pack);
    if (f.existsSync()) await f.delete();
  }
}

class _DigestSink implements Sink<Digest> {
  late Digest value;
  @override
  void add(Digest data) => value = data;
  @override
  void close() {}
}
