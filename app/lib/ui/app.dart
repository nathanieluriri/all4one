import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import '../audio/matcher.dart';
import '../audio/media_keys.dart';
import '../audio/live.dart';
import '../audio/narrator.dart';
import '../audio/packs.dart';
import '../audio/player.dart';
import '../audio/sound.dart';
import '../data/db.dart';
import '../data/importer.dart';
import '../data/library.dart';
import '../data/models.dart';
import '../data/settings.dart';
import '../data/sync.dart';
import '../demo/demo.dart' show demo, demoFree, demoFrom;
import '../formats/unpack.dart' show freeSpace;
import '../platform/files.dart';
import '../platform/work.dart';
import 'widgets.dart' show showNote;

/// Everything that lives as long as the app does.
class App {
  App._(this.dir, this.store, this.settings, this.lib, PackStore? packs) : importer = Importer(lib), player = Player(lib, settings), packs = packs ?? PackStore(p.join(dir, 'models'), from: demo ? demoFrom : null, free: demo ? demoFree : freeSpace) {
    Importer.measure = Player.measure;
    Work.onTimeout = showNote;
    player.addListener(_follow);
    narrator.addListener(_follow);
  }

  factory App.open(String dir, {PackStore? packs}) {
    Directory(p.join(dir, 'books')).createSync(recursive: true);
    final store = Store(p.join(dir, 'library.db'));
    final settings = Settings(store);
    return App._(dir, store, settings, Library(store, p.join(dir, 'books'), settings), packs);
  }

  final String dir;
  final Store store;
  final Settings settings;
  final Library lib;
  final Importer importer;
  final Player player;
  final PackStore packs;
  late final narrator = Narrator(lib, settings, packs, p.join(dir, 'speech'));

  late final matcher = Matcher(lib, packs, p.join(dir, 'models'));

  late final sync = Sync(lib, settings, read: Files.readSync, write: Files.writeSync);

  /// The audiobook or narration that the mini player shows.
  final sound = ValueNotifier<Sound?>(null);

  void _follow() {
    for (final s in <Sound>[player, narrator]) {
      if (s.item != null && sound.value != s && s.playing) use(s);
      if (s.item == null && sound.value == s) sound.value = null;
    }
  }

  /// Only one thing talks at a time.
  void use(Sound s) {
    final old = sound.value;
    if (old == s) return;
    sound.value = s;
    if (old != null) unawaited(old.pause());
  }

  late final live = Live(lib, settings, p.join(dir, 'art'));
  late final mediaKeys = MediaKeys(lib, sound, live);

  final navigator = GlobalKey<NavigatorState>();
  BuildContext get rootContext => navigator.currentContext!;

  Item? get nowPlaying => sound.value?.item;

  /// Ends what the last run left half done.
  Future<void> tidy() async {
    await packs.tidy();
    await matcher.polishAll();
  }

  /// What the device can have back when it runs out of memory.
  Future<void> relax() => Future.wait([narrator.relax(), matcher.relax()]);

  Future<void> close() async {
    await Future.wait([narrator.shutDown(), matcher.shutDown()]);
    await player.shutDown();
    await sync.run().timeout(const Duration(seconds: 4), onTimeout: () {});
    store.close();
  }
}

late App app;
