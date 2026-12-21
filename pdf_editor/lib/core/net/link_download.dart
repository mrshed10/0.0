import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

/// A file fetched from a link the user typed.
class LinkFile {
  const LinkFile(this.bytes, this.fileName, this.contentType);
  final Uint8List bytes;
  final String fileName;
  final String? contentType;
}

class LinkDownloadException implements Exception {
  const LinkDownloadException(this.reason);

  /// 'invalid', 'status:<code>', 'tooLarge', 'network'.
  final String reason;

  @override
  String toString() => 'LinkDownloadException($reason)';
}

/// Downloads a single file from an https link that the user entered
/// (template import). Nothing is sent except the request itself: no
/// account, no cookies, no analytics.
class LinkDownload {
  static const maxBytes = 40 * 1024 * 1024;

  /// The link as an https URI, or null. Adds https:// when missing.
  static Uri? parse(String text) {
    var t = text.trim();
    if (t.isEmpty || t.contains(' ')) return null;
    if (!t.contains('://')) t = 'https://$t';
    final u = Uri.tryParse(t);
    if (u == null || u.scheme != 'https' || u.host.isEmpty || !u.host.contains('.')) return null;
    return u;
  }

  /// Name from Content-Disposition, else the last path segment.
  static String fileNameOf(Uri uri, String? disposition) {
    if (disposition != null) {
      final m = RegExp(r'''filename\*?=(?:UTF-8'')?"?([^";]+)"?''', caseSensitive: false).firstMatch(disposition);
      if (m != null) {
        final n = Uri.decodeComponent(m.group(1)!.trim());
        if (n.isNotEmpty) return n.split(RegExp(r'[\\/]')).last;
      }
    }
    final seg = uri.pathSegments.where((s) => s.isNotEmpty);
    return seg.isEmpty ? 'download' : seg.last;
  }

  static Future<LinkFile> fetch(Uri uri, {int limit = maxBytes}) async {
    if (uri.scheme != 'https') throw const LinkDownloadException('invalid');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20)
      ..userAgent = 'ArabicPdfEditor';
    try {
      final req = await client.getUrl(uri);
      req.followRedirects = true;
      req.maxRedirects = 5;
      final res = await req.close().timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) throw LinkDownloadException('status:${res.statusCode}');
      if (res.contentLength > limit) throw const LinkDownloadException('tooLarge');
      final out = BytesBuilder(copy: false);
      await for (final chunk in res.timeout(const Duration(seconds: 30))) {
        out.add(chunk);
        if (out.length > limit) throw const LinkDownloadException('tooLarge');
      }
      final last = res.redirects.isEmpty ? uri : res.redirects.last.location;
      return LinkFile(
        out.takeBytes(),
        fileNameOf(uri.resolveUri(last), res.headers.value('content-disposition')),
        res.headers.contentType?.mimeType,
      );
    } on LinkDownloadException {
      rethrow;
    } on SocketException {
      throw const LinkDownloadException('network');
    } on TimeoutException {
      throw const LinkDownloadException('network');
    } on HttpException {
      throw const LinkDownloadException('network');
    } on HandshakeException {
      throw const LinkDownloadException('network');
    } finally {
      client.close(force: true);
    }
  }
}
