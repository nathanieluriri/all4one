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
  const Pack(this.id, this.name, this.url, this.bytes, this.sum, this.files);
  final String id, name, url;
  final int bytes;

  /// The SHA-256 of the download.
  final String sum;

  /// What is kept of the archive. Without every one of these it doesn't work.
  final List<String> files;

  static const _from = 'https://github.com/k2-fsa/sherpa-onnx/releases/download';

  /// Kokoro 82M, reduced to 8-bit numbers, with every English voice.
  static const voices = Pack('kokoro', 'Natural voices', '$_from/tts-models/kokoro-int8-multi-lang-v1_0.tar.bz2', 132371493, '986f8279096a8feeba7debbb229c9d878cb52caed46ad53279b2a0557bf121d7',
      ['model.int8.onnx', 'voices.bin', 'tokens.txt', 'lexicon-us-en.txt', 'lexicon-gb-en.txt', 'LICENSE']);

  /// A small English speech recogniser that also says when each word was said.
  static const ears = Pack('zipformer-en', 'Word matching', '$_from/asr-models/sherpa-onnx-zipformer-small-en-2023-06-26.tar.bz2', 112232184, 'c8bff1091c26c49731cddbcd60ef18061142ea11523df1b73bf1b14451b9c15e',
      ['encoder-epoch-99-avg-1.int8.onnx', 'decoder-epoch-99-avg-1.int8.onnx', 'joiner-epoch-99-avg-1.int8.onnx', 'tokens.txt']);

  /// Adds capital letters and punctuation to what the recogniser heard.
  static const points = Pack('punct-en', 'Punctuation', '$_from/punctuation-models/sherpa-onnx-online-punct-en-2024-08-06.tar.bz2', 30667839, '9f5e5a72c7d2829635bd074fce92b6bbd5b78da8a52e7ad8ed1be933f366b99d',
      ['model.int8.onnx', 'bpe.vocab']);

  static const all = [voices, ears, points];
}

enum PackStep { waiting, downloading, checking, unpacking }

/// Where a download is: the step, from 0 to 1 how far, and whether it is fetched
/// [again] because it arrived damaged.
typedef PackState = ({PackStep step, double part, bool again});

class PackStore extends ChangeNotifier {
  PackStore(this.root, {this.packs = Pack.all, this.from, this.free = freeSpace, this.pause = const Duration(seconds: 2)});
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

  String dir(Pack k) => p.join(root, k.id);
  File _part(Pack k) => File('${dir(k)}.part');
  Directory _new(Pack k) => Directory('${dir(k)}.new');

  /// There while a download goes on, so one that was cut off by the end of the
  /// app is known at the next start.
  File _want(Pack k) => File('${dir(k)}.want');

  bool ready(Pack k) {
    if (_ready.contains(k.id)) return true;
    if (!File(p.join(dir(k), 'done')).existsSync() || !_whole(k, dir(k))) return false;
    return _ready.add(k.id);
  }

  bool _whole(Pack k, String dir) => k.files.every((n) {
        final f = File(p.join(dir, p.joinAll(n.split('/'))));
        return f.existsSync() && f.lengthSync() > 0;
      });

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
        final d = Directory(dir(k)), part = _part(k), want = _want(k).existsSync();
        if (ready(k)) {
          await _drop(part);
          await _drop(_want(k));
          continue;
        }
        await _drop(d);
        if (want || part.existsSync() && await part.length() >= k.bytes) {
          unawaited(download(k));
        } else if (part.existsSync() && DateTime.now().difference(await part.lastModified()).inDays > 7) {
          await _drop(part);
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
          if (_state[k.id] case final s?) progress(s.part, packLine(k, s));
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
    final part = _part(k), want = _want(k);
    var keep = false;
    String Function()? say;
    try {
      await Directory(root).create(recursive: true);
      await want.writeAsString('1');
      for (var again = false; ; again = true) {
        _state[k.id] = (step: PackStep.waiting, part: 0, again: again);
        final have = part.existsSync() ? await part.length() : 0;
        final need = k.bytes * 3 - have, room = free(root);
        if (room != null && room < need) throw _Full(need);
        try {
          await _fetch(k, part);
          await _check(k, part);
          await _unpack(k, part);
          break;
        } on _Damaged catch (e) {
          debugPrint('pack ${k.id}: damaged, $e');
          if (part.existsSync()) await part.delete();
          if (again) rethrow;
        }
      }
      return true;
    } on Cancelled {
      if (keep = _late.contains(k.id)) say = () => 'Android stopped the download after a long time. Try again and it goes on from there';
    } on _Damaged {
      say = () => 'The file arrived damaged, two times. Try again in a while';
    } on _Full catch (e) {
      keep = true;
      say = () => _full(e.need);
    } on FileSystemException catch (e) {
      debugPrint('pack ${k.id}: $e');
      final full = const {28, 112, 122}.contains(e.osError?.errorCode);
      say = () => full ? _full(k.bytes * 3) : 'The file couldn\'t be saved on this device. Try again';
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

class _Full implements Exception {
  _Full(this.need);
  final int need;
}
