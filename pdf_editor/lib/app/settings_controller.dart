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
    _consent = (s.get('consentVersion', defaultValue: 0) as num).toInt();
    ArabicTextService.instance.preferred = _engine;
  }

  late String _localeCode;
  late ThemeMode _themeMode;
  late String _defaultFontId;
  late String _engine;
  late int _consent;

  /// Version of the terms the user accepted on this device (0 = never).
  int get consentVersion => _consent;

  void acceptConsent(int version) {
    _consent = version;
    HiveStore.settings.put('consentVersion', version);
    HiveStore.settings.put('consentAt', DateTime.now().toIso8601String());
    notifyListeners();
  }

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
