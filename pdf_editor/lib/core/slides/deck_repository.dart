import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../storage/app_paths.dart';
import '../storage/hive_store.dart';
import 'slide_model.dart';
import 'slide_ops.dart';

/// Stores presentations (Hive) so they stay editable. Pictures are copied
/// into the app's assets folder.
class DeckRepository extends ChangeNotifier {
  static const _uuid = Uuid();

  String newId() => _uuid.v4();

  List<Deck> get all {
    final list = [for (final m in HiveStore.decks.values) Deck.fromMap(m)];
    list.sort((a, b) => b.updated.compareTo(a.updated));
    return list;
  }

  Deck? byId(String id) {
    final m = HiveStore.decks.get(id);
    return m == null ? null : Deck.fromMap(m);
  }

  /// The deck last read from the library file at [path].
  Deck? bySource(String path) {
    for (final d in all) {
      if (d.source == path) return d;
    }
    return null;
  }

  /// A new deck with a title slide.
  Deck create({required String title, required bool rtl, Size size = Deck.wideSize, String theme = 'office'}) {
    final d = Deck(
      id: newId(),
      title: title,
      updated: DateTime.now(),
      width: size.width,
      height: size.height,
      rtl: rtl,
      theme: DeckTheme.preset(theme),
    );
    d.slides.add(SlideOps.newSlide(SlideLayout.title, d, newId));
    save(d);
    return d;
  }

  Future<void> save(Deck d, {bool touch = true}) async {
    if (touch) d.updated = DateTime.now();
    await HiveStore.decks.put(d.id, d.toMap());
    notifyListeners();
  }

  Future<Deck> duplicate(Deck d, String title) async {
    final copy = Deck.fromMap(d.toMap());
    final n = Deck(
      id: newId(),
      title: title,
      updated: DateTime.now(),
      width: copy.width,
      height: copy.height,
      theme: copy.theme,
      rtl: copy.rtl,
      slides: [for (final s in copy.slides) SlideOps.copySlide(s, newId)],
    );
    await save(n);
    return n;
  }

  Future<void> delete(Deck d) async {
    await HiveStore.decks.delete(d.id);
    notifyListeners();
  }

  /// Writes picture bytes into the assets folder and returns the path.
  Future<String> saveImage(String name, Uint8List bytes) async {
    final ext = p.extension(name).isEmpty ? '.png' : p.extension(name).toLowerCase();
    final f = File(p.join(AppPaths.instance.assets.path, '${newId()}$ext'));
    await f.writeAsBytes(bytes, flush: true);
    return f.path;
  }

  /// Copies a picture into the assets folder and returns the copy's path.
  Future<String> copyImage(String path) async {
    final ext = p.extension(path).isEmpty ? '.jpg' : p.extension(path).toLowerCase();
    final dest = p.join(AppPaths.instance.assets.path, '${newId()}$ext');
    await File(path).copy(dest);
    return dest;
  }
}
