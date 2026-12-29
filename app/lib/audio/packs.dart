import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../data/fmt.dart' as fmt;
import '../formats/unpack.dart';
import '../platform/work.dart';

/// A model that is downloaded once and then works offline.
class Pack {
  const Pack(this.id, this.name, this.url, this.bytes, this.sum, this.files, {this.others = const []});
  final String id, name, url;
  final int bytes;

  /// The SHA-256 of the download.
  final String sum;

  /// What is kept of the archive. Without every one of these it doesn't work.
  final List<String> files;

  /// Where to get it when [url] doesn't have it. Each has its own size and sum, and
  /// may hold another build of the same voices.
  final List<Pack> others;

  static const _from = 'https://github.com/k2-fsa/sherpa-onnx/releases/download', _ours = 'https://github.com/nathanieluriri/all4one/releases/download/voices-1';

  /// Kitten nano 0.8. The copy upstream is the same model, not made smaller, and
  /// has no word list: the app brings one.
  static const quick = Pack('kitten', 'Quick voices', '$_ours/quick.tar.bz2', 19305606, 'c44da086d67179c3e4fb3acc4a6cce3a9d0106a8fca093ed655ad83fdc0fa16b',
      ['model.onnx', 'voices.bin', 'tokens.txt', 'lexicon-us-en.txt', 'LICENSE', 'NOTICE.txt'],
      others: [
        Pack('kitten', 'Quick voices', '$_from/tts-models/kitten-nano-en-v0_8-fp32.tar.bz2', 63815222, '16092117bfe591ddcd58d078e1454603b8e1caea46f85653b2c2efae76bd883e', ['model.fp32.onnx', 'voices.bin', 'tokens.txt', 'LICENSE']),
      ]);

  static const _kokoro = 'kokoro-int8-multi-lang-v1_0.tar.bz2', _kokoroSum = '986f8279096a8feeba7debbb229c9d878cb52caed46ad53279b2a0557bf121d7';
  static const _kokoroFiles = ['model.int8.onnx', 'voices.bin', 'tokens.txt', 'lexicon-us-en.txt', 'lexicon-gb-en.txt', 'LICENSE'];
  static const _kokoroThere = Pack('kokoro', 'Natural voices', '$_from/tts-models/$_kokoro', 132371493, _kokoroSum, _kokoroFiles);

  /// Kokoro 82M with every English voice, reduced to 8-bit numbers.
  static const naturalPhone = Pack('kokoro', 'Natural voices', '$_ours/$_kokoro', 132371493, _kokoroSum, _kokoroFiles, others: [_kokoroThere]);

  /// The same, about twice as fast on a computer, for more memory.
  static const naturalComputer = Pack('kokoro', 'Natural voices', '$_ours/natural.tar.bz2', 112089886, 'c86b1b689429433838c250543c0b84d6bcb37761d4bd39824bf6892df9e5f8c9',
      ['model.onnx', 'voices.bin', 'tokens.txt', 'lexicon-us-en.txt', 'lexicon-gb-en.txt', 'LICENSE', 'NOTICE.txt'],
      others: [_kokoroThere]);
  static final voices = Platform.isAndroid ? naturalPhone : naturalComputer;

  static const _super = 'sherpa-onnx-supertonic-3-tts-int8-2026-05-11.tar.bz2', _superSum = '82fa96f91c4ef8abaae3a14a3f4153facf88bed821d1f7331cec2700f432c427';
  static const _superFiles = ['duration_predictor.int8.onnx', 'text_encoder.int8.onnx', 'vector_estimator.int8.onnx', 'vocoder.int8.onnx', 'tts.json', 'unicode_indexer.bin', 'voice.bin'];

  /// Supertonic 3, which speaks 31 languages.
  static const world = Pack('supertonic', 'Worldwide voices', '$_ours/$_super', 128774318, _superSum, _superFiles, others: [Pack('supertonic', 'Worldwide voices', '$_from/tts-models/$_super', 128774318, _superSum, _superFiles)]);

