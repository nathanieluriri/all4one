import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../data/lang.dart';
import 'flac.dart';
import 'give_back.dart';
import 'language.dart';
import 'level.dart';
import 'packs.dart';
import 'say.dart';

/// Who makes the speech.
enum Engine {
  quick,
  natural,
  world,
  system;

  String get title => t('voice.engine.$name');

  Pack? get pack => switch (this) { quick => Pack.quick, natural => Pack.voices, world => Pack.world, system => null };

  /// Which one the files in [dir] are for.
  static Engine at(String dir) => File(p.join(dir, 'tts.json')).existsSync()
      ? world
      : File(p.join(dir, 'lexicon-gb-en.txt')).existsSync()
          ? natural
          : quick;
}

class Voice {
  const Voice(this.id, this._name, this._accent, {this.sid = -1, this.engine = Engine.system, this.lang = 'en', this.nth = 0});
  final String id, _name, _accent;

  /// A name, or the key of a text.
  String get name => _own(_name);
  String get accent => _own(_accent);
  String _own(String s) => s.startsWith('voice.') ? t(s, {'n': nth, 'language': languageName(lang)}) : s;

  /// The code of its language, like "fr" or "pt-BR".
  final String lang;
  final Engine engine;

  /// Its number in the pack, or -1 for a voice of the system.
  final int sid;

  /// Which one it is of those that speak its language, when it has no name.
  final int nth;
  bool get made => engine != Engine.system;
  bool speaks(String code) => lang.toLowerCase().split(RegExp('[-_]')).first == code;
}

const quickVoices = [
  Voice('q_tobi', 'Tobi', 'voice.accent.us', sid: 0, engine: Engine.quick),
  Voice('q_ada', 'Ada', 'voice.accent.us', sid: 1, engine: Engine.quick),
  Voice('q_femi', 'Femi', 'voice.accent.us', sid: 2, engine: Engine.quick),
  Voice('q_zuri', 'Zuri', 'voice.accent.us', sid: 3, engine: Engine.quick),
  Voice('q_musa', 'Musa', 'voice.accent.us', sid: 4, engine: Engine.quick),
  Voice('q_amara', 'Amara', 'voice.accent.us', sid: 5, engine: Engine.quick),
  Voice('q_leo', 'Leo', 'voice.accent.us', sid: 6, engine: Engine.quick),
  Voice('q_nia', 'Nia', 'voice.accent.us', sid: 7, engine: Engine.quick),
];

const naturalVoices = [
  Voice('af_heart', 'Heart', 'voice.accent.us', sid: 3, engine: Engine.natural),
  Voice('af_bella', 'Bella', 'voice.accent.us', sid: 2, engine: Engine.natural),
  Voice('af_nicole', 'Nicole', 'voice.accent.usWhisper', sid: 6, engine: Engine.natural),
  Voice('af_sarah', 'Sarah', 'voice.accent.us', sid: 9, engine: Engine.natural),
  Voice('af_nova', 'Nova', 'voice.accent.us', sid: 7, engine: Engine.natural),
  Voice('am_michael', 'Michael', 'voice.accent.us', sid: 16, engine: Engine.natural),
  Voice('am_fenrir', 'Fenrir', 'voice.accent.us', sid: 14, engine: Engine.natural),
  Voice('am_puck', 'Puck', 'voice.accent.us', sid: 18, engine: Engine.natural),
  Voice('bf_emma', 'Emma', 'voice.accent.british', sid: 21, engine: Engine.natural),
  Voice('bf_isabella', 'Isabella', 'voice.accent.british', sid: 22, engine: Engine.natural),
  Voice('bm_george', 'George', 'voice.accent.british', sid: 26, engine: Engine.natural),
  Voice('bm_fable', 'Fable', 'voice.accent.british', sid: 25, engine: Engine.natural),
];

