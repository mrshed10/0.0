import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../../core/storage/hive_store.dart';

/// Persistence used by [ColorStore]; swapped for an in-memory one in tests.
abstract class ColorStorage {
  List<int> read(String key);
  void write(String key, List<int> values);
}

class HiveColorStorage implements ColorStorage {
  @override
  List<int> read(String key) => ((HiveStore.settings.get(key) as List?) ?? const []).cast<int>();

  @override
  void write(String key, List<int> values) => HiveStore.settings.put(key, values);
}

class MemoryColorStorage implements ColorStorage {
  final _data = <String, List<int>>{};
  @override
  List<int> read(String key) => _data[key] ?? const [];
  @override
  void write(String key, List<int> values) => _data[key] = List.of(values);
}

/// Recently used colors and the user's saved swatches, shared by every
/// color control in the app.
class ColorStore extends ChangeNotifier {
  ColorStore(this._storage) {
    _recent = _storage.read(_recentKey).map(Color.new).toList();
    _saved = _storage.read(_savedKey).map(Color.new).toList();
  }

  static const _recentKey = 'recent_colors';
  static const _savedKey = 'saved_colors';
  static const maxRecent = 16;
  static const maxSaved = 40;

  static ColorStore? _instance;
  static ColorStore get instance => _instance ??= ColorStore(HiveColorStorage());
  @visibleForTesting
  static set instance(ColorStore s) => _instance = s;

  final ColorStorage _storage;
  late List<Color> _recent;
  late List<Color> _saved;

  List<Color> get recent => List.unmodifiable(_recent);
  List<Color> get saved => List.unmodifiable(_saved);

  void addRecent(Color c) {
    _recent.removeWhere((e) => e.toARGB32() == c.toARGB32());
    _recent.insert(0, c);
    if (_recent.length > maxRecent) _recent.removeRange(maxRecent, _recent.length);
    _storage.write(_recentKey, [for (final c in _recent) c.toARGB32()]);
    notifyListeners();
  }

  bool isSaved(Color c) => _saved.any((e) => e.toARGB32() == c.toARGB32());

  void save(Color c) {
    if (isSaved(c)) return;
    _saved.add(c);
    if (_saved.length > maxSaved) _saved.removeAt(0);
    _storage.write(_savedKey, [for (final c in _saved) c.toARGB32()]);
    notifyListeners();
  }

  void unsave(Color c) {
    _saved.removeWhere((e) => e.toARGB32() == c.toARGB32());
    _storage.write(_savedKey, [for (final c in _saved) c.toARGB32()]);
    notifyListeners();
  }
}
