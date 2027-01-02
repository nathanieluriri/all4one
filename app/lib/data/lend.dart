import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../audio/together.dart' show keepSound;
import '../platform/work.dart';
import 'importer.dart';
import 'lang.dart';
import 'library.dart';
import 'mates.dart';
import 'models.dart';

/// How far one is with the books of another device.
enum Reach { asking, open, refused, away, old }

/// The books of another device, as it told them. They are never written down here.
class Shelf {
  Shelf(this.mate);
  final String mate;
  Reach reach = Reach.asking;
  List<Item> books = const [];
  late var _byId = <String, Item>{};
  Item? operator [](String? id) => _byId[id];

  /// One entry for each title, as in the library.
  Iterable<Item> get titles => books.where((i) => !(i.isAudio && _byId.containsKey(i.pair)));
}

class _File {
  _File(this.name, this.size, this.sum) : have = Uint8List((size + Loan.piece - 1) ~/ Loan.piece) {
    left = have.length;
  }
  final String name, sum;
  final int size;
  final Uint8List have;
  final coming = <int>{};
  late int left;
  int bytesOf(int n) => min(Loan.piece, size - n * Loan.piece);
}

/// A book that comes over from another device: to be kept, or only to be read or heard now.
class Loan {
  Loan._(this.item, this._files) {
    got = _files.fold(0, (n, f) => n + [for (var i = 0; i < f.have.length; i++) if (f.have[i] == 1) f.bytesOf(i)].fold(0, (a, b) => a + b));
  }
  static const piece = 1 << 17;

  /// How much of an audiobook that isn't kept comes in advance.
  static const ahead = 64 << 20;

  final Item item;
  final List<_File> _files;
  late int got;
  bool _runs = false, over = false, broken = false;
  var _step = Completer<void>();
  final _urgent = <(int, int)>{};
  (int, int) _aim = (0, 0);

  Map<String, dynamic> get _about => item.extra['loan'] as Map<String, dynamic>;
  String get mate => '${_about['mate']}';
  String get their => '${_about['id']}';
  bool get keep => _about['keep'] == true;
  int get size => _files.fold(0, (n, f) => n + f.size);
  double get part => size == 0 ? 1 : got / size;
  bool get whole => _files.every((f) => f.left == 0);

  void _tell() {
    final s = _step;
    _step = Completer();
    s.complete();
  }

  bool _free((int, int) x) => _files[x.$1].have[x.$2] == 0 && !_files[x.$1].coming.contains(x.$2);

  /// The piece that is needed most.
  (int, int)? _next() {
    _urgent.removeWhere((x) => _files[x.$1].have[x.$2] == 1);
    for (final x in _urgent) {
      if (_free(x)) return x;
    }
    final short = item.isAudio && !keep;
    var far = 0;
    final (from, at) = _aim;
    for (var k = 0; k < _files.length + (short ? 0 : 1); k++) {
      if (short && from + k >= _files.length) return null;
      final f = (from + k) % _files.length;
      for (var n = k == 0 ? at : 0; n < _files[f].have.length; n++) {
        if (short && (far += piece) > ahead) return null;
        if (_free((f, n))) return (f, n);
      }
    }
    return null;
  }
}

class _Away implements Exception {
  const _Away();
}

final _plainName = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,120}$');

/// Opens the books of this device to other devices of the same person, and theirs to this one.
class Lend extends ChangeNotifier {
  Lend(this.mates, this.lib, this.sounds) {
    mates
      ..onShelf = _heard
      ..addListener(_looked);
    lib.addListener(_moved);
    final old = clock().subtract(const Duration(days: 3)), gone = <String>[];
    for (final i in lib.lent.toList()) {
      final l = _again(i);
      if (l == null || !l.keep && (i.openedAt ?? i.addedAt).isBefore(old)) {
        gone.add(i.id);
      } else {
        _loans[i.id] = l;
      }
    }
    if (gone.isNotEmpty) unawaited(lib.remove(gone));
  }

  final Mates mates;
  final Library lib;

  /// The folder with the sentences that voices have made.
  final String sounds;

  /// Asks the person here whether [m] may open the books of this device.
  Future<bool> Function(Mate m)? onAsk;

  /// How much room there is, when that is known.
  int? Function()? room;
  void Function(Item i)? onKept, onSounds;
  void Function(String why)? onTrouble;

