import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import '../audio/conversions.dart';
import '../audio/matcher.dart';
import '../audio/media_keys.dart';
import '../audio/live.dart';
import '../audio/narrator.dart';
import '../audio/packs.dart';
import '../audio/player.dart';
import '../audio/sound.dart';
import '../audio/tally.dart';
import '../audio/together.dart';
import '../data/lend.dart';
import '../audio/voices.dart' show Engine;
import '../data/db.dart';
import '../data/importer.dart';
import '../data/lang.dart';
import '../data/library.dart';
import '../data/mates.dart';
import '../data/models.dart';
import '../data/settings.dart';
import '../data/sync.dart';
import '../demo/demo.dart' show demo, demoFree, demoFrom;
import '../formats/unpack.dart' show freeSpace;
import '../platform/files.dart';
import '../platform/work.dart';
import 'open.dart';
import 'widgets.dart' show showNote;
import 'work_strip.dart' show packEnded, wordsEnded;

/// Everything that lives as long as the app does.
class App {
  App._(this.dir, this.store, this.settings, this.lib, PackStore? packs, this._narrator) : importer = Importer(lib), player = Player(lib, settings), packs = packs ?? PackStore(p.join(dir, 'models'), from: demo ? demoFrom : null, free: demo ? demoFree : freeSpace) {
    Importer.measure = Player.measure;
    Work.onTimeout = showNote;
    player.addListener(_follow);
    narrator.addListener(_follow);
    narrator.speech.onReady = _ready;
    this.packs
      ..addListener(_fit)
      ..onEnd = packEnded;
    matcher.onEnd = wordsEnded;
    _here.addAll(_voices.where((e) => this.packs.ready(e.pack!)));
    narrator.choice.upgrade();
  }

  factory App.open(String dir, {PackStore? packs, Narrator Function(App app)? narrator}) {
    Directory(p.join(dir, 'books')).createSync(recursive: true);
    final store = Store(p.join(dir, 'library.db'));
    final settings = Settings(store);
    return App._(dir, store, settings, Library(store, p.join(dir, 'books'), settings), packs, narrator);
  }

  final String dir;
  final Store store;
  final Settings settings;
  final Library lib;
  final Importer importer;
  final Player player;
  final PackStore packs;
  final Narrator Function(App app)? _narrator;
  late final narrator = _narrator?.call(this) ?? Narrator(lib, settings, packs, p.join(dir, 'speech'));

  late final tally = Tally(lib, p.join(dir, 'speech'));

  /// Whole books that are converted to sound, one after the other.
  late final conversions = Conversions(lib, settings, narrator.speech, tally, voice: narrator.choice.byId);

  /// The people one reads together with.
  late final mates = Mates(lib, settings);
  late final together = Together(mates, conversions, p.join(dir, 'speech'), build: (v) => v.engine.pack == null ? '' : packs.build(v.engine.pack!));

  /// Books that go from one device of the reader to another.
  late final lend = Lend(mates, lib, p.join(dir, 'speech'));

  late final matcher = Matcher(lib, packs, p.join(dir, 'models'));

  late final sync = Sync(lib, settings, read: Files.readSync, write: Files.writeSync);

  /// The audiobook or narration that the mini player shows.
  final sound = ValueNotifier<Sound?>(null);

  static const _voices = [Engine.quick, Engine.natural, Engine.world];
  final _here = <Engine>{};

  /// Tries every voice out as soon as it was downloaded.
  void _fit() {
    for (final e in _voices) {
      if (!packs.ready(e.pack!)) {
        _here.remove(e);
      } else if (_here.add(e)) {
        unawaited(narrator.speech.fit(e));
      }
    }
  }

  /// Tells that a book is ready: with a notification, or in the app when that is
  /// what the reader looks at.
  void _ready(Item book) {
    final here = WidgetsBinding.instance.lifecycleState;
    if (live.canTell && here != null && here != AppLifecycleState.resumed) {
      unawaited(live.ready(book));
    } else {
      showNote(t('live.ready', {'book': book.title}), action: t('common.listen'), onAction: () {
        navigator.currentState!.popUntil((r) => r.isFirst);
        unawaited(openBook(rootContext, book, narrate: true));
      });
    }
  }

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

  /// The pages that answer for the app are ready now.
  void Function()? onReady;

  /// Ends what the last run left half done.
  Future<void> tidy() async {
    await packs.tidy();
    await matcher.goOn();
    await conversions.open();
    onReady?.call();
    await mates.refresh();
  }

  /// What the device can have back when it runs out of memory.
  Future<void> relax() => Future.wait([narrator.relax(), matcher.relax()]);

  Future<void> close() async {
    together.close();
    await lend.close();
    await mates.close();
    await conversions.close();
    await Future.wait([narrator.shutDown(), matcher.shutDown()]);
    await player.shutDown();
    await lib.remove(lib.going);
    await sync.run().timeout(const Duration(seconds: 4), onTimeout: () {});
    store.close();
  }
}

late App app;
