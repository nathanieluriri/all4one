import 'dart:io';
import 'dart:math';

import 'package:all4one/audio/packs.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Serves one file like a real server does, and badly when asked to.
class _Server {
  _Server(this._http, this.data) {
    _http.listen(_answer);
  }
  static Future<_Server> start(List<int> data) async => _Server(await HttpServer.bind(InternetAddress.loopbackIPv4, 0), data);
  final HttpServer _http;
  List<int> data;

  /// Bytes after which each answer in turn is cut off.
  final cuts = <int>[];

  /// What each answer in turn sends in place of [data].
  final wrong = <List<int>>[];
  final asked = <String?>[];
  Duration slow = Duration.zero;

  Uri get url => Uri.parse('http://127.0.0.1:${_http.port}/x.tar.bz2');

  Future<void> _answer(HttpRequest r) async {
    final range = r.headers.value(HttpHeaders.rangeHeader), from = int.parse(range?.substring(6).replaceAll('-', '') ?? '0');
    asked.add(range);
    final all = wrong.isEmpty ? data : wrong.removeAt(0), cut = cuts.isEmpty ? null : cuts.removeAt(0);
    if (from >= all.length) {
      r.response.statusCode = 416;
      return r.response.close();
    }
    final out = r.response
      ..statusCode = range == null ? 200 : 206
      ..contentLength = all.length - from;
    final socket = await out.detachSocket();
    try {
      final send = all.sublist(from, cut == null ? all.length : min(all.length, from + cut));
      for (var i = 0; i < send.length; i += 4096) {
        socket.add(send.sublist(i, min(send.length, i + 4096)));
        await socket.flush();
        if (slow > Duration.zero) await Future<void>.delayed(slow);
      }
    } on SocketException {
      // The other side has hung up.
    }
    cut == null ? await socket.close().catchError((_) {}) : socket.destroy();
  }

  Future<void> close() => _http.close(force: true);
}

