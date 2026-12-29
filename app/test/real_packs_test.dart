import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:all4one/audio/ears.dart';
import 'package:all4one/audio/level.dart';
import 'package:all4one/audio/narrator.dart';
import 'package:all4one/audio/packs.dart';
import 'package:all4one/audio/punctuate.dart';
import 'package:all4one/audio/voices.dart';
import 'package:all4one/data/db.dart';
import 'package:all4one/data/importer.dart';
import 'package:all4one/data/library.dart';
import 'package:all4one/data/settings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'silent_deck.dart';

/// Runs with the real models. A4_PACKS names the folder they are kept in; those
/// that are missing are downloaded into it the way the app does.
final _where = Platform.environment['A4_PACKS'];
final _skip = _where == null ? 'Set A4_PACKS to a folder for the voice packs (300 MB) to run this' : null;

const _heard = 'it was a bright cold morning when the letter came mister harris read it twice and put it down '
    'what does it say asked his wife from the door he did not answer at once i think he said at last that we shall have to go to london '
    'she looked at the rain on the window and sighed then we will go together';

int _mb() => ProcessInfo.currentRss >> 20;

void main() {
  final packs = PackStore(_where ?? '');
  late Directory dir;

  Future<void> need(Pack k) async {
    if (!await packs.download(k)) fail('${k.name}: ${packs.error(k)}');
  }

  setUpAll(() {
    if (_skip != null) return;
    // Quick from upstream takes its word list out of the app. The binding answers every download with an error,
    // unless it is told to leave them alone.
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null;
    dir = Directory.systemTemp.createTempSync('a4real');
    // The app has this library beside it. A test has to be shown where it is.
    final list = (jsonDecode(File('.dart_tool/package_config.json').readAsStringSync()) as Map)['packages'] as List;
    final at = Uri.parse(list.firstWhere((x) => (x as Map)['name'] == 'sherpa_onnx_linux')['rootUri'] as String).toFilePath();
    DynamicLibrary.open(p.join(at, 'linux', Abi.current() == Abi.linuxArm64 ? 'aarch64' : 'x64', 'libsherpa-onnx-c-api.so'));
  });
  tearDownAll(() => _skip != null ? null : dir.deleteSync(recursive: true));

  test('the punctuation pack installs, and gives a transcript capitals and full stops', () async {
    final steps = <PackStep>{};
    packs.addListener(() {
      if (packs.progress(Pack.points) case final s?) steps.add(s.step);
    });
    await need(Pack.points);
    debugPrint('steps: ${steps.map((s) => s.name).join(', ')}');
    final words = _heard.split(' ');
    final said = await punctuate(packs.dir(Pack.points), [for (final (i, w) in words.indexed) ...[w, i * 300, i * 300 + 250]], (_) {});
    final text = [for (var i = 0; i < said.length; i += 3) said[i]].join(' ');
    debugPrint('before: $_heard\nafter:  $text');
    expect(said.length, words.length * 3);
    expect(text, startsWith('It was a bright cold morning'));
    expect('.'.allMatches(text).length + '?'.allMatches(text).length, greaterThan(2));
    expect(text, contains('London'));
  }, timeout: const Timeout(Duration(minutes: 10)), skip: _skip);

  test('four books opened and closed leave no model behind', () async {
    await need(Pack.voices);
    final seen = <int>[];
    debugPrint('speaker: ${_mb()} MB before');
    for (var i = 1; i <= 4; i++) {
      final s = await NaturalSpeaker.start(packs.dir(Pack.voices));
      final out = p.join(dir.path, 'said$i.wav');
      await s.make('The lamp was lit before the rain began, and nobody in the house had noticed.', 3, out);
      expect((await readClip(out)).ms, greaterThan(2000));
      final loaded = _mb();
      await s.stop();
      await expectLater(s.make('Too late.', 3, out), throwsStateError);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      seen.add(_mb());
      debugPrint('speaker: round $i, $loaded MB with the model, ${seen.last} MB after');
    }
    expect(seen.last - seen.first, lessThan(120));
  }, timeout: const Timeout(Duration(minutes: 20)), skip: _skip);

  test('Quick says the first sentences of Alice with less than 3 % of the words wrong', () async {
    await need(Pack.quick);
    await need(Pack.ears);
    final text = File('../docs/specs/tools/alice.txt').readAsLinesSync(), v = await NaturalSpeaker.start(packs.dir(Pack.quick)), e = await Ears.start(packs.dir(Pack.ears));
    var wrong = 0, all = 0, ms = 0, took = 0, bytes = 0;
    for (final (i, t) in text.indexed) {
      final flac = p.join(dir.path, 'alice$i.flac'), wav = p.join(dir.path, 'alice$i.wav'), watch = Stopwatch()..start();
      await v.make(t, 0, flac);
      took += watch.elapsedMilliseconds;
      ms += (await readClip(flac)).ms;
      bytes += File(flac).lengthSync();
      await v.make(t, 0, wav);
      writeWav(wav, _to16k(File(wav).readAsBytesSync()), 16000);
      final said = _plain(t), heard = _plain((await e.hear(wav, (_) {})).map((w) => w.$1).join(' ')), off = _off(said, heard);
      wrong += off;
      all += said.length;
      if (off > 0) debugPrint('$off off: ${heard.join(' ')}');
    }
    await v.stop();
    await e.stop();
    debugPrint('Quick: $wrong of $all words wrong, ${(ms / 1000).toStringAsFixed(1)} s of speech in ${(took / 1000).toStringAsFixed(1)} s, FLAC is ${(bytes / ms / 48 * 100).round()} % of WAV, $bytes bytes');
    expect(wrong / all, lessThan(.03));
  }, timeout: const Timeout(Duration(minutes: 10)), skip: _skip);

  test('a model that was cut short is told, and never loaded', () async {
    await need(Pack.quick);
    final mine = PackStore(p.join(dir.path, 'cut')), store = Store(p.join(dir.path, 'cut.db')), lib = Library(store, p.join(dir.path, 'books'), Settings(store));
    Directory(mine.dir(Pack.quick)).createSync(recursive: true);
    for (final f in Directory(packs.dir(Pack.quick)).listSync().whereType<File>()) {
      f.copySync(p.join(mine.dir(Pack.quick), p.basename(f.path)));
    }
    await mine.vouch(Pack.quick);
    final book = File(p.join(dir.path, 'one.md'))..writeAsStringSync('# One\n\nThe rain had stopped.\n');
    final item = (await Importer(lib).add([book.path])).added.single;
    lib.settings
      ..set('voice', 'q_tobi')
      ..note('voiceSpeed.kitten.threads', 2);
    // The copy upstream has another name for it.
    final model = [for (final f in const ['model.onnx', 'model.fp32.onnx']) File(p.join(mine.dir(Pack.quick), f))].singleWhere((f) => f.existsSync()), n = Narrator(lib, lib.settings, mine, p.join(dir.path, 'speech'), deck: () => SilentDeck(() => 0, 1));
    final watch = Stopwatch()..start();
    expect(await mine.sound(Pack.quick), isTrue);
    debugPrint('looking at ${model.lengthSync() >> 20} MB took ${watch.elapsedMilliseconds} ms');
    model.openSync(mode: FileMode.append)
      ..truncateSync(model.lengthSync() ~/ 2)
      ..closeSync();
    await n.start(item);
    expect(n.problem, startsWith('The files of the Quick voices are damaged'));
    expect((n.playing, n.speech.broken), (false, Pack.quick));
    await n.shutDown();
    store.close();
  }, timeout: const Timeout(Duration(minutes: 10)), skip: _skip);

  test('all voices are equally loud, and none is cut off at the top', () async {
    final all = <double>[];
    for (final e in [Engine.quick, Engine.world, Engine.natural]) {
      await need(e.pack!);
      final s = await NaturalSpeaker.start(packs.dir(e.pack!));
      for (final v in voicesOf(e)) {
        final out = p.join(dir.path, 'loud.wav');
        await s.make('In another moment down went Alice after it, never once considering how in the world she was to get out again.', v.sid, out);
        final pcm = Int16List.sublistView(File(out).readAsBytesSync(), 44), rate = ByteData.sublistView(File(out).readAsBytesSync()).getUint32(24, Endian.little);
        all.add(loudnessOf(Float32List.fromList([for (final x in pcm) x / 32768]), rate)!);
        expect(pcm.map((x) => x.abs()).reduce(max), lessThan(29500), reason: v.name);
      }
      await s.stop();
    }
    debugPrint('loudness: ${all.reduce(min).toStringAsFixed(1)} to ${all.reduce(max).toStringAsFixed(1)} LUFS');
    expect(all.reduce(max) - all.reduce(min), lessThan(2));
  }, timeout: const Timeout(Duration(minutes: 20)), skip: _skip);

  test('titles and short cries can be understood in Quick, and begin softly', () async {
    await need(Pack.quick);
    await need(Pack.ears);
    final v = await NaturalSpeaker.start(packs.dir(Pack.quick)), e = await Ears.start(packs.dir(Pack.ears));
    for (final (name, list) in const [
      ('titles', ['Chapter One', 'Prologue', 'Introduction', 'Part Two', 'The Long Road', 'The Letter', 'A New Friend', 'The Storm', 'The Pool of Tears', 'Pig and Pepper', 'A Mad Tea-Party', 'Who Stole the Tarts']), //
      ('cries', ['Why?', 'Yes!', 'Stop!', 'Run!', 'Wait!', 'Never!', 'Please!', 'Come here!', 'Good morning!', 'Thank you!', 'Are you sure?', 'Look!', '--oh, dear me, no.']),
    ]) {
      var wrong = 0, all = 0;
      for (final sid in [0, 1]) {
        for (final t in list) {
          final wav = p.join(dir.path, 'short.wav');
          await v.make(t, sid, wav);
          final x = _to16k(File(wav).readAsBytesSync());
          expect(x.take(160).map((s) => s.abs()).reduce(max), lessThan(.02), reason: '$t begins with a click');
          writeWav(wav, Float32List(x.length + 9600)..setAll(4800, x), 16000);
          final heard = (await e.hear(wav, (_) {})).map((w) => w.$1).join(' ');
          final off = _off(_plain(t), _plain(heard));
          if (off > 0) debugPrint('$t: $heard');
          wrong += off;
          all += _plain(t).length;
        }
      }
      debugPrint('$name: $wrong of $all words wrong');
      expect(wrong / all, lessThan(.15), reason: name);
    }
    await v.stop();
    await e.stop();
  }, timeout: const Timeout(Duration(minutes: 10)), skip: _skip);

  test('every made voice speaks, women higher than men', () async {
    for (final e in [Engine.quick, Engine.world]) {
      await need(e.pack!);
      final s = await NaturalSpeaker.start(packs.dir(e.pack!)), pitch = <int, double>{};
      for (final v in voicesOf(e)) {
        final out = p.join(dir.path, '${v.id}.wav');
        await s.make('So suddenly that Alice had not a moment to think about stopping herself before she found herself falling down a very deep well.', v.sid, out);
        final wav = File(out).readAsBytesSync();
        pitch[v.sid] = _pitch(Int16List.sublistView(wav, 44), ByteData.sublistView(wav).getUint32(24, Endian.little));
        debugPrint('${v.name}: ${pitch[v.sid]!.round()} Hz, ${(await readClip(out)).ms} ms');
      }
      await s.stop();
      bool man(int sid) => e == Engine.quick ? sid.isEven : sid > 4;
      final men = [for (final x in pitch.entries) if (man(x.key)) x.value], women = [for (final x in pitch.entries) if (!man(x.key)) x.value];
      expect(men.reduce(max), lessThan(women.reduce(min)));
    }
  }, timeout: const Timeout(Duration(minutes: 10)), skip: _skip);

  test('Worldwide reads other languages, and odd signs do not stop it', () async {
    await need(Pack.world);
    final s = await NaturalSpeaker.start(packs.dir(Pack.world));
    for (final (lang, t) in const [
      ('fr', 'Longtemps, je me suis couché de bonne heure.'), ('de', 'Alles Glück ist gleich, jedes Unglück ist es auf seine Weise.'), ('ja', '吾輩は猫である。名前はまだ無い。'), ('ar', 'يولد جميع الناس أحرارا متساوين في الكرامة والحقوق.'), //
      ('hi', 'सभी मनुष्य जन्म से स्वतंत्र हैं।'), ('en', 'It cost £5 (or 6 €) ☃ in 1984 … 🙂'), //
    ]) {
      final out = p.join(dir.path, 'world.flac');
      await s.make(t, 0, out, lang: lang);
      final c = await readClip(out);
      debugPrint('$lang: ${c.ms} ms, ${File(out).lengthSync()} bytes');
      expect(c.ms, greaterThan(1200), reason: lang);
    }
    await s.stop();
  }, timeout: const Timeout(Duration(minutes: 10)), skip: _skip);

  test('four chapters heard leave no recogniser behind', () async {
    await need(Pack.ears);
    final wav = _to16k(File(p.join(dir.path, 'said1.wav')).readAsBytesSync());
    final path = p.join(dir.path, 'hear.wav');
    writeWav(path, wav, 16000);
    final seen = <int>[];
    debugPrint('recogniser: ${_mb()} MB before');
    for (var i = 1; i <= 4; i++) {
      final e = await Ears.start(packs.dir(Pack.ears));
      final words = await e.hear(path, (_) {});
      expect(words.map((w) => w.$1).join(' ').toLowerCase(), contains('rain began'));
      final loaded = _mb();
      await e.stop();
      await Future<void>.delayed(const Duration(milliseconds: 500));
      seen.add(_mb());
      debugPrint('recogniser: round $i, $loaded MB with the model, ${seen.last} MB after');
    }
    expect(seen.last - seen.first, lessThan(120));
  }, timeout: const Timeout(Duration(minutes: 10)), skip: _skip);

  test('hush ends a long recording early', () async {
    await need(Pack.ears);
    final one = _to16k(File(p.join(dir.path, 'said1.wav')).readAsBytesSync()), all = Float32List(one.length * 40);
    for (var i = 0; i < 40; i++) {
      all.setAll(i * one.length, one);
    }
    final path = p.join(dir.path, 'long.wav'), e = await Ears.start(packs.dir(Pack.ears));
    writeWav(path, all, 16000);
    final whole = (await e.hear(path, (_) {})).length;
    final cut = (await e.hear(path, (_) => e.hush())).length;
    expect(cut, lessThan(whole / 3));
    await e.stop();
  }, timeout: const Timeout(Duration(minutes: 10)), skip: _skip);
}

