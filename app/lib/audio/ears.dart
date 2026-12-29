import 'dart:async';
import 'dart:ffi' show AllocatorAlloc, Int32, Int32Pointer, Pointer;
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:path/path.dart' as p;
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'give_back.dart';

/// A word heard in a recording, with its time in milliseconds.
typedef Heard = (String word, int start, int end);

/// Writes part of any sound file as the plain 16 kHz recording the model needs.
Future<void> decodeSound(String from, String out, {required int startMs, required int lengthMs}) async {
  final player = mk.Player();
  try {
    final n = player.platform! as mk.NativePlayer;
    for (final (k, v) in [
      ('ao', 'pcm'),
      ('ao-pcm-file', out),
      ('ao-pcm-waveheader', 'yes'),
      ('audio-samplerate', '16000'),
      ('audio-channels', 'mono'),
      ('audio-format', 's16'),
    ]) {
      await n.setProperty(k, v);
    }
    final end = player.stream.completed.firstWhere((v) => v);
    final bad = player.stream.error.first;
    unawaited(bad.then((_) {}, onError: (_) {}));
    await player.open(mk.Media(Uri.file(from).toString(), start: Duration(milliseconds: startMs), end: Duration(milliseconds: startMs + lengthMs)));
    await Future.any([end, bad.then((e) => throw StateError(e))]).timeout(const Duration(minutes: 4));
    await player.stop();
  } finally {
    await player.dispose();
  }
}

/// The speech recogniser, working away from the screen.
class Ears {
  Ears._(this._to, this._halt);
  final SendPort _to;

  /// Memory both sides can see, since the other one is too busy to hear.
  final Pointer<Int32> _halt;
  final _gone = Completer<void>();
  Completer<List<Heard>>? _job;
  void Function(double part)? _onPart;
  bool _stopping = false;

  static Future<Ears> start(String dir) async {
    final from = ReceivePort(), first = Completer<Object?>();
    final halt = calloc<Int32>();
    Ears? me;
    from.listen((m) {
      if (m == null) {
        from.close();
        calloc.free(halt);
        me?._ended();
      }
      if (!first.isCompleted) return first.complete(m);
      switch (m) {
        case final double d:
          me?._onPart?.call(d);
        case final List<Heard> words:
          me?._job?.complete(words);
        case final String e:
          me?._job?.completeError(StateError(e));
      }
    });
    await Isolate.spawn(_run, (from.sendPort, dir, max(1, min(4, Platform.numberOfProcessors ~/ 2)), halt.address), onExit: from.sendPort);
    final hello = await first.future;
    if (hello is! SendPort) throw StateError('$hello');
    return me = Ears._(hello, halt);
  }

  Future<List<Heard>> hear(String wav, void Function(double part) onPart) {
    if (_stopping) return Future.error(StateError('stopped'));
    _halt.value = 0;
    _onPart = onPart;
    final job = _job = Completer<List<Heard>>();
    _to.send(wav);
    return job.future;
  }

  /// Ends the job after a few more seconds of sound, with what it heard so far.
  void hush() {
    if (!_gone.isCompleted) _halt.value = 1;
  }

  void _ended() {
    _stopping = true;
    if (_job case final j? when !j.isCompleted) j.completeError(StateError('stopped'));
    _gone.complete();
  }

  /// Gives the memory of the model back.
  Future<void> stop() {
    if (!_stopping) {
      _stopping = true;
      hush();
      _to.send(null);
    }
    return _gone.future;
  }

  static void _run((SendPort, String, int, int) start) {
    final (to, dir, threads, at) = start;
    final halt = Pointer<Int32>.fromAddress(at);
    final sherpa.OfflineRecognizer model;
    try {
      sherpa.initBindings();
      final files = Directory(dir).listSync().map((f) => f.path).toList();
      String named(String k) => files.firstWhere((f) => p.basename(f).startsWith(k));
      model = sherpa.OfflineRecognizer(sherpa.OfflineRecognizerConfig(
        model: sherpa.OfflineModelConfig(
          transducer: sherpa.OfflineTransducerModelConfig(encoder: named('encoder'), decoder: named('decoder'), joiner: named('joiner')),
          tokens: named('tokens'),
          numThreads: threads,
          debug: false,
        ),
      ));
    } on Object catch (e) {
      to.send('$e');
      return;
    }
    final from = ReceivePort();
    to.send(from.sendPort);
    from.listen((m) {
      if (m == null) {
        model.free();
        giveBack();
        from.close();
        return;
      }
      try {
        to.send(_hear(model, m as String, to, halt));
      } on Object catch (e) {
        to.send('$e');
      }
    });
  }

  static const _rate = 16000;

  static List<Heard> _hear(sherpa.OfflineRecognizer model, String path, SendPort to, Pointer<Int32> halt) {
    final bytes = File(path).readAsBytesSync();
    final pcm = Int16List.sublistView(bytes, 44, 44 + (bytes.length - 44) ~/ 2 * 2);
    final out = <Heard>[];
    var at = 0;
    while (at < pcm.length && halt.value == 0) {
      final end = _cut(pcm, at);
      if (end - at > _rate ~/ 5) {
        final samples = Float32List(end - at);
        for (var i = 0; i < samples.length; i++) {
          samples[i] = pcm[at + i] / 32768;
        }
        final stream = model.createStream()..acceptWaveform(samples: samples, sampleRate: _rate);
        model.decode(stream);
        final r = model.getResult(stream);
        stream.free();
        _words(r.tokens, r.timestamps, at * 1000 ~/ _rate, (end - at) * 1000 ~/ _rate, out);
      }
      at = end;
      to.send(at / pcm.length);
    }
    return out;
  }

  /// Ends each piece in the quietest moment, 10 to 22 seconds in.
  static int _cut(Int16List pcm, int from) {
    const lo = _rate * 10, hi = _rate * 22, win = _rate ~/ 8;
    if (pcm.length - from <= hi) return pcm.length;
    var best = from + hi, low = double.infinity;
    for (var i = from + lo; i + win < from + hi; i += win ~/ 2) {
      var sum = 0.0;
      for (var k = i; k < i + win; k += 2) {
        sum += pcm[k] * pcm[k];
      }
      if (sum < low) {
        low = sum;
        best = i + win ~/ 2;
      }
    }
    return best;
  }

  static void _words(List<String> tokens, List<double> times, int base, int length, List<Heard> out) {
    final first = out.length;
    var word = '';
    var start = 0;
    void end(int at) {
      if (word.isNotEmpty) out.add((word, start, max(start + 60, at)));
      word = '';
    }

    for (final (i, t) in tokens.indexed) {
      final ms = base + (times[i] * 1000).round();
      final fresh = t.startsWith('▁') || t.startsWith(' ');
      if (fresh) end(ms);
      final part = t.replaceAll(RegExp('[▁ ]'), '');
      if (word.isEmpty) start = ms;
      word += part;
    }
    end(base + length);
    // A word before a pause ends with its own sound, not with the pause.
    for (var i = first; i < out.length; i++) {
      final (w, a, b) = out[i];
      out[i] = (w, a, min(b, a + 180 + w.length * 95));
    }
  }
}
