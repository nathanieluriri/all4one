import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../platform/battery.dart';
import '../platform/work.dart';
import 'library.dart';
import 'models.dart';
import 'nearby.dart';
import 'settings.dart';
import 'sync.dart';

/// What somebody else sees of this device.
class Shares {
  Shares({this.all = false, Set<String>? books, this.marks = false, this.lend = false}) : books = books ?? {};
  bool all, marks;

  /// Whether the other device may open and copy the books of this one.
  bool lend;
  final Set<String> books;
  static Shares of(String s) {
    final m = jsonDecode(s) as Map;
    return Shares(all: m['all'] == true, marks: m['marks'] == true, lend: m['lend'] == true, books: {...(m['books'] as List).cast<String>()});
  }

  @override
  String toString() => jsonEncode({'all': all, 'marks': marks, 'lend': lend, 'books': books.toList()});
}

/// A device that was introduced to this one.
class Mate {
  Mate(this.id, this.name, this.secret, this.pairedAt, {this.seenAt, Shares? share}) : share = share ?? Shares();
  final String id;
  String name;
  final List<int> secret;
  final DateTime pairedAt;
  DateTime? seenAt;
  final Shares share;
  Wire? wire;

  /// Which messages it knows. Books can be lent from 2 on.
  int speaks = 1;
  bool get here => wire != null;

  Map<String, Object?> toRow() => {
        'id': id, 'name': name, 'secret': base64Encode(secret), 'paired_at': pairedAt.millisecondsSinceEpoch, 'seen_at': seenAt?.millisecondsSinceEpoch, 'share': '$share', //
      };
}

/// How far somebody else is in a book.
class Theirs {
  Theirs(this.mate, this.row);
  final Mate mate;
  final Map<String, Object?> row;
  String get hash => row['hash']! as String;

  /// What it is called, in a form that two files of the same book share.
  String get title => row['title']! as String;
  String get name => row['name']! as String;
  String get author => row['author']! as String;
  String get chapter => row['chapter']! as String;
  double get progress => (row['progress']! as num).toDouble();
  bool get finished => row['status'] == Status.finished.name;
  DateTime get movedAt => DateTime.fromMillisecondsSinceEpoch(row['moved_at']! as int);
  late final List<({String text, String note, double at})> marks = [
    for (final m in jsonDecode(row['marks']! as String) as List) (text: '${(m as Map)['text']}', note: '${m['note']}', at: (m['at'] as num).toDouble()),
  ];
}

enum Meeting { looking, showing, trying, wrong, failed, nobody, done }

/// The people one reads together with. Their devices find each other on the same network, and every message between them
/// is sealed. It is a map with a word for what it is, so that a server could carry it one day.
class Mates extends ChangeNotifier {
  Mates(this.lib, this.settings, {Finder? finder, this.pace = const Duration(seconds: 4)}) : finder = finder ?? Finder() {
    for (final r in lib.store.mates()) {
      all.add(Mate(r['id']! as String, r['name']! as String, base64Decode(r['secret']! as String), DateTime.fromMillisecondsSinceEpoch(r['paired_at']! as int),
          seenAt: r['seen_at'] == null ? null : DateTime.fromMillisecondsSinceEpoch(r['seen_at']! as int), share: Shares.of(r['share']! as String)));
    }
    _read();
    lib.addListener(_moved);
    settings.addListener(_set);
  }

  final Library lib;
  final Settings settings;
  final Finder finder;

  /// How long it waits before it calls again.
  final Duration pace;
  final all = <Mate>[];
  var _theirs = <Theirs>[];

  /// Hears about everything that isn't about progress, and about who comes and goes.
  void Function(Mate m, Map<String, Object?> what, Uint8List bytes)? onMessage;

  /// Hears what is about the books themselves.
  void Function(Mate m, Map<String, Object?> what, Uint8List bytes)? onShelf;
  void Function(Mate m, bool here)? onHere;
  void Function(Mate m)? onGone;

  List<Theirs> get theirs => _theirs;
  Mate? operator [](String? id) => all.where((m) => m.id == id).firstOrNull;
  String get _me => settings.deviceId;

  void _read() {
    _theirs = [for (final r in lib.store.theirs()) if (this[r['mate']! as String] case final m?) Theirs(m, r)]..sort((a, b) => b.movedAt.compareTo(a.movedAt));
    _byHash = {for (final x in _theirs) if (x.hash.isNotEmpty) (x.mate.id, x.hash): x};
    _byTitle = {for (final x in _theirs) (x.mate.id, x.title): x};
  }

  var _byHash = <(String, String), Theirs>{}, _byTitle = <(String, String), Theirs>{};

  /// What the others are at in [i].
  List<Theirs> inBook(Item i) => [for (final m in all) ?_byHash[(m.id, i.hash)] ?? _byTitle[(m.id, Sync.titled(i))]];

