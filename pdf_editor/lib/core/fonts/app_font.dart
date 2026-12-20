/// A font usable in the editor preview (Flutter) and embeddable in PDFs.
class AppFont {
  const AppFont({
    required this.id,
    required this.displayName,
    required this.family,
    required this.path,
    this.boldPath,
    this.builtin = false,
    this.isCff = false,
  });

  final String id;
  final String displayName;

  /// Family name registered with Flutter for on-screen previews.
  final String family;

  /// Absolute path of the regular font file.
  final String path;

  /// Optional real bold face (otherwise bold is synthesized).
  final String? boldPath;
  final bool builtin;

  /// OpenType/CFF (.otf) font: only the native engine can embed it.
  final bool isCff;

  Map<String, Object?> toMap() => {
    'id': id,
    'displayName': displayName,
    'family': family,
    'path': path,
    'isCff': isCff,
  };

  static AppFont fromMap(Map m) => AppFont(
    id: m['id'] as String,
    displayName: m['displayName'] as String,
    family: m['family'] as String,
    path: m['path'] as String,
    isCff: m['isCff'] as bool? ?? false,
  );
}
