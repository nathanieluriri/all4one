import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class ZipEntry {
  ZipEntry(this.name, this.method, this.packed, this.size, this.offset, this.encrypted);
  final String name;
  final int method, packed, size, offset;
  final bool encrypted;
}

/// Reads single entries straight from the central directory, so opening page
/// 180 of a 400 MB comic never touches the other 179.
class ZipReader {
  ZipReader._(this._source, this.entries);
  final _Source _source;
  final Map<String, ZipEntry> entries;
  late final Map<String, String> _lower = {for (final n in entries.keys) n.toLowerCase(): n};

  static Future<ZipReader> open(String path) async {
    final file = await File(path).open();
    try {
      return await _parse(_FileSource(file, await file.length()));
    } catch (_) {
      await file.close();
      rethrow;
    }
  }

  static Future<ZipReader> memory(Uint8List bytes) => _parse(_MemorySource(bytes));

  static Future<ZipReader> _parse(_Source src) async {
    final tailSize = src.length < 66000 ? src.length : 66000;
    final tail = await src.read(src.length - tailSize, tailSize);
    var at = -1;
    for (var i = tail.length - 22; i >= 0; i--) {
      if (tail[i] == 0x50 && tail[i + 1] == 0x4b && tail[i + 2] == 5 && tail[i + 3] == 6) {
        at = i;
        break;
      }
    }
    if (at < 0) throw const FormatException('Not a zip file');
    final end = ByteData.sublistView(tail, at);
    var count = end.getUint16(10, Endian.little);
    var dirSize = end.getUint32(12, Endian.little);
    var dirAt = end.getUint32(16, Endian.little);
    if (count == 0xffff || dirSize == 0xffffffff || dirAt == 0xffffffff) {
      final locator = ByteData.sublistView(tail, at - 20);
      final z64At = locator.getUint64(8, Endian.little);
      final z64 = ByteData.sublistView(await src.read(z64At, 56));
      count = z64.getUint64(32, Endian.little);
      dirSize = z64.getUint64(40, Endian.little);
      dirAt = z64.getUint64(48, Endian.little);
    }
    final dir = await src.read(dirAt, dirSize);
    final view = ByteData.sublistView(dir);
    final entries = <String, ZipEntry>{};
    var p = 0;
    for (var i = 0; i < count && p + 46 <= dir.length; i++) {
      if (view.getUint32(p, Endian.little) != 0x02014b50) break;
      final flags = view.getUint16(p + 8, Endian.little);
      final method = view.getUint16(p + 10, Endian.little);
      var packed = view.getUint32(p + 20, Endian.little);
      var size = view.getUint32(p + 24, Endian.little);
      final nameLen = view.getUint16(p + 28, Endian.little);
      final extraLen = view.getUint16(p + 30, Endian.little);
      final noteLen = view.getUint16(p + 32, Endian.little);
      var offset = view.getUint32(p + 42, Endian.little);
      final raw = dir.sublist(p + 46, p + 46 + nameLen);
      if (size == 0xffffffff || packed == 0xffffffff || offset == 0xffffffff) {
        var e = p + 46 + nameLen;
        final stop = e + extraLen;
        while (e + 4 <= stop) {
          final id = view.getUint16(e, Endian.little), len = view.getUint16(e + 2, Endian.little);
          if (id == 1) {
            var q = e + 4;
            if (size == 0xffffffff) {
              size = view.getUint64(q, Endian.little);
              q += 8;
            }
            if (packed == 0xffffffff) {
              packed = view.getUint64(q, Endian.little);
              q += 8;
            }
            if (offset == 0xffffffff) offset = view.getUint64(q, Endian.little);
          }
          e += 4 + len;
        }
      }
      String name;
      try {
        name = utf8.decode(raw);
      } catch (_) {
        name = latin1.decode(raw);
      }
      name = name.replaceAll('\\', '/');
      if (!name.endsWith('/')) entries[name] = ZipEntry(name, method, packed, size, offset, flags & 1 == 1);
      p += 46 + nameLen + extraLen + noteLen;
    }
    return ZipReader._(src, entries);
  }

  bool has(String name) => entries.containsKey(name) || _lower.containsKey(name.toLowerCase());

  Future<Uint8List?> read(String name) async {
    final e = entries[name] ?? entries[_lower[name.toLowerCase()]];
    if (e == null) return null;
    if (e.encrypted) throw const FormatException('This file is password protected');
    final head = ByteData.sublistView(await _source.read(e.offset, 30));
    final start = e.offset + 30 + head.getUint16(26, Endian.little) + head.getUint16(28, Endian.little);
    final data = await _source.read(start, e.packed);
    if (e.method == 0) return data;
    if (e.method != 8) throw FormatException('Unsupported zip method ${e.method}');
    return Uint8List.fromList(ZLibDecoder(raw: true).convert(data));
  }

  Future<String?> text(String name) async {
    final b = await read(name);
    return b == null ? null : decodeText(b);
  }

  Future<void> close() => _source.close();
}

abstract class _Source {
  int get length;
  Future<Uint8List> read(int at, int count);
  Future<void> close();
}

class _FileSource implements _Source {
  _FileSource(this.file, this.length);
  final RandomAccessFile file;
  @override
  final int length;
  Future<void> _turn = Future.value();

  // RandomAccessFile allows one pending operation, so reads queue up.
  @override
  Future<Uint8List> read(int at, int count) {
    final result = _turn.then((_) async {
      if (at < 0 || at + count > length) throw const FormatException('Damaged zip file');
      await file.setPosition(at);
      return file.read(count);
    });
    _turn = result.then((_) {}, onError: (_) {});
    return result;
  }

