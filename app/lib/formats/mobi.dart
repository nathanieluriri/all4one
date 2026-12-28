import 'dart:convert';
import 'dart:typed_data';

import 'book.dart';
import 'zip.dart';

class _Head {
  _Head(Uint8List r) : _r = r, _v = ByteData.sublistView(r) {
    if (r.length < 32 || latin1.decode(r.sublist(16, 20)) != 'MOBI') throw const FormatException('Not a Kindle book');
  }
  final Uint8List _r;
  final ByteData _v;
  int _u32(int at) => at + 4 <= _r.length ? _v.getUint32(at) : 0xffffffff;

  int get compression => _v.getUint16(0);
  int get textRecords => _v.getUint16(8);
  int get encryption => _v.getUint16(12);
  int get length => _u32(20);
  bool get utf8Text => _u32(28) == 65001;
  int get version => _u32(36);
  int get resourceStart => _u32(108);
  int get huff => _u32(112);
  int get huffCount => _u32(116);
  bool get hasExth => _u32(128) & 0x40 != 0;
  int get trailing => length >= 228 ? _u32(240) : 0;
  int get ncx => length >= 232 ? _u32(244) : 0xffffffff;
  int get fdst => _u32(192);
  int get frag => _u32(248);
  int get skel => _u32(252);

  String get title {
    final at = _u32(84), len = _u32(88);
    return at + len > _r.length ? '' : text(_r.sublist(at, at + len));
  }

  String text(List<int> b) => utf8Text ? utf8.decode(b, allowMalformed: true) : decodeCp1252(b);

  late final Map<int, List<Uint8List>> exth = () {
    final out = <int, List<Uint8List>>{};
    if (!hasExth) return out;
    final base = 16 + length;
    if (base + 12 > _r.length || latin1.decode(_r.sublist(base, base + 4)) != 'EXTH') return out;
    var p = base + 12;
    for (var i = _u32(base + 8); i > 0 && p + 8 <= _r.length; i--) {
      final type = _u32(p), len = _u32(p + 4);
      if (len < 8 || p + len > _r.length) break;
      (out[type] ??= []).add(_r.sublist(p + 8, p + len));
      p += len;
    }
    return out;
  }();

  String? field(int type) {
    final v = exth[type];
    return v == null ? null : v.map((b) => text(b).trim()).where((s) => s.isNotEmpty).join(', ');
  }

  int? number(int type) {
    final v = exth[type]?.first;
    return v == null || v.length != 4 ? null : ByteData.sublistView(v).getUint32(0);
  }
}

class _Row {
  _Row(this.name, this.tags);
  final String name;
  final Map<int, List<int>> tags;
}

(int, int) _varLen(Uint8List b, int at) {
  var value = 0, n = 0;
  while (n < 4 && at + n < b.length) {
    final c = b[at + n++];
    value = (value << 7) | (c & 0x7f);
    if (c & 0x80 != 0) break;
  }
  return (value, n);
}

/// MOBI, PRC and AZW3. A file can hold the old and the new layout side by
/// side, in which case the new one is read.
class MobiBook extends RawBook {
  MobiBook._(this._records);
  final List<Uint8List> _records;
  late _Head _head;
  late int _base;
  late int _resources;
  @override
  final meta = BookMeta();
  @override
  final sections = <RawSection>[];
  @override
  final toc = <TocEntry>[];
  final _anchorSection = <String, int>{};
  List<Uint8List> _flows = [];
  int? _coverRecord;

  static MobiBook parse(Uint8List file) {
    final v = ByteData.sublistView(file);
    if (file.length < 80 || latin1.decode(file.sublist(60, 68)) != 'BOOKMOBI') {
      if (file.length > 4 && latin1.decode(file.sublist(0, 4)) == 'TPZ0') throw const LockedFile();
      throw const FormatException('Not a Kindle book');
    }
    final n = v.getUint16(76);
    final at = [for (var i = 0; i < n; i++) v.getUint32(78 + i * 8), file.length];
    final records = [for (var i = 0; i < n; i++) Uint8List.sublistView(file, at[i], at[i + 1] < at[i] ? at[i] : at[i + 1])];
    return MobiBook._(records).._read();
  }

