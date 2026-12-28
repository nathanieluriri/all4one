import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import '../audio/player.dart';
import '../audio/sound.dart';
import '../data/db.dart';
import '../data/importer.dart';
import '../data/library.dart';
import '../data/models.dart';
import '../data/settings.dart';

/// Everything that lives as long as the app does.
class App {
  App._(this.dir, this.store, this.settings, this.lib) : importer = Importer(lib), player = Player(lib, settings) {
    Importer.measure = Player.measure;
    player.addListener(_follow);
  }

  factory App.open(String dir) {
    Directory(p.join(dir, 'books')).createSync(recursive: true);
    final store = Store(p.join(dir, 'library.db'));
    final settings = Settings(store);
    return App._(dir, store, settings, Library(store, p.join(dir, 'books'), settings));
  }

  final String dir;
  final Store store;
  final Settings settings;
  final Library lib;
  final Importer importer;
  final Player player;

  /// The audiobook or narration that the mini player shows.
  final sound = ValueNotifier<Sound?>(null);

  void _follow() {
    if (player.item != null && sound.value != player && player.playing) use(player);
    if (player.item == null && sound.value == player) sound.value = null;
  }

  /// Only one thing talks at a time.
  void use(Sound s) {
    final old = sound.value;
    if (old == s) return;
    sound.value = s;
    if (old != null) unawaited(old.pause());
  }

  final navigator = GlobalKey<NavigatorState>();
  BuildContext get rootContext => navigator.currentContext!;

  Item? get nowPlaying => sound.value?.item;

  Future<void> close() async {
    await player.shutDown();
    store.close();
  }
}

late App app;
