import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'give_back.dart';
import 'say.dart';

class Voice {
  const Voice(this.id, this.name, this.accent, {this.sid = -1});
  final String id, name, accent;

  /// Its number in the Kokoro pack, or -1 for a voice of the system.
  final int sid;
  bool get natural => sid >= 0;
}

const naturalVoices = [
  Voice('af_heart', 'Heart', 'US English', sid: 3),
  Voice('af_bella', 'Bella', 'US English', sid: 2),
  Voice('af_nicole', 'Nicole', 'US English, whispered', sid: 6),
  Voice('af_sarah', 'Sarah', 'US English', sid: 9),
  Voice('af_nova', 'Nova', 'US English', sid: 7),
  Voice('am_michael', 'Michael', 'US English', sid: 16),
  Voice('am_fenrir', 'Fenrir', 'US English', sid: 14),
  Voice('am_puck', 'Puck', 'US English', sid: 18),
  Voice('bf_emma', 'Emma', 'British English', sid: 21),
  Voice('bf_isabella', 'Isabella', 'British English', sid: 22),
  Voice('bm_george', 'George', 'British English', sid: 26),
  Voice('bm_fable', 'Fable', 'British English', sid: 25),
];

/// A spoken sentence as a sound file, with where its quiet parts are.
class Clip {
  const Clip(this.path, this.ms, this.quiet, [this.weights]);
  final String path;
  final int ms;
  final List<(int, int)> quiet;

  /// How long each word is compared with the others, when the voice knows.
  final List<double>? weights;
}

/// Voices that come with the device: Android's and Windows' own, and espeak-ng
/// on Linux when it is installed.
abstract final class SystemVoices {
  static const _channel = MethodChannel('all4one/speech');
  static List<Voice>? _all;

  static Future<List<Voice>> all() async {
    if (_all != null) return _all!;
    try {
      if (Platform.isLinux) {
        final has = await Process.run('espeak-ng', ['--version']);
        return _all = has.exitCode == 0
            ? const [Voice('sys:en-us', 'espeak US', 'Built into Linux, robotic'), Voice('sys:en-gb', 'espeak UK', 'Built into Linux, robotic')]
            : const [];
      }
      final list = await _channel.invokeListMethod<Map<Object?, Object?>>('voices') ?? const [];
      return _all = [for (final v in list) Voice('sys:${v['id']}', '${v['name']}', '${v['lang']}')];
    } on Object {
      return _all = const [];
    }
  }

  static Future<void> make(String text, String voice, String out) async {
    final id = voice.startsWith('sys:') ? voice.substring(4) : '';
    if (Platform.isLinux) {
      final r = await Process.run('espeak-ng', ['-v', id.isEmpty ? 'en-us' : id, '-s', '160', '-w', out, '--', text]);
      if (r.exitCode != 0) throw ProcessException('espeak-ng', const [], '${r.stderr}');
    } else {
      await _channel.invokeMethod<void>('say', {'text': text, 'voice': id, 'path': out});
    }
  }
}

class _Ask {
  _Ask(this.id, this.text, this.sid, this.out);
  final int id, sid;
  final String text, out;
}

/// Runs the Kokoro model away from the screen's own work.
class NaturalSpeaker {
  NaturalSpeaker._(this._to);
  final SendPort _to;
  final _queue = <(_Ask, Completer<void>)>[];
  (_Ask, Completer<void>)? _now;
  final _gone = Completer<void>();
  bool _stopping = false;
  int _next = 0;

  static Future<NaturalSpeaker> start(String dir) async {
    final from = ReceivePort(), first = Completer<Object?>();
    NaturalSpeaker? me;
    from.listen((m) {
      if (m == null) {
        from.close();
        me?._ended();
      }
      if (!first.isCompleted) return first.complete(m);
      if (m case (final int _, final String? error)) me?._done(error);
    });
    final threads = max(1, min(4, Platform.numberOfProcessors ~/ 2));
    await Isolate.spawn(_run, (from.sendPort, dir, threads), onExit: from.sendPort);
    final hello = await first.future;
    if (hello is! SendPort) throw StateError('$hello');
    return me = NaturalSpeaker._(hello);
  }

  Future<void> make(String text, int sid, String out) {
    if (_stopping) return Future.error(StateError('stopped'));
    final c = Completer<void>();
    _queue.add((_Ask(_next++, text, sid, out), c));
    _feed();
    return c.future;
  }

  void _feed() {
    if (_now != null || _queue.isEmpty) return;
    _to.send((_now = _queue.removeAt(0)).$1);
  }

  void _done(String? error) {
    final c = _now?.$2;
    _now = null;
    error == null ? c?.complete() : c?.completeError(StateError(error));
    _feed();
  }

  void _ended() {
    _stopping = true;
    for (final (_, c) in [?_now, ..._queue]) {
      c.completeError(StateError('stopped'));
    }
    _now = null;
    _queue.clear();
    _gone.complete();
  }

  /// Finishes the sentence it is at, then gives the memory of the model back.
  Future<void> stop() {
    if (!_stopping) {
      _stopping = true;
      for (final (_, c) in _queue) {
        c.completeError(StateError('stopped'));
      }
      _queue.clear();
      _to.send(null);
    }
    return _gone.future;
  }

