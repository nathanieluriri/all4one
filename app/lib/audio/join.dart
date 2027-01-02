import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'flac.dart';

/// What makes up one audiobook: sounds in their order, and where chapters begin among them.
typedef Joining = ({List<String> files, List<(int, String)> chapters, Map<String, String> tags, String? cover, String out});

/// Puts the sentences of a voice into one FLAC. The sound itself is not touched, each block only gets its new number.
/// Gives the length in milliseconds.
Future<int> joinFlac(Joining job, {void Function(double part)? onPart, bool Function()? stopped}) async {
  final port = ReceivePort(), isolate = await Isolate.spawn(_work, (job, port.sendPort), onError: port.sendPort);
  try {
    await for (final x in port) {
      if (stopped?.call() ?? false) {
        isolate.kill(priority: Isolate.immediate);
        final half = File('${job.out}.part');
        if (half.existsSync()) half.deleteSync();
        throw const JoinStopped();
      }
      if (x is double) onPart?.call(x);
      if (x is int) return x;
      if (x is List) throw FormatException('${x.first}');
    }
    throw const FormatException('nothing came back');
  } finally {
    port.close();
  }
}

class JoinStopped implements Exception {
  const JoinStopped();
}

void _work((Joining, SendPort) x) {
  final (job, tell) = x;
  final half = File('${job.out}.part');
  try {
    tell.send(_join(job, half, tell.send));
  } on Object {
    if (half.existsSync()) half.deleteSync();
    rethrow;
  }
}

const _every = 20;

/// Only the last block of a file may be shorter than this. The end of a sentence that is, half a millisecond, is left out.
const _least = 16;

/// Sounds of older versions are plain samples.
Uint8List _soundOf(String path) {
  final b = File(path).readAsBytesSync();
  if (!path.endsWith('.wav')) return b;
  final v = ByteData.sublistView(b);
  return flacOf(Int16List.fromList([for (var i = 44; i + 1 < b.length; i += 2) v.getInt16(i, Endian.little)]), v.getUint32(24, Endian.little));
}

Uint8List _headOf(String path) {
  if (path.endsWith('.wav')) return _soundOf(path);
  final f = File(path).openSync();
  try {
    return f.readSync(42);
  } finally {
    f.closeSync();
  }
}

int _join(Joining job, File half, void Function(double) tell) {
  final starts = {for (final (at, name) in job.chapters) at: name}, rate = _rateOf(_soundOf(job.files.first));
  final gap = flacOf(Int16List(rate * 7 ~/ 10), rate);
  // Lengths first, because the chapters and the seek table stand in front.
  var samples = 0;
  final marks = <(int, String)>[];
  for (final (i, f) in job.files.indexed) {
    final b = _headOf(f);
    if (_rateOf(b) != rate) throw const FormatException('the sounds differ');
    if (starts[i] case final name?) {
      if (i > 0) samples += rate * 7 ~/ 10;
      marks.add((samples, name));
    }
    samples += _samplesOf(b);
  }

  final out = half.openSync(mode: FileMode.write);
  try {
    final points = (samples / rate / _every).ceil(), seeks = Uint8List(points * 18), table = ByteData.sublistView(seeks);
    void block(int kind, List<int> body, {bool last = false}) => out.writeFromSync([(last ? 0x80 : 0) | kind, body.length >> 16 & 255, body.length >> 8 & 255, body.length & 255, ...body]);
    out.writeFromSync('fLaC'.codeUnits);
    block(0, [0, 16, 16, 0, 0, 0, 0, 0, 0, 0, rate >> 12 & 255, rate >> 4 & 255, (rate & 15) << 4, 0xF0 | samples >> 32 & 15, samples >> 24 & 255, samples >> 16 & 255, samples >> 8 & 255, samples & 255, ...List.filled(16, 0)]);
    block(3, seeks);
    final seekAt = out.positionSync() - seeks.length;
    block(4, _words({
      ...job.tags,
      for (final (n, (at, name)) in marks.indexed) ...{'CHAPTER${'${n + 1}'.padLeft(3, '0')}': _clock(at * 1000 ~/ rate), 'CHAPTER${'${n + 1}'.padLeft(3, '0')}NAME': name},
    }));
    final cover = job.cover == null ? null : File(job.cover!);
    if (cover != null && cover.existsSync() && cover.lengthSync() < 8 << 20) block(6, _picture(cover.readAsBytesSync()));
    block(1, const [0, 0, 0, 0], last: true);

    final first = out.positionSync();
    var at = 0, next = 0;
    void add(Uint8List file) {
      for (final (from, to, head, size) in _frames(file)) {
        if (size < _least) continue;
        if (next < points && at + size > next * _every * rate) {
          table
            ..setUint64(next * 18, at)
            ..setUint64(next * 18 + 8, out.positionSync() - first)
            ..setUint16(next * 18 + 16, size);
          next++;
        }
        out.writeFromSync(_again(file, from, to, head, at));
        at += size;
      }
    }

    for (final (i, f) in job.files.indexed) {
      if (i > 0 && starts.containsKey(i)) add(gap);
      add(_soundOf(f));
      if (i % 40 == 0) tell(i / job.files.length);
    }
    if (at != samples) throw const FormatException('a sound is not whole');
    for (; next < points; next++) {
      table.setInt64(next * 18, -1);
    }
    out
      ..setPositionSync(seekAt)
      ..writeFromSync(seeks);
  } finally {
    out.closeSync();
  }
  half.renameSync(job.out);
  return samples * 1000 ~/ rate;
}

