import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../data/mates.dart';
import '../data/models.dart';
import '../data/sync.dart';
import 'conversions.dart';
import 'tally.dart';
import 'voices.dart';

/// Somebody wants to make a book together.
class Offer {
  Offer(this.mate, this.item, this.voice, this.lang, this.print);
  final Mate mate;
  final Item item;
  final Voice voice;
  final String lang, print;
}

class _Pair {
  _Pair(this.conversion, this.lines, this.print);
  final Conversion conversion;
  final Lines lines;
  final String print;

  /// What the other device has, what it makes right now, and where both set out from.
  final theirs = <int>{};
  int? theirNow, from;
  DateTime theirSince = DateTime(0);
  final coming = <String, DateTime>{}, bad = <String>{};
}

/// Two devices make one audiobook. One goes forward from where its reader is, the other comes towards it from the other
/// end, and every sentence that one has made goes to the other. So nobody has to hand out work: they meet wherever they
/// meet, and when one is gone or rests, the other simply goes on.
class Together implements Share {
  Together(this.mates, this.list, this.cache, {this.build}) {
    mates
      ..onMessage = _heard
      ..onHere = _here
      ..onGone = (m) {
        for (final c in list.list.where((c) => c.mate == m.id)) {
          _alone(c);
        }
        onGone?.call(m);
      };
    list
      ..share = this
      ..addListener(_look);
  }

  final Mates mates;
  final Conversions list;
  final String cache;

  /// Which build of a voice is here. Another one sounds a little different.
  final String Function(Voice v)? build;

  /// Asks the person at this device.
  Future<bool> Function(Offer o)? onOffer;
  void Function(Mate m, String why, String voice)? onRefused;
  void Function(Mate m)? onGone;

  final _pairs = <Conversion, _Pair>{}, _asked = <String, (Item, Voice, String)>{};
  static const _atOnce = 4;

  String printOf(Lines l, Voice v) => sha256.convert(utf8.encode('${build?.call(v)} ${l.all.map((x) => x.name).join(' ')}')).toString();
  bool asked(Mate m) => _asked.containsKey(m.id);

  /// Whether both are at it right now.
  bool working(Conversion c) => _pairs.containsKey(c) && (mates[c.mate]?.here ?? false);

  @override
  bool shared(Conversion c) => working(c);

  Future<void> ask(Mate m, Item i, Voice v, String lang) async {
    final l = await list.tally.lines(i, v, lang);
    if (l == null || !m.here) return;
    _asked[m.id] = (i, v, lang);
    await m.wire?.send({'t': 'make', 'hash': i.hash, 'title': Sync.titled(i), 'voice': v.id, 'voiceName': v.name, 'lang': lang, 'print': printOf(l, v)});
  }

  void _heard(Mate m, Map<String, Object?> what, Uint8List bytes) => unawaited(_act(m, what, bytes).catchError((Object e) => debugPrint('together: $e')));

  Future<void> _act(Mate m, Map<String, Object?> what, Uint8List bytes) async {
    final c = list.list.where((c) => c.mate == m.id && _pairs[c]?.print == what['print']).firstOrNull, x = _pairs[c];
    switch (what['t']) {
      case 'make':
        await _offered(m, what);
      case 'make.no':
        final was = _asked.remove(m.id);
        if (was != null) onRefused?.call(m, '${what['why']}', was.$2.name);
      case 'make.yes':
        final was = _asked.remove(m.id);
        if (was == null) return;
        await _begin(list.add(was.$1, was.$2, was.$3, mate: m.id));
      case 'have':
        if (x == null) {
          // It may still be counting its sentences.
          if (!list.list.any((c) => c.mate == m.id)) await m.wire?.send({'t': 'drop', 'print': what['print']});
          return;
        }
        _bits(x, base64Decode(what['bits']! as String));
        if (_leads(m)) {
          x.from ??= list.start(x.conversion, x.lines);
        } else if (what['from'] case final int f) {
          x.from = f.clamp(0, x.lines.all.length - 1);
        }
        if (what['again'] != true) await _have(m, x, again: true);
        _pull(m, x);
        list.wake();
      case 'made':
        if (x == null || what['i'] is! int) return;
        final i = what['i']! as int;
        if (i < 0 || i >= x.lines.all.length) return;
        x.theirs.addAll(x.lines.where[x.lines.all[i].name]!);
        _pull(m, x);
      case 'now':
        x
          ?..theirNow = what['i'] as int?
          ..theirSince = DateTime.now();
      case 'get':
        if (x != null && what['name'] is String) await _give(m, x, what['name']! as String);
      case 'file':
        if (x != null) await _got(m, x, what, bytes);
      case 'drop':
        if (c != null) _alone(c);
    }
  }

