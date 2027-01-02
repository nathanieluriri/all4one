import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../data/lang.dart';
import 'book.dart';
import 'zip.dart';

class AudioChapter {
  AudioChapter(this.title, this.startMs);
  final String title;
  final int startMs;
}

class AudioInfo {
  String? title, artist, album, genre, comment;
  int? year, track;
  int durationMs = 0;
  Uint8List? cover;
  List<AudioChapter> chapters = [];
}

Future<AudioInfo> readAudio(String path) async {
  final f = await File(path).open();
  final info = AudioInfo();
  try {
    final head = await f.read(12);
    if (head.length < 12) throw BadFile(t('import.audioEmpty'));
    if (latin1.decode(head.sublist(4, 8)) == 'ftyp') {
      if (latin1.decode(head.sublist(8, 11)) == 'aax') throw const LockedFile();
      await _Mp4(f, info).read();
    } else if (latin1.decode(head.sublist(0, 4)) == 'fLaC') {
      await _flac(f, info);
    } else {
      await _mp3(f, info);
    }
  } finally {
    await f.close();
  }
  return info;
}

class _Mp4 {
  _Mp4(this.f, this.info);
  final RandomAccessFile f;
  final AudioInfo info;
  final _tracks = <_Track>[];
  List<AudioChapter> _nero = [];

  static const _parents = {'moov', 'udta', 'trak', 'mdia', 'minf', 'stbl', 'ilst', 'tref'};

  Future<void> read() async {
    await _walk(0, await f.length(), '');
    final chap = _tracks.expand((t) => t.chapters).toSet();
    final text = _tracks.where((t) => chap.contains(t.id) && t.handler == 'text').firstOrNull;
    if (text != null) {
      try {
        info.chapters = await _textTrack(text);
      } on RangeError {
        info.chapters = [];
      }
    }
    if (info.chapters.isEmpty) info.chapters = _nero;
  }

  Future<Uint8List> _at(int at, int n) async {
    await f.setPosition(at);
    return f.read(n);
  }

  Future<void> _walk(int from, int to, String path) async {
    var at = from;
    while (at + 8 <= to) {
      final h = ByteData.sublistView(await _at(at, 16));
      if (h.lengthInBytes < 8) return;
      var size = h.getUint32(0);
      final type = latin1.decode(h.buffer.asUint8List(h.offsetInBytes + 4, 4));
      var head = 8;
      if (size == 1 && h.lengthInBytes >= 16) {
        size = h.getUint64(8);
        head = 16;
      } else if (size == 0) {
        size = to - at;
      }
      if (size < head || at + size > to) return;
      final body = at + head, end = at + size;
      if (type == 'trak') _tracks.add(_Track());
      if (_parents.contains(type)) {
        await _walk(body, end, '$path/$type');
      } else if (type == 'meta') {
        final peek = await _at(body + 4, 4);
        await _walk(latin1.decode(peek) == 'hdlr' ? body : body + 4, end, '$path/meta');
      } else if (path.endsWith('ilst')) {
        await _tag(type, body, end);
      } else if (const {'mvhd', 'mdhd', 'tkhd', 'hdlr', 'chap', 'stts', 'stsz', 'stco', 'co64', 'stsc', 'chpl'}.contains(type)) {
        _leaf(type, await _at(body, end - body));
      }
      at = end;
    }
  }

