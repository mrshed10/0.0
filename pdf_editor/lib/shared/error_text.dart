import 'dart:async';
import 'dart:io';

import 'package:pdfrx/pdfrx.dart' as rx;

import '../core/fonts/font_manager.dart';
import '../core/net/link_download.dart';
import '../core/ocr/ocr_packs.dart';
import '../core/pdf/pdf_input.dart';
import '../l10n/gen/app_localizations.dart';

enum ErrorKind { noSpace, offline, password, damaged, other }

/// What went wrong, in terms a user can act on.
ErrorKind friendlyErrorKind(Object e) {
  if (e is FileSystemException) {
    final code = e.osError?.errorCode;
    // ENOSPC (28) / EDQUOT (122): storage full.
    if (code == 28 || code == 122 || '${e.osError?.message}'.toLowerCase().contains('no space')) {
      return ErrorKind.noSpace;
    }
    return ErrorKind.other;
  }
  if (e is SocketException || e is HandshakeException || e is HttpException || e is TimeoutException) {
    return ErrorKind.offline;
  }
  if (e is LinkDownloadException) return e.reason == 'network' ? ErrorKind.offline : ErrorKind.other;
  if (e is FontImportException) return e.message == 'offline' ? ErrorKind.offline : ErrorKind.other;
  if (e is OcrPackException) return e.offline ? ErrorKind.offline : ErrorKind.other;
  if (e is rx.PdfPasswordException || e is PdfPasswordRequiredException) return ErrorKind.password;
  if (e is DamagedPdfException) return ErrorKind.damaged;
  if (e is rx.PdfException) return ErrorKind.damaged;
  return ErrorKind.other;
}

/// A short, localized message for [e].
String friendlyErrorMessage(AppLocalizations l, Object e) => switch (friendlyErrorKind(e)) {
  ErrorKind.noSpace => l.errorNoSpace,
  ErrorKind.offline => l.errorOffline,
  ErrorKind.password => l.errorPassword,
  ErrorKind.damaged => l.errorDamaged,
  ErrorKind.other => l.errorGeneric(e is FileSystemException ? (e.osError?.message ?? e.message) : '$e'),
};
