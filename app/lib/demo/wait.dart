import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../audio/deck.dart';
import '../audio/narrator.dart';
import '../audio/packs.dart';
import '../audio/speech.dart';
import '../audio/voice_choice.dart';
import '../audio/voices.dart';
import '../data/importer.dart';
import '../data/models.dart';
import '../ui/app.dart';

/// Reading aloud with a voice that is only pretended, so that every moment of the wait can be looked at.
/// `A4_GO=wait:4` gets four minutes ready at once and goes on from there at five times the speed of speech.
/// After the minutes come the rate and any of dry, stuck, full, fit, natural and the name of a buddy: `wait:9.9:8:pip`.
class DemoWait {
  DemoWait({this.minutes = 0, this.rate = 5, this.words = const {}, this.clock, this.scale = 1});

  factory DemoWait.of(String go) {
    final l = go.split(':').skip(1).toList();
    return DemoWait(minutes: double.tryParse(l.elementAtOrNull(0) ?? '') ?? 0, rate: double.tryParse(l.elementAtOrNull(1) ?? '') ?? 5, words: {...l});
  }

  final double minutes, rate;
  final Set<String> words;

  /// Seconds that a film counts by itself. Without it time is real.
  final double Function()? clock;

  /// How much longer sentences are than they should be, which makes the wait of a film shorter.
  final double scale;
  final _real = Stopwatch()..start();
  double _skipped = 0;
  int now() => ((clock?.call() ?? _real.elapsedMicroseconds / 1e6) * 1000 + _skipped).round();

  final _due = <(int, Completer<void>)>[];
  Future<void> pass(num ms) {
    if (clock == null) return Future.delayed(Duration(microseconds: (ms * 1000).round()));
    final c = Completer<void>();
    _due.add((now() + ms.round(), c));
    return c.future;
  }

  /// Lets go of everybody whose time has come.
  void tick() {
    for (final d in [..._due]) {
      if (d.$1 > now()) continue;
      _due.remove(d);
      d.$2.complete();
    }
  }

  late final _Voice voice = _Voice(this);
  late final Speech speech;

  Narrator narrator(App a) {
    final packs = _Packs(), engine = words.contains('natural') ? Engine.natural : Engine.quick;
    a.settings
      ..set('voice', engine == Engine.natural ? 'af_heart' : 'q_tobi')
      ..note('voiceSpeed.${engine.pack!.id}', words.contains('new') ? null : rate)
      ..note('voiceSpeed.${engine.pack!.id}.threads', 2);
    speech = Speech(a.lib, a.settings, packs, p.join(a.dir, 'speech'), speak: (_) async => voice, battery: () async => null, now: now);
    return Narrator(a.lib, a.settings, packs, p.join(a.dir, 'speech'), speech: speech, choice: VoiceChoice(a.settings, packs, phone: true, system: () async => const [], speaking: (_) async => null), deck: () => _Deck(this));
  }

  /// A book with a long first chapter.
  static Future<Item> book(App a) async {
    final b = StringBuffer('<?xml version="1.0" encoding="utf-8"?><FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0"><description><title-info><book-title>Alice in Wonderland</book-title><lang>en</lang></title-info></description><body>');
    for (final (i, name) in const ['Down the Rabbit-Hole', 'The Pool of Tears', 'A Caucus-Race and a Long Tale', 'The Rabbit Sends in a Little Bill', 'Advice from a Caterpillar', 'Pig and Pepper'].indexed) {
      b.write('<section><title><p>$name</p></title>');
      for (var k = 0; k < 6; k++) {
        for (final (j, t) in _text.split('\n').indexed) {
          if (i + k == 0) b.write('<p>$t</p>');
          if (i + k > 0 && (i + k * 3 + j) % 4 != 0) b.write('<p>${_again(t, i * 6 + k)}</p>');
        }
      }
      b.write('</section>');
    }
    b.write('</body></FictionBook>');
    final f = File(p.join(a.dir, 'alice.fb2'))..writeAsStringSync('$b');
    return (await Importer(a.lib).add([f.path])).added.single;
  }

  /// The same told differently, since speech for a sentence that was there before is there at once.
  static String _again(String t, int n) {
    const how = ['Then', 'And so', 'By and by', 'After a while', 'Once more', 'Later on', 'At last', 'Before long', 'Soon', 'Meanwhile', 'Again', 'All the same'], who = ['Alice', 'Ada', 'Zuri', 'Amara'];
    return t.replaceAll('Alice', who[n ~/ 12]).splitMapJoin(RegExp(r'(^|[.?!]”? )(“?)([A-Z])(?=[^.?!]*[.?!])'), onMatch: (m) => '${m[1]}${how[n % 12]}, ${m[2]}${m[3] == 'I' || m[3] == 'A' ? m[3] : m[3]!.toLowerCase()}');
  }

