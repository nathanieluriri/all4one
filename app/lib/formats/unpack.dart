import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

import 'book.dart';

@Native<Int32 Function(Pointer<Utf8>, Pointer<Utf8>, Pointer<Utf8>, Pointer<Int32>)>(symbol: 'a4_unpack')
external int _unpack(Pointer<Utf8> path, Pointer<Utf8> dir, Pointer<Utf8> ends, Pointer<Int32> state);

@Native<Int64 Function(Pointer<Utf8>)>(symbol: 'a4_free_space')
external int _free(Pointer<Utf8> path);

/// Bytes that still fit in the folder [dir], or null when nobody can tell.
int? freeSpace(String dir) {
  final a = dir.toNativeUtf8();
  try {
    final n = _free(a);
    return n < 0 ? null : n;
  } finally {
    malloc.free(a);
  }
}

class Cancelled implements Exception {
  const Cancelled();
}

const imageEnds = '.jpg|.jpeg|.png|.gif|.webp|.bmp|comicinfo.xml';

/// Takes the pictures out of a RAR, 7z or tar file, or the files that end in one
/// of [ends], in lower case. Returns their names; file number i in [dir] belongs
/// to name i.
Future<List<String>> unpackArchive(String path, String dir, {String ends = imageEnds, void Function(double part)? onPart, bool Function()? stop}) async {
  await Directory(dir).create(recursive: true);
  final state = calloc<Int32>(4), where = state.address;
  final look = onPart == null && stop == null
      ? null
      : Timer.periodic(const Duration(milliseconds: 100), (_) {
          if (stop?.call() ?? false) state[0] = 1;
          onPart?.call(state[2] / 1000);
        });
  final int code, why;
  try {
    code = await _away(path, dir, ends, where);
    why = state[3];
  } finally {
    look?.cancel();
    calloc.free(state);
  }
  if (code == 2) throw const FormatException('This archive has a password or a method that can\'t be read');
  if (code == 3) throw FileSystemException('Couldn\'t write the files', dir, OSError('', why));
  if (code == 4) throw const Cancelled();
  if (code != 0) throw const FormatException('This archive is damaged');
  final names = await File('$dir/names').readAsString();
  return names.split('\n').where((n) => n.isNotEmpty).toList();
}

// On its own, so that nothing of the caller goes along.
Future<int> _away(String path, String dir, String ends, int state) => Isolate.run(() => _run(path, dir, ends, state));

int _run(String path, String dir, String ends, int state) {
  final a = path.toNativeUtf8(), b = dir.toNativeUtf8(), c = ends.toNativeUtf8();
  try {
    return _unpack(a, b, c, Pointer.fromAddress(state));
  } finally {
    malloc
      ..free(a)
      ..free(b)
      ..free(c);
  }
}

/// What a file really is, whatever its name says. Many .cbr files are zips.
Future<String?> sniff(String path) async {
  final f = await File(path).open();
  try {
    final h = await f.read(300);
    if (h.length < 8) return null;
    bool at(int o, List<int> m) => h.length >= o + m.length && [for (var i = 0; i < m.length; i++) h[o + i] == m[i]].every((x) => x);
    if (at(0, [0x50, 0x4b, 3, 4])) return 'zip';
    if (at(0, [0x52, 0x61, 0x72, 0x21])) return 'rar';
    if (at(0, [0x37, 0x7a, 0xbc, 0xaf])) return '7z';
    if (at(257, 'ustar'.codeUnits)) return 'tar';
    if (at(0, '%PDF'.codeUnits)) return 'pdf';
    if (at(60, 'BOOKMOBI'.codeUnits)) return 'mobi';
    if (at(0, 'TPZ0'.codeUnits) || at(0, [0xea, 0x44, 0x52, 0x4d])) throw const LockedFile();
    if (at(4, 'ftypaax'.codeUnits)) throw const LockedFile();
    return null;
  } finally {
    await f.close();
  }
}
