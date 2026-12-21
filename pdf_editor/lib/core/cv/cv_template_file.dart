import 'dart:convert';
import 'dart:typed_data';

import 'cv_model.dart';

/// Shareable CV template files (JSON): layout, design, section titles,
/// fonts, custom sections and (optionally) the text. The photo and
/// signature are never included.
class CvTemplateFile {
  static const format = 'arabic-pdf-editor/cv-template';
  static const extension = 'json';

  static Uint8List encode(CvData cv, {bool withContent = true}) {
    final m = Map<String, Object?>.from(cv.toMap())
      ..remove('id')
      ..remove('updated')
      ..remove('photo')
      ..remove('signature');
    if (!withContent) {
      final blank = CvData.fromMap({...cv.toMap(), 'photo': null, 'signature': null})..clearContent();
      m
        ..clear()
        ..addAll(blank.toMap()..removeWhere((k, _) => const {'id', 'updated', 'photo', 'signature'}.contains(k)));
    }
    return Uint8List.fromList(
      utf8.encode(const JsonEncoder.withIndent(' ').convert({'format': format, 'version': 1, 'cv': m})),
    );
  }

  /// The CV map of a template file (without id). Throws [FormatException].
  static Map<String, Object?> decode(Uint8List bytes) {
    Object? json;
    try {
      var text = utf8.decode(bytes, allowMalformed: false);
      if (text.startsWith('\uFEFF')) text = text.substring(1);
      json = jsonDecode(text);
    } catch (_) {
      throw const FormatException('not a template');
    }
    if (json is! Map || json['format'] != format || json['cv'] is! Map) {
      throw const FormatException('not a template');
    }
    final cv = Map<String, Object?>.from(json['cv'] as Map)
      ..remove('photo')
      ..remove('signature');
    // Validate by parsing once.
    CvData.fromMap({...cv, 'id': 'check'});
    return cv;
  }
}
