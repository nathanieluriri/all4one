import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:all4one/audio/ears.dart';
import 'package:all4one/audio/packs.dart';
import 'package:all4one/audio/punctuate.dart';
import 'package:all4one/audio/voices.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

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
    final said = await punctuate(packs.dir(Pack.points), [for (final (i, w) in words.indexed) ...[w, i * 300, i * 300 + 250]]);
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

/// Three samples of 24 kHz sound become two.
Float32List _to16k(Uint8List wav) {
  final from = Int16List.sublistView(wav, 44), out = Float32List(from.length ~/ 3 * 2);
  for (var i = 0; i < out.length; i++) {
    final at = i * 3 ~/ 2;
    out[i] = (i.isEven ? from[at] : (from[at] + from[at + 1]) / 2) / 32768;
  }
  return out;
}