  @override
  Future<void> close() => _turn.then((_) => file.close());
}

class _MemorySource implements _Source {
  _MemorySource(this.bytes);
  final Uint8List bytes;
  @override
  int get length => bytes.length;
  @override
  Future<Uint8List> read(int at, int count) async {
    if (at < 0 || at + count > length) throw const FormatException('Damaged zip file');
    return Uint8List.sublistView(bytes, at, at + count);
  }

  @override
  Future<void> close() async {}
}

/// Writes an uncompressed zip. Comic pages are already compressed images.
class ZipStoreWriter {
  ZipStoreWriter(String path) : _out = File(path).openSync(mode: FileMode.write);
  final RandomAccessFile _out;
  final _dir = BytesBuilder();
  var _count = 0;
  var _at = 0;

  static final _table = List<int>.generate(256, (n) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = c & 1 == 1 ? 0xedb88320 ^ (c >> 1) : c >> 1;
    }
    return c;
  });

  static int crc32(List<int> data) {
    var c = 0xffffffff;
    for (final b in data) {
      c = _table[(c ^ b) & 0xff] ^ (c >> 8);
    }
    return c ^ 0xffffffff;
  }

  void add(String name, Uint8List data) {
    final raw = utf8.encode(name);
    final crc = crc32(data);
    final head = ByteData(30)
      ..setUint32(0, 0x04034b50, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(6, 0x800, Endian.little)
      ..setUint32(14, crc, Endian.little)
      ..setUint32(18, data.length, Endian.little)
      ..setUint32(22, data.length, Endian.little)
      ..setUint16(26, raw.length, Endian.little);
    final entry = ByteData(46)
      ..setUint32(0, 0x02014b50, Endian.little)
      ..setUint16(4, 20, Endian.little)
      ..setUint16(6, 20, Endian.little)
      ..setUint16(8, 0x800, Endian.little)
      ..setUint32(16, crc, Endian.little)
      ..setUint32(20, data.length, Endian.little)
      ..setUint32(24, data.length, Endian.little)
      ..setUint16(28, raw.length, Endian.little)
      ..setUint32(42, _at, Endian.little);
    _out
      ..writeFromSync(head.buffer.asUint8List())
      ..writeFromSync(raw)
      ..writeFromSync(data);
    _dir
      ..add(entry.buffer.asUint8List())
      ..add(raw);
    _at += 30 + raw.length + data.length;
    _count++;
  }

  void close() {
    final dir = _dir.takeBytes();
    final end = ByteData(22)
      ..setUint32(0, 0x06054b50, Endian.little)
      ..setUint16(8, _count, Endian.little)
      ..setUint16(10, _count, Endian.little)
      ..setUint32(12, dir.length, Endian.little)
      ..setUint32(16, _at, Endian.little);
    _out
      ..writeFromSync(dir)
      ..writeFromSync(end.buffer.asUint8List())
      ..closeSync();
  }
}

const _cp1252 = {
  0x80: 0x20ac, 0x82: 0x201a, 0x83: 0x192, 0x84: 0x201e, 0x85: 0x2026, 0x86: 0x2020, 0x87: 0x2021, 0x88: 0x2c6,
  0x89: 0x2030, 0x8a: 0x160, 0x8b: 0x2039, 0x8c: 0x152, 0x8e: 0x17d, 0x91: 0x2018, 0x92: 0x2019, 0x93: 0x201c,
  0x94: 0x201d, 0x95: 0x2022, 0x96: 0x2013, 0x97: 0x2014, 0x98: 0x2dc, 0x99: 0x2122, 0x9a: 0x161, 0x9b: 0x203a,
  0x9c: 0x153, 0x9e: 0x17e, 0x9f: 0x178, //
};

String decodeCp1252(List<int> b) => String.fromCharCodes(b.map((c) => _cp1252[c] ?? c));

String decodeText(Uint8List b) {
  if (b.length >= 2 && b[0] == 0xff && b[1] == 0xfe) return _utf16(b, Endian.little);
  if (b.length >= 2 && b[0] == 0xfe && b[1] == 0xff) return _utf16(b, Endian.big);
  final from = b.length >= 3 && b[0] == 0xef && b[1] == 0xbb && b[2] == 0xbf ? 3 : 0;
  try {
    return utf8.decode(Uint8List.sublistView(b, from));
  } on FormatException {
    return decodeCp1252(b);
  }
}

String _utf16(Uint8List b, Endian e) {
  final v = ByteData.sublistView(b);
  return String.fromCharCodes([for (var i = 2; i + 1 < b.length; i += 2) v.getUint16(i, e)]);
}

String resolvePath(String base, String href) {
  final clean = Uri.decodeFull(href.split('#').first.replaceAll('%23', '\u0000')).replaceAll('\u0000', '#');
  final parts = clean.startsWith('/') ? <String>[] : (base.split('/')..removeLast());
  for (final s in clean.split('/')) {
    if (s == '..') {
      if (parts.isNotEmpty) parts.removeLast();
    } else if (s.isNotEmpty && s != '.') {
      parts.add(s);
    }
  }
  return parts.join('/');
}

int naturalCompare(String a, String b) {
  final re = RegExp(r'\d+|\D+');
  final x = re.allMatches(a.toLowerCase()).map((m) => m[0]!).toList();
  final y = re.allMatches(b.toLowerCase()).map((m) => m[0]!).toList();
  for (var i = 0; i < x.length && i < y.length; i++) {
    final m = BigInt.tryParse(x[i]), n = BigInt.tryParse(y[i]);
    final c = m != null && n != null ? m.compareTo(n) : x[i].compareTo(y[i]);
    if (c != 0) return c;
  }
  return x.length.compareTo(y.length);
}
