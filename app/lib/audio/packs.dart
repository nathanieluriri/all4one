import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../formats/unpack.dart';

/// A model that is downloaded once and then works offline.
class Pack {
  const Pack(this.id, this.url, this.bytes, this.keep);
  final String id, url;
  final int bytes;
  final bool Function(String name) keep;

  static const _from = 'https://github.com/k2-fsa/sherpa-onnx/releases/download';

  /// Kokoro 82M, reduced to 8-bit numbers, with every English voice.
  static final voices = Pack('kokoro', '$_from/tts-models/kokoro-int8-multi-lang-v1_0.tar.bz2', 132371493,
      (n) => const {'model.int8.onnx', 'voices.bin', 'tokens.txt', 'lexicon-us-en.txt', 'lexicon-gb-en.txt', 'LICENSE'}.contains(n));

  /// A small English speech recogniser that also says when each word was said.
  static final ears = Pack('zipformer-en', '$_from/asr-models/sherpa-onnx-zipformer-small-en-2023-06-26.tar.bz2', 112232184,
      (n) => n.endsWith('.int8.onnx') || n == 'tokens.txt');

  /// Adds capital letters and punctuation to what the recogniser heard.
  static final points = Pack('punct-en', '$_from/punctuation-models/sherpa-onnx-online-punct-en-2024-08-06.tar.bz2', 30667839, (n) => n == 'model.int8.onnx' || n == 'bpe.vocab');
}

class PackStore extends ChangeNotifier {
  PackStore(this.root);
  final String root;
  final _progress = <String, double>{};
  final _errors = <String, String>{};
  final _cancelled = <String>{};

  String dir(Pack k) => p.join(root, k.id);
  bool ready(Pack k) => File(p.join(dir(k), 'done')).existsSync();

  /// From 0 to 1 while it downloads, a little over 1 while it unpacks.
  double? progress(Pack k) => _progress[k.id];
  String? error(Pack k) => _errors[k.id];

  void cancel(Pack k) => _cancelled.add(k.id);

  Future<void> remove(Pack k) async {
    final d = Directory(dir(k));
    if (d.existsSync()) await d.delete(recursive: true);
    notifyListeners();
  }

  Future<bool> download(Pack k) async {
    if (ready(k)) return true;
    if (_progress.containsKey(k.id)) return false;
    _errors.remove(k.id);
    _cancelled.remove(k.id);
    _progress[k.id] = 0;
    notifyListeners();
    final file = File('${dir(k)}.part'), work = Directory('${dir(k)}.new');
    try {
      await Directory(root).create(recursive: true);
      await _fetch(k, file);
      _progress[k.id] = 1.01;
      notifyListeners();
      final names = await unpackArchive(file.path, work.path, ends: '');
      final out = Directory(dir(k));
      if (out.existsSync()) await out.delete(recursive: true);
      for (final (i, full) in names.indexed) {
        final name = full.split('/').skip(1).join('/');
        final from = File(p.join(work.path, '$i'));
        if (name.isEmpty || name.contains('..') || !k.keep(name)) continue;
        final to = File(p.join(out.path, p.joinAll(name.split('/'))));
        await to.parent.create(recursive: true);
        await from.rename(to.path);
      }
      await File(p.join(out.path, 'done')).writeAsString('1');
      await file.delete();
      return true;
    } on _Cancelled {
      if (file.existsSync()) await file.delete();
      return false;
    } on FileSystemException catch (e) {
      _errors[k.id] = const {28, 112}.contains(e.osError?.errorCode) ? 'There is not enough space on this device' : 'Couldn\'t save the download';
      return false;
    } on Object catch (e) {
      debugPrint('pack ${k.id}: $e');
      _errors[k.id] = 'The download stopped. Check your connection and try again';
      return false;
    } finally {
      if (work.existsSync()) await work.delete(recursive: true);
      _progress.remove(k.id);
      notifyListeners();
    }
  }

  /// Picks up a download that stopped halfway.
  Future<void> _fetch(Pack k, File file) async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      var have = file.existsSync() ? await file.length() : 0;
      if (have >= k.bytes) return;
      final req = await http.getUrl(Uri.parse(k.url));
      if (have > 0) req.headers.set(HttpHeaders.rangeHeader, 'bytes=$have-');
      final res = await req.close();
      if (res.statusCode != 200 && res.statusCode != 206) throw HttpException('status ${res.statusCode}');
      if (res.statusCode == 200) have = 0;
      final out = file.openWrite(mode: have > 0 ? FileMode.append : FileMode.write);
      var shown = 0;
      try {
        await for (final part in res.timeout(const Duration(seconds: 40))) {
          if (_cancelled.contains(k.id)) throw _Cancelled();
          out.add(part);
          have += part.length;
          if (have - shown > 1 << 19) {
            shown = have;
            _progress[k.id] = (have / k.bytes).clamp(0, 1);
            await out.flush();
            notifyListeners();
          }
        }
      } finally {
        await out.close();
      }
      if (have != k.bytes) throw const HttpException('wrong length');
    } finally {
      http.close(force: true);
    }
  }
}

class _Cancelled implements Exception {}