  final _shelves = <String, Shelf>{}, _loans = <String, Loan>{};
  final _waits = <int, (String, Completer<(Map<String, Object?>, Uint8List)>)>{};
  int _n = 0;
  bool _closed = false;

  Shelf? shelf(String mate) => _shelves[mate];

  /// What is here of a book over there, whole or on its way.
  Loan? loanOf(String mate, String id) => _loans.values.where((l) => l.mate == mate && l.their == id).firstOrNull;
  Item? mine(Item far) => lib.everything.where((i) => i.hash.isNotEmpty && i.hash == far.hash).firstOrNull;

  // Questions and answers.

  Future<(Map<String, Object?>, Uint8List)> _call(String mate, Map<String, Object?> what, [Duration most = const Duration(seconds: 30)]) async {
    final w = mates[mate]?.wire, n = ++_n, c = Completer<(Map<String, Object?>, Uint8List)>();
    if (w == null || _closed) throw const _Away();
    _waits[n] = (mate, c);
    unawaited(w.send({...what, 'n': n}));
    try {
      final back = await c.future.timeout(most, onTimeout: () => throw const _Away());
      if (back.$1['no'] == true) throw const FormatException('refused');
      return back;
    } finally {
      _waits.remove(n);
    }
  }

  void _heard(Mate m, Map<String, Object?> what, Uint8List bytes) {
    if (what['t'] == 'shelf.re') {
      final x = _waits[what['n']];
      if (x != null && x.$1 == m.id && !x.$2.isCompleted) x.$2.complete((what, bytes));
      return;
    }
    unawaited(_serve(m, what).catchError((Object e) {
      debugPrint('lend: $e');
      _answer(m, what, {'no': true});
    }));
  }

  void _answer(Mate m, Map<String, Object?> to, Map<String, Object?> what, [List<int> bytes = const []]) {
    if (to['n'] is int) unawaited(m.wire?.send({'t': 'shelf.re', 'n': to['n'], ...what}, bytes));
  }

  void _looked() {
    for (final (mate, c) in _waits.values.toList()) {
      if (!(mates[mate]?.here ?? false) && !c.isCompleted) c.completeError(const _Away());
    }
    for (final s in _shelves.values) {
      final here = mates[s.mate]?.here ?? false;
      if (!here && s.reach == Reach.open) s.reach = Reach.away;
      if (here && s.reach == Reach.away) unawaited(look(s.mate));
    }
    for (final l in _loans.values) {
      if (mates[l.mate]?.here ?? false) {
        _kick(l);
        _place(l.item);
      }
    }
    for (final i in lib.everything) {
      if (i.extra['sounds'] case {'mate': final String m} when mates[m]?.here ?? false) unawaited(_sounds(i));
    }
    notifyListeners();
  }

  // What this device gives.

  final _asking = <String>{}, _refused = <String, DateTime>{};

  Future<bool> _may(Mate m, {bool ask = false}) async {
    if (lib.settings.incognito) return false;
    if (m.share.lend || !ask) return m.share.lend;
    final no = _refused[m.id];
    if (no != null && DateTime.now().difference(no) < const Duration(minutes: 1) || !_asking.add(m.id)) return false;
    try {
      final yes = await onAsk?.call(m) ?? false;
      yes ? mates.share(m, (s) => s.lend = true) : _refused[m.id] = DateTime.now();
      return yes;
    } finally {
      _asking.remove(m.id);
    }
  }