  Uint8List _rec(int i) => _records[_base + i];

  void _read() {
    _base = 0;
    _head = _Head(_records[0]);
    if (_head.encryption != 0) throw const LockedFile();
    _resources = _head.resourceStart;
    final first = _head;
    if (_head.version < 8) {
      final next = _head.number(121);
      if (next != null && next < _records.length && next > 0) {
        try {
          _head = _Head(_records[next]);
          _base = next;
        } on FormatException {
          _base = 0;
        }
      }
    }
    final h = _head;
    String? pick(int t) => h.field(t) ?? first.field(t);
    meta
      ..title = pick(503) ?? (h.title.isEmpty ? first.title : h.title)
      ..author = _names(h.exth[100] ?? first.exth[100], h)
      ..language = pick(524)
      ..description = pick(103)?.replaceAll(RegExp(r'<[^>]+>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim()
      ..year = int.tryParse(RegExp(r'\d{4}').stringMatch(pick(106) ?? '') ?? '')
      ..subjects = pick(105)?.split(RegExp('[,;]')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList() ?? [];
    final cover = h.number(201) ?? first.number(201) ?? h.number(202) ?? first.number(202);
    if (cover != null && cover != 0xffffffff) _coverRecord = _resources + cover;

    final raw = _text();
    h.version >= 8 ? _readNew(raw) : _readOld(raw);
    if (sections.isEmpty) throw const FormatException('This book has no text');
  }

  static String? _names(List<Uint8List>? names, _Head h) => names
      ?.map((b) {
        final p = h.text(b).split(',');
        return p.length == 2 ? '${p[1].trim()} ${p[0].trim()}' : h.text(b).trim();
      })
      .join(', ');

  Uint8List _text() {
    final out = BytesBuilder(copy: false);
    final List<int> Function(Uint8List) unpack = switch (_head.compression) {
      1 => (b) => b,
      2 => _palmDoc,
      17480 => _Huff(_rec(_head.huff), [for (var i = 1; i < _head.huffCount; i++) _rec(_head.huff + i)]).unpack,
      _ => throw const FormatException('Unknown Kindle compression'),
    };
    final flags = _head.trailing == 0xffffffff ? 0 : _head.trailing;
    for (var i = 1; i <= _head.textRecords && _base + i < _records.length; i++) {
      var r = _rec(i);
      for (var f = flags >> 1; f != 0; f >>= 1) {
        if (f & 1 == 0) continue;
        var size = 0;
        for (final b in r.sublist(r.length < 4 ? 0 : r.length - 4)) {
          if (b & 0x80 != 0) size = 0;
          size = (size << 7) | (b & 0x7f);
        }
        r = Uint8List.sublistView(r, 0, (r.length - size).clamp(0, r.length));
      }
      if (flags & 1 == 1 && r.isNotEmpty) {
        r = Uint8List.sublistView(r, 0, (r.length - (r.last & 3) - 1).clamp(0, r.length));
      }
      out.add(unpack(r));
    }
    return out.takeBytes();
  }

  static List<int> _palmDoc(Uint8List a) {
    final out = <int>[];
    for (var i = 0; i < a.length; i++) {
      final b = a[i];
      if (b == 0 || (b > 8 && b < 0x80)) {
        out.add(b);
      } else if (b <= 8) {
        for (var k = 0; k < b && i + 1 < a.length; k++) {
          out.add(a[++i]);
        }
      } else if (b < 0xc0) {
        if (i + 1 >= a.length) break;
        final pair = (b << 8) | a[++i];
        final back = (pair & 0x3fff) >> 3, len = (pair & 7) + 3;
        for (var k = 0; k < len; k++) {
          out.add(out.length - back >= 0 && back > 0 ? out[out.length - back] : 32);
        }
      } else {
        out
          ..add(32)
          ..add(b ^ 0x80);
      }
    }
    return out;
  }

  (List<_Row>, Map<int, String>) _index(int at) {
    final main = _rec(at);
    final v = ByteData.sublistView(main);
    if (latin1.decode(main.sublist(0, 4)) != 'INDX') throw const FormatException('Damaged index');
    final tagx = v.getUint32(4), count = v.getUint32(24), strings = v.getUint32(52);
    final tagxLen = v.getUint32(tagx + 4), controls = v.getUint32(tagx + 8);
    final table = [for (var p = tagx + 12; p + 4 <= tagx + tagxLen; p += 4) main.sublist(p, p + 4)];
    final names = <int, String>{};
    for (var i = 0; i < strings; i++) {
      final r = _rec(at + count + i + 1);
      var p = 0;
      while (p < r.length) {
        final key = p;
        final (len, n) = _varLen(r, p);
        p += n;
        if (len == 0 || p + len > r.length) break;
        names[i * 0x10000 + key] = _head.text(r.sublist(p, p + len));
        p += len;
      }
    }
    final rows = <_Row>[];
    for (var i = 0; i < count; i++) {
      final r = _rec(at + 1 + i);
      final rv = ByteData.sublistView(r);
      final idxt = rv.getUint32(20), n = rv.getUint32(24);
      for (var j = 0; j < n; j++) {
        final o = rv.getUint16(idxt + 4 + 2 * j);
        final len = r[o];
        final name = latin1.decode(r.sublist(o + 1, o + 1 + len));
        final start = o + 1 + len;
        var control = 0, p = start + controls;
        final plan = <(int, int?, int, int)>[];
        for (final t in table) {
          if (t[3] & 1 == 1) {
            control++;
            continue;
          }
          final mask = t[2], value = r[start + control] & mask;
          if (value == mask && _bits(mask) > 1) {
            final (bytes, k) = _varLen(r, p);
            p += k;
            plan.add((t[0], null, bytes, t[1]));
          } else if (value != 0) {
            var shift = 0;
            while ((mask >> shift) & 1 == 0) {
              shift++;
            }
            plan.add((t[0], value >> shift, 0, t[1]));
          }
        }
        final tags = <int, List<int>>{};
        for (final (tag, times, bytes, per) in plan) {
          final values = <int>[];
          if (times != null) {
            for (var k = 0; k < times * per; k++) {
              final (x, m) = _varLen(r, p);
              values.add(x);
              p += m;
            }
          } else {
            var used = 0;
            while (used < bytes) {
              final (x, m) = _varLen(r, p);
              values.add(x);
              p += m;
              used += m;
              if (m == 0) break;
            }
          }
          tags[tag] = values;
        }
        rows.add(_Row(name, tags));
      }
    }
    return (rows, names);
  }

  static int _bits(int x) {
    var n = 0;
    for (; x != 0; x >>= 1) {
      n += x & 1;
    }
    return n;
  }

  void _readNew(Uint8List raw) {
    final fdst = _head.fdst != 0xffffffff && _base + _head.fdst < _records.length ? _rec(_head.fdst) : Uint8List(0);
    if (fdst.length > 12 && latin1.decode(fdst.sublist(0, 4)) == 'FDST') {
      final v = ByteData.sublistView(fdst);
      _flows = [
        for (var i = 0; i < v.getUint32(8); i++)
          Uint8List.sublistView(raw, v.getUint32(12 + i * 8).clamp(0, raw.length), v.getUint32(16 + i * 8).clamp(0, raw.length)),
      ];
    }
    final html = _flows.isEmpty ? raw : _flows[0];
    final (skels, _) = _index(_head.skel);
    final (frags, _) = _index(_head.frag);
    final chunks = <Uint8List>[];
    final fragAt = <(int, int)>[];
    var f = 0;
    for (final s in skels) {
      final offset = s.tags[6]![0], length = s.tags[6]![1];
      final body = BytesBuilder();
      var doc = Uint8List.sublistView(html, offset, offset + length);
      var p = offset + length;
      for (var k = 0; k < s.tags[1]![0] && f < frags.length; k++, f++) {
        final len = frags[f].tags[6]![1];
        final insert = (int.parse(frags[f].name) - offset).clamp(0, doc.length);
        body
          ..add(Uint8List.sublistView(doc, 0, insert))
          ..add(Uint8List.sublistView(html, p, (p + len).clamp(0, html.length)))
          ..add(Uint8List.sublistView(doc, insert));
        doc = body.takeBytes();
        fragAt.add((chunks.length, insert));
        p += len;
      }
      chunks.add(doc);
    }

    final wanted = <int, Set<int>>{};
    String mark(int fid, int off) => 'p$fid-$off';
    void want(int fid, int off) {
      if (fid >= fragAt.length) return;
      final (section, insert) = fragAt[fid];
      (wanted[section] ??= {}).add(insert + off);
      _anchorSection[mark(fid, off)] = section;
      _markAt[(section, insert + off)] = mark(fid, off);
    }

    final link = RegExp(r'kindle:pos:fid:([0-9A-V]+):off:([0-9A-V]+)');
    for (final c in chunks) {
      for (final m in link.allMatches(latin1.decode(c))) {
        want(int.parse(m[1]!, radix: 32), int.parse(m[2]!, radix: 32));
      }
    }
    final entries = <(String, int, int, int)>[];
    if (_head.ncx != 0xffffffff && _base + _head.ncx < _records.length) {
      final (rows, names) = _index(_head.ncx);
      for (final r in rows) {
        final pos = r.tags[6], label = names[r.tags[3]?.firstOrNull];
        if (pos == null || pos.length < 2 || label == null) continue;
        want(pos[0], pos[1]);
        entries.add((label, pos[0], pos[1], r.tags[4]?.firstOrNull ?? 0));
      }
    }

    for (var i = 0; i < chunks.length; i++) {
      var s = _decode(_withMarks(chunks[i], i, wanted[i] ?? const {}));
      s = s.replaceAllMapped(link, (m) => '#${mark(int.parse(m[1]!, radix: 32), int.parse(m[2]!, radix: 32))}');
      final css = StringBuffer();
      for (final m in RegExp(r'kindle:flow:([0-9A-V]+)\?mime=text/css').allMatches(s)) {
        final n = int.parse(m[1]!, radix: 32);
        if (n < _flows.length) css.writeln(_decode(_flows[n]));
      }
      s = s.replaceAllMapped(RegExp(r'kindle:embed:([0-9A-V]+)[^"\x27)]*'), (m) => 'rec:${int.parse(m[1]!, radix: 32)}');
      sections.add(RawSection('$i', () async => s, css: '$css'));
    }
    for (final (label, fid, off, depth) in entries) {
      final to = _anchorSection[mark(fid, off)];
      if (to != null) toc.add(TocEntry(label, to, anchor: mark(fid, off), depth: depth));
    }
    _nameSections();
  }

  final _markAt = <(int, int), String>{};

  Uint8List _withMarks(Uint8List doc, int section, Set<int> at) {
    if (at.isEmpty) return doc;
    final out = BytesBuilder();
    var from = 0;
    for (final want in at.toList()..sort()) {
      var p = want.clamp(0, doc.length);
      final open = doc.lastIndexOf(0x3c, p - 1 < 0 ? 0 : p - 1), shut = doc.lastIndexOf(0x3e, p - 1 < 0 ? 0 : p - 1);
      if (open > shut) p = open;
      if (p < from) p = from;
      out
        ..add(Uint8List.sublistView(doc, from, p))
        ..add(utf8.encode('<a id="${_markAt[(section, want)]}"></a>'));
      from = p;
    }
    out.add(Uint8List.sublistView(doc, from));
    return out.takeBytes();
  }

  String _decode(Uint8List b) => _head.text(b);

  void _readOld(Uint8List raw) {
    final asText = latin1.decode(raw);
    final wanted = <int>{};
    for (final m in RegExp('filepos\\s*=\\s*["\']?(\\d+)', caseSensitive: false).allMatches(asText)) {
      wanted.add(int.parse(m[1]!));
    }
    final entries = <(String, int, int)>[];
    if (_head.ncx != 0xffffffff && _head.ncx != 0 && _base + _head.ncx < _records.length) {
      try {
        final (rows, names) = _index(_head.ncx);
        for (final r in rows) {
          final pos = r.tags[1]?.firstOrNull, label = names[r.tags[3]?.firstOrNull];
          if (pos == null || label == null) continue;
          wanted.add(pos);
          entries.add((label, pos, r.tags[4]?.firstOrNull ?? 0));
        }
      } on Exception {
        entries.clear();
      }
    }
    final cuts = [0, for (final m in RegExp(r'<mbp:pagebreak[^>]*>', caseSensitive: false).allMatches(asText)) m.start, raw.length];
    final guide = RegExp('<reference[^>]*type\\s*=\\s*["\']?toc["\']?[^>]*>', caseSensitive: false).firstMatch(asText)?[0];
    final tocAt = guide == null ? null : int.tryParse(RegExp(r'filepos\D*(\d+)').firstMatch(guide)?[1] ?? '');
    int? tocSection;
    for (var i = 0; i + 1 < cuts.length; i++) {
      final from = cuts[i], to = cuts[i + 1];
      final here = wanted.where((w) => w >= from && (w < to || i + 2 == cuts.length)).toSet();
      final n = sections.length;
      for (final w in here) {
        _anchorSection['f$w'] = n;
        _markAt[(n, w - from)] = 'f$w';
      }
      if (tocAt != null && tocAt >= from && tocAt < to) tocSection = n;
      var s = _decode(_withMarks(Uint8List.sublistView(raw, from, to), n, {for (final w in here) w - from}));
      if (s.replaceAll(RegExp(r'<[^>]+>|&nbsp;|\s'), '').isEmpty && !s.contains(RegExp('recindex', caseSensitive: false))) {
        for (final w in here) {
          _anchorSection['f$w'] = n;
        }
        if (i + 2 < cuts.length) continue;
      }
      s = s
          .replaceAll(RegExp(r'</?mbp:[^>]*>'), '')
          .replaceAllMapped(RegExp('filepos\\s*=\\s*["\']?(\\d+)["\']?', caseSensitive: false), (m) => 'href="#f${int.parse(m[1]!)}"')
          .replaceAllMapped(RegExp('(?:hi|lo)?recindex\\s*=\\s*["\']?(\\d+)["\']?', caseSensitive: false), (m) => 'src="rec:${int.parse(m[1]!)}"')
          .replaceAllMapped(RegExp(r'<(p|div|blockquote)\b([^>]*)>', caseSensitive: false), (m) {
            final a = m[2]!;
            String? unit(String k) => RegExp('$k\\s*=\\s*["\']?(-?[\\d.]+(?:em|pt|px|%)?)').firstMatch(a)?[1];
            final top = unit('height'), indent = unit('width');
            if (top == null && indent == null) return m[0]!;
            return '<${m[1]}$a style="${top == null ? '' : 'margin-top:$top;'}${indent == null ? '' : 'text-indent:$indent;'}">';
          });
      sections.add(RawSection('$n', () async => s));
    }
    for (final (label, pos, depth) in entries) {
      final to = _anchorSection['f$pos'];
      if (to != null && to < sections.length) toc.add(TocEntry(label, to, anchor: 'f$pos', depth: depth));
    }
    if (toc.isEmpty && tocSection != null && tocSection < sections.length) _tocFromLinks(sections[tocSection].html);
    _nameSections();
  }

  void _tocFromLinks(Future<String> Function() html) {
    _late = () async {
      final s = await html();
      for (final m in RegExp(r'<a[^>]*href="#(f\d+)"[^>]*>(.*?)</a>', dotAll: true, caseSensitive: false).allMatches(s)) {
        final label = m[2]!.replaceAll(RegExp(r'<[^>]+>'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
        final to = _anchorSection[m[1]!];
        if (label.isNotEmpty && to != null && to < sections.length) toc.add(TocEntry(label, to, anchor: m[1]));
      }
      _nameSections();
    };
  }

  Future<void> Function()? _late;

  Future<void> finish() async => _late?.call();

  void _nameSections() {
    for (final t in toc) {
      sections[t.section].title ??= t.title;
    }
  }

  @override
  (int, String?)? resolve(String fromSection, String href) {
    if (!href.startsWith('#')) return null;
    final at = _anchorSection[href.substring(1)];
    return at == null || at >= sections.length ? null : (at, href.substring(1));
  }

  @override
  Future<Uint8List?> cover() async {
    final r = _coverRecord;
    return r == null || r >= _records.length ? null : _image(_records[r]);
  }

  @override
  Future<Uint8List?> resource(String href) async {
    final n = href.startsWith('rec:') ? int.tryParse(href.substring(4)) : null;
    if (n == null || n < 1 || _resources + n - 1 >= _records.length) return null;
    return _image(_records[_resources + n - 1]);
  }

  static Uint8List? _image(Uint8List r) {
    if (r.length < 8) return null;
    const kinds = ['\xff\xd8\xff', 'GIF8', '\x89PNG', 'BM', 'RIFF'];
    final head = latin1.decode(r.sublist(0, 4));
    return kinds.any(head.startsWith) ? r : null;
  }
}

class _Huff {
  _Huff(Uint8List huff, List<Uint8List> cdics) {
    final v = ByteData.sublistView(huff);
    if (latin1.decode(huff.sublist(0, 4)) != 'HUFF') throw const FormatException('Damaged Kindle text');
    final a = v.getUint32(8), b = v.getUint32(12);
    _quick = [for (var i = 0; i < 256; i++) v.getUint32(a + i * 4)];
    _min = [0, for (var i = 0; i < 32; i++) v.getUint32(b + i * 8)];
    _max = [0, for (var i = 0; i < 32; i++) v.getUint32(b + i * 8 + 4)];
    for (final c in cdics) {
      final cv = ByteData.sublistView(c);
      final total = cv.getUint32(8), bits = cv.getUint32(12);
      final n = (1 << bits) < total - _words.length ? 1 << bits : total - _words.length;
      for (var i = 0; i < n; i++) {
        final o = 16 + cv.getUint16(16 + i * 2);
        final x = cv.getUint16(o);
        _words.add(c.sublist(o + 2, o + 2 + (x & 0x7fff)));
        _done.add(x & 0x8000 != 0);
      }
    }
  }
  late final List<int> _quick, _min, _max;
  final _words = <Uint8List>[];
  final _done = <bool>[];

  List<int> unpack(Uint8List data) {
    final out = BytesBuilder(copy: false);
    final total = data.length * 8;
    var i = 0;
    while (i < total) {
      final byte = i >> 3, shift = i & 7;
      var window = 0;
      for (var k = 0; k < 5; k++) {
        window = (window << 8) | (byte + k < data.length ? data[byte + k] : 0);
      }
      final bits = (window >> (8 - shift)) & 0xffffffff;
      final q = _quick[bits >> 24];
      var len = q & 0x1f, value = q >> 8;
      if (q & 0x80 == 0) {
        while (len < 32 && (bits >> (32 - len)) < _min[len]) {
          len++;
        }
        value = _max[len];
      }
      i += len;
      if (len == 0 || i > total) break;
      final code = value - (bits >> (32 - len));
      if (code < 0 || code >= _words.length) break;
      if (!_done[code]) {
        _done[code] = true;
        _words[code] = Uint8List.fromList(unpack(_words[code]));
      }
      out.add(_words[code]);
    }
    return out.takeBytes();
  }
}