  /// The book here that is the same as the one over there.
  Item? find(String hash, String title) => lib.everything.where((i) => i.hash.isNotEmpty && i.hash == hash).firstOrNull ?? lib.everything.where((i) => Sync.titled(i) == title).firstOrNull;

  // Being there.

  ServerSocket? _server;
  Timer? _beat;
  int _beats = 0;
  bool _asleep = false, _closed = false;
  bool get _wanted => !_closed && !_asleep && !settings.incognito && (all.isNotEmpty || _code != null || _looks);

  Future<void>? _turning;

  /// Starts or stops, whatever fits now.
  Future<void> refresh() async {
    while (_turning != null) {
      await _turning;
    }
    final turn = Completer<void>();
    _turning = turn.future;
    try {
      _wanted ? await _start() : await _stop();
    } on Object catch (e) {
      debugPrint('mates: $e');
    } finally {
      _turning = null;
      turn.complete();
    }
  }

  Future<void> _start() async {
    finder
      ..known = [for (final m in all) (id: m.id, secret: m.secret)]
      ..onKnown = _found
      ..onShowing = _seen;
    if (_server == null) {
      unawaited(Battery.network(true));
      final s = _server = await ServerSocket.bind(finder.alone ? InternetAddress.loopbackIPv4 : InternetAddress.anyIPv4, 0);
      s.listen(_called, onError: (Object e) => debugPrint('mates: $e'));
    }
    if (!finder.open) await finder.start();
    _beats = 0;
    _beat?.cancel();
    _beat = Timer.periodic(pace, (_) => _tick());
    _tick();
  }

  Future<void> _stop() async {
    _beat?.cancel();
    _beat = null;
    finder.stop();
    final s = _server;
    _server = null;
    for (final m in all) {
      _leave(m);
    }
    if (s == null) return;
    unawaited(Battery.network(false));
    await s.close();
  }

  void _tick() {
    final n = _beats++, s = _server;
    if (s == null) return;
    for (final m in all.where((m) => m.here)) {
      if (DateTime.now().difference(_heardAt[m.id]!) > pace * 12) {
        _leave(m);
      } else if (n % 4 == 0) {
        unawaited(m.wire!.send({'t': 'ping'}));
      }
    }
    // After a while with nobody there it calls less often, for the battery.
    final quick = n < 15 || _code != null || _looks;
    if (!quick && n % 5 != 0 || _code == null && !_looks && all.every((m) => m.here)) return;
    if (n % 10 == 9) unawaited(finder.look());
    unawaited(finder.call(_me, s.port, name: _code == null ? null : sayName()));
  }

  /// How this device is called on the other one.
  String Function() sayName = () => 'one4all';

  /// The app went to the back, where it may be frozen any time, or came to the front.
  void sleep(bool on) {
    if (on && Work.jobs.isNotEmpty) return;
    if (_asleep == on) return;
    _asleep = on;
    unawaited(refresh());
  }

  final _dialing = <String>{}, _heardAt = <String, DateTime>{};

  Future<void> _found(String id, InternetAddress address, int port) async {
    final m = this[id];
    if (m == null || m.here || !_dialing.add(id)) return;
    try {
      // Only one of two should call, and the other one only if that doesn't.
      if (_me.compareTo(id) > 0) {
        await Future<void>.delayed(pace);
        if (m.here || _server == null) return;
      }
      final s = await Socket.connect(address, port, timeout: const Duration(seconds: 5));
      s.setOption(SocketOption.tcpNoDelay, true);
      try {
        _join(m, await callKnown(s, (id: m.id, secret: m.secret)).timeout(const Duration(seconds: 8)));
      } on Object {
        s.destroy();
        rethrow;
      }
    } on Object catch (e) {
      debugPrint('mates: $e');
    } finally {
      _dialing.remove(id);
    }
  }

  int _open = 0;
  Future<void> _called(Socket s) async {
    if (_open > 6) return s.destroy();
    _open++;
    String? code;
    final known = [for (final m in all) (id: m.id, secret: m.secret)];
    try {
      s.setOption(SocketOption.tcpNoDelay, true);
      final (wire, them, secret) = await answer(s, known, code: () {
        // One try at a time, because each of them could find out a part of it.
        if (_busy || _code == null) return null;
        _busy = true;
        return code = _code;
      }).timeout(const Duration(seconds: 12));
      if (them != null) return _join(this[them.id]!, wire);
      if (code == null || code != _code) throw const Refused('not now');
      await _meet(wire, secret!);
      _code = null;
      _say(Meeting.done);
    } on Object catch (e) {
      debugPrint('mates: $e');
      s.destroy();
      // A code that somebody tried is known in part.
      if (code != null && code == _code) {
        _code = ++_tries < 5 ? _fresh() : null;
        _say(_code == null ? Meeting.failed : Meeting.showing);
      }
    } finally {
      _open--;
      if (code != null) _busy = false;
    }
  }