  Future<void> _serve(Mate m, Map<String, Object?> what) async {
    if (!await _may(m, ask: what['t'] == 'shelf.list')) return _answer(m, what, {'no': true});
    if (what['t'] == 'shelf.list') {
      return _answer(m, what, {'books': [for (final i in lib.everything.take(5000)) _out(i)]});
    }
    final i = lib[what['id'] as String?];
    if (i == null || i.lent) return _answer(m, what, {'no': true});
    final name = '${what['name']}', dir = p.join(lib.root, i.id);
    switch (what['t']) {
      case 'shelf.cover':
        final f = i.cover == null ? null : File(lib.coverPath(i)!);
        _answer(m, what, {'none': f == null}, f == null ? const [] : await f.readAsBytes());
      case 'shelf.book':
        final files = [
          for (final f in Directory(dir).listSync().whereType<File>())
            if (_plainName.hasMatch(p.basename(f.path)) && (!p.basename(f.path).startsWith('cover') || p.basename(f.path) == i.cover)) f,
        ]..sort((a, b) => a.path.compareTo(b.path));
        _answer(m, what, {
          'book': {..._out(i), 'description': _short(i.description, 4000)},
          'chapters': [for (final c in lib.store.chapters(i.id)) [c.title, c.a, c.b, c.depth]],
          'tracks': [for (final x in lib.store.tracks(i.id)) [x.file, x.startMs, x.durationMs]],
          'files': [for (final f in files) [p.basename(f.path), await f.length(), await Importer.fingerprint(f.path)]],
        });
      case 'shelf.get':
        if (!_plainName.hasMatch(name)) return _answer(m, what, {'no': true});
        final f = await File(p.join(dir, name)).open();
        try {
          await f.setPosition(what['at']! as int);
          _answer(m, what, const {}, await f.read(min(Loan.piece, what['size']! as int)));
        } finally {
          await f.close();
        }
      case 'shelf.sounds':
        final d = Directory(p.join(sounds, i.id));
        _answer(m, what, {'names': [if (d.existsSync()) for (final f in d.listSync()) if (f.path.endsWith('.flac')) p.basenameWithoutExtension(f.path)]});
      case 'shelf.sound':
        final f = File(p.join(sounds, i.id, '$name.flac'));
        if (!_plainName.hasMatch(name) || !f.existsSync()) return _answer(m, what, {'no': true});
        _answer(m, what, {'more': jsonDecode(await File('${f.path}.json').readAsString())}, await f.readAsBytes());
      case 'shelf.place':
        final at = _whole(what['at']), place = _placeOf(what['place']);
        if (place == null || at > DateTime.now().millisecondsSinceEpoch + 60000 || at <= (i.movedAt?.millisecondsSinceEpoch ?? 0)) return;
        final when = DateTime.fromMillisecondsSinceEpoch(at), far = _real(what['progress']).clamp(0.0, 1.0);
        i
          ..place = place
          ..progress = far
          ..unit = _whole(what['unit'])
          ..movedAt = when
          ..openedAt = when
          ..startedAt ??= when
          ..status = far >= .995 ? Status.finished : Status.reading;
        if (i.finished) i.finishedAt ??= when;
        lib.save(i);
    }
  }

  // How a book is told.

  static String _short(Object? s, int most) => s is! String ? '' : s.length <= most ? s : s.substring(0, most);
  static int _whole(Object? v) => v is num && v.isFinite ? max(0, v.toInt()) : 0;
  static double _real(Object? v) => v is num && v.isFinite ? v.toDouble() : 0;
  static Map<String, dynamic>? _placeOf(Object? v) => v is! Map || v.length > 8
      ? null
      : {for (final e in v.entries) if (e.key is String && e.value is num && (e.value as num).isFinite && (e.value as num) >= 0) e.key as String: e.value};

  static const _extras = {'lens', 'issues', 'mode', 'guessed', 'short', 'by'};

  Map<String, Object?> _out(Item i) {
    final row = i.toRow()..remove('description'), spoken = lib.store.spoken(i.id);
    return row
      ..['cover'] = i.cover != null
      ..['extra'] = {for (final k in _extras) k: ?i.extra[k]}
      ..['spoken'] = [for (final s in spoken) (s['total']! as int) == 0 ? 0.0 : (s['ready']! as int) / (s['total']! as int)].fold<double>(0, max);
  }

