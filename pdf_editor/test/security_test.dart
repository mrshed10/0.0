import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:arabic_pdf_editor/core/backup/backup_service.dart';
import 'package:arabic_pdf_editor/core/document/doc_export.dart';
import 'package:arabic_pdf_editor/core/document/doc_model.dart';
import 'package:arabic_pdf_editor/core/document/doc_render_service.dart';
import 'package:arabic_pdf_editor/core/ocr/ocr_packs.dart';
import 'package:arabic_pdf_editor/core/office/docx_import.dart';
import 'package:arabic_pdf_editor/core/office/ooxml.dart';
import 'package:arabic_pdf_editor/core/platform/incoming_files.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:flutter_test/flutter_test.dart';

/// Checks for the fixes of the pre-release security review: zip bombs in
/// Office files and backups, Android backup and "Open with" rules, release
/// signing, links from imported documents and OCR downloads.
void main() {
  late Directory tmp;

  setUpAll(() => tmp = Directory.systemTemp.createTempSync('security'));
  tearDownAll(() => tmp.deleteSync(recursive: true));

  /// A zip of [files]; deflated so a part of zeros is a few hundred bytes.
  Uint8List zip(Map<String, List<int>> files) {
    final a = Archive();
    files.forEach((name, data) => a.add(ArchiveFile(name, data.length, data)));
    return Uint8List.fromList(ZipEncoder().encodeBytes(a));
  }

  /// Rewrites the unpacked size every header of [bytes] declares: what a
  /// zip bomb looks like to a reader before it inflates anything.
  Uint8List declare(Uint8List bytes, int size) {
    final out = Uint8List.fromList(bytes);
    final v = ByteData.sublistView(out);
    for (var i = 0; i + 4 <= out.length; i++) {
      final sig = v.getUint32(i, Endian.little);
      if (sig == 0x04034b50 && i + 26 <= out.length) v.setUint32(i + 22, size, Endian.little);
      if (sig == 0x02014b50 && i + 28 <= out.length) v.setUint32(i + 24, size, Endian.little);
    }
    return out;
  }

  const documentXml =
      '<?xml version="1.0"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
      '<w:body><w:p><w:r><w:t>مرحبا</w:t></w:r></w:p></w:body></w:document>';

  group('Office files: zip bomb limits (item 2)', () {
    test('a normal docx still imports', () async {
      final content = await DocxImporter(
        newId: () => 'x',
        saveImage: (_, _) async => '',
      ).parse(zip({'word/document.xml': utf8.encode(documentXml)}));
      expect(content.blocks.single.runs.single.text, 'مرحبا');
    });

    test('a part that declares more than the limit is refused before it is unpacked', () {
      final bomb = declare(zip({'word/document.xml': utf8.encode(documentXml)}), OoxmlPackage.maxEntryBytes + 1);
      expect(
        () => OoxmlPackage.decode(bomb),
        throwsA(isA<OfficeFormatException>().having((e) => e.tooLarge, 'tooLarge', isTrue)),
      );
    });

    test('parts that together unpack past the total limit are refused', () {
      // Three parts of 190 MB each (declared), each under the per-part limit.
      final files = {for (var i = 0; i < 3; i++) 'p$i.xml': utf8.encode('<a/>')};
      final bomb = declare(zip(files), 190 * 1024 * 1024);
      expect(
        () => OoxmlPackage.decode(bomb),
        throwsA(isA<OfficeFormatException>().having((e) => e.message, 'message', 'file too large')),
      );
    });

    test('too many parts are refused', () {
      final many = zip({for (var i = 0; i <= OoxmlPackage.maxEntries; i++) 'p$i': const []});
      expect(
        () => OoxmlPackage.decode(many),
        throwsA(isA<OfficeFormatException>().having((e) => e.message, 'message', 'too many parts')),
      );
    });

    test('a part never inflates past its declared size (what the limits rely on)', () {
      // 1 MB of zeros that claims to be 16 bytes.
      final lying = declare(zip({'word/document.xml': Uint8List(1024 * 1024)}), 16);
      final pkg = OoxmlPackage.decode(lying);
      List<int>? got;
      try {
        got = pkg.bytes('word/document.xml');
      } catch (_) {
        got = null; // refusing to read it is fine too
      }
      expect(got == null || got.length <= 16, isTrue, reason: 'read ${got?.length} bytes');
    });

    test('an oversized file is refused without being read into memory', () async {
      final f = File('${tmp.path}/huge.docx');
      final raf = f.openSync(mode: FileMode.write)..truncateSync(OoxmlPackage.maxFileBytes + 1); // sparse
      raf.closeSync();
      await expectLater(
        OoxmlPackage.readFile(f.path),
        throwsA(isA<OfficeFormatException>().having((e) => e.tooLarge, 'tooLarge', isTrue)),
      );
      expect(
        () => OoxmlPackage.decode(Uint8List(OoxmlPackage.maxFileBytes + 1)),
        throwsA(isA<OfficeFormatException>()),
      );
    });
  });

  group('Backup restore: size limits (item 3)', () {
    Uint8List backup(Map<String, List<int>> files) => zip({
      BackupService.manifestName: utf8.encode(jsonEncode({'app': BackupService.appId, 'format': 1})),
      ...files,
    });

    test('a backup that unpacks far beyond its size is refused, and nothing is written', () async {
      final c = Directory('${tmp.path}/devBomb')..createSync();
      AppPaths.initForTesting(c);
      final bytes = declare(backup({'d/library/a.pdf': utf8.encode('%PDF')}), 900 * 1024 * 1024);
      final z = File('${tmp.path}/bomb.zip')..writeAsBytesSync(bytes);
      await expectLater(
        BackupService.instance.inspect(z),
        throwsA(isA<BackupException>().having((e) => e.message, 'message', 'too large')),
      );
      await expectLater(BackupService.instance.stageRestore(z), throwsA(isA<BackupException>()));
      expect(BackupService.instance.hasPendingRestore, isFalse);
      expect(File('${c.path}/library/a.pdf').existsSync(), isFalse);
      AppPaths.initForTesting(tmp);
    });

    test('a staged bomb is refused when applied too, keeping the current data', () async {
      final c = Directory('${tmp.path}/devStaged')..createSync();
      final paths = AppPaths.initForTesting(c);
      File('${paths.library.path}/mine.pdf').writeAsStringSync('mine');
      // Staged by an older version without the check: copied straight in.
      final bytes = declare(backup({'d/library/a.pdf': utf8.encode('%PDF')}), 900 * 1024 * 1024);
      File('${c.path}/restore_pending.zip').writeAsBytesSync(bytes);
      expect(await BackupService.instance.applyPending(), isFalse);
      expect(File('${paths.library.path}/mine.pdf').readAsStringSync(), 'mine');
      expect(File('${c.path}/library/a.pdf').existsSync(), isFalse);
      expect(BackupService.instance.hasPendingRestore, isFalse);
      AppPaths.initForTesting(tmp);
    });

    test('limits: entry count and unpacked size against the zip size', () {
      Archive of(int n, int size) {
        final a = Archive();
        for (var i = 0; i < n; i++) {
          a.add(ArchiveFile('f$i', size, const <int>[]));
        }
        return a;
      }

      expect(
        () => BackupService.checkLimits(of(BackupService.maxEntries + 1, 0), 1 << 30),
        throwsA(isA<BackupException>()),
      );
      // A real backup (pictures and PDFs stored as they are) passes.
      BackupService.checkLimits(of(100, 1024 * 1024), 100 * 1024 * 1024);
      // 10× its size plus 256 MB is the most a backup may unpack to.
      final zipBytes = 10 * 1024 * 1024;
      final allowed = BackupService.allowedUnpacked(zipBytes);
      expect(allowed, zipBytes * 10 + 256 * 1024 * 1024);
      BackupService.checkLimits(of(1, allowed), zipBytes);
      expect(() => BackupService.checkLimits(of(1, allowed + 1), zipBytes), throwsA(isA<BackupException>()));
      expect(BackupService.allowedUnpacked(1 << 40), BackupService.maxTotalBytes);
    });
  });

  group('Android manifest and build (items 4, 6, 7)', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();

    test('no Android cloud backup or device transfer of user data', () {
      expect(manifest, contains('android:allowBackup="false"'));
      expect(manifest, contains('android:fullBackupContent="false"'));
      expect(manifest, contains('android:dataExtractionRules="@xml/data_extraction_rules"'));
      final rules = File('android/app/src/main/res/xml/data_extraction_rules.xml').readAsStringSync();
      for (final section in ['cloud-backup', 'device-transfer']) {
        final body = RegExp('<$section>(.*?)</$section>', dotAll: true).firstMatch(rules)!.group(1)!;
        for (final domain in ['root', 'file', 'database', 'sharedpref', 'external']) {
          expect(body, contains('<exclude domain="$domain" path="." />'), reason: '$section/$domain');
        }
        expect(body, isNot(contains('<include')));
      }
    });

    test('"Open with" takes content:// only and the one permission is INTERNET', () {
      expect(manifest, isNot(contains('android:scheme="file"')));
      expect(RegExp(r'uses-permission android:name="([^"]+)"').allMatches(manifest).map((m) => m.group(1)).toList(), [
        'android.permission.INTERNET',
      ]);
      final handler = File('android/app/src/main/kotlin/com/murshedalsalehi/arabic_pdf_editor/IncomingFileHandler.kt')
          .readAsStringSync();
      // The activity is exported, so the code checks too, whatever the filters say.
      expect(handler, contains('uri.scheme?.lowercase() != "content"'));
      expect(handler, contains(r'authority.startsWith("$own.")'));
      expect(handler, contains('const val MAX_BYTES = 1024L * 1024 * 1024'));
    });

    test('a release build without the upload key fails unless explicitly allowed', () {
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradle, contains('throw GradleException('));
      expect(gradle, contains('allowDebugSigning -> signingConfigs.getByName("debug")'));
      expect(gradle, contains('else -> null'));
      // The old silent fallback is gone.
      expect(gradle, isNot(contains('} else {\n                signingConfigs.getByName("debug")')));
      expect(File('android/key.properties').existsSync(), isFalse, reason: 'never in the repository');
    });

    test('rejections from "Open with" reach the app as such', () {
      expect(IncomingEvent.parse('/cache/incoming/a.pdf'), isA<IncomingFile>());
      expect(
        IncomingEvent.parse('rejected:tooLarge'),
        isA<IncomingRejected>().having((e) => e.reason, 'reason', IncomingRejection.tooLarge),
      );
      expect(
        IncomingEvent.parse('rejected:blocked'),
        isA<IncomingRejected>().having((e) => e.reason, 'reason', IncomingRejection.blocked),
      );
      expect(IncomingEvent.parse(null), isNull);
      expect(IncomingEvent.parse(''), isNull);
    });
  });

  group('links from documents (item 8)', () {
    test('only web, e-mail and phone links are kept', () {
      for (final bad in [
        'javascript:alert(1)',
        'JavaScript:alert(1)',
        'file:///data/data/x/db.hive',
        'intent://scan/#Intent;scheme=zxing;end',
        'content://com.murshedalsalehi.arabicpdf.flutter.share_provider/x',
        'data:text/html,<script>1</script>',
        'vbscript:x',
        'smb://host/share',
        '',
      ]) {
        expect(DocRenderService.normalizeLink(bad), isNull, reason: bad);
      }
      expect(DocRenderService.normalizeLink('https://example.com/a'), 'https://example.com/a');
      expect(DocRenderService.normalizeLink('HTTP://example.com'), 'HTTP://example.com');
      expect(DocRenderService.normalizeLink('mailto:a@b.co'), 'mailto:a@b.co');
      expect(DocRenderService.normalizeLink('tel:0555123456'), 'tel:0555123456');
      expect(DocRenderService.normalizeLink('example.com'), 'https://example.com');
      expect(DocRenderService.normalizeLink('example.com:8080/x'), 'https://example.com:8080/x');
      expect(DocRenderService.normalizeLink('a@b.co'), 'mailto:a@b.co');
      expect(DocRenderService.normalizeLink('+966 55 123 4567'), 'tel:+966551234567');
      // Opened without asking: https, mailto, tel; plain http asks first.
      expect(DocRenderService.directLinkSchemes, {'https', 'mailto', 'tel'});
      expect(DocRenderService.linkSchemes, {'https', 'http', 'mailto', 'tel'});
    });

    test('a blocked link is not written into exported files', () async {
      DocBlock para(String text, String link) => DocBlock(
        id: text,
        runs: [TextRun(text, RunStyle(link: link))],
      );
      final doc = RichDoc(
        id: 'd',
        title: 't',
        updated: DateTime(2026),
        blocks: [para('bad', 'javascript:alert(1)'), para('good', 'https://example.com')],
      );
      final html = DocExport.html(doc);
      expect(html, isNot(contains('javascript:')));
      expect(html, contains('href="https://example.com"'));
      final docx = ZipDecoder().decodeBytes(DocExport.docx(doc));
      final rels = utf8.decode(docx.findFile('word/_rels/document.xml.rels')!.content);
      expect(rels, isNot(contains('javascript:')));
      expect(rels, contains('https://example.com'));
    });
  });

  group('OCR pack download (item 9)', () {
    late HttpServer server;
    var sent = 0;

    setUp(() async {
      sent = 0;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      OcrPacks.urlOverride = (pack) => Uri.parse('http://127.0.0.1:${server.port}/${pack.fileName}');
    });
    tearDown(() async {
      OcrPacks.urlOverride = null;
      await server.close(force: true);
    });

    test('a server that sends more than the pack is cut off before the hash check', () async {
      AppPaths.initForTesting(Directory('${tmp.path}/ocr')..createSync());
      final pack = OcrPacks.byCode('ara');
      // No Content-Length: the size is only known by counting.
      server.listen((req) async {
        req.response.bufferOutput = false;
        final chunk = Uint8List(64 * 1024);
        try {
          for (var i = 0; i < 400; i++) {
            req.response.add(chunk);
            sent += chunk.length;
            await req.response.flush();
          }
        } catch (_) {}
        await req.response.close().catchError((_) {});
      });
      var received = 0;
      await expectLater(
        OcrPacks.instance.download(pack, onProgress: (r, _) => received = r),
        throwsA(isA<OcrPackException>().having((e) => '$e', 'message', contains('too large'))),
      );
      // Nothing past the cap was kept, though the server had 25 MB to send.
      expect(received, lessThanOrEqualTo(pack.maxDownloadBytes));
      expect(sent, greaterThan(pack.maxDownloadBytes));
      expect(File('${OcrPacks.instance.file(pack).path}.part').existsSync(), isFalse);
      expect(OcrPacks.instance.isInstalled(pack), isFalse);
      AppPaths.initForTesting(tmp);
    });

    test('a declared size over the pack size is refused at once', () async {
      AppPaths.initForTesting(Directory('${tmp.path}/ocr2')..createSync());
      final pack = OcrPacks.byCode('eng');
      server.listen((req) async {
        req.response.contentLength = pack.maxDownloadBytes + 1;
        req.response.add(Uint8List(16));
        await req.response.close().catchError((_) {});
      });
      await expectLater(OcrPacks.instance.download(pack), throwsA(isA<OcrPackException>()));
      expect(OcrPacks.instance.isInstalled(pack), isFalse);
      AppPaths.initForTesting(tmp);
    });
  });
}
