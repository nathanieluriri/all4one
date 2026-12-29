import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'lang.dart';
import 'library.dart';
import 'models.dart';
import 'settings.dart';

/// Another device that is further along in a book.
class Ahead {
  const Ahead(this.item, this.device, this.when, this.place, this.progress, this.unit);
  final Item item;
  final String device;
  final DateTime when;
  final Map<String, dynamic> place;
  final double progress;
  final int unit;
}

/// Reads and writes one small file per device in a folder the user picked.
/// Books never go into it, only places, marks, tabs and sessions.
class Sync extends ChangeNotifier {
  Sync(this.lib, this.settings, {required this.read, required this.write});
  final Library lib;
  final Settings settings;
  final Future<Map<String, String>> Function(String folder) read;
  final Future<void> Function(String folder, String name, String text) write;

  bool busy = false, _lost = false;
  String? get problem => _lost ? t('sync.unreachable') : null;
  List<String> devices = const [];
  final _ahead = <String, Ahead>{};

  bool get on => settings.proPreview && settings.syncFolder != null;
  List<Ahead> get ahead => _ahead.values.toList()..sort((a, b) => b.when.compareTo(a.when));
  Ahead? aheadIn(Item i) => _ahead[i.id];

  /// One that the reader didn't name says what it is in English, and each device shows that in its own language.
  String get name => settings.deviceName.isNotEmpty ? settings.deviceName : (Platform.isAndroid ? 'phone' : Platform.isWindows ? 'Windows computer' : 'Linux computer');

  static String _plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();
  static String _titled(Item i) => '${i.kind.name}|${_plain(i.title)}|${_plain(i.author)}';

  Future<void> run() async {
    final folder = settings.syncFolder;
    if (!on || busy) return;
    busy = true;
    _lost = false;
    notifyListeners();
    try {
      final mine = '${settings.deviceId}.all4one.json';
      final files = await read(folder!);
      final names = <String>[];
      for (final e in files.entries) {
        if (e.key == mine) continue;
        try {
          final d = jsonDecode(e.value) as Map<String, dynamic>;
          if (d['v'] != 1) continue;
          names.add((d['device'] as Map)['name'] as String);
          _take(d);
        } on Object catch (x) {
          // One damaged file must not stop the others.
          debugPrint('sync ${e.key}: $x');
        }
      }
      devices = names;
      final text = jsonEncode(export());
      if (files[mine] == null || _body(files[mine]!) != _body(text)) await write(folder, mine, text);
      settings.set('syncedAt', DateTime.now().millisecondsSinceEpoch);
    } on Object catch (e) {
      debugPrint('sync: $e');
      _lost = true;
    }
    busy = false;
    lib.changed();
    notifyListeners();
  }

  static String _body(String s) => s.replaceFirst(RegExp(r'"at":\d+,'), '');

  Map<String, dynamic> export() {
    int? ms(DateTime? t) => t?.millisecondsSinceEpoch;
    return {
      'v': 1,
      'at': DateTime.now().millisecondsSinceEpoch,
      'device': {'id': settings.deviceId, 'name': name},
      'items': [
        for (final i in lib.everything)
          {
            'id': i.id, 'hash': i.hash, 'title': _titled(i), 'progress': i.progress, 'place': i.place, 'unit': i.unit, 'status': i.status.name, //
            'moved': ms(i.movedAt), 'started': ms(i.startedAt), 'finished': ms(i.finishedAt),
          },
      ],
      'saved': [
        for (final s in lib.allSaved)
          {
            'id': s.id, 'item': s.item, 'kind': s.kind.name, 'place': s.place, 'at': s.at, 'text': s.text, 'note': s.note, 'color': s.color, //
            'made': ms(s.createdAt), 'changed': ms(s.updatedAt),
          },
      ],
      'gone': lib.store.deletedSaved(),
      'sessions': [
        for (final s in lib.sessions)
          if (s.device.isEmpty || s.device == settings.deviceId)
            {'id': s.id, 'item': s.item, 'fmt': s.fmt, 'act': s.act.name, 'start': ms(s.start), 'seconds': s.seconds, 'from': s.from, 'to': s.to},
      ],
      'tabs': [
        for (final t in lib.tabs.where((t) => t.kind == TabKind.custom)) {'id': t.id, 'name': t.name, 'items': t.items.toList()},
      ],
    };
  }

