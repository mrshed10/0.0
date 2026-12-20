import 'dart:convert';
import 'dart:typed_data';

/// Font file kinds we accept.
enum FontFileKind { trueType, openTypeCff, invalid }

/// Reads the font format and its human-readable name from the `name` table
/// of a TrueType/OpenType file, without any native dependency.
class FontNameReader {
  static FontFileKind kind(Uint8List b) {
    if (b.length < 12) return FontFileKind.invalid;
    final tag = ByteData.sublistView(b).getUint32(0);
    if (tag == 0x00010000 || tag == 0x74727565 /* 'true' */ ) return FontFileKind.trueType;
    if (tag == 0x4F54544F /* 'OTTO' */ ) return FontFileKind.openTypeCff;
    return FontFileKind.invalid;
  }

  /// Returns the full font name (nameID 4) or family (nameID 1), preferring
  /// Windows Unicode English records. Null when the table cannot be read.
  static String? readName(Uint8List b) {
    try {
      final d = ByteData.sublistView(b);
      final numTables = d.getUint16(4);
      int? nameOffset;
      for (var i = 0; i < numTables; i++) {
        final rec = 12 + i * 16;
        if (d.getUint32(rec) == 0x6E616D65 /* 'name' */ ) {
          nameOffset = d.getUint32(rec + 8);
          break;
        }
      }
      if (nameOffset == null) return null;
      final count = d.getUint16(nameOffset + 2);
      final strOffset = nameOffset + d.getUint16(nameOffset + 4);
      String? best;
      var bestScore = -1;
      for (var i = 0; i < count; i++) {
        final r = nameOffset + 6 + i * 12;
        final platform = d.getUint16(r);
        final encoding = d.getUint16(r + 2);
        final language = d.getUint16(r + 4);
        final nameId = d.getUint16(r + 6);
        final length = d.getUint16(r + 8);
        final offset = d.getUint16(r + 10);
        if (nameId != 4 && nameId != 1) continue;
        final start = strOffset + offset;
        if (start + length > b.length) continue;
        final raw = b.sublist(start, start + length);
        String value;
        if (platform == 3 || platform == 0) {
          final units = <int>[];
          for (var j = 0; j + 1 < raw.length; j += 2) {
            units.add((raw[j] << 8) | raw[j + 1]);
          }
          value = String.fromCharCodes(units);
        } else if (platform == 1 && encoding == 0) {
          value = latin1.decode(raw, allowInvalid: true);
        } else {
          continue;
        }
        value = value.trim();
        if (value.isEmpty) continue;
        var score = nameId == 4 ? 2 : 1;
        if (platform == 3) score += 4;
        if (language == 0x0409) score += 2;
        if (score > bestScore) {
          bestScore = score;
          best = value;
        }
      }
      return best?.replaceAll(RegExp(r'\s+Regular$'), '');
    } catch (_) {
      return null;
    }
  }

  /// Unicode code points mapped by the font's `cmap` (formats 4 and 12).
  static Set<int> coverage(Uint8List b) {
    final result = <int>{};
    try {
      final d = ByteData.sublistView(b);
      final numTables = d.getUint16(4);
      int? cmap;
      for (var i = 0; i < numTables; i++) {
        final rec = 12 + i * 16;
        if (d.getUint32(rec) == 0x636D6170 /* 'cmap' */ ) cmap = d.getUint32(rec + 8);
      }
      if (cmap == null) return result;
      final n = d.getUint16(cmap + 2);
      int? best;
      var bestFormat = 0;
      for (var i = 0; i < n; i++) {
        final r = cmap + 4 + i * 8;
        final platform = d.getUint16(r), encoding = d.getUint16(r + 2);
        final off = cmap + d.getUint32(r + 4);
        final format = d.getUint16(off);
        final unicode = platform == 0 || (platform == 3 && (encoding == 1 || encoding == 10));
        if (!unicode) continue;
        if (format == 12 || (format == 4 && bestFormat != 12)) {
          best = off;
          bestFormat = format;
        }
      }
      if (best == null) return result;
      if (bestFormat == 4) {
        final segX2 = d.getUint16(best + 6);
        final ends = best + 14, starts = ends + segX2 + 2, deltas = starts + segX2, offsets = deltas + segX2;
        for (var s = 0; s < segX2 ~/ 2; s++) {
          final end = d.getUint16(ends + s * 2), start = d.getUint16(starts + s * 2);
          final delta = d.getUint16(deltas + s * 2), roff = d.getUint16(offsets + s * 2);
          for (var c = start; c <= end && c != 0xFFFF; c++) {
            int glyph;
            if (roff == 0) {
              glyph = (c + delta) & 0xFFFF;
            } else {
              final addr = offsets + s * 2 + roff + (c - start) * 2;
              glyph = d.getUint16(addr);
              if (glyph != 0) glyph = (glyph + delta) & 0xFFFF;
            }
            if (glyph != 0) result.add(c);
          }
        }
      } else {
        final groups = d.getUint32(best + 12);
        for (var g = 0; g < groups; g++) {
          final r = best + 16 + g * 12;
          final start = d.getUint32(r), end = d.getUint32(r + 4);
          for (var c = start; c <= end && c - start < 0x10000; c++) {
            result.add(c);
          }
        }
      }
    } catch (_) {}
    return result;
  }
}