  static void _run((SendPort, String, int) start) {
    final (to, dir, threads) = start;
    final sherpa.OfflineTts tts;
    final lists = <bool, Lexicon>{};
    final Lexicon Function(bool british) lexicon;
    try {
      sherpa.initBindings();
      String at(String n) => p.join(dir, n);
      lexicon = (gb) => lists[gb] ??= Lexicon.read(at(gb ? 'lexicon-gb-en.txt' : 'lexicon-us-en.txt'), british: gb);
      tts = sherpa.OfflineTts(sherpa.OfflineTtsConfig(
        model: sherpa.OfflineTtsModelConfig(
          kokoro: sherpa.OfflineTtsKokoroModelConfig(
            model: at('model.int8.onnx'),
            voices: at('voices.bin'),
            tokens: at('tokens.txt'),
            lexicon: at('lexicon-us-en.txt'),
          ),
          numThreads: threads,
          debug: false,
        ),
        maxNumSentences: 1,
      ));
    } on Object catch (e) {
      to.send('$e');
      return;
    }
    final from = ReceivePort();
    to.send(from.sendPort);
    from.listen((m) {
      if (m == null) {
        tts.free();
        giveBack();
        from.close();
        return;
      }
      final a = m as _Ask;
      try {
        final said = lexicon(a.sid >= 20).say(a.text);
        if (said.sounds.isEmpty) throw StateError('nothing to say');
        final audio = tts.generateWithConfig(text: '', config: sherpa.OfflineTtsGenerationConfig(sid: a.sid, phonemeCodepoints: [said.sounds.runes.toList()]));
        if (audio.samples.isEmpty) throw StateError('no sound');
        File('${a.out}.words').writeAsStringSync(said.weights.join(' '));
        writeWav(a.out, _trim(audio.samples, audio.sampleRate, a.text), audio.sampleRate);
        to.send((a.id, null));
      } on Object catch (e) {
        to.send((a.id, '$e'));
      }
    });
  }
}

/// Takes off the silence around a sentence and puts back a natural pause.
Float32List _trim(Float32List s, int rate, String text) {
  var a = 0, z = s.length;
  while (a < z && s[a].abs() < .008) {
    a++;
  }
  while (z > a && s[z - 1].abs() < .008) {
    z--;
  }
  final part = RegExp(r'[,;:—][”"’]?$').hasMatch(text.trim());
  final lead = rate ~/ 25, tail = (rate * (part ? .16 : .34)).round();
  final from = max(0, a - lead), to = min(s.length, z + rate ~/ 50);
  return Float32List(to - from + tail)..setRange(0, to - from, s, from);
}

void writeWav(String path, Float32List samples, int rate) {
  final n = samples.length;
  final b = ByteData(44 + n * 2);
  void tag(int at, String s) {
    for (var i = 0; i < 4; i++) {
      b.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  const e = Endian.little;
  tag(0, 'RIFF');
  b.setUint32(4, 36 + n * 2, e);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  b
    ..setUint32(16, 16, e)
    ..setUint16(20, 1, e)
    ..setUint16(22, 1, e)
    ..setUint32(24, rate, e)
    ..setUint32(28, rate * 2, e)
    ..setUint16(32, 2, e)
    ..setUint16(34, 16, e);
  tag(36, 'data');
  b.setUint32(40, n * 2, e);
  for (var i = 0; i < n; i++) {
    b.setInt16(44 + i * 2, (samples[i].clamp(-1.0, 1.0) * 32767).round(), e);
  }
  File('$path.part')
    ..writeAsBytesSync(b.buffer.asUint8List())
    ..renameSync(path);
}

/// Reads a sound file's length and its quiet stretches.
Future<Clip> readClip(String path) => Isolate.run(() {
      final bytes = File(path).readAsBytesSync(), v = ByteData.sublistView(bytes), known = File('$path.words');
      final weights = known.existsSync() ? [for (final w in known.readAsStringSync().split(' ')) ?double.tryParse(w)] : null;
      var at = 12, rate = 24000, channels = 1, bits = 16, data = 44, size = max(0, bytes.length - 44);
      while (at + 8 <= bytes.length) {
        final id = String.fromCharCodes(bytes, at, at + 4), len = v.getUint32(at + 4, Endian.little);
        if (id == 'fmt ') {
          channels = v.getUint16(at + 10, Endian.little);
          rate = v.getUint32(at + 12, Endian.little);
          bits = v.getUint16(at + 22, Endian.little);
        } else if (id == 'data') {
          data = at + 8;
          size = min(len, bytes.length - data);
          break;
        }
        at += 8 + len + (len & 1);
      }
      if (bits != 16) return Clip(path, size * 1000 ~/ max(1, rate * channels * bits ~/ 8), const [], weights);
      final step = rate ~/ 100 * channels, n = size ~/ 2 ~/ max(1, step);
      final loud = List.filled(n, 0.0);
      var top = 0.0;
      for (var i = 0; i < n; i++) {
        var sum = 0.0;
        for (var k = 0; k < step; k += channels) {
          final s = v.getInt16(data + (i * step + k) * 2, Endian.little) / 32768;
          sum += s * s;
        }
        loud[i] = sqrt(sum / (step / channels));
        top = max(top, loud[i]);
      }
      final floor = max(.004, top * .045);
      final quiet = <(int, int)>[];
      var from = -1;
      for (var i = 0; i <= n; i++) {
        final still = i < n && loud[i] < floor;
        if (still && from < 0) from = i;
        if (!still && from >= 0) {
          if (i - from >= 7 || from == 0 || i == n) quiet.add((from * 10, i * 10));
          from = -1;
        }
      }
      return Clip(path, n * 10, quiet, weights);
    });