  void _leaf(String type, Uint8List b) {
    final v = ByteData.sublistView(b);
    final t = _tracks.lastOrNull;
    switch (type) {
      case 'mvhd':
        final wide = b[0] == 1;
        final scale = v.getUint32(wide ? 20 : 12);
        final d = wide ? v.getUint64(24) : v.getUint32(16);
        if (scale > 0) info.durationMs = d * 1000 ~/ scale;
      case 'mdhd':
        t?.scale = v.getUint32(b[0] == 1 ? 20 : 12);
      case 'tkhd':
        t?.id = v.getUint32(b[0] == 1 ? 20 : 12);
      case 'hdlr':
        t?.handler = latin1.decode(b.sublist(8, 12));
      case 'chap':
        t?.chapters.addAll([for (var i = 0; i + 4 <= b.length; i += 4) v.getUint32(i)]);
      case 'stts':
        t?.times = [for (var i = 0; i < v.getUint32(4); i++) (v.getUint32(8 + i * 8), v.getUint32(12 + i * 8))];
      case 'stsz':
        final same = v.getUint32(4), n = v.getUint32(8);
        t?.sizes = same > 0 ? List.filled(n > 100000 ? 0 : n, same) : [for (var i = 0; i < n && t.handler != 'soun'; i++) v.getUint32(12 + i * 4)];
      case 'stco':
        if (t?.handler != 'soun') t?.offsets = [for (var i = 0; i < v.getUint32(4); i++) v.getUint32(8 + i * 4)];
      case 'co64':
        if (t?.handler != 'soun') t?.offsets = [for (var i = 0; i < v.getUint32(4); i++) v.getUint64(8 + i * 8)];
      case 'stsc':
        if (t?.handler != 'soun') t?.runs = [for (var i = 0; i < v.getUint32(4); i++) (v.getUint32(8 + i * 12), v.getUint32(12 + i * 12))];
      case 'chpl':
        var p = b[0] == 1 ? 9 : 5;
        final n = b[p - 1];
        for (var i = 0; i < n && p + 9 <= b.length; i++) {
          final start = v.getUint64(p) ~/ 10000, len = b[p + 8];
          _nero.add(AudioChapter(utf8.decode(b.sublist(p + 9, (p + 9 + len).clamp(0, b.length)), allowMalformed: true), start));
          p += 9 + len;
        }
    }
  }

  Future<List<AudioChapter>> _textTrack(_Track t) async {
    final starts = <int>[];
    var clock = 0;
    for (final (n, d) in t.times) {
      for (var i = 0; i < n; i++) {
        starts.add(clock * 1000 ~/ (t.scale == 0 ? 1 : t.scale));
        clock += d;
      }
    }
    final out = <AudioChapter>[];
    var sample = 0;
    for (var chunk = 0; chunk < t.offsets.length; chunk++) {
      var per = 1;
      for (final (first, n) in t.runs) {
        if (chunk + 1 >= first) per = n;
      }
      var at = t.offsets[chunk];
      for (var i = 0; i < per && sample < t.sizes.length && sample < starts.length; i++, sample++) {
        final b = await _at(at, t.sizes[sample]);
        at += t.sizes[sample];
        if (b.length < 2) continue;
        final len = (b[0] << 8 | b[1]).clamp(0, b.length - 2);
        final raw = Uint8List.fromList(b.sublist(2, 2 + len));
        out.add(AudioChapter(decodeText(raw).trim(), starts[sample]));
      }
    }
    return out;
  }

  Future<void> _tag(String type, int from, int to) async {
    if (to - from < 16 || to - from > 20 << 20) return;
    final b = await _at(from, to - from);
    if (latin1.decode(b.sublist(4, 8)) != 'data') return;
    final data = b.sublist(16);
    String text() => utf8.decode(data, allowMalformed: true).trim();
    switch (type) {
      case '\xa9nam':
        info.title = text();
      case '\xa9ART':
        info.artist = text();
      case 'aART':
        info.artist ??= text();
      case '\xa9alb':
        info.album = text();
      case '\xa9gen':
        info.genre = text();
      case '\xa9cmt' || 'desc' || 'ldes':
        info.comment ??= text();
      case '\xa9day':
        info.year = int.tryParse(RegExp(r'\d{4}').stringMatch(text()) ?? '');
      case 'trkn':
        if (data.length >= 4) info.track = data[2] << 8 | data[3];
      case 'covr':
        info.cover ??= data;
    }
  }
}

class _Track {
  int id = 0, scale = 1;
  String handler = '';
  final chapters = <int>[];
  List<(int, int)> times = [], runs = [];
  List<int> sizes = [], offsets = [];
}