  /// Everything from another device is looked at before it is believed.
  static Item? _in(Object? r, {String? as}) {
    if (r is! Map) return null;
    final kind = Kind.values.asNameMap()[r['kind']], fmt = _short(r['fmt'], 8), id = _short(r['id'], 40), file = _short(r['file'], 120);
    if (kind == null || fileKinds[fmt] != kind || !_plainName.hasMatch(id) || !_plainName.hasMatch(file)) return null;
    DateTime? at(String k) => r[k] is int ? DateTime.fromMillisecondsSinceEpoch(_whole(r[k]).clamp(0, DateTime.now().millisecondsSinceEpoch)) : null;
    String? text(String k, int most) => r[k] is String ? _short(r[k], most) : null;
    var tags = const <String>[];
    try {
      tags = [for (final t in (jsonDecode('${r['tags']}') as List).take(20)) _short(t, 60)];
    } on Object {
      // A book without them is fine too.
    }
    final x = r['extra'] is Map ? r['extra'] as Map : const <String, Object?>{};
    final place = r['place'] is String ? _placeOf(jsonDecode(r['place'] as String)) : null;
    return Item(id: as ?? id, kind: kind, fmt: fmt, title: _short(r['title'], 400), author: _short(r['author'], 400), addedAt: as == null ? at('added_at') ?? clock() : clock())
      ..series = text('series', 200)
      ..seriesNo = r['series_no'] == null ? null : _real(r['series_no'])
      ..year = r['year'] is int ? r['year'] as int : null
      ..language = text('language', 20)
      ..description = text('description', 4000)
      ..tags = tags
      ..units = _whole(r['units'])
      ..durationMs = _whole(r['duration_ms'])
      ..size = _whole(r['size'])
      ..progress = _real(r['progress']).clamp(0, 1)
      ..place = place
      ..unit = _whole(r['unit'])
      ..status = Status.values.asNameMap()[r['status']] ?? Status.want
      ..openedAt = at('opened_at')
      ..startedAt = at('started_at')
      ..finishedAt = at('finished_at')
      ..movedAt = at('moved_at')
      ..file = file
      ..hash = _short(r['hash'], 80)
      ..pair = text('pair', 40)
      ..extra = {
        if (x['lens'] case final List l) 'lens': [for (final n in l) _whole(n)],
        if (x['issues'] is int) 'issues': _whole(x['issues']),
        for (final k in const ['mode', 'guessed', 'short', 'by'])
          if (x[k] is String) k: _short(x[k], 200),
        if (as == null) ...{'cover': r['cover'] == true, 'spoken': _real(r['spoken']).clamp(0.0, 1.0)},
      };
  }

  // What the other device has.

  /// Asks for the books of [mate]. The person over there says yes once.
  Future<void> look(String mate) async {
    final s = _shelves[mate] ??= Shelf(mate), m = mates[mate];
    if (m == null || !m.here) {
      s.reach = Reach.away;
      return notifyListeners();
    }
    if (s.books.isEmpty) s.reach = Reach.asking;
    notifyListeners();
    try {
      final (r, _) = await _call(mate, {'t': 'shelf.list'}, m.speaks < 2 ? const Duration(seconds: 2) : const Duration(minutes: 2));
      final covers = {for (final i in s.books) if (i.cover != null) i.id: i.cover};
      s
        ..books = [for (final b in r['books']! as List) ?_in(b)?..cover = covers['${(b as Map)['id']}']]
        ..reach = Reach.open;
      s._byId = {for (final i in s.books) i.id: i};
    } on _Away {
      s.reach = m.here ? (m.speaks < 2 ? Reach.old : Reach.refused) : Reach.away;
    } on Object catch (e) {
      debugPrint('lend: $e');
      s
        ..reach = Reach.refused
        ..books = const [];
      s._byId = {};
    }
    notifyListeners();
  }

  /// Puts books on the shelf of a device that isn't real.
  @visibleForTesting
  void pretend(String mate, List<Item> books, [Reach reach = Reach.open]) {
    _shelves[mate] = Shelf(mate)
      ..books = books
      ..reach = reach
      .._byId = {for (final i in books) i.id: i};
    notifyListeners();
  }

  final _covers = <String>{};
  int _fetching = 0;
  late final _art = Directory.systemTemp.createTempSync('one4all-covers');

  /// Gets the picture of a book when it is about to be seen.
  void cover(String mate, Item i) {
    if (i.cover != null || i.extra['cover'] != true || _fetching > 3 || !_covers.add('$mate ${i.id}')) return;
    _fetching++;
    unawaited(() async {
      try {
        final (_, bytes) = await _call(mate, {'t': 'shelf.cover', 'id': i.id});
        final f = File(p.join(_art.path, '$mate-${i.id}.png'.replaceAll(RegExp(r'[^A-Za-z0-9.-]'), '_')));
        await f.writeAsBytes(bytes);
        i.cover = f.path;
      } on _Away {
        _covers.remove('$mate ${i.id}');
      } on Object catch (e) {
        debugPrint('lend: $e');
      } finally {
        _fetching--;
        if (!_closed) notifyListeners();
      }
    }());
  }

  // Getting a book.

