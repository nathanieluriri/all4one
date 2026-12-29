import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:all4one/audio/packs.dart';
import 'package:all4one/platform/work.dart';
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

  /// What is at other addresses, and null where nothing is.
  final places = <String, List<int>?>{};
  Duration slow = Duration.zero;

  /// What the next answers do instead. The last one stays while [stuck].
  final odd = <Future<void> Function(HttpRequest r)>[];
  bool stuck = false;

  Uri get url => Uri.parse('http://127.0.0.1:${_http.port}/x.tar.bz2');

  Future<void> _answer(HttpRequest r) async {
    final range = r.headers.value(HttpHeaders.rangeHeader), from = int.parse(range?.substring(6).replaceAll('-', '') ?? '0');
    asked.add(range);
    if (odd.isNotEmpty) return (stuck ? odd.first : odd.removeAt(0))(r);
    final at = r.uri.path.substring(1), here = places.containsKey(at) ? places[at] : data;
    if (here == null || r.method == 'HEAD') {
      r.response.statusCode = here == null ? 404 : 200;
      return r.response.close();
    }
    final all = wrong.isEmpty ? here : wrong.removeAt(0), cut = cuts.isEmpty ? null : cuts.removeAt(0);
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

  PackStore store(Pack k, {int? Function(String)? free}) => PackStore(p.join(dir.path, 'models'), packs: [k], pause: const Duration(milliseconds: 20), quiet: const Duration(milliseconds: 300), free: free ?? (_) => null);
  File part(PackStore s, Pack k) => File('${s.dir(k)}.part');

  /// Waits until the store says [what].
  Future<void> until(PackStore s, Pack k, bool Function(PackState? v) what) async {
    for (var i = 0; i < 1000 && !what(s.progress(k)); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(what(s.progress(k)), isTrue, reason: '${s.progress(k)?.step} ${s.progress(k)?.part} ${s.progress(k)?.hold}');
  }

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
    expect(seen.map((v) => v.step).toSet(), {PackStep.starting, PackStep.downloading, PackStep.checking, PackStep.unpacking});
    final parts = [for (final v in seen) if (v.step == PackStep.downloading) v.part];
    expect(parts.length, greaterThan(2));
    expect(parts, [...parts]..sort());
    final all = [for (final v in seen) v.whole];
    expect(all, [...all]..sort(), reason: 'one bar that runs once');
    expect(all.first, 0);
    expect(all.last, greaterThan(.93));
    expect(packLine(k, const PackState(PackStep.unpacking, .5)), 'Putting it in place · 97%');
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

  test('waits for the connection as long as it takes, and keeps what is here', () async {
    final k = pack(tar(['model-1'])), s = store(k), waited = <PackState>[];
    s.addListener(() {
      if (s.progress(k) case final v? when v.step == PackStep.waiting) waited.add(v);
    });
    server.cuts.addAll([50000, ...List.filled(9, 0)]);
    expect(await s.download(k), isTrue, reason: s.error(k));
    whole(s, k);
    expect(server.asked, hasLength(11));
    expect(waited.first.part, greaterThan(0));
    expect(packLine(k, waited.first), startsWith('Waiting for the connection · '));
  });

  test('the pauses grow, and end at once when the reader is back', () async {
    final k = pack(tar(['model-1'])), s = PackStore(p.join(dir.path, 'models'), packs: [k], pause: const Duration(milliseconds: 100), free: (_) => null), times = <int>[], watch = Stopwatch()..start();
    server
      ..stuck = true
      ..odd.add((r) async {
        times.add(watch.elapsedMilliseconds);
        r.response.statusCode = 503;
        await r.response.close();
      });
    final job = s.download(k);
    await until(s, k, (_) => times.length == 4);
    expect(times[3] - times[2], greaterThan((times[1] - times[0]) * 2));
    await until(s, k, (v) => v?.step == PackStep.waiting);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    server.odd.clear();
    final back = watch.elapsedMilliseconds;
    s.nudge();
    expect(await job, isTrue);
    expect(watch.elapsedMilliseconds - back, lessThan(700), reason: 'the next pause was 800');
    whole(s, k);
  });

  test('waits without any server, and only a Stop ends that', () async {
    final k = pack(tar(['model-1'])), s = store(k), port = server.url.port;
    await server.close();
    final job = s.download(k);
    await until(s, k, (v) => v?.step == PackStep.waiting);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(s.progress(k)?.step, PackStep.waiting);
    final data = server.data;
    server = _Server(await HttpServer.bind(InternetAddress.loopbackIPv4, port), data);
    expect(await job, isTrue);
    whole(s, k);
    await s.remove(k);
    await server.close();
    final next = s.download(k);
    await until(s, k, (v) => v?.step == PackStep.waiting);
    s.cancel(k);
    expect(await next, isFalse);
    expect(s.error(k), isNull);
  });

  test('says that it waits when the connection is open but nothing comes', () async {
    final data = tar(['model-1']), k = pack(data), s = store(k), hold = Completer<void>();
    server.odd.add((r) async {
      r.response
        ..contentLength = data.length
        ..bufferOutput = false
        ..add(data.sublist(0, 20000));
      await r.response.flush();
      await hold.future;
    });
    final job = s.download(k);
    await until(s, k, (v) => v?.step == PackStep.waiting);
    expect(server.asked, hasLength(1), reason: 'it is said before the connection is given up');
    expect(s.progress(k)!.part, 20000 / data.length);
    expect(await job, isTrue);
    expect(server.asked.last, 'bytes=20000-');
    whole(s, k);
    hold.complete();
  });

  test('a download that waits goes on after a restart of the app', () async {
    final data = tar(['model-1']), k = pack(data), s = store(k);
    server.cuts.add(30000);
    server.stuck = true;
    unawaited(s.download(k));
    await until(s, k, (v) => v?.step == PackStep.waiting && v!.part > 0);
    // The app ends without a word. Its last breath must not touch the files.
    final copy = Directory(p.join(dir.path, 'copy'))..createSync();
    for (final f in Directory(s.root).listSync().whereType<File>()) {
      f.copySync(p.join(copy.path, p.basename(f.path)));
    }
    s.cancel(k);
    final next = PackStore(copy.path, packs: [k], free: (_) => null);
    await next.tidy();
    await until(next, k, (v) => v == null);
    whole(next, k);
    expect(server.asked.last, startsWith('bytes='));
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

  group('an answer that is not the file costs nothing', () {
    late Pack k;
    late PackStore s;
    late List<int> data;
    setUp(() {
      data = tar(['model-1']);
      k = pack(data);
      s = store(k);
      Directory(s.root).createSync(recursive: true);
      part(s, k).writeAsBytesSync(data.sublist(0, 20000));
      server.stuck = true;
    });

    for (final (name, hold, line, answer) in <(String, Hold, String, Future<void> Function(HttpRequest))>[
      ('a page to sign in', Hold.signIn, 'This network may want you to sign in first', (r) async {
        r.response
          ..headers.contentType = ContentType.html
          ..write('<html>Sign in</html>');
        await r.response.close();
      }),
      ('a page that does not say that it is one', Hold.signIn, 'This network may want', (r) async {
        const page = '<html>Sign in to this network</html>';
        r.response
          ..contentLength = page.length
          ..write(page);
        await r.response.close();
      }),
      ('a server that is busy', Hold.busy, 'The server is busy', (r) async {
        r.response.statusCode = 503;
        await r.response.close();
      }),
      ('too many asking', Hold.busy, 'The server is busy', (r) async {
        r.response.statusCode = 429;
        await r.response.close();
      }),
    ]) {
      test(name, () async {
        server.odd.add(answer);
        final job = s.download(k);
        await until(s, k, (v) => v?.step == PackStep.waiting && v?.hold == hold);
        await until(s, k, (_) => server.asked.length > 3);
        expect(packLine(k, s.progress(k)!), startsWith(line));
        expect(part(s, k).lengthSync(), 20000);
        server.odd.clear();
        expect(await job, isTrue);
        whole(s, k);
        expect(server.asked.toSet(), {'bytes=20000-'});
      });
    }

    for (final (name, answer) in <(String, Future<void> Function(HttpRequest))>[
      ('nothing there', (r) async {
        r.response.statusCode = 404;
        await r.response.close();
      }),
      ('another file', (r) async {
        r.response
          ..contentLength = 5
          ..write('other');
        await r.response.close();
      }),
    ]) {
      test('$name ends it, with a word on what to do', () async {
        server.odd.add(answer);
        expect(await s.download(k), isFalse);
        expect(s.error(k), 'The file isn\'t there any more. A newer version of all4one may know where to find it.');
        expect(s.worthRetry(k), isFalse);
        expect(part(s, k).readAsBytesSync(), data.sublist(0, 20000));
      });
    }

    test('a few words without a size', () async {
      server.odd.add((r) async {
        r.response.write('OK');
        await r.response.close();
      });
      final job = s.download(k);
      await until(s, k, (_) => server.asked.length > 3);
      expect(part(s, k).lengthSync(), 20000);
      server.odd.clear();
      expect(await job, isTrue);
      whole(s, k);
    });

    test('a server that starts from the front again', () async {
      server.odd.addAll([
        (r) async {
          r.response.contentLength = data.length;
          final socket = await r.response.detachSocket();
          socket.add(data.sublist(0, 9000));
          await socket.flush();
          socket.destroy();
        },
        (r) async {
          r.response
            ..contentLength = data.length
            ..add(data);
          await r.response.close();
        },
      ]);
      server.stuck = false;
      final job = s.download(k);
      await until(s, k, (_) => server.asked.length > 1);
      expect(part(s, k).lengthSync(), greaterThanOrEqualTo(20000));
      expect(await job, isTrue);
      whole(s, k);
      expect(server.asked, ['bytes=20000-', 'bytes=20000-']);
    });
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
    final need = (k.bytes * 3 / 1024).ceil(), more = ((k.bytes * 3 - (100 << 10)) / 1024).ceil();
    expect(s.error(k), 'There isn\'t enough space. It needs $need KB free: the download is ${(k.bytes / 1024).ceil()} KB, and grows when it is put in place. There is 100 KB, so free $more KB more, then try again.');
    expect(s.worthRetry(k), isFalse);
    expect(server.asked, isEmpty);
  });

  test('a disk that fills up while saving is told as such', () async {
    final k = pack(tar(['model-1']));
    final s = store(k);
    Directory(s.root).createSync(recursive: true);
    Link(part(s, k).path).createSync('/dev/full');
    expect(await s.download(k), isFalse);
    expect(s.error(k), allOf(startsWith('There isn\'t enough space. It needs ${(k.bytes * 3 / 1024).ceil()} KB free'), endsWith('Free some space, then try again.')));
    expect(File('${s.dir(k)}.want').existsSync(), isFalse);
    expect(s.ready(k), isFalse);
  });

  test('the free space of this disk is known', () {
    final n = PackStore('').free(dir.path);
    expect(n, isNotNull);
    expect(n, greaterThan(0));
    expect(PackStore('').free('/no/such/place'), isNull);
  });

  test('a reader can stop it, and go on later from there', () async {
    final k = pack(tar(['model-1'])), s = store(k), ends = <bool>[];
    s.onEnd = (_, ok) => ends.add(ok);
    server.slow = const Duration(milliseconds: 40);
    final job = s.download(k);
    await until(s, k, (v) => v?.step == PackStep.downloading && v!.part > .05);
    expect(await s.download(k), isFalse, reason: 'it is already on its way');
    s.cancel(k);
    expect(await job, isFalse);
    expect(s.error(k), isNull);
    final kept = s.kept(k);
    expect(kept, greaterThan(0));
    expect(ends, isEmpty, reason: 'the reader knows');
    server.slow = Duration.zero;
    final next = store(k);
    await next.tidy();
    expect(next.progress(k), isNull, reason: 'a restart does not go on with what was stopped');
    expect(next.kept(k), kept);
    next.onEnd = (_, ok) => ends.add(ok);
    expect(await next.download(k), isTrue);
    expect(server.asked.last, 'bytes=$kept-');
    expect(ends, [true]);
    whole(next, k);
  });

  test('Stop during the check acts at once', () async {
    final data = List.filled(120 << 20, 7), k = Pack('x', 'Words', '${server.url}', data.length, '0' * 64, wanted), s = store(k);
    Directory(s.root).createSync(recursive: true);
    part(s, k).writeAsBytesSync(data);
    final job = s.download(k);
    await until(s, k, (v) => v?.step == PackStep.checking);
    final watch = Stopwatch()..start();
    s.cancel(k);
    expect(await job, isFalse);
    expect(watch.elapsedMilliseconds, lessThan(200));
    expect(s.error(k), isNull);
    expect(s.kept(k), data.length);
    final next = store(k);
    await next.tidy();
    expect(next.progress(k), isNull);
  });

  test('what was kept goes after two weeks', () async {
    final data = tar(['model-1']), k = pack(data), s = store(k);
    Directory(s.root).createSync(recursive: true);
    part(s, k).writeAsBytesSync(data.sublist(0, 20000));
    File('${s.dir(k)}.want').writeAsStringSync('0');
    part(s, k).setLastModifiedSync(DateTime.now().subtract(const Duration(days: 13)));
    await s.tidy();
    expect(s.kept(k), 20000);
    part(s, k).setLastModifiedSync(DateTime.now().subtract(const Duration(days: 15)));
    await s.tidy();
    expect(Directory(s.root).listSync(), isEmpty);
  });

  test('or when another download needs the room', () async {
    final data = tar(['model-1']), k = pack(data), old = Pack('old', 'Old', k.url, 1 << 20, k.sum, wanted);
    var room = data.length * 3 - 5000;
    final s = PackStore(p.join(dir.path, 'models'), packs: [old, k], free: (_) => room + (File(p.join(dir.path, 'models', 'old.part')).existsSync() ? 0 : 9000));
    Directory(s.root).createSync(recursive: true);
    part(s, old).writeAsBytesSync(data.sublist(0, 4000));
    expect(await s.download(k), isFalse, reason: 'it would not help');
    expect(s.kept(old), 4000);
    part(s, old).writeAsBytesSync(data.sublist(0, 9000));
    expect(await s.download(k), isTrue, reason: s.error(k));
    expect(s.kept(old), 0);
  });

  test('when Android stops it, it goes on as soon as the reader is back', () async {
    Work.phone = false;
    addTearDown(() => Work.phone = null);
    final k = pack(tar(['model-1'])), s = store(k);
    server.slow = const Duration(milliseconds: 40);
    final job = s.download(k);
    await until(s, k, (v) => v?.step == PackStep.downloading && v!.part > .05);
    Work.stopAll(late: true);
    expect(await job, isFalse);
    expect(s.error(k), startsWith('Android stopped the download'));
    server.slow = Duration.zero;
    s.nudge();
    expect(s.error(k), isNull);
    await until(s, k, (v) => v == null);
    whole(s, k);
  });

  test('knows what a removal frees', () async {
    final k = pack(tar(['model-1'])), s = store(k);
    expect(await s.size(k), 0);
    await s.download(k);
    expect(await s.size(k), 60000 + 10 + File('${s.dir(k)}/done').lengthSync());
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

  group('with a second place', () {
    late Pack k;
    late List<int> big;
    setUp(() {
      big = tar(['model-1']);
      final small = tar(['./model.onnx', './more'], from: 'model-1'), at = '${server.url}'.replaceAll('x.tar.bz2', '');
      server.places.addAll({'small': small, 'big': big});
      k = Pack('x', 'Words', '${at}small', small.length, '${sha256.convert(small)}', wanted, others: [
        Pack('x', 'Words', '${at}big', big.length, '${sha256.convert(big)}', const ['model.onnx', 'big.onnx']),
      ]);
    });

    test('the first is taken when it has the pack', () async {
      final s = store(k);
      await s.look(k);
      expect(s.offer(k).bytes, k.bytes);
      expect(await s.download(k), isTrue);
      whole(s, k);
    });

    test('the second is taken when the first page is not there', () async {
      server.places['small'] = null;
      final s = store(k);
      expect(await s.download(k), isTrue, reason: s.error(k));
      expect(s.ready(k), isTrue);
      expect(s.offer(k).bytes, big.length);
      expect(File(p.join(s.dir(k), 'big.onnx')).lengthSync(), 90000);
      expect(store(k).ready(k), isTrue, reason: 'after a restart as well');
      expect(Directory(s.root).listSync(), hasLength(1));
    });

    test('its real size is known before the download', () async {
      server.places['small'] = null;
      final s = store(k);
      var told = 0;
      s.addListener(() => told++);
      await s.look(k);
      expect((s.offer(k).bytes, told), (big.length, 1));
      await server.close();
      await store(k).look(k);
    });

    test('and also when the first sends damaged files', () async {
      server.places['small'] = List.filled(k.bytes, 7);
      final s = store(k);
      expect(await s.download(k), isTrue, reason: s.error(k));
      expect(server.asked, hasLength(3));
    });

    test('a download from the second goes on where it was', () async {
      server.places['small'] = null;
      server.slow = const Duration(milliseconds: 20);
      final s = store(k), job = s.download(k);
      await until(s, k, (v) => v?.step == PackStep.downloading && v!.part > .1 && s.offer(k).bytes == big.length);
      s.cancel(k);
      expect(await job, isFalse);
      server.slow = Duration.zero;
      final next = store(k);
      expect(next.offer(k).bytes, big.length, reason: 'the button says what is still to come');
      expect(next.kept(k), greaterThan(0));
      expect(await next.download(k), isTrue);
      expect(server.asked.last, startsWith('bytes='));
      expect(Directory(s.root).listSync(), hasLength(1));
    });

    test('it says so when nobody has it', () async {
      server.places.addAll({'small': null, 'big': null});
      final s = store(k);
      expect(await s.download(k), isFalse);
      expect(s.error(k), startsWith('The file isn\'t there any more'));
      expect(Directory(s.root).listSync(), isEmpty);
    });
  });

  test('the real packs say what they need', () {
    for (final k in [for (final k in Pack.all) ...[k, ...k.others]]) {
      expect(k.sum, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(k.files, isNotEmpty);
    }
    expect(Pack.all.map((k) => k.id).toSet(), hasLength(Pack.all.length));
  });
}
