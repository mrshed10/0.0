import 'package:material_ui/material_ui.dart';

import '../core/arabic/arabic_text_service.dart';
import '../core/fonts/font_manager.dart';
import '../core/storage/hive_store.dart';

/// User preferences persisted in Hive.
class SettingsController extends ChangeNotifier {
  SettingsController() {
    final s = HiveStore.settings;
    _localeCode = s.get('locale', defaultValue: 'system') as String;
    _themeMode = ThemeMode.values.byName(s.get('theme', defaultValue: 'system') as String);
    _defaultFontId = s.get('defaultFont', defaultValue: FontManager.defaultFontId) as String;
    _engine = s.get('engine', defaultValue: 'native') as String;
    ArabicTextService.instance.preferred = _engine;
  }

  late String _localeCode;
  late ThemeMode _themeMode;
  late String _defaultFontId;
  late String _engine;

  /// 'system', 'ar' or 'en'.
  String get localeCode => _localeCode;
  Locale? get locale => _localeCode == 'system' ? null : Locale(_localeCode);
  ThemeMode get themeMode => _themeMode;
  String get defaultFontId => _defaultFontId;
  String get engine => _engine;

  void setLocale(String code) {
    _localeCode = code;
    HiveStore.settings.put('locale', code);
    notifyListeners();
  }

  void setThemeMode(ThemeMode mode) {
    _themeMode = mode;
    HiveStore.settings.put('theme', mode.name);
    notifyListeners();
  }

  void setDefaultFont(String id) {
    _defaultFontId = id;
    HiveStore.settings.put('defaultFont', id);
    notifyListeners();
  }

  void setEngine(String engine) {
    _engine = engine;
    ArabicTextService.instance.preferred = engine;
    HiveStore.settings.put('engine', engine);
    notifyListeners();
  }
}