  void _take(Map<String, dynamic> d) {
    final device = (d['device'] as Map).cast<String, dynamic>();
    final byHash = {for (final i in lib.everything) if (i.hash.isNotEmpty) i.hash: i}, byTitle = {for (final i in lib.everything) _titled(i): i};
    DateTime? at(Object? v) => v is int ? DateTime.fromMillisecondsSinceEpoch(v) : null;
    final same = <String, Item>{};
    for (final r in (d['items'] as List).cast<Map<String, dynamic>>()) {
      final i = byHash[r['hash']] ?? byTitle[r['title']];
      if (i == null) continue;
      same[r['id'] as String] = i;
      _place(i, r, device, at);
    }

    final known = {for (final s in lib.allSaved) s.id: s}, gone = lib.store.deletedSaved();
    for (final r in (d['saved'] as List).cast<Map<String, dynamic>>()) {
      final i = same[r['item']], changed = at(r['changed'])!;
      if (i == null) continue;
      final id = r['id'] as String, old = known[id];
      if (old != null && !changed.isAfter(old.updatedAt) || (gone[id] ?? 0) >= changed.millisecondsSinceEpoch) continue;
      lib.putSaved(Saved(
        id: id,
        item: i.id,
        kind: MarkKind.values.byName(r['kind'] as String),
        place: (r['place'] as Map).cast<String, dynamic>(),
        at: (r['at'] as num).toDouble(),
        text: r['text'] as String,
        note: r['note'] as String,
        color: r['color'] as int,
        createdAt: at(r['made'])!,
        updatedAt: changed,
      ));
    }
    for (final e in (d['gone'] as Map).cast<String, dynamic>().entries) {
      final s = known[e.key];
      if (s != null && !s.updatedAt.isAfter(at(e.value)!)) lib.dropSaved(s);
    }

    final had = {for (final s in lib.sessions) s.id: s.seconds};
    for (final r in (d['sessions'] as List).cast<Map<String, dynamic>>()) {
      final i = same[r['item']], id = r['id'] as String;
      if (i == null || had[id] == r['seconds']) continue;
      lib.mergeSession(Session(
        id: id,
        item: i.id,
        fmt: r['fmt'] as String,
        act: Act.values.byName(r['act'] as String),
        start: at(r['start'])!,
        seconds: r['seconds'] as int,
        from: (r['from'] as num).toDouble(),
        to: (r['to'] as num).toDouble(),
        device: device['id'] as String,
      ));
    }

    var moved = false;
    for (final r in (d['tabs'] as List).cast<Map<String, dynamic>>()) {
      final name = r['name'] as String;
      var t = lib.tabs.where((t) => t.kind == TabKind.custom && (t.id == r['id'] || _plain(t.name) == _plain(name))).firstOrNull;
      if (t == null) {
        t = ShelfTab(id: r['id'] as String, name: name, kind: TabKind.custom, pos: lib.tabs.length);
        lib.tabs.add(t);
        moved = true;
      }
      for (final id in (r['items'] as List).cast<String>()) {
        if (same[id] case final i? when t.items.add(lib.titleOf(i).id)) moved = true;
      }
    }
    if (moved) lib.saveTabs();
  }

  void _place(Item i, Map<String, dynamic> r, Map<String, dynamic> device, DateTime? Function(Object?) at) {
    final when = at(r['moved']);
    if (when == null) return;
    final far = (r['progress'] as num).toDouble(), place = (r['place'] as Map?)?.cast<String, dynamic>();
    if (r['status'] == 'finished' && i.status != Status.finished && (i.movedAt == null || when.isAfter(i.movedAt!))) {
      i
        ..status = Status.finished
        ..progress = 1
        ..place = place
        ..unit = r['unit'] as int
        ..startedAt ??= at(r['started'])
        ..finishedAt = at(r['finished']) ?? when
        ..movedAt = when;
      lib.store.putItem(i);
      _ahead.remove(i.id);
      return;
    }
    if (place == null || i.movedAt != null && !when.isAfter(i.movedAt!)) return;
    final next = Ahead(i, device['name'] as String, when, place, far, r['unit'] as int);
    // A book never opened here simply takes over the place.
    if (i.place == null) return take(next);
    if ((far - i.progress).abs() < .004 || _said(i) >= when.millisecondsSinceEpoch) return;
    if (_ahead[i.id] case final a? when a.when.isAfter(when)) return;
    _ahead[i.id] = next;
  }

  int _said(Item i) => (settings.raw('stay') as Map?)?[i.id] as int? ?? 0;

  void take(Ahead a) {
    a.item
      ..place = a.place
      ..progress = a.progress
      ..unit = a.unit
      ..movedAt = a.when
      ..openedAt ??= a.when
      ..startedAt ??= a.when
      ..status = a.progress >= .995 ? Status.finished : Status.reading;
    lib.store.putItem(a.item);
    _ahead.remove(a.item.id);
    lib.changed();
    notifyListeners();
  }

  void stay(Ahead a) {
    settings.set('stay', {...?(settings.raw('stay') as Map?)?.cast<String, dynamic>(), a.item.id: a.when.millisecondsSinceEpoch});
    _ahead.remove(a.item.id);
    notifyListeners();
  }
}