Future<void> _flac(RandomAccessFile f, AudioInfo info) async {
  final total = await f.length(), marks = <String, (int?, String?)>{};
  var at = 4, last = false;
  while (!last && at + 4 <= total) {
    await f.setPosition(at);
    final h = await f.read(4), size = h[1] << 16 | h[2] << 8 | h[3];
    last = h[0] & 128 != 0;
    at += 4 + size;
    if (at > total) break;
    final kind = h[0] & 127;
    if (kind != 0 && kind != 4 && kind != 6) continue;
    final b = await f.read(size), v = ByteData.sublistView(b);
    if (kind == 0 && size >= 18) {
      final rate = b[10] << 12 | b[11] << 4 | b[12] >> 4;
      if (rate > 0) info.durationMs = ((b[13] & 15) << 32 | v.getUint32(14)) * 1000 ~/ rate;
    } else if (kind == 4 && size >= 8) {
      var k = 4 + v.getUint32(0, Endian.little);
      if (k + 4 > size) continue;
      final n = v.getUint32(k, Endian.little);
      k += 4;
      for (var i = 0; i < n && k + 4 <= size; i++) {
        final to = k + 4 + v.getUint32(k, Endian.little);
        if (to > size) break;
        final x = utf8.decode(b.sublist(k + 4, to), allowMalformed: true), eq = x.indexOf('=');
        k = to;
        if (eq > 0) _tag(info, marks, x.substring(0, eq).toUpperCase(), x.substring(eq + 1));
      }
    } else if (kind == 6 && size >= 32) {
      final kindAt = 8 + v.getUint32(4);
      if (kindAt + 4 > size) continue;
      final start = kindAt + 4 + v.getUint32(kindAt) + 20;
      if (start <= size) info.cover ??= b.sublist(start, min(size, start + v.getUint32(start - 4)));
    }
  }
  info.chapters = [
    for (final e in marks.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
      if (e.value case (final ms?, final name)) AudioChapter(name ?? '', ms),
  ];
}

void _tag(AudioInfo info, Map<String, (int?, String?)> marks, String key, String value) {
  if (value.isEmpty) return;
  switch (key) {
    case 'TITLE':
      info.title = value;
    case 'ARTIST':
      info.artist ??= value;
    case 'ALBUM':
      info.album = value;
    case 'GENRE':
      info.genre = value;
    case 'DESCRIPTION' || 'COMMENT':
      info.comment = value;
    case 'DATE':
      info.year = int.tryParse(value.split('-').first);
    case 'TRACKNUMBER':
      info.track = int.tryParse(value.split('/').first);
    default:
      final m = RegExp(r'^CHAPTER(\d+)(NAME)?$').firstMatch(key);
      if (m == null) return;
      final (ms, name) = marks[m[1]!] ?? (null, null);
      if (m[2] != null) {
        marks[m[1]!] = (ms, value);
      } else if (RegExp(r'^(\d+):(\d+):(\d+)(?:\.(\d{1,3}))?').firstMatch(value) case final c?) {
        marks[m[1]!] = (((int.parse(c[1]!) * 60 + int.parse(c[2]!)) * 60 + int.parse(c[3]!)) * 1000 + int.parse((c[4] ?? '0').padRight(3, '0')), name);
      }
  }
}

Future<void> _mp3(RandomAccessFile f, AudioInfo info) async {
  final total = await f.length();
  await f.setPosition(0);
  final h = await f.read(10);
  var audio = 0;
  if (latin1.decode(h.sublist(0, 3)) == 'ID3') {
    final size = h[6] << 21 | h[7] << 14 | h[8] << 7 | h[9];
    audio = size + 10;
    _id3(await f.read(size), h[3], info);
  }
  await f.setPosition(audio);
  final b = await f.read(8192);
  for (var i = 0; i + 4 < b.length; i++) {
    if (b[i] != 0xff || b[i + 1] & 0xe0 != 0xe0) continue;
    final version = (b[i + 1] >> 3) & 3, layer = (b[i + 1] >> 1) & 3, rateIndex = b[i + 2] >> 4, hz = (b[i + 2] >> 2) & 3;
    if (version == 1 || layer != 1 || rateIndex == 0 || rateIndex == 15 || hz == 3) continue;
    const v1 = [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320];
    const v2 = [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160];
    final kbps = (version == 3 ? v1 : v2)[rateIndex];
    final rate =
        const [44100, 48000, 32000][hz] ~/
        (version == 3
            ? 1
            : version == 2
            ? 2
            : 4);
    final perFrame = version == 3 ? 1152 : 576;
    final mono = b[i + 3] >> 6 == 3;
    final side = version == 3 ? (mono ? 17 : 32) : (mono ? 9 : 17);
    final x = i + 4 + side;
    int? frames;
    if (x + 12 < b.length) {
      final tag = latin1.decode(b.sublist(x, x + 4));
      final v = ByteData.sublistView(b);
      if ((tag == 'Xing' || tag == 'Info') && v.getUint32(x + 4) & 1 == 1) frames = v.getUint32(x + 8);
      if (latin1.decode(b.sublist(i + 36, i + 40)) == 'VBRI') frames = v.getUint32(i + 50);
    }
    info.durationMs = frames != null ? frames * perFrame * 1000 ~/ rate : (total - audio) * 8 ~/ kbps;
    return;
  }
}

void _id3(Uint8List b, int version, AudioInfo info) {
  String text(Uint8List d) {
    if (d.isEmpty) return '';
    final body = d.sublist(1);
    final s = switch (d[0]) {
      0 => decodeCp1252(body),
      3 => utf8.decode(body, allowMalformed: true),
      _ => decodeText(d[0] == 2 ? Uint8List.fromList([0xfe, 0xff, ...body]) : body),
    };
    return s.split('\u0000').first.trim();
  }

  void frames(Uint8List b, void Function(String id, Uint8List data) use) {
    final old = version == 2;
    var p = 0;
    while (p + (old ? 6 : 10) <= b.length && b[p] != 0) {
      final id = latin1.decode(b.sublist(p, p + (old ? 3 : 4)));
      final int size, head;
      if (old) {
        size = b[p + 3] << 16 | b[p + 4] << 8 | b[p + 5];
        head = 6;
      } else {
        size = version == 4 ? b[p + 4] << 21 | b[p + 5] << 14 | b[p + 6] << 7 | b[p + 7] : b[p + 4] << 24 | b[p + 5] << 16 | b[p + 6] << 8 | b[p + 7];
        head = 10;
      }
      if (size <= 0 || p + head + size > b.length) return;
      use(id, b.sublist(p + head, p + head + size));
      p += head + size;
    }
  }

  frames(b, (id, d) {
    switch (id) {
      case 'TIT2' || 'TT2':
        info.title = text(d);
      case 'TPE1' || 'TP1':
        info.artist = text(d);
      case 'TPE2' || 'TP2':
        info.artist ??= text(d);
      case 'TALB' || 'TAL':
        info.album = text(d);
      case 'TCON' || 'TCO':
        info.genre = text(d);
      case 'TRCK' || 'TRK':
        info.track = int.tryParse(text(d).split('/').first);
      case 'TYER' || 'TDRC' || 'TYE' || 'TDRL':
        info.year ??= int.tryParse(RegExp(r'\d{4}').stringMatch(text(d)) ?? '');
      case 'APIC' || 'PIC':
        if (info.cover != null) return;
        var p = id == 'PIC' ? 5 : d.indexOf(0, 1) + 2;
        if (d[0] == 0 || d[0] == 3) {
          p = d.indexOf(0, p) + 1;
        } else {
          while (p + 1 < d.length && (d[p] != 0 || d[p + 1] != 0)) {
            p += 2;
          }
          p += 2;
        }
        if (p > 0 && p < d.length) info.cover = d.sublist(p);
      case 'CHAP':
        final z = d.indexOf(0);
        final start = ByteData.sublistView(d).getUint32(z + 1);
        var title = '';
        frames(d.sublist(z + 17), (sub, sd) {
          if (sub == 'TIT2') title = text(sd);
        });
        info.chapters.add(AudioChapter(title, start));
    }
  });
  info.chapters.sort((a, b) => a.startMs - b.startMs);
}