  void _join(Mate m, Wire w) {
    if (_server == null || !all.contains(m)) return w.close();
    m.wire?.close();
    m.wire = w;
    _heardAt[m.id] = DateTime.now();
    unawaited(_listen(m, w));
    _sent.remove(m.id);
    unawaited(w.send({'t': 'hello', 'name': sayName(), 'v': 2}));
    _tell(m);
    onHere?.call(m, true);
    notifyListeners();
  }

  Future<void> _listen(Mate m, Wire w) async {
    try {
      while (m.wire == w) {
        final (what, bytes) = await w.next();
        _heardAt[m.id] = DateTime.now();
        switch (what['t']) {
          case 'ping':
            break;
          case 'hello':
            m
              ..name = _short(what['name'], 40)
              ..speaks = what['v'] is int ? what['v']! as int : 1;
            _keep(m);
          case 'books':
            _take(m, what['books'] as List);
          case 'bye':
            _drop(m);
            onGone?.call(m);
            return;
          default:
            '${what['t']}'.startsWith('shelf.') ? onShelf?.call(m, what, bytes) : onMessage?.call(m, what, bytes);
        }
      }
    } on Object catch (e) {
      debugPrint('mates: $e');
    }
    if (m.wire == w) _leave(m);
  }

  void _leave(Mate m) {
    final w = m.wire;
    if (w == null) return;
    m
      ..wire = null
      ..seenAt = DateTime.now();
    w.close();
    if (all.contains(m)) lib.store.putMate(m.toRow());
    onHere?.call(m, false);
    _beats = 0;
    notifyListeners();
  }

  void _keep(Mate m) {
    lib.store.putMate(m.toRow());
    notifyListeners();
  }

  // Being introduced.

  String? _code;
  int _tries = 0;
  bool _busy = false, _looks = false;
  Meeting? meeting;

  /// The code that this device shows.
  String? get code => _code;

  /// The device that shows a code.
  Showing? found;
  Mate? met;
  Timer? _giveUp;

  static String _fresh() => '${Random.secure().nextInt(1000000)}'.padLeft(6, '0');

  void _say(Meeting? m) {
    meeting = m;
    notifyListeners();
  }

  Future<void> show() async {
    found = met = null;
    _tries = 0;
    _looks = false;
    _code = _fresh();
    _say(Meeting.showing);
    _wait(const Duration(minutes: 5));
    await refresh();
  }

  Future<void> search() async {
    found = met = null;
    _code = null;
    _looks = true;
    _say(Meeting.looking);
    _wait(const Duration(seconds: 40));
    await refresh();
  }

  void _wait(Duration d) {
    _giveUp?.cancel();
    _giveUp = Timer(d, () {
      if (meeting != Meeting.looking && meeting != Meeting.showing || found != null) return;
      _code = null;
      _looks = false;
      _say(Meeting.nobody);
      unawaited(refresh());
    });
  }

  void _seen(Showing s) {
    if (!_looks || found != null && found!.address == s.address && found!.port == s.port) return;
    found = s;
    notifyListeners();
  }

  Future<void> type(String code) async {
    final to = found;
    if (to == null || _busy || !RegExp(r'^\d{6}$').hasMatch(code)) return;
    _busy = true;
    _say(Meeting.trying);
    Socket? s;
    try {
      s = await Socket.connect(to.address, to.port, timeout: const Duration(seconds: 5));
      s.setOption(SocketOption.tcpNoDelay, true);
      final (wire, secret) = await callWithCode(s, code).timeout(const Duration(seconds: 12));
      await _meet(wire, secret);
      _looks = false;
      _say(Meeting.done);
    } on Object catch (e) {
      debugPrint('mates: $e');
      s?.destroy();
      // Whoever shows it hangs up as soon as a part of it is wrong.
      _say(e is Refused || e is SocketException && s != null ? Meeting.wrong : Meeting.failed);
    } finally {
      _busy = false;
    }
  }

  Future<void> _meet(Wire w, List<int> secret) async {
    unawaited(w.send({'id': _me, 'name': sayName()}));
    final (who, _) = await w.next().timeout(const Duration(seconds: 8));
    final id = _short(who['id'], 80);
    if (id.isEmpty || id == _me) throw const Refused('the same device');
    final old = this[id];
    if (old != null) {
      _leave(old);
      all.remove(old);
    }
    final m = met = Mate(id, _short(who['name'], 40), secret, DateTime.now(), share: old?.share);
    all.add(m);
    _keep(m);
    await refresh();
    _join(m, w);
  }