  /// A small English speech recogniser that also says when each word was said.
  static const ears = Pack('zipformer-en', 'Word matching', '$_from/asr-models/sherpa-onnx-zipformer-small-en-2023-06-26.tar.bz2', 112232184, 'c8bff1091c26c49731cddbcd60ef18061142ea11523df1b73bf1b14451b9c15e',
      ['encoder-epoch-99-avg-1.int8.onnx', 'decoder-epoch-99-avg-1.int8.onnx', 'joiner-epoch-99-avg-1.int8.onnx', 'tokens.txt']);

  /// Adds capital letters and punctuation to what the recogniser heard.
  static const points = Pack('punct-en', 'Punctuation', '$_from/punctuation-models/sherpa-onnx-online-punct-en-2024-08-06.tar.bz2', 30667839, '9f5e5a72c7d2829635bd074fce92b6bbd5b78da8a52e7ad8ed1be933f366b99d',
      ['model.int8.onnx', 'bpe.vocab']);

  static final all = [quick, voices, world, ears, points];
}

enum PackStep { waiting, downloading, checking, unpacking }

/// Where a download is: the step, from 0 to 1 how far, and whether it is fetched
/// [again] because it arrived damaged.
typedef PackState = ({PackStep step, double part, bool again});

class PackStore extends ChangeNotifier {
  PackStore(this.root, {List<Pack>? packs, this.from, this.free = freeSpace, this.pause = const Duration(seconds: 2)}) : packs = packs ?? Pack.all;
  final String root;
  final List<Pack> packs;

  /// Another place to download from, for tests.
  final Uri Function(Pack k)? from;
  final int? Function(String dir) free;

  /// How long it waits before it tries a lost connection again.
  final Duration pause;
  final _state = <String, PackState>{};
  final _errors = <String, String>{};
  final _cancelled = <String>{}, _late = <String>{};
  final _ready = <String>{};
  final _open = <String, HttpClient>{};

  /// How many of the places a pack can come from turned out not to have it.
  final _gone = <String, int>{};

  /// The pack as it would be downloaded now, with the size of that download.
  Pack offer(Pack k) => _places(k)[_gone[k.id] ?? 0];
  static List<Pack> _places(Pack k) => [k, ...k.others];

  String dir(Pack k) => p.join(root, k.id);
  File _part(Pack k, [int place = 0]) => File('${dir(k)}.part${place == 0 ? '' : place}');
  Directory _new(Pack k) => Directory('${dir(k)}.new');

  /// There while a download goes on, so one that was cut off by the end of the
  /// app is known at the next start.
  File _want(Pack k) => File('${dir(k)}.want');

  bool ready(Pack k) {
    if (_ready.contains(k.id)) return true;
    if (!File(p.join(dir(k), 'done')).existsSync() || !_whole(k, dir(k))) return false;
    return _ready.add(k.id);
  }

  bool _whole(Pack k, String dir) => _places(k).any((k) => k.files.every((n) {
        final f = File(p.join(dir, p.joinAll(n.split('/'))));
        return f.existsSync() && f.lengthSync() > 0;
      }));