const worldVoices = [
  Voice('w_lina', 'Lina', 'voice.accent.world', sid: 0, engine: Engine.world),
  Voice('w_sofia', 'Sofia', 'voice.accent.world', sid: 1, engine: Engine.world),
  Voice('w_hana', 'Hana', 'voice.accent.world', sid: 2, engine: Engine.world),
  Voice('w_ines', 'Ines', 'voice.accent.world', sid: 3, engine: Engine.world),
  Voice('w_marta', 'Marta', 'voice.accent.world', sid: 4, engine: Engine.world),
  Voice('w_omar', 'Omar', 'voice.accent.world', sid: 5, engine: Engine.world),
  Voice('w_luca', 'Luca', 'voice.accent.world', sid: 6, engine: Engine.world),
  Voice('w_kofi', 'Kofi', 'voice.accent.world', sid: 7, engine: Engine.world),
  Voice('w_anton', 'Anton', 'voice.accent.world', sid: 8, engine: Engine.world),
  Voice('w_mateo', 'Mateo', 'voice.accent.world', sid: 9, engine: Engine.world),
];

const madeVoices = [...quickVoices, ...naturalVoices, ...worldVoices];
Iterable<Voice> voicesOf(Engine e) => madeVoices.where((v) => v.engine == e);

/// A spoken sentence as a sound file, with where its quiet parts are.
class Clip {
  const Clip(this.path, this.ms, this.quiet, [this.weights]);
  final String path;
  final int ms;
  final List<(int, int)> quiet;

  /// How long each word is compared with the others, when the voice knows.
  final List<double>? weights;
}

/// The text called [key] for what people hold: a phone, or a computer.
String tHere(String key, [Map<String, Object> fill = const {}]) => t('$key.${Platform.isAndroid ? 'phone' : 'computer'}', fill);

/// Voices that come with the device: Android's and Windows' own, and espeak-ng
/// on Linux when it is installed.
abstract final class SystemVoices {
  static const _channel = MethodChannel('all4one/speech');
  static List<Voice>? _all;
  static String _said = '';

  static Future<List<Voice>> all() async {
    if (_all != null && _said == Lang.code) return _all!;
    _said = Lang.code;
    try {
      if (Platform.isLinux) {
        final has = await Process.run('espeak-ng', ['--version']);
        return _all = has.exitCode == 0
            ? const [Voice('sys:en-us', 'espeak US', 'voice.accent.linux'), Voice('sys:en-gb', 'espeak UK', 'voice.accent.linux')]
            : const [];
      }
      final list = await _channel.invokeListMethod<Map<Object?, Object?>>('voices', {'lang': _said}) ?? const [];
      return _all = [for (final v in list) Voice('sys:${v['id']}', '${v['name'] ?? 'voice.nth'}', '${v['lang']}', lang: '${v['tag'] ?? v['lang']}', nth: v['n'] as int? ?? 0)];
    } on Object {
      return _all = const [];
    }
  }

  /// The first one that speaks [lang], which is a code like "fr".
  static Future<Voice?> speaking(String lang) async {
    final all = await SystemVoices.all();
    final hit = all.where((v) => v.speaks(lang)).firstOrNull;
    if (hit != null || !Platform.isLinux || all.isEmpty) return hit;
    final r = await Process.run('espeak-ng', ['--voices=$lang']);
    return r.exitCode == 0 && '${r.stdout}'.trim().contains('\n') ? Voice('sys:$lang', 'voice.espeak', 'voice.accent.linux', lang: lang) : null;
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
  _Ask(this.id, this.text, this.sid, this.out, this.lang, this.at);
  final int id, sid;
  final String text, out, lang;
  final (int, int)? at;
}

/// Runs a voice model away from the screen's own work.
class NaturalSpeaker {
  NaturalSpeaker._(this._to);
  final SendPort _to;
  final _queue = <(_Ask, Completer<void>)>[];
  (_Ask, Completer<void>)? _now;
  final _gone = Completer<void>();
  bool _stopping = false;
  int _next = 0;

  /// How many threads it takes when nobody has measured what is best.
  static int get someThreads => max(1, min(4, Platform.numberOfProcessors ~/ 2));