  void endMeeting() {
    _giveUp?.cancel();
    _code = null;
    _looks = false;
    found = null;
    _say(null);
    unawaited(refresh());
  }

  /// Ends it, on both devices when the other one is there.
  Future<void> part(Mate m) async {
    await m.wire?.send({'t': 'bye'}).timeout(const Duration(seconds: 2), onTimeout: () => false);
    _drop(m);
  }

  void _drop(Mate m) {
    _leave(m);
    all.remove(m);
    lib.store.dropMate(m.id);
    _read();
    notifyListeners();
    unawaited(refresh());
  }

  // Progress.

  static String _short(Object? s, int most) => s is! String ? '' : s.length <= most ? s : s.substring(0, most);

  void share(Mate m, void Function(Shares s) change) {
    change(m.share);
    _keep(m);
    _tell(m);
  }

  bool shares(Mate m, Item i) => m.share.all || m.share.books.contains(i.id);

  void _set() {
    final quiet = settings.quietTimes;
    if (settings.incognito != (quiet.isNotEmpty && quiet.last.length == 1)) {
      final now = DateTime.now().millisecondsSinceEpoch;
      settings.set('quietTimes', [
        ...quiet.skip(max(0, quiet.length - 40)),
        if (settings.incognito) [now],
      ].map((q) => !settings.incognito && q.length == 1 ? [...q, now] : q).toList());
      unawaited(refresh());
    }
  }

  /// Whether a book was last read while nothing was to be shared.
  bool _quiet(Item i) {
    final at = i.movedAt?.millisecondsSinceEpoch;
    return at != null && settings.quietTimes.any((q) => at >= q[0] && (q.length < 2 || at <= q[1]));
  }

  Timer? _soon;
  void _moved() => _soon ??= Timer(pace ~/ 2, () {
        _soon = null;
        for (final m in all) {
          _tell(m);
        }
      });

  final _sent = <String, String>{};
  void _tell(Mate m) {
    if (!m.here || settings.incognito) return;
    final books = [for (final i in lib.everything) if (i.startedAt != null && shares(m, i) && !_quiet(i)) i]..sort((a, b) => (b.movedAt ?? b.startedAt!).compareTo(a.movedAt ?? a.startedAt!));
    final what = [
      for (final i in books.take(300))
        {
          'book': i.id, 'hash': i.hash, 'title': Sync.titled(i), 'name': _short(i.title, 200), 'author': _short(i.author, 200), //
          'progress': i.progress, 'unit': i.unit, 'units': i.units, 'chapter': _chapter(i), 'status': i.status.name, 'at': (i.movedAt ?? i.startedAt!).millisecondsSinceEpoch,
          'marks': [if (m.share.marks) for (final s in lib.savedIn(i).where((s) => s.kind != MarkKind.bookmark).take(200)) {'text': _short(s.text, 600), 'note': _short(s.note, 2000), 'at': s.at}],
        },
    ];
    final text = jsonEncode(what);
    if (_sent[m.id] == text) return;
    _sent[m.id] = text;
    unawaited(m.wire!.send({'t': 'books', 'books': what}));
  }

  String _chapter(Item i) {
    if (i.kind != Kind.ebook && !i.isAudio) return '';
    final list = lib.store.chapters(i.id).where((c) => c.depth >= 0).toList();
    return i.unit >= 0 && i.unit < list.length ? _short(list[i.unit].title, 120) : '';
  }

  void _take(Mate m, List books) {
    num n(Object? v, num most) => v is num && v.isFinite ? v.clamp(0, most) : 0;
    lib.store.setTheirs(m.id, [
      for (final b in books.take(300).whereType<Map>())
        {
          'mate': m.id, 'book': _short(b['book'], 80), 'hash': _short(b['hash'], 80), 'title': _short(b['title'], 500), 'name': _short(b['name'], 200), 'author': _short(b['author'], 200), //
          'progress': n(b['progress'], 1).toDouble(), 'unit': n(b['unit'], 1 << 30).toInt(), 'units': n(b['units'], 1 << 30).toInt(), 'chapter': _short(b['chapter'], 120),
          'status': _short(b['status'], 20), 'moved_at': n(b['at'], DateTime.now().millisecondsSinceEpoch).toInt(),
          'marks': jsonEncode([
            if (b['marks'] case final List l)
              for (final s in l.take(200).whereType<Map>()) {'text': _short(s['text'], 600), 'note': _short(s['note'], 2000), 'at': n(s['at'], 1)},
          ]),
        },
    ]);
    _read();
    notifyListeners();
  }

  Future<void> close() async {
    _closed = true;
    _soon?.cancel();
    _giveUp?.cancel();
    lib.removeListener(_moved);
    settings.removeListener(_set);
    await refresh();
  }
}
