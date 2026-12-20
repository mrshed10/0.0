/// A PDF file on disk plus its password, if any.
class PdfInput {
  const PdfInput(this.path, {this.password});
  final String path;
  final String? password;
}