  /// Brings a book here. With [keep] it becomes part of the library, and so does its audiobook.
  Future<Loan?> get(String mate, Item far, {required bool keep}) async {
    final had = loanOf(mate, far.id);
    if (had != null) {
      if (keep && !had.keep) {
        had._about['keep'] = true;
        lib.save(had.item);
      }
      had.broken = false;
      _kick(had);
      notifyListeners();
      return had;
    }
    Loan? l;
    try {
      final (r, _) = await _call(mate, {'t': 'shelf.book', 'id': far.id});
      l = await _start(mate, far.id, r, keep: keep);
    } on _Away {
      onTrouble?.call(t('far.away', {'name': mates[mate]?.name ?? ''}));
    } on FileSystemException {
      onTrouble?.call(t('import.noSpace'));
    } on Object catch (e) {
      debugPrint('lend: $e');
      onTrouble?.call(t('far.failed'));
    }
    if (l != null) _kick(l);
    notifyListeners();
    return l;
  }

  Future<Loan> _start(String mate, String their, Map<String, Object?> r, {required bool keep}) async {
    final id = newId(), item = _in(r['book'], as: id)!, files = <_File>[];
    for (final f in (r['files']! as List).take(2000).cast<List<Object?>>()) {
      final name = f[0]! as String;
      if (!_plainName.hasMatch(name) || files.any((x) => x.name.toLowerCase() == name.toLowerCase())) throw const FormatException('a name');
      files.add(_File(name, _whole(f[1]), _short(f[2], 80)));
    }
    if (!files.any((f) => f.name == item.file)) throw const FormatException('no file');
    final chapters = [for (final c in (r['chapters']! as List).take(20000).cast<List<Object?>>()) Chapter(_short(c[0], 400), _whole(c[1]), _whole(c[2]), depth: (c[3]! as int).clamp(-20, 20))];
    final tracks = [for (final x in (r['tracks']! as List).take(2000).cast<List<Object?>>()) if (files.any((f) => f.name == x[0])) Track(x[0]! as String, _whole(x[1]), _whole(x[2]))];
    final loan = {'mate': mate, 'id': their, 'keep': keep, 'pair': item.pair, 'at': item.movedAt?.millisecondsSinceEpoch ?? 0, 'files': [for (final f in files) [f.name, f.size, f.sum]]};
    item
      ..pair = null
      ..cover = files.where((f) => f.name.startsWith('cover')).firstOrNull?.name
      ..extra['loan'] = loan;
    final l = Loan._(item, files), left = room?.call();
    if (left != null && l.size > left - (200 << 20)) throw const FileSystemException('full');
    final dir = Directory(p.join(lib.root, id))..createSync(recursive: true);
    for (final f in files) {
      final to = File(p.join(dir.path, f.name)).openSync(mode: FileMode.write);
      to
        ..truncateSync(f.size)
        ..closeSync();
    }
    lib.add(item, chapters: chapters, tracks: tracks);
    return _loans[id] = l;
  }

  Loan? _again(Item i) {
    try {
      final files = [for (final f in (i.extra['loan'] as Map)['files'] as List) _File((f as List)[0] as String, f[1] as int, f[2] as String)];
      final have = File(p.join(lib.root, i.id, '.have'));
      if (have.existsSync()) {
        final bits = have.readAsBytesSync();
        var at = 0;
        for (final f in files) {
          for (var n = 0; n < f.have.length && at < bits.length; n++, at++) {
            f.have[n] = bits[at];
            f.left -= bits[at];
          }
        }
      }
      return Loan._(i, files);
    } on Object catch (e) {
      debugPrint('lend: $e');
      return null;
    }
  }

  void _note(Loan l) {
    if (!l.over) File(p.join(lib.root, l.item.id, '.have')).writeAsBytesSync([for (final f in l._files) ...f.have]);
  }

  void _kick(Loan l) {
    if (l._runs || l.over || l.broken || _closed || l._next() == null && !(l.whole && l.keep)) return;
    l._runs = true;
    final job = l.keep
        ? Work.run<void>(() => t('far.copying', {'book': l.item.title}), (at) => _run(l, at), about: l, onStop: (late) => late ? l.broken = true : unawaited(drop(l)))
        : _run(l, null);
    unawaited(job.catchError((Object e) => debugPrint('lend: $e')).whenComplete(() {
      l._runs = false;
      // Something may have been asked for while it ended.
      if (!l.over && (mates[l.mate]?.here ?? false)) _kick(l);
      if (!_closed) notifyListeners();
    }));
  }