int _rateOf(Uint8List b) {
  if (b.length < 42 || String.fromCharCodes(b, 0, 4) != 'fLaC' || b[4] & 127 != 0) throw const FormatException('not a FLAC');
  // One channel of 16 bits, the only kind that is made here.
  if ((b[20] & 15) != 0 || b[21] >> 4 != 15) throw const FormatException('another kind of sound');
  return b[18] << 12 | b[19] << 4 | b[20] >> 4;
}

int _samplesOf(Uint8List b) {
  final n = (b[21] & 15) << 32 | b[22] << 24 | b[23] << 16 | b[24] << 8 | b[25], rest = n % 4096;
  return rest < _least ? n - rest : n;
}

String _clock(int ms) => '${'${ms ~/ 3600000}'.padLeft(2, '0')}:${'${ms ~/ 60000 % 60}'.padLeft(2, '0')}:${'${ms ~/ 1000 % 60}'.padLeft(2, '0')}.${'${ms % 1000}'.padLeft(3, '0')}';

List<int> _little(int n) => [n & 255, n >> 8 & 255, n >> 16 & 255, n >> 24 & 255];
List<int> _big(int n) => [n >> 24 & 255, n >> 16 & 255, n >> 8 & 255, n & 255];

List<int> _words(Map<String, String> tags) {
  final out = BytesBuilder()
    ..add(_little(7))
    ..add('one4all'.codeUnits)
    ..add(_little(tags.length));
  for (final e in tags.entries) {
    final b = utf8.encode('${e.key}=${e.value}');
    out
      ..add(_little(b.length))
      ..add(b);
  }
  return out.takeBytes();
}

List<int> _picture(Uint8List b) {
  final png = b.length > 24 && b[0] == 0x89, mime = png ? 'image/png' : 'image/jpeg', v = ByteData.sublistView(b);
  return [..._big(3), ..._big(mime.length), ...mime.codeUnits, ..._big(0), ..._big(png ? v.getUint32(16) : 0), ..._big(png ? v.getUint32(20) : 0), ..._big(24), ..._big(0), ..._big(b.length), ...b];
}

/// The blocks of a file as this app writes it: from, to, the length of the head, and how many samples.
Iterable<(int, int, int, int)> _frames(Uint8List b) sync* {
  var at = 4;
  while (true) {
    final last = b[at] & 128 != 0;
    at += 4 + (b[at + 1] << 16 | b[at + 2] << 8 | b[at + 3]);
    if (last) break;
  }
  var number = 0;
  while (at < b.length) {
    final head = _head(b, at, number);
    if (head == null) throw const FormatException('a block is broken');
    // A block doesn't say how long it is. It ends where its sum is right and the next one begins.
    var sum = sixteenOf(b, at, at + head.$1, 0), to = at + head.$1;
    while (true) {
      if (to + 2 > b.length) throw const FormatException('a block is broken');
      if (sum == (b[to] << 8 | b[to + 1]) && (to + 2 == b.length || _head(b, to + 2, number + 1) != null)) break;
      sum = sixteenOf(b, to, to + 1, sum);
      to++;
    }
    yield (at, to + 2, head.$1, head.$2);
    at = to + 2;
    number++;
  }
}

/// The length of the head of a block at [at] and its samples, when block [number] begins there.
(int, int)? _head(Uint8List b, int at, int number) {
  if (at + 7 > b.length || b[at] != 0xFF || b[at + 1] != 0xF8) return null;
  final code = b[at + 2] >> 4, n = numberOf(number), size = code == 7 ? 2 : 0, end = at + 4 + n.length + size;
  if (code != 7 && code != 12 || end >= b.length) return null;
  for (final (i, x) in n.indexed) {
    if (b[at + 4 + i] != x) return null;
  }
  if (eightOf(b, at, end) != b[end]) return null;
  return (end + 1 - at, code == 12 ? 4096 : (b[end - 2] << 8 | b[end - 1]) + 1);
}

/// The same block, counted in samples from the beginning, since the blocks are of different lengths now.
Uint8List _again(Uint8List b, int from, int to, int head, int at) {
  final code = b[from + 2] >> 4, n = numberOf(at), out = Uint8List(4 + n.length + (code == 7 ? 2 : 0) + 1 + (to - from - head));
  out
    ..[0] = 0xFF
    ..[1] = 0xF9
    ..[2] = b[from + 2]
    ..[3] = b[from + 3]
    ..setAll(4, n);
  var k = 4 + n.length;
  if (code == 7) {
    out[k++] = b[from + head - 3];
    out[k++] = b[from + head - 2];
  }
  out[k] = eightOf(out, 0, k);
  out.setRange(k + 1, out.length - 2, b, from + head);
  final sum = sixteenOf(out, 0, out.length - 2, 0);
  out
    ..[out.length - 2] = sum >> 8
    ..[out.length - 1] = sum & 255;
  return out;
}

/// About how much room the joined file takes.
int joinedSize(Iterable<String> files) => files.fold(1 << 20, (n, f) => n + max(0, File(f).lengthSync()));