  Future<void> _offered(Mate m, Map<String, Object?> what) async {
    Future<void> no(String why) async => m.wire?.send({'t': 'make.no', 'why': why});
    final i = mates.find('${what['hash']}', '${what['title']}');
    if (i == null) return no('noBook');
    final v = await list.voice('${what['voice']}'), lang = '${what['lang']}';
    if (v == null || !v.made) return no('noVoice');
    final l = await list.tally.lines(i, v, lang);
    if (l == null || printOf(l, v) != what['print']) return no('differs');
    final yes = await onOffer?.call(Offer(m, i, v, lang, '${what['print']}')) ?? false;
    if (!yes) return no('refused');
    final c = list.add(i, v, lang, mate: m.id);
    await m.wire?.send({'t': 'make.yes', 'print': what['print']});
    await _begin(c);
  }

  void _alone(Conversion c) {
    _pairs.remove(c);
    c.mate = null;
    list.saved();
  }

  Future<void> _begin(Conversion c) async {
    final m = mates[c.mate];
    if (m == null || !m.here) return;
    final l = await list.tally.lines(c.item, c.voice, c.lang);
    if (l == null || l.all.isEmpty || !list.list.contains(c) || !m.here) return;
    final x = _pairs[c] = _Pair(c, l, printOf(l, c.voice));
    if (_leads(m)) x.from = list.start(c, l);
    await _have(m, x);
  }

  void _here(Mate m, bool here) {
    if (!here) {
      _asked.remove(m.id);
      _pairs.removeWhere((c, _) => c.mate == m.id);
      return list.wake();
    }
    for (final c in list.list.where((c) => c.mate == m.id)) {
      unawaited(_begin(c));
    }
  }

  /// Both have to say the same of who goes forward.
  bool _leads(Mate m) => mates.settings.deviceId.compareTo(m.id) < 0;

  Future<void> _have(Mate m, _Pair x, {bool again = false}) async {
    final bits = Uint8List((x.lines.all.length + 7) ~/ 8);
    for (var i = 0; i < x.lines.all.length; i++) {
      if (x.lines.has(i)) bits[i >> 3] |= 1 << (i & 7);
    }
    await m.wire?.send({'t': 'have', 'print': x.print, 'bits': base64Encode(bits), 'from': ?(_leads(m) ? x.from : null), if (again) 'again': true});
  }

  void _bits(_Pair x, Uint8List bits) {
    x.theirs.clear();
    for (var i = 0; i < x.lines.all.length && i >> 3 < bits.length; i++) {
      if (bits[i >> 3] >> (i & 7) & 1 == 1) x.theirs.add(i);
    }
  }

  void _pull(Mate m, _Pair x) {
    final now = DateTime.now();
    x.coming.removeWhere((_, at) => now.difference(at) > const Duration(minutes: 1));
    for (final i in x.theirs) {
      if (x.coming.length >= _atOnce) return;
      final name = x.lines.all[i].name;
      if (x.lines.has(i) || x.coming.containsKey(name) || x.bad.contains(name)) continue;
      x.coming[name] = now;
      unawaited(m.wire?.send({'t': 'get', 'print': x.print, 'name': name}));
    }
  }

  String _file(_Pair x, String name) => p.join(cache, x.conversion.item.id, '$name.flac');