  /// Finds out which place has the pack, so its real size shows before the tap.
  Future<void> look(Pack k) async {
    if (ready(k) || k.others.every((o) => o.bytes == k.bytes) || _gone.containsKey(k.id) || _state.containsKey(k.id)) return;
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final res = await (await http.headUrl(from?.call(k) ?? Uri.parse(k.url))).close().timeout(const Duration(seconds: 8));
      if (!_lacks(res.statusCode) || _state.containsKey(k.id)) return;
      _gone[k.id] = 1;
      notifyListeners();
    } on Object catch (e) {
      debugPrint('pack ${k.id}: $e');
    } finally {
      http.close(force: true);
    }
  }

  static bool _lacks(int status) => status == HttpStatus.notFound || status == HttpStatus.gone;

  PackState? progress(Pack k) => _state[k.id];
  String? error(Pack k) => _errors[k.id];

  void cancel(Pack k) {
    if (!_state.containsKey(k.id)) return;
    _cancelled.add(k.id);
    _open[k.id]?.close(force: true);
  }

  Future<void> remove(Pack k) async {
    _ready.remove(k.id);
    final d = Directory(dir(k));
    if (d.existsSync()) await d.delete(recursive: true);
    notifyListeners();
  }

  void _at(Pack k, PackStep step, double part) {
    final again = _state[k.id]?.again ?? false;
    _state[k.id] = (step: step, part: part.clamp(0, 1), again: again);
    notifyListeners();
  }

  /// Puts away what an earlier run left behind, and ends what it had begun.
  Future<void> tidy() async {
    for (final k in packs) {
      if (_state.containsKey(k.id)) continue;
      try {
        await _drop(_new(k));
        final d = Directory(dir(k)), want = _want(k).existsSync();
        final parts = [for (final (i, x) in _places(k).indexed) if (_part(k, i).existsSync()) (_part(k, i), x)];
        if (ready(k)) {
          for (final (f, _) in parts) {
            await _drop(f);
          }
          await _drop(_want(k));
          continue;
        }
        await _drop(d);
        if (want || parts.any((x) => x.$1.lengthSync() >= x.$2.bytes)) {
          unawaited(download(k));
          continue;
        }
        for (final (f, _) in parts) {
          if (DateTime.now().difference(await f.lastModified()).inDays > 7) await _drop(f);
        }
      } on FileSystemException catch (e) {
        debugPrint('pack ${k.id}: $e');
      }
    }
  }

  Future<bool> download(Pack k) async {
    if (ready(k)) return true;
    if (_state.containsKey(k.id)) return false;
    _errors.remove(k.id);
    _cancelled.remove(k.id);
    _late.remove(k.id);
    _at(k, PackStep.waiting, 0);
    try {
      return await Work.run('Getting ${k.name.toLowerCase()}', (progress) async {
        void tell() {
          if (_state[k.id] case final s?) progress(s.part, packLine(offer(k), s));
        }

        addListener(tell);
        try {
          return await _get(k);
        } finally {
          removeListener(tell);
        }
      }, onStop: (late) {
        if (late) _late.add(k.id);
        cancel(k);
      });
    } finally {
      _state.remove(k.id);
      _cancelled.remove(k.id);
      notifyListeners();
    }
  }

  Future<bool> _get(Pack k) async {
    final want = _want(k), places = _places(k);
    var place = _gone[k.id] ?? 0;
    // A download that was cut off goes on where it was.
    final begun = List.generate(places.length, (i) => i).where((i) => i > place && _part(k, i).existsSync()).firstOrNull;
    if (begun != null && !_part(k, place).existsSync()) place = _gone[k.id] = begun;
    var part = _part(k, place);
    var keep = false;
    String Function()? say;
    try {
      await Directory(root).create(recursive: true);
      await want.writeAsString('1');
      for (var again = false; ;) {
        final from = places[place];
        part = _part(k, place);
        _state[k.id] = (step: PackStep.waiting, part: 0, again: again);
        final have = part.existsSync() ? await part.length() : 0;
        final need = from.bytes * 3 - have, room = free(root);
        if (room != null && room < need) throw _Full(need);
        try {
          await _fetch(from, part);
          await _check(from, part);
          await _unpack(from, part);
          break;
        } on _Damaged catch (e) {
          debugPrint('pack ${k.id}: damaged, $e');
          if (part.existsSync()) await part.delete();
          if (!again) {
            again = true;
            continue;
          }
          if (place + 1 == places.length) rethrow;
        } on _Missing {
          debugPrint('pack ${k.id}: ${from.url} is not there');
          if (place + 1 == places.length) rethrow;
          await _drop(part);
        }
        _gone[k.id] = ++place;
        again = false;
      }
      return true;
    } on Cancelled {
      if (keep = _late.contains(k.id)) say = () => 'Android stopped the download after a long time. Try again and it goes on from there';
    } on _Damaged {
      _gone.remove(k.id);
      say = () => 'The file arrived damaged, two times. Try again in a while';
    } on _Missing {
      _gone.remove(k.id);
      say = () => 'The file isn\'t where it should be. Try again in a while';
    } on _Full catch (e) {
      keep = true;
      say = () => _full(e.need);
    } on FileSystemException catch (e) {
      debugPrint('pack ${k.id}: $e');
      final full = const {28, 112, 122}.contains(e.osError?.errorCode);
      say = () => full ? _full(offer(k).bytes * 3) : 'The file couldn\'t be saved on this device. Try again';
    } on Object catch (e) {
      debugPrint('pack ${k.id}: $e');
      keep = true;
      say = () => 'The connection stopped. Try again and it goes on from there';
    } finally {
      await _drop(_new(k));
      if (!keep) await _drop(part);
      await _drop(want);
      if (say != null) _errors[k.id] = say();
    }
    return false;
  }

  static Future<void> _drop(FileSystemEntity e) async {
    try {
      if (e.existsSync()) await e.delete(recursive: true);
    } on FileSystemException catch (e) {
      debugPrint('pack: $e');
    }
  }

  String _full(int need) {
    final room = free(root);
    return 'Not enough space. This needs ${fmt.bytes(need)} free${room == null || room >= need ? '' : ', and there is ${fmt.bytes(room)}'}';
  }

  void _stopped(Pack k) {
    if (_cancelled.contains(k.id)) throw const Cancelled();
  }

  /// Picks up a download that stopped halfway, and does so by itself a few times.
  Future<void> _fetch(Pack k, File file) async {
    for (var tries = 0; ;) {
      _stopped(k);
      final before = file.existsSync() ? await file.length() : 0;
      if (before == k.bytes) return;
      if (before > k.bytes) throw _Damaged('$before bytes');
      try {
        return await _ask(k, file, before);
      } on Cancelled {
        rethrow;
      } on _Damaged {
        rethrow;
      } on _Missing {
        rethrow;
      } on FileSystemException {
        rethrow;
      } on Object catch (e) {
        _stopped(k);
        debugPrint('pack ${k.id}: $e');
        final now = file.existsSync() ? await file.length() : 0;
        tries = now > before ? 1 : tries + 1;
        if (tries > 3) rethrow;
        _at(k, PackStep.waiting, now / k.bytes);
        for (var i = 0; i < 10 * tries; i++) {
          await Future<void>.delayed(pause ~/ 10);
          _stopped(k);
        }
      }
    }
  }

  Future<void> _ask(Pack k, File file, int have) async {
    final http = _open[k.id] = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await http.getUrl(from?.call(k) ?? Uri.parse(k.url));
      if (have > 0) req.headers.set(HttpHeaders.rangeHeader, 'bytes=$have-');
      // The sizes below are those of the file, not of a squeezed copy.
      req.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      final res = await req.close().timeout(const Duration(seconds: 40));
      _stopped(k);
      if (res.statusCode == HttpStatus.requestedRangeNotSatisfiable) throw _Damaged('range refused');
      if (_lacks(res.statusCode)) throw _Missing();
      if (res.statusCode != 200 && res.statusCode != 206) throw HttpException('status ${res.statusCode}');
      if (res.statusCode == 200) have = 0;
      if (res.contentLength >= 0 && have + res.contentLength != k.bytes) throw _Damaged('${res.contentLength} bytes offered');
      final out = await file.open(mode: have > 0 ? FileMode.append : FileMode.write);
      final shown = Stopwatch()..start();
      _at(k, PackStep.downloading, have / k.bytes);
      try {
        await for (final bytes in res.timeout(const Duration(seconds: 40))) {
          _stopped(k);
          await out.writeFrom(bytes);
          have += bytes.length;
          if (have > k.bytes) throw _Damaged('too long');
          if (shown.elapsedMilliseconds > 100) {
            shown.reset();
            _at(k, PackStep.downloading, have / k.bytes);
          }
        }
      } finally {
        await out.close();
      }
      if (have != k.bytes) throw HttpException('ended after $have bytes');
    } finally {
      _open.remove(k.id);
      http.close(force: true);
    }
  }

  Future<void> _check(Pack k, File file) async {
    _at(k, PackStep.checking, 0);
    final port = ReceivePort();
    port.listen((v) => _at(k, PackStep.checking, v as double));
    try {
      if (await _sumOf(file.path, port.sendPort) != k.sum) throw _Damaged('wrong sum');
    } finally {
      port.close();
    }
    _stopped(k);
  }

  static Future<String> _sumOf(String path, SendPort to) => Isolate.run(() {
        final f = File(path).openSync(), size = f.lengthSync();
        late Digest sum;
        final into = sha256.startChunkedConversion(ChunkedConversionSink.withCallback((all) => sum = all.single));
        try {
          for (var at = 0; at < size;) {
            final some = f.readSync(1 << 21);
            if (some.isEmpty) break;
            into.add(some);
            to.send((at += some.length) / size);
          }
        } finally {
          f.closeSync();
        }
        into.close();
        return '$sum';
      });

  Future<void> _unpack(Pack k, File file) async {
    _at(k, PackStep.unpacking, 0);
    final work = _new(k), out = Directory(dir(k));
    final List<String> names;
    try {
      if (work.existsSync()) await work.delete(recursive: true);
      names = await unpackArchive(file.path, p.join(work.path, 'all'),
          ends: {for (final f in k.files) f.toLowerCase()}.join('|'), onPart: (v) => _at(k, PackStep.unpacking, v), stop: () => _cancelled.contains(k.id));
    } on FormatException catch (e) {
      throw _Damaged(e.message);
    }
    final to = p.join(work.path, 'out');
    for (final (i, full) in names.indexed) {
      // Some archives start each name with "./", and some have no top folder.
      final name = full.split('/').where((x) => x.isNotEmpty && x != '.').toList();
      final f = [name.join('/'), name.skip(1).join('/')].where(k.files.contains).firstOrNull;
      if (f == null) continue;
      final at = File(p.join(to, p.joinAll(f.split('/'))));
      await at.parent.create(recursive: true);
      await File(p.join(work.path, 'all', '$i')).rename(at.path);
    }
    if (!_whole(k, to)) throw _Damaged('files are missing');
    await File(p.join(to, 'done')).writeAsString('1', flush: true);
    if (out.existsSync()) await out.delete(recursive: true);
    // Everything appears at once, so there is never half a pack.
    await Directory(to).rename(out.path);
  }
}

/// What a download is doing, in a few words.
String packLine(Pack k, PackState s) {
  final v = '${(s.part * 100).floor()}%';
  return switch (s.step) {
    PackStep.waiting => s.part > 0 ? 'Waiting for the connection' : 'Starting',
    PackStep.downloading => '${s.again ? 'It arrived damaged, getting it again · ' : ''}${fmt.bytes((k.bytes * s.part).round())} of ${fmt.bytes(k.bytes)}',
    PackStep.checking => 'Checking · $v',
    PackStep.unpacking => 'Unpacking · $v',
  };
}

class _Damaged implements Exception {
  _Damaged(this.why);
  final String why;
  @override
  String toString() => why;
}

/// The server is there, but not the file.
class _Missing implements Exception {}

class _Full implements Exception {
  _Full(this.need);
  final int need;
}
