import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

const _block = 4096;

/// Packs one channel of 16-bit sound as FLAC, without losing a bit. It takes about
/// half the space of the plain samples.
Uint8List flacOf(Int16List pcm, int rate) {
  final out = _Bits(pcm.length + 256), n = pcm.length;
  for (final c in 'fLaC'.codeUnits) {
    out.put(c, 8);
  }
  out
    ..put(0x80, 8)
    ..put(34, 24)
    ..put(_block, 16)
    ..put(_block, 16)
    ..put(0, 24)
    ..put(0, 24)
    ..put(rate, 20)
    ..put(0, 3)
    ..put(15, 5)
    ..put(0, 4)
    ..put(n, 32);
  for (final b in md5.convert(_little(pcm)).bytes) {
    out.put(b, 8);
  }
  for (var at = 0, i = 0; at < n; at += _block, i++) {
    _frame(out, Int16List.sublistView(pcm, at, min(n, at + _block)), i);
  }
  return out.done();
}

Uint8List _little(Int16List pcm) {
  if (Endian.host == Endian.little) return Uint8List.sublistView(pcm);
  final b = ByteData(pcm.length * 2);
  for (final (i, s) in pcm.indexed) {
    b.setInt16(i * 2, s, Endian.little);
  }
  return b.buffer.asUint8List();
}

void _frame(_Bits out, Int16List x, int index) {
  final n = x.length, from = out.at;
  out
    ..put(0xFFF8, 16)
    ..put(n == _block ? 12 : 7, 4)
    ..put(0, 4)
    ..put(0, 4)
    ..put(4, 3)
    ..put(0, 1);
  _count(out, index);
  if (n != _block) out.put(n - 1, 16);
  out.put(_sum(out.bytes, from, out.at, _eight, 8), 8);

  if (x.every((s) => s == x[0])) {
    out
      ..put(0, 8)
      ..put(x[0] & 0xFFFF, 16);
  } else {
    _sound(out, x);
  }
  out.fill();
  out.put(_sum(out.bytes, from, out.at, _sixteen, 16), 16);
}

void _count(_Bits out, int v) {
  for (final b in numberOf(v)) {
    out.put(b, 8);
  }
}

/// A number the way UTF-8 writes a letter, as blocks are numbered.
List<int> numberOf(int v) {
  if (v < 0x80) return [v];
  var more = 1;
  while (v >= 1 << (6 * more + 6 - more)) {
    more++;
  }
  return [(0xFF00 >> (more + 1)) & 0xFF | v >> (6 * more), for (var k = more - 1; k >= 0; k--) 0x80 | (v >> (6 * k)) & 0x3F];
}

/// The sum at the end of a head, and the one at the end of a block.
int eightOf(Uint8List b, int from, int to) => _sum(b, from, to, _eight, 8);
int sixteenOf(Uint8List b, int from, int to, [int before = 0]) => _sum(b, from, to, _sixteen, 16, before);

void _sound(_Bits out, Int16List x) {
  final n = x.length;
  // Each round takes the difference to a better guess from the samples before.
  var rest = Int32List.fromList(x), order = 0, least = 1 << 62;
  var now = rest;
  for (var o = 0; o <= min(4, n - 1); o++) {
    if (o > 0) {
      final next = Int32List(n);
      for (var i = o; i < n; i++) {
        next[i] = now[i] - now[i - 1];
      }
      now = next;
    }
    var sum = 0;
    for (var i = min(4, n - 1); i < n; i++) {
      sum += now[i].abs();
    }
    if (sum < least) {
      least = sum;
      order = o;
      rest = now;
    }
  }

  final folded = Uint32List(n);
  for (var i = order; i < n; i++) {
    final v = rest[i];
    folded[i] = v >= 0 ? v << 1 : (-v << 1) - 1;
  }
  var parts = 0, keys = const <int>[], cost = 1 << 62;
  for (var p = 0; p <= 6 && n % (1 << p) == 0 && n >> p > 4; p++) {
    final size = n >> p, some = <int>[];
    var bits = 6;
    for (var k = 0; k < 1 << p; k++) {
      final a = k == 0 ? order : k * size, z = (k + 1) * size;
      final (key, c) = _key(folded, a, z);
      some.add(key);
      bits += 4 + c;
    }
    if (bits < cost) (parts, keys, cost) = (p, some, bits);
  }
  if (n <= 4 || order * 16 + cost >= n * 16) {
    out.put(2, 8);
    for (final s in x) {
      out.put(s & 0xFFFF, 16);
    }
    return;
  }

  out.put((8 | order) << 1, 8);
  for (var i = 0; i < order; i++) {
    out.put(x[i] & 0xFFFF, 16);
  }
  out
    ..put(0, 2)
    ..put(parts, 4);
  for (final (i, key) in keys.indexed) {
    final size = n >> parts;
    out.put(key, 4);
    for (var k = i == 0 ? order : i * size; k < (i + 1) * size; k++) {
      final v = folded[k];
      out
        ..zeros(v >> key)
        ..put(1 << key | v & (1 << key) - 1, key + 1);
    }
  }
}

/// The Rice parameter that packs [a] to [z] best, and the bits it takes.
(int, int) _key(Uint32List v, int a, int z) {
  var sum = 0;
  for (var i = a; i < z; i++) {
    sum += v[i];
  }
  final mean = sum / max(1, z - a), near = mean < 1 ? 0 : (log(mean) / ln2).floor();
  var best = 0, least = 1 << 62;
  for (var k = max(0, min(14, near - 1)); k <= min(14, near + 1); k++) {
    var bits = (z - a) * (k + 1);
    for (var i = a; i < z; i++) {
      bits += v[i] >> k;
    }
    if (bits < least) (best, least) = (k, bits);
  }
  return (best, least);
}

class _Bits {
  _Bits(int size) : bytes = Uint8List(size);
  Uint8List bytes;
  int at = 0, _hold = 0, _held = 0;

  void put(int v, int n) {
    if (n > 24) {
      put(v >> 24, n - 24);
      return put(v & 0xFFFFFF, 24);
    }
    _hold = _hold << n | v & (1 << n) - 1;
    _held += n;
    if (at + 8 > bytes.length) bytes = Uint8List(bytes.length * 2)..setRange(0, at, bytes);
    while (_held >= 8) {
      _held -= 8;
      bytes[at++] = _hold >> _held;
    }
    _hold &= (1 << _held) - 1;
  }

  void zeros(int n) {
    for (; n > 24; n -= 24) {
      put(0, 24);
    }
    if (n > 0) put(0, n);
  }

  void fill() => put(0, -_held & 7);
  Uint8List done() => Uint8List.sublistView(bytes, 0, at);
}

Uint16List _table(int poly, int bits) => Uint16List.fromList([
      for (var i = 0; i < 256; i++)
        () {
          var c = i << (bits - 8);
          for (var k = 0; k < 8; k++) {
            c = c & 1 << (bits - 1) != 0 ? c << 1 ^ poly : c << 1;
          }
          return c & (1 << bits) - 1;
        }(),
    ]);
final _eight = _table(0x07, 8), _sixteen = _table(0x8005, 16);

int _sum(Uint8List b, int from, int to, Uint16List table, int bits, [int before = 0]) {
  final all = (1 << bits) - 1;
  var c = before;
  for (var i = from; i < to; i++) {
    c = (c << 8 ^ table[c >> (bits - 8) ^ b[i]]) & all;
  }
  return c;
}
