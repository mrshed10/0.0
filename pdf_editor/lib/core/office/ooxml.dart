import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

/// Thrown for files that are not readable Office Open XML packages
/// (legacy .doc/.xls/.ppt, encrypted or damaged files).
class OfficeFormatException implements Exception {
  const OfficeFormatException(this.message);
  final String message;

  /// Refused by the size limits (see [OoxmlPackage]), not damaged.
  bool get tooLarge => const {'file too large', 'part too large', 'too many parts'}.contains(message);

  @override
  String toString() => message;
}

const relNs = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

/// Prefix-independent element / attribute access (matches local names).
extension OoxmlElement on XmlElement {
  XmlElement? el(String local) => getElement(local, namespaceUri: '*');
  Iterable<XmlElement> els(String local) => findElements(local, namespaceUri: '*');
  Iterable<XmlElement> all(String local) => findAllElements(local, namespaceUri: '*');

  /// Attribute by local name, qualified (`w:val`) or not (`r`).
  String? at(String local) => getAttribute(local) ?? getAttribute(local, namespaceUri: '*');

  /// The relationship id (`r:id`), not to be confused with a plain `id`.
  String? get rid => getAttribute('id', namespaceUri: relNs);

  /// `w:val` style attribute of a child element.
  String? val(String child) => el(child)?.at('val');

  /// OOXML on/off properties (`<w:b/>`, `<w:b w:val="0"/>`, `b="1"`).
  bool flag(String child) {
    final e = el(child);
    if (e == null) return false;
    final v = e.at('val');
    return v == null || !(v == '0' || v == 'false' || v == 'off' || v == 'none');
  }
}

/// A zipped Office package.
///
/// Office files come from anywhere ("Open with", mail, downloads), so a
/// small file that unpacks to gigabytes (a zip bomb) must fail cleanly
/// instead of running the device out of memory. The zip reader never
/// inflates an entry past the size its directory declares, so checking the
/// declared sizes before reading anything bounds what can be unpacked.
class OoxmlPackage {
  OoxmlPackage._(this._zip);

  /// Largest Office file accepted.
  static const maxFileBytes = 100 * 1024 * 1024;

  /// Largest single part once unpacked.
  static const maxEntryBytes = 200 * 1024 * 1024;

  /// All parts together once unpacked.
  static const maxTotalBytes = 500 * 1024 * 1024;

  /// Most parts in one package (real files have tens to a few thousand).
  static const maxEntries = 10000;

  /// Reads an Office file, refusing one larger than [maxFileBytes] before
  /// loading it.
  static Future<Uint8List> readFile(String path) async {
    final f = File(path);
    if (await f.length() > maxFileBytes) throw const OfficeFormatException('file too large');
    return f.readAsBytes();
  }

  factory OoxmlPackage.decode(Uint8List bytes) {
    if (bytes.length > maxFileBytes) throw const OfficeFormatException('file too large');
    // Zip local header "PK\x03\x04"; OLE2 (legacy binary Office) starts D0 CF.
    if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4B) {
      throw const OfficeFormatException('not an Office Open XML file');
    }
    final Archive zip;
    try {
      zip = ZipDecoder().decodeBytes(bytes);
    } catch (_) {
      throw const OfficeFormatException('damaged file');
    }
    checkLimits(zip);
    return OoxmlPackage._(zip);
  }

  /// Throws when [zip] has too many parts or unpacks too large.
  @visibleForTesting
  static void checkLimits(Archive zip) {
    if (zip.length > maxEntries) throw const OfficeFormatException('too many parts');
    var total = 0;
    for (final f in zip) {
      final size = f.size;
      if (size < 0 || size > maxEntryBytes) throw const OfficeFormatException('part too large');
      total += size;
      if (total > maxTotalBytes) throw const OfficeFormatException('file too large');
    }
  }

  final Archive _zip;

  Uint8List? bytes(String path) => _zip.findFile(path)?.content;

  XmlElement? xml(String path) {
    final b = bytes(path);
    if (b == null) return null;
    try {
      return XmlDocument.parse(_decodeUtf8(b)).rootElement;
    } catch (_) {
      return null;
    }
  }

  /// Relationship id → target path (resolved against [part]'s folder).
  Map<String, String> rels(String part) {
    final dir = p.posix.dirname(part);
    final relsPath = p.posix.join(dir, '_rels', '${p.posix.basename(part)}.rels');
    final root = xml(relsPath);
    if (root == null) return const {};
    return {
      for (final r in root.els('Relationship'))
        if (r.at('Id') != null && r.at('Target') != null && r.at('TargetMode') != 'External')
          r.at('Id')!: _resolve(dir, r.at('Target')!),
    };
  }

  /// External targets (web links) of [part]'s relationships.
  Map<String, String> externalRels(String part) {
    final dir = p.posix.dirname(part);
    final root = xml(p.posix.join(dir, '_rels', '${p.posix.basename(part)}.rels'));
    if (root == null) return const {};
    return {
      for (final r in root.els('Relationship'))
        if (r.at('Id') != null && r.at('Target') != null && r.at('TargetMode') == 'External')
          r.at('Id')!: r.at('Target')!,
    };
  }

  static String _resolve(String dir, String target) =>
      target.startsWith('/') ? target.substring(1) : p.posix.normalize(p.posix.join(dir, target));

  static String _decodeUtf8(Uint8List b) {
    // Strip a UTF-8 BOM; the xml parser wants a clean string.
    final start = b.length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF ? 3 : 0;
    return utf8.decode(Uint8List.sublistView(b, start), allowMalformed: true);
  }
}

/// Whether Arabic letters outnumber Latin ones in [text].
bool mostlyArabic(String text) {
  var ar = 0, lat = 0;
  for (final c in text.runes) {
    if ((c >= 0x0600 && c <= 0x06FF) || (c >= 0x0750 && c <= 0x077F) || (c >= 0xFB50 && c <= 0xFEFF)) {
      ar++;
    } else if ((c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A)) {
      lat++;
    }
  }
  return ar > 0 && ar >= lat;
}

/// `RRGGBB` → ARGB int, or null for `auto` / invalid values.
int? hexColor(String? v) {
  if (v == null || v.length != 6) return null;
  final n = int.tryParse(v, radix: 16);
  return n == null ? null : 0xFF000000 | n;
}