  Future<void> _give(Mate m, _Pair x, String name) async {
    // Only what belongs to this book leaves the device.
    final f = x.lines.where.containsKey(name) ? File(_file(x, name)) : null, more = f == null ? null : File('${f.path}.json');
    if (f == null || !f.existsSync() || !more!.existsSync()) {
      await m.wire?.send({'t': 'file', 'print': x.print, 'name': name, 'none': true});
      return;
    }
    final bytes = await f.readAsBytes();
    await m.wire?.send({'t': 'file', 'print': x.print, 'name': name, 'sum': '${sha256.convert(bytes)}', 'more': jsonDecode(await more.readAsString())}, bytes);
  }

  Future<void> _got(Mate m, _Pair x, Map<String, Object?> what, Uint8List bytes) async {
    final name = what['name'];
    if (name is! String || !x.coming.containsKey(name)) return;
    try {
      if (what['none'] == true || !await _write(x, name, what, bytes)) {
        x
          ..bad.add(name)
          ..theirs.removeAll(x.lines.where[name]!);
      }
    } finally {
      x.coming.remove(name);
    }
    _pull(m, x);
    list.wake();
  }

  /// Puts a sound where it would be if it had been made here, once it is what it says.
  Future<bool> _write(_Pair x, String name, Map<String, Object?> what, Uint8List bytes) async {
    if ('${sha256.convert(bytes)}' != what['sum']) return false;
    final at = x.lines.all[x.lines.where[name]!.first], to = File(_file(x, name)), ms = await keepSound(to, what['more'], bytes, at: [at.section, at.from]);
    if (ms == null) return false;
    list.tally.made(x.conversion.item.id, to.path, ms);
    return true;
  }

  @override
  int? pick(Conversion c, Lines lines, int from) {
    final m = mates[c.mate], x = _pairs[c];
    if (m == null || !m.here || x == null) return Conversions.missing(lines, from);
    _pull(m, x);
    final n = lines.all.length, start = x.from ?? from, ahead = _leads(m);
    // It may have been stopped in the middle of it.
    final busy = DateTime.now().difference(x.theirSince) < const Duration(minutes: 1) ? x.theirNow : null;
    for (var k = 0; k < n; k++) {
      final i = (ahead ? start + k : start - 1 - k + 2 * n) % n;
      if (lines.has(i) || x.theirs.contains(i) || busy == i) continue;
      unawaited(m.wire?.send({'t': 'now', 'print': x.print, 'i': i}));
      return i;
    }
    unawaited(m.wire?.send({'t': 'now', 'print': x.print}));
    return null;
  }

  @override
  void made(String item, String name) {
    for (final x in _pairs.values.where((x) => x.conversion.item.id == item)) {
      final i = x.lines.where[name]?.first;
      // What came from there is known there.
      if (i != null && !x.theirs.contains(i)) unawaited(mates[x.conversion.mate]?.wire?.send({'t': 'made', 'print': x.print, 'i': i}));
    }
  }

  void _look() {
    for (final c in _pairs.keys.where((c) => !list.list.contains(c)).toList()) {
      final x = _pairs.remove(c)!;
      unawaited(mates[c.mate]?.wire?.send({'t': 'drop', 'print': x.print}));
    }
  }

  void close() => list.removeListener(_look);
}

/// Writes a sentence that another device has made to [to], and gives its length. Null when it isn't one.
Future<int?> keepSound(File to, Object? more, Uint8List bytes, {List<int>? at}) async {
  if (bytes.length < 42 || bytes.length > 8 << 20 || String.fromCharCodes(bytes, 0, 4) != 'fLaC' || more is! Map) return null;
  final ms = more['ms'], quiet = more['quiet'], words = more['words'], place = at ?? more['at'];
  if (ms is! int || ms <= 0 || ms > 1800000 || quiet is! List || quiet.any((q) => q is! int || q < 0 || q > ms)) return null;
  if (to.existsSync()) return ms;
  await to.parent.create(recursive: true);
  final half = File('${to.path}.part');
  await half.writeAsBytes(bytes);
  await File('${to.path}.json').writeAsString(jsonEncode({
    'ms': ms, 'quiet': quiet, //
    if (place is List && place.length == 2 && place.every((n) => n is int && n >= 0)) 'at': place,
    if (words is List && words.every((w) => w is num && w.isFinite && w >= 0)) 'words': words,
  }));
  await half.rename(to.path);
  return ms;
}