List<String> _plain(String t) => [for (final w in t.toLowerCase().replaceAll(RegExp("[^a-z' ]"), ' ').split(' ')) if (w.replaceAll(RegExp("^'+|'+\$"), '') case final x when x.isNotEmpty) x];

/// How many words have to be changed, added or left out.
int _off(List<String> a, List<String> b) {
  var row = List.generate(b.length + 1, (i) => i);
  for (final (i, x) in a.indexed) {
    final next = [i + 1];
    for (final (j, y) in b.indexed) {
      next.add([row[j + 1] + 1, next[j] + 1, row[j] + (x == y ? 0 : 1)].reduce(min));
    }
    row = next;
  }
  return row.last;
}

/// The middle pitch of a voice in Hz.
double _pitch(Int16List x, int rate) {
  final n = rate ~/ 25, all = <double>[];
  for (var at = 0; at + 2 * n < x.length; at += n) {
    double like(int by) {
      var sum = 0.0;
      for (var i = at; i < at + n; i++) {
        sum += x[i] * x[i + by];
      }
      return sum;
    }

    final own = like(0);
    if (own / n < 1e6) continue;
    var best = 0, most = 0.0;
    for (var by = rate ~/ 400; by < rate ~/ 60 && by < n; by++) {
      final v = like(by);
      if (v > most) (best, most) = (by, v);
    }
    if (most > own * .5) all.add(rate / best);
  }
  all.sort();
  return all[all.length ~/ 2];
}

/// Three samples of 24 kHz sound become two.
Float32List _to16k(Uint8List wav) {
  final from = Int16List.sublistView(wav, 44), out = Float32List(from.length ~/ 3 * 2);
  for (var i = 0; i < out.length; i++) {
    final at = i * 3 ~/ 2;
    out[i] = (i.isEven ? from[at] : (from[at] + from[at + 1]) / 2) / 32768;
  }
  return out;
}
