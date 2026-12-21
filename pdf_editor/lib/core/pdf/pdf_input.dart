/// A PDF file on disk plus its password, if any.
class PdfInput {
  const PdfInput(this.path, {this.password});
  final String path;
  final String? password;
}

/// The file is not a readable PDF (empty, truncated or another format).
class DamagedPdfException implements Exception {
  const DamagedPdfException(this.detail);
  final String detail;

  @override
  String toString() => 'DamagedPdfException($detail)';
}

/// The password is missing or wrong (Syncfusion path; PDFium has its own).
class PdfPasswordRequiredException implements Exception {
  const PdfPasswordRequiredException();

  @override
  String toString() => 'PdfPasswordRequiredException';
}