  static Future<NaturalSpeaker> start(String dir, {int? threads}) async {
    // The copy of Quick from upstream comes without the word list.
    final words = Engine.at(dir) == Engine.quick && !File(p.join(dir, 'lexicon-us-en.txt')).existsSync() ? (await rootBundle.load('assets/voices/words-us.txt.gz')).buffer.asUint8List() : null;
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
    await Isolate.spawn(_run, (from.sendPort, dir, threads ?? someThreads, words), onExit: from.sendPort);
    final hello = await first.future;
    if (hello is! SendPort) throw StateError('$hello');
    return me = NaturalSpeaker._(hello);
  }

  /// Speaks [text] into the file [out]. [at] is its place in the book, a section and
  /// an offset, which is kept beside it.
  Future<void> make(String text, int sid, String out, {String lang = 'en', (int, int)? at}) {
    if (_stopping) return Future.error(StateError('stopped'));
    final c = Completer<void>();
    _queue.add((_Ask(_next++, text, sid, out, lang, at), c));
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

  static void _run((SendPort, String, int, Uint8List?) start) {
    final (to, dir, threads, words) = start;
    final sherpa.OfflineTts tts;
    final lists = <bool, Lexicon>{}, engine = Engine.at(dir);
    final Lexicon Function(bool british) lexicon;
    try {
      sherpa.initBindings();
      String at(String n) => p.join(dir, n);
      String model() => at(const ['model.onnx', 'model.int8.onnx', 'model.fp32.onnx'].firstWhere((n) => File(at(n)).existsSync()));
      lexicon = (gb) => lists[gb] ??= words != null ? Lexicon.parse(utf8.decode(gzip.decode(words))) : Lexicon.read(at(gb ? 'lexicon-gb-en.txt' : 'lexicon-us-en.txt'), british: gb);
      tts = sherpa.OfflineTts(sherpa.OfflineTtsConfig(
        model: sherpa.OfflineTtsModelConfig(
          kokoro: engine != Engine.natural
              ? const sherpa.OfflineTtsKokoroModelConfig()
              : sherpa.OfflineTtsKokoroModelConfig(model: model(), voices: at('voices.bin'), tokens: at('tokens.txt'), lexicon: at('lexicon-us-en.txt')),
          kitten: engine != Engine.quick ? const sherpa.OfflineTtsKittenModelConfig() : sherpa.OfflineTtsKittenModelConfig(model: model(), voices: at('voices.bin'), tokens: at('tokens.txt')),
          supertonic: engine != Engine.world
              ? const sherpa.OfflineTtsSupertonicModelConfig()
              : sherpa.OfflineTtsSupertonicModelConfig(
                  durationPredictor: at('duration_predictor.int8.onnx'),
                  textEncoder: at('text_encoder.int8.onnx'),
                  vectorEstimator: at('vector_estimator.int8.onnx'),
                  vocoder: at('vocoder.int8.onnx'),
                  ttsJson: at('tts.json'),
                  unicodeIndexer: at('unicode_indexer.bin'),
                  voiceStyle: at('voice.bin'),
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

    void say(_Ask a) {
      final said = engine == Engine.world ? null : lexicon(engine == Engine.natural && a.sid >= 20).say(a.text);
      final sounds = said == null || engine == Engine.natural ? said?.sounds : quickEnd(quickSounds(said.sounds));
      // Signs that nobody can say are a short pause, so the reading goes on.
      if (sounds != null && sounds.isEmpty) return keepClip(a.out, Float32List(6000), 24000, at: a.at);
      final audio = tts.generateWithConfig(
        text: sounds == null ? worldText(a.text, a.lang) : '',
        config: sounds == null
            ? sherpa.OfflineTtsGenerationConfig(sid: a.sid, numSteps: 5, extra: {'lang': a.lang})
            : sherpa.OfflineTtsGenerationConfig(sid: a.sid, phonemeCodepoints: [sounds.runes.toList()]),
      );
      if (audio.samples.isEmpty) throw StateError('no sound');
      keepClip(a.out, _trim(levelled(audio.samples, audio.sampleRate), audio.sampleRate, a.text), audio.sampleRate, weights: said?.weights, at: a.at);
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
        say(a);
        to.send((a.id, null));
      } on FileSystemException catch (e) {
        to.send((a.id, const {28, 112, 122}.contains(e.osError?.errorCode) ? diskFull : '$e'));
      } on Object catch (e) {
        to.send((a.id, '$e'));
      }
    });
  }
}

/// What a speaker answers when the device has no room for the file.
const diskFull = 'disk full';

/// Worldwide leaves most signs out. In English they are written as words for it.
String worldText(String s, String lang) {
  if (lang != 'en') return s;
  for (final (a, b) in const [
    (r'([₦¥])(\d[\d,.]*\d|\d)', r'$2 $1'), ('₦', 'naira'), ('¥', 'yen'), (r'\s?°\s?C\b', ' degrees Celsius'), (r'\s?°\s?F\b', ' degrees Fahrenheit'), (r'\s?°', ' degrees'), ('²', ' squared'), ('³', ' cubed'), //
    (r'(?<=^|[\s(])[-−](?=\d)', 'minus '), (r'(?<=\d)–(?=\d)', ' to '), (r'\s*\+\s*(?=\d)', ' plus '), (r'\s*=\s*', ' equals '), (r'\s*×\s*', ' times '), (r'\s*÷\s*', ' divided by '), //
  ]) {
    s = s.replaceAllMapped(RegExp(a), (m) => b.replaceAllMapped(RegExp(r'\$(\d)'), (n) => m[int.parse(n[1]!)]!));
  }
  return s;
}

/// Quick learned its sounds the way espeak writes them, and the word list has
/// Kokoro's. Without this every fifth word comes out wrong.
String quickSounds(String s) {
  s = s.replaceAll('ˈi', 'ˈiː').replaceAll('ˌi', 'ˌiː');
  for (final (a, b) in const [
    ('ɜɹ', 'ɜː'), ('əɹ', 'ɚ'), ('A', 'eɪ'), ('I', 'aɪ'), ('W', 'aʊ'), ('Y', 'ɔɪ'), ('O', 'oʊ'), ('Q', 'əʊ'), ('ʤ', 'dʒ'), ('ʧ', 'tʃ'), ('ᵊ', 'ə'), ('T', 'ɾ'), ('ɑ', 'ɑː'), ('ɔɹ', 'ɔːɹ'), //
  ]) {
    s = s.replaceAll(a, b);
  }
  return s.replaceAll(RegExp('ɔ(?![ɪː])'), 'ɔː').replaceAllMapped(RegExp('([ˈˌ])u(?!ː)'), (m) => '${m[1]}uː');
}

/// Quick only knows whole sentences. A title or a short cry without a full stop comes out garbled and cut off at
/// both ends, and a dash at the beginning makes it say something of its own.
String quickEnd(String s) {
  s = s.replaceFirst(RegExp('^[—…,;:.!? ]+(?=.)'), '').replaceAll(RegExp(' ?— ?'), ', ').trim();
  final end = RegExp('([^”) ])[”) ]*\$').firstMatch(s)?[1] ?? '.';
  return end == '.' || s.length > 60 && !'!?…'.contains(end) ? s : '$s.';
}

/// Takes off the silence around a sentence and puts back a natural pause.
Float32List _trim(Float32List s, int rate, String text) {
  var a = 0, z = s.length;
  while (a < z && s[a].abs() < .005) {
    a++;
  }
  while (z > a && s[z - 1].abs() < .005) {
    z--;
  }
  final part = RegExp(r'[,;:—][”"’]?$').hasMatch(text.trim());
  final lead = rate ~/ 25, tail = (rate * (part ? .11 : .29)).round(), soft = rate ~/ 200;
  final from = a - lead, first = max(0, from), to = min(s.length, z + soft * 14), out = Float32List(to - from + tail);
  for (var i = first; i < to; i++) {
    out[i - from] = s[i] * min(1, min(i - first + 1, to - i) / soft);
  }
  return out;
}

/// Saves made speech. A FLAC gets what is needed to play it in a small file beside
/// it, so the sound is never read again for that.
void keepClip(String out, Float32List samples, int rate, {List<double>? weights, (int, int)? at}) {
  if (!out.endsWith('.flac')) {
    if (weights != null) File('$out.words').writeAsStringSync(weights.join(' '));
    return writeWav(out, samples, rate);
  }
  final pcm = Int16List(samples.length);
  for (var i = 0; i < pcm.length; i++) {
    pcm[i] = (samples[i].clamp(-1.0, 1.0) * 32767).round();
  }
  _keepFlac(out, pcm, rate, weights, at);
}

void _keepFlac(String out, Int16List pcm, int rate, List<double>? weights, (int, int)? at) {
  final (ms, quiet) = _quiet(pcm, rate);
  File('$out.json').writeAsStringSync(jsonEncode({
    'ms': ms,
    'quiet': [for (final (a, b) in quiet) ...[a, b]],
    if (weights != null) 'words': [for (final w in weights) double.parse(w.toStringAsFixed(2))],
    if (at != null) 'at': [at.$1, at.$2],
  }));
  File('$out.part')
    ..writeAsBytesSync(flacOf(pcm, rate))
    ..renameSync(out);
}

/// Turns what a system voice wrote into the same kind of file. Sound of an odd kind
/// stays the WAV it is.
Future<String> pressClip(String wav, String out, {(int, int)? at}) => Isolate.run(() {
      final bytes = File(wav).readAsBytesSync(), v = ByteData.sublistView(bytes);
      final (data, size, rate, channels, bits) = _wav(bytes, v);
      if (bits != 16) return File(wav).renameSync('${out.substring(0, out.length - 5)}.wav').path;
      final pcm = Int16List(size ~/ 2 ~/ channels);
      for (var i = 0; i < pcm.length; i++) {
        pcm[i] = v.getInt16(data + i * 2 * channels, Endian.little);
      }
      final even = levelled(Float32List.fromList([for (final s in pcm) s / 32768]), rate);
      keepClip(out, even, rate, at: at);
      File(wav).deleteSync();
      return out;
    });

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
Future<Clip> readClip(String path) async {
  if (path.endsWith('.flac')) {
    final m = jsonDecode(await File('$path.json').readAsString()) as Map<String, dynamic>, q = (m['quiet'] as List).cast<int>();
    return Clip(path, m['ms'] as int, [for (var i = 0; i + 1 < q.length; i += 2) (q[i], q[i + 1])], (m['words'] as List?)?.cast<num>().map((w) => w.toDouble()).toList());
  }
  return Isolate.run(() {
    final bytes = File(path).readAsBytesSync(), v = ByteData.sublistView(bytes), known = File('$path.words');
    final weights = known.existsSync() ? [for (final w in known.readAsStringSync().split(' ')) ?double.tryParse(w)] : null;
    final (data, size, rate, channels, bits) = _wav(bytes, v);
    if (bits != 16) return Clip(path, size * 1000 ~/ max(1, rate * channels * bits ~/ 8), const [], weights);
    final pcm = Int16List(size ~/ 2 ~/ max(1, channels));
    for (var i = 0; i < pcm.length; i++) {
      pcm[i] = v.getInt16(data + i * 2 * channels, Endian.little);
    }
    final (ms, quiet) = _quiet(pcm, rate);
    return Clip(path, ms, quiet, weights);
  });
}

/// Where the samples of a WAV are, and what they are like.
(int data, int size, int rate, int channels, int bits) _wav(Uint8List bytes, ByteData v) {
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
  return (data, size, rate, channels, bits);
}

/// The length in milliseconds and the quiet stretches in it.
(int, List<(int, int)>) _quiet(Int16List pcm, int rate) {
  final step = rate ~/ 100, n = pcm.length ~/ max(1, step);
  final loud = List.filled(n, 0.0);
  var top = 0.0;
  for (var i = 0; i < n; i++) {
    var sum = 0.0;
    for (var k = 0; k < step; k++) {
      final s = pcm[i * step + k] / 32768;
      sum += s * s;
    }
    loud[i] = sqrt(sum / step);
    top = max(top, loud[i]);
  }
  final floor = max(.004, top * .045), quiet = <(int, int)>[];
  var from = -1;
  for (var i = 0; i <= n; i++) {
    final still = i < n && loud[i] < floor;
    if (still && from < 0) from = i;
    if (!still && from >= 0) {
      if (i - from >= 7 || from == 0 || i == n) quiet.add((from * 10, i * 10));
      from = -1;
    }
  }
  return (n * 10, quiet);
}