void main() {
  late Directory dir;
  late _Server server;
  setUp(() async {
    dir = Directory.systemTemp.createTempSync('a4packs');
    final top = Directory(p.join(dir.path, 'src', 'model-1'))..createSync(recursive: true);
    final dice = Random(1);
    File(p.join(top.path, 'model.onnx')).writeAsBytesSync([for (var i = 0; i < 60000; i++) dice.nextInt(256)]);
    File(p.join(top.path, 'README.md')).writeAsStringSync('not wanted');
    File(p.join(top.path, 'big.onnx')).writeAsBytesSync([for (var i = 0; i < 90000; i++) dice.nextInt(256)]);
    Directory(p.join(top.path, 'more')).createSync();
    File(p.join(top.path, 'more', 'Words.txt')).writeAsStringSync('some words');
    server = await _Server.start(const []);
  });
  tearDown(() async {
    await server.close();
    dir.deleteSync(recursive: true);
  });

  List<int> tar(List<String> names, {String from = '.'}) {
    final r = Process.runSync('tar', ['cjf', p.join(dir.path, 'x.tar.bz2'), '-C', p.join(dir.path, 'src', from), ...names]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    return File(p.join(dir.path, 'x.tar.bz2')).readAsBytesSync();
  }

  const wanted = ['model.onnx', 'more/Words.txt'];
  Pack pack(List<int> data, {List<String> files = wanted}) {
    server.data = data;
    return Pack('x', 'Words', '${server.url}', data.length, '${sha256.convert(data)}', files);
  }

  PackStore store(Pack k, {int? Function(String)? free}) => PackStore(p.join(dir.path, 'models'), packs: [k], pause: const Duration(milliseconds: 20), free: free ?? (_) => null);
  File part(PackStore s, Pack k) => File('${s.dir(k)}.part');

  void whole(PackStore s, Pack k) {
    expect(s.error(k), isNull);
    expect(s.ready(k), isTrue);
    expect(File(p.join(s.dir(k), 'model.onnx')).lengthSync(), 60000);
    expect(File(p.join(s.dir(k), 'more', 'Words.txt')).readAsStringSync(), 'some words');
    expect(Directory(s.root).listSync().map((e) => p.basename(e.path)), ['x'], reason: 'nothing is left beside it');
  }

  for (final (name, names, from) in const [
    ('a top folder', ['model-1'], '.'),
    ('names that start with ./', ['./model-1'], '.'),
    ('no top folder', ['model.onnx', 'README.md', 'big.onnx', 'more'], 'model-1'),
    ('no top folder and ./', ['./model.onnx', './big.onnx', './more'], 'model-1'),
  ]) {
    test('installs an archive with $name', () async {
      final k = pack(tar(names, from: from)), s = store(k);
      expect(await s.download(k), isTrue, reason: s.error(k));
      whole(s, k);
      expect(File(p.join(s.dir(k), 'README.md')).existsSync(), isFalse);
      expect(s.progress(k), isNull);
      expect(await s.download(k), isTrue);
      expect(server.asked, hasLength(1), reason: 'it is not fetched a second time');
    });
  }

  test('shows each step moving forward', () async {
    final k = pack(tar(['model-1'])), s = store(k), seen = <PackState>[];
    server.slow = const Duration(milliseconds: 15);
    s.addListener(() {
      if (s.progress(k) case final v?) seen.add(v);
    });
    expect(await s.download(k), isTrue);
    expect(seen.map((v) => v.step).toSet(), {PackStep.waiting, PackStep.downloading, PackStep.checking, PackStep.unpacking});
    final parts = [for (final v in seen) if (v.step == PackStep.downloading) v.part];
    expect(parts.length, greaterThan(2));
    expect(parts, [...parts]..sort());
    expect(packLine(k, (step: PackStep.unpacking, part: .4, again: false)), 'Unpacking · 40%');
  });

  test('goes on by itself when the connection is cut', () async {
    final k = pack(tar(['model-1'])), s = store(k);
    server.cuts.addAll([30000, 40000]);
    expect(await s.download(k), isTrue, reason: s.error(k));
    whole(s, k);
    expect(server.asked, hasLength(3));
    expect(server.asked.first, isNull);
    expect(server.asked[1], startsWith('bytes='));
  });

  test('says when the connection stopped, and goes on from there at the next try', () async {
    final k = pack(tar(['model-1'])), s = store(k);
    server.cuts.addAll([50000, 0, 0, 0, 0]);
    expect(await s.download(k), isFalse);
    expect(s.error(k), startsWith('The connection stopped'));
    final kept = part(s, k).lengthSync();
    expect(kept, greaterThan(0));
    server.cuts.clear();
    expect(await s.download(k), isTrue);
    expect(server.asked.last, 'bytes=$kept-');
    whole(s, k);
  });

  test('says when there is no server at all', () async {
    final k = pack(tar(['model-1'])), s = store(k);
    await server.close();
    expect(await s.download(k), isFalse);
    expect(s.error(k), startsWith('The connection stopped'));
  });

  test('fetches a damaged file again by itself, once', () async {
    final data = tar(['model-1']), k = pack(data), s = store(k), bad = [...data]..[5000] ^= 255;
    final again = <bool>{};
    s.addListener(() => again.add(s.progress(k)?.again ?? false));
    server.wrong.add(bad);
    expect(await s.download(k), isTrue, reason: s.error(k));
    whole(s, k);
    expect(server.asked, [null, null]);
    expect(again, {false, true});
  });

  test('gives up on a file that arrives damaged two times, and leaves nothing', () async {
    final data = tar(['model-1']), k = pack(data), s = store(k), bad = [...data]..[5000] ^= 255;
    server.wrong.addAll([bad, bad]);
    expect(await s.download(k), isFalse);
    expect(s.error(k), startsWith('The file arrived damaged'));
    expect(server.asked, hasLength(2));
    expect(Directory(s.root).listSync(), isEmpty);
    expect(await s.download(k), isTrue, reason: 'Try again really tries again');
    whole(s, k);
  });

  test('checks the part that was kept too', () async {
    final data = tar(['model-1']), k = pack(data), s = store(k);
    Directory(s.root).createSync(recursive: true);
    part(s, k).writeAsBytesSync(List.filled(9000, 7));
    expect(await s.download(k), isTrue, reason: s.error(k));
    expect(server.asked, ['bytes=9000-', null]);
    whole(s, k);
  });

  test('a page in place of the file is not taken for it', () async {
    final k = pack(tar(['model-1'])), s = store(k), page = '<html>Sign in to this network</html>'.codeUnits;
    server.wrong.addAll([page, page]);
    expect(await s.download(k), isFalse);
    expect(s.error(k), startsWith('The file arrived damaged'));
  });

  for (final (name, make) in <(String, List<int> Function(List<int>))>[
    ('cut short by whoever made it', (d) => d.sublist(0, d.length ~/ 2)),
    ('that is no archive', (d) => List.filled(20000, 65)),
  ]) {
    test('an archive $name is called damaged', () async {
      final k = pack(make(tar(['model-1']))), s = store(k);
      expect(await s.download(k), isFalse);
      expect(s.error(k), startsWith('The file arrived damaged'));
      expect(s.ready(k), isFalse);
      expect(Directory(s.root).listSync(), isEmpty);
    });
  }

  test('a pack without a file it needs is not called ready', () async {
    final k = pack(tar(['model-1']), files: ['model.onnx', 'tokens.txt']), s = store(k);
    expect(await s.download(k), isFalse);
    expect(s.error(k), startsWith('The file arrived damaged'));
    expect(s.ready(k), isFalse);
    expect(Directory(s.root).listSync(), isEmpty);
  });

  test('neither is one with an empty file', () async {
    File(p.join(dir.path, 'src', 'model-1', 'empty.txt')).createSync();
    final k = pack(tar(['model-1']), files: ['model.onnx', 'empty.txt']), s = store(k);
    expect(await s.download(k), isFalse);
    expect(s.ready(k), isFalse);
  });

  test('asks for room before it starts, and says how much', () async {
    final k = pack(tar(['model-1'])), s = store(k, free: (_) => 100 << 10);
    expect(await s.download(k), isFalse);
    expect(s.error(k), 'Not enough space. This needs ${(k.bytes * 3 / 1024).ceil()} KB free, and there is 100 KB');
    expect(server.asked, isEmpty);
  });

  test('a disk that fills up while saving is told as such', () async {
    final k = pack(tar(['model-1']));
    final s = store(k);
    Directory(s.root).createSync(recursive: true);
    Link(part(s, k).path).createSync('/dev/full');
    expect(await s.download(k), isFalse);
    expect(s.error(k), 'Not enough space. This needs ${(k.bytes * 3 / 1024).ceil()} KB free');
    expect(File('${s.dir(k)}.want').existsSync(), isFalse);
    expect(s.ready(k), isFalse);
  });

  test('the free space of this disk is known', () {
    final n = PackStore('').free(dir.path);
    expect(n, isNotNull);
    expect(n, greaterThan(0));
    expect(PackStore('').free('/no/such/place'), isNull);
  });

  test('a reader can stop it, and nothing is left', () async {
    final k = pack(tar(['model-1'])), s = store(k);
    server.slow = const Duration(milliseconds: 40);
    final job = s.download(k);
    while (s.progress(k)?.step != PackStep.downloading) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(await s.download(k), isFalse, reason: 'it is already on its way');
    s.cancel(k);
    expect(await job, isFalse);
    expect(s.error(k), isNull);
    expect(Directory(s.root).listSync(), isEmpty);
    server.slow = Duration.zero;
    expect(await s.download(k), isTrue);
  });

  test('ends at the next start what the last one had begun', () async {
    final data = tar(['model-1']), k = pack(data), s = store(k);
    Directory(s.dir(k)).createSync(recursive: true);
    File(p.join(s.dir(k), 'model.onnx')).writeAsStringSync('half');
    Directory('${s.dir(k)}.new').createSync();
    File('${s.dir(k)}.new/0').writeAsStringSync('half');
    File('${s.dir(k)}.want').writeAsStringSync('1');
    part(s, k).writeAsBytesSync(data.sublist(0, 20000));
    expect(s.ready(k), isFalse);
    await s.tidy();
    while (s.progress(k) != null) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    whole(s, k);
    expect(server.asked, ['bytes=20000-']);
  });

  test('installs a whole file that an older version could not, without a new download', () async {
    final data = tar(['./model-1']), k = pack(data), s = store(k);
    Directory(s.root).createSync(recursive: true);
    part(s, k).writeAsBytesSync(data);
    await s.tidy();
    while (s.progress(k) != null) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    whole(s, k);
    expect(server.asked, isEmpty);
  });

  test('does not start a download that was given up', () async {
    final data = tar(['model-1']), k = pack(data), s = store(k);
    Directory(s.root).createSync(recursive: true);
    part(s, k).writeAsBytesSync(data.sublist(0, 20000));
    await s.tidy();
    expect(s.progress(k), isNull);
    expect(server.asked, isEmpty);
    expect(part(s, k).existsSync(), isTrue);
  });

  test('a pack that lost a file is put away', () async {
    final k = pack(tar(['model-1'])), s = store(k);
    await s.download(k);
    File(p.join(s.dir(k), 'model.onnx')).deleteSync();
    final next = store(k);
    expect(next.ready(k), isFalse);
    await next.tidy();
    expect(Directory(next.root).listSync(), isEmpty);
  });

  test('the real packs say what they need', () {
    for (final k in Pack.all) {
      expect(k.sum, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(k.files, isNotEmpty);
    }
    expect(Pack.all.map((k) => k.id).toSet(), hasLength(Pack.all.length));
  });
}