  Future<void> _run(Loan l, Progress? at) async {
    final watch = Stopwatch()..start();
    at?.call(l.part);
    Future<void> pull() async {
      while (!l.over && !l.broken && !_closed) {
        final x = l._next();
        if (x == null) return;
        final (f, n) = x;
        final file = l._files[f];
        file.coming.add(n);
        try {
          final (_, bytes) = await _call(l.mate, {'t': 'shelf.get', 'id': l.their, 'name': file.name, 'at': n * Loan.piece, 'size': file.bytesOf(n)});
          if (l.over) return;
          if (bytes.length != file.bytesOf(n)) throw const FormatException('the file has changed');
          final to = File(p.join(lib.root, l.item.id, file.name)).openSync(mode: FileMode.append);
          try {
            to
              ..setPositionSync(n * Loan.piece)
              ..writeFromSync(bytes);
          } finally {
            to.closeSync();
          }
          file
            ..have[n] = 1
            ..left -= 1;
          l.got += bytes.length;
          l._tell();
        } on _Away {
          return;
        } on Object catch (e) {
          debugPrint('lend: $e');
          l.broken = true;
          onTrouble?.call(t(e is FileSystemException ? 'import.noSpace' : 'far.failed'));
        } finally {
          file.coming.remove(n);
        }
        if (watch.elapsedMilliseconds > 250) {
          watch.reset();
          at?.call(l.part);
          _note(l);
          notifyListeners();
        }
      }
    }

    await Future.wait([for (var i = 0; i < 4; i++) pull()]);
    if (_closed || l.over) return;
    _note(l);
    if (!l.whole) return;
    for (final f in l._files) {
      if (await Importer.fingerprint(p.join(lib.root, l.item.id, f.name)) == f.sum) continue;
      onTrouble?.call(t('far.failed'));
      return drop(l);
    }
    if (l.keep) {
      _kept(l);
      await _sounds(l.item, at);
    }
    l._tell();
  }

  void _kept(Loan l) {
    final i = l.item, about = l._about, pair = about['pair'];
    l.over = true;
    _loans.remove(i.id);
    final have = File(p.join(lib.root, i.id, '.have'));
    if (have.existsSync()) have.deleteSync();
    i.extra
      ..remove('loan')
      ..['far'] = about['id'];
    if (!i.isAudio) i.extra['sounds'] = {'mate': about['mate'], 'id': about['id']};
    lib.land(i);
    final other = lib.everything.where((x) => pair != null && x.extra['far'] == pair && x.pair == null && x.isAudio != i.isAudio).firstOrNull;
    if (other != null) i.isAudio ? lib.link(other, i) : lib.link(i, other);
    onKept?.call(i);
  }

  final _sounding = <String>{};

  /// What voices have made of a book comes along, so that it isn't made twice.
  Future<void> _sounds(Item i, [Progress? at]) async {
    final from = i.extra['sounds'];
    if (from is! Map || !_sounding.add(i.id)) return;
    final mate = '${from['mate']}', id = '${from['id']}';
    try {
      final (r, _) = await _call(mate, {'t': 'shelf.sounds', 'id': id});
      final names = [for (final n in r['names']! as List) if (n is String && _plainName.hasMatch(n)) n], all = names.length;
      Future<void> pull() async {
        while (names.isNotEmpty && !(at?.stopped ?? false)) {
          final name = names.removeLast(), to = File(p.join(sounds, i.id, '$name.flac'));
          if (to.existsSync()) continue;
          try {
            final (what, bytes) = await _call(mate, {'t': 'shelf.sound', 'id': id, 'name': name});
            await keepSound(to, what['more'], bytes);
          } on FormatException {
            // That one went away meanwhile.
          }
          at?.call(all == 0 ? 1 : 1 - names.length / all, t('far.sounds'));
        }
      }

      await Future.wait([for (var k = 0; k < 4; k++) pull()]);
      if (at?.stopped ?? false) return;
      i.extra['sounds'] = all > 0 ? true : null;
      lib.save(i);
      if (all > 0) onSounds?.call(i);
    } on _Away {
      // It goes on when the other device is back.
    } on Object catch (e) {
      debugPrint('lend: $e');
    } finally {
      _sounding.remove(i.id);
    }
  }

  /// Lets go of a book that isn't kept, or that was still on its way.
  Future<void> drop(Loan l) async {
    l.over = true;
    _loans.remove(l.item.id);
    l._tell();
    await lib.remove([l.item.id]);
    if (!_closed) notifyListeners();
  }

