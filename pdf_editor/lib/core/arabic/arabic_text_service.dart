import '../fonts/font_manager.dart';
import 'fallback_text_engine.dart';
import 'native_text_engine.dart';
import 'text_engine.dart';

/// Chooses the text engine used when writing text into PDFs.
class ArabicTextService {
  ArabicTextService._();
  static final instance = ArabicTextService._();

  final native = NativeTextEngine();
  final fallback = FallbackTextEngine();

  /// User preference: 'native' (default) or 'compat'.
  String preferred = 'native';

  Future<TextEngine> engine() async {
    if (preferred == 'native' && await native.isAvailable()) return native;
    // Amiri covers Arabic and Latin, so mixed text never loses glyphs.
    fallback.fallbackFontPath ??= FontManager.instance.byId('amiri').path;
    return fallback;
  }
}