  /// Does what the words ask for, once the wait has begun.
  Future<void> act(App a) async {
    final n = a.narrator;
    if (words.contains('stuck') || words.contains('full')) {
      while (!n.speech.waiting) {
        await pass(50);
      }
      await pass(1500);
      voice.broken = true;
    }
    if (words.contains('fit')) unawaited(n.speech.fit(n.speech.voice?.engine ?? Engine.quick));
    if (words.contains('jump')) {
      while (!n.playing || n.waiting) {
        await pass(50);
      }
      voice.hurry = false;
      await pass(1200);
      await n.jump(3, 0);
    }
  }

  static const _text = '''Alice was beginning to get very tired of sitting by her sister on the bank, and of having nothing to do: once or twice she had peeped into the book her sister was reading, but it had no pictures or conversations in it, “and what is the use of a book,” thought Alice “without pictures or conversations?”
So she was considering in her own mind (as well as she could, for the hot day made her feel very sleepy and stupid), whether the pleasure of making a daisy-chain would be worth the trouble of getting up and picking the daisies, when suddenly a White Rabbit with pink eyes ran close by her.
There was nothing so very remarkable in that; nor did Alice think it so very much out of the way to hear the Rabbit say to itself, “Oh dear! Oh dear! I shall be late!”
But when the Rabbit actually took a watch out of its waistcoat-pocket, and looked at it, and then hurried on, Alice started to her feet.
She ran across the field after it, and was just in time to see it pop down a large rabbit-hole under the hedge. In another moment down went Alice after it.
The rabbit-hole went straight on like a tunnel for some way, and then dipped suddenly down. Either the well was very deep, or she fell very slowly.
“Well!” thought Alice to herself, “after such a fall as this, I shall think nothing of tumbling down stairs! How brave they will all think me at home!”
Down, down, down. Would the fall never come to an end? “I wonder how many miles I have fallen by this time?” she said aloud.''';
}

class _Voice implements NaturalSpeaker {
  _Voice(this.w);
  final DemoWait w;
  bool broken = false, hurry = true;

  @override
  Future<void> make(String text, int sid, String out, {String lang = 'en', (int, int)? at}) async {
    if (broken) throw StateError(w.words.contains('full') ? diskFull : 'no');
    final from = w.now(), ms = ((400 + text.length * 62) * w.scale).round();
    keepClip(out, Float32List(ms * 8), 8000, at: at);
    final took = ms / w.rate;
    if (hurry && w.speech.readyMs < w.minutes * 60000 && out.contains(RegExp(r'\w{20}\.flac$'))) {
      w._skipped += took;
    } else {
      await w.pass(max(0, took - (w.now() - from)));
    }
  }

  @override
  Future<void> stop() async {}
  @override
  Object? noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Packs extends PackStore {
  _Packs() : super('/nowhere');
  @override
  bool ready(Pack k) => true;
}

class _Deck implements Deck {
  _Deck(this.w);
  final DemoWait w;
  final _done = StreamController<void>.broadcast(), _at = StreamController<int>.broadcast();
  int _round = 0;
  double _left = 0, _speed = 1;
  int _from = 0;
  @override
  bool ended = false;
  @override
  Stream<int> get position => _at.stream;
  @override
  Stream<void> get done => _done.stream;
  @override
  Future<void> queue(String? path, {Duration breath = Duration.zero}) async {}
  @override
  Future<void> open(String path, {required double speed, required bool play}) async {
    ended = false;
    _speed = speed;
    _left = (await readClip(path)).ms.toDouble();
    if (play) await this.play();
  }

  @override
  Future<void> play() async {
    final round = ++_round;
    _from = w.now();
    unawaited(w.pass(_left / _speed).then((_) {
      if (round != _round) return;
      ended = true;
      _done.add(null);
    }));
  }

  @override
  Future<void> pause() async {
    _round++;
    _left = max(0, _left - (w.now() - _from) * _speed);
  }

  @override
  Future<void> rate(double speed) async => _speed = speed;
  @override
  Future<void> stop() => pause();
  @override
  Future<void> dispose() => pause();
}