  /// Waits until all of [l] is here. False when it won't be.
  Future<bool> ready(Loan l) async {
    while (!l.whole && !l.over && !l.broken && !_closed && (mates[l.mate]?.here ?? false)) {
      await l._step.future.timeout(const Duration(seconds: 1), onTimeout: () {});
    }
    return l.whole;
  }

  // Hearing it before it is all here.

  HttpServer? _tap;
  final _secret = List.generate(4, (_) => newId()).join();

  /// Where the player gets a file that isn't all here. Null when it can read the file itself.
  Future<Uri?> source(Item i, String name) async {
    final l = _loans[i.id], f = l?._files.indexWhere((f) => f.name == name) ?? -1;
    if (l == null || f < 0 || l._files[f].left == 0) return null;
    l
      .._aim = (f, 0)
      ..broken = false;
    _kick(l);
    final s = _tap ??= await HttpServer.bind(InternetAddress.loopbackIPv4, 0)..listen((r) => unawaited(_pour(r).catchError((Object e) => debugPrint('lend: $e'))));
    return Uri(scheme: 'http', host: '127.0.0.1', port: s.port, pathSegments: [_secret, i.id, name]);
  }

  Future<void> _pour(HttpRequest r) async {
    final path = r.uri.pathSegments, l = path.length == 3 && path[0] == _secret ? _loans[path[1]] : null;
    final n = l?._files.indexWhere((f) => f.name == path[2]) ?? -1;
    if (l == null || n < 0) {
      r.response.statusCode = HttpStatus.notFound;
      return r.response.close();
    }
    final f = l._files[n], range = RegExp(r'^bytes=(\d+)-(\d*)$').firstMatch(r.headers.value('range') ?? '');
    final from = int.parse(range?[1] ?? '0'), to = min(f.size - 1, int.tryParse(range?[2] ?? '') ?? f.size - 1), out = r.response;
    out.headers.set('accept-ranges', 'bytes');
    if (from > to) {
      out
        ..statusCode = HttpStatus.requestedRangeNotSatisfiable
        ..headers.set('content-range', 'bytes */${f.size}');
      return out.close();
    }
    out.contentLength = to - from + 1;
    if (range != null) {
      out
        ..statusCode = HttpStatus.partialContent
        ..headers.set('content-range', 'bytes $from-$to/${f.size}');
    }
    if (r.method == 'HEAD') return out.close();
    final file = await File(p.join(lib.root, l.item.id, f.name)).open();
    try {
      for (var at = from; at <= to;) {
        final k = at ~/ Loan.piece;
        if (!await _piece(l, n, k)) throw const _Away();
        await file.setPosition(at);
        final bytes = await file.read(min(to + 1, (k + 1) * Loan.piece) - at);
        out.add(bytes);
        await out.flush();
        at += bytes.length;
      }
      await out.close();
    } finally {
      await file.close();
    }
  }

  Future<bool> _piece(Loan l, int f, int k) async {
    l._aim = (f, k);
    _kick(l);
    final since = Stopwatch()..start();
    while (l._files[f].have[k] == 0) {
      if (l.over || _closed || since.elapsed > const Duration(seconds: 40)) return false;
      l._urgent.add((f, k));
      _kick(l);
      await l._step.future.timeout(const Duration(seconds: 1), onTimeout: () {});
    }
    return true;
  }

  // The place goes back to where the book lives.

  Timer? _soon;
  void _moved() => _soon ??= Timer(mates.pace, () {
        _soon = null;
        for (final l in _loans.values.toList()) {
          _place(l.item);
        }
      });

  void _place(Item i) {
    final about = i.extra['loan'], at = i.movedAt?.millisecondsSinceEpoch ?? 0, w = about is Map ? mates['${about['mate']}']?.wire : null;
    if (w == null || i.place == null || at <= _whole((about as Map)['at'])) return;
    about['at'] = at;
    lib.store.putItem(i);
    unawaited(w.send({'t': 'shelf.place', 'id': about['id'], 'place': i.place, 'progress': i.progress, 'unit': i.unit, 'at': at}));
  }

  Future<void> close() async {
    _closed = true;
    _soon?.cancel();
    mates.removeListener(_looked);
    lib.removeListener(_moved);
    for (final (_, c) in _waits.values.toList()) {
      if (!c.isCompleted) c.completeError(const _Away());
    }
    for (final l in _loans.values) {
      l._tell();
    }
    await _tap?.close(force: true);
    if (_covers.isNotEmpty && _art.existsSync()) _art.deleteSync(recursive: true);
  }
}
