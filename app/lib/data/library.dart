import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'db.dart';
import 'fmt.dart';
import 'lang.dart';
import 'models.dart';
import 'settings.dart';

final _random = Random.secure();
String newId() => List.generate(12, (_) => '0123456789abcdefghijklmnopqrstuvwxyz'[_random.nextInt(36)]).join();

/// All books, tabs, marks and sessions. Kept in memory, written through to the
/// database as they change.
class Library extends ChangeNotifier {
  Library(this.store, this.root, this.settings) {
    for (final i in store.items()) {
      _items[i.id] = i;
    }
    tabs = store.tabs();
    if (tabs.isEmpty && settings.raw('tabsSeen') != true) {
      _resetTabs();
      settings.set('tabsSeen', true);
    }
    for (final s in store.saved()) {
      (_saved[s.item] ??= []).add(s);
    }
    sessions = store.sessions();
    if (settings.deviceId.isEmpty) settings.set('deviceId', newId());
  }

  bool _held = false;

  /// For a page that saves as it closes, when nothing else may redraw yet.
  void whileClosing(void Function() job) {
    _held = true;
    job();
    _held = false;
    scheduleMicrotask(notifyListeners);
  }

  @override
  void notifyListeners() {
    if (!_held) super.notifyListeners();
  }

  final Store store;
  final Settings settings;

  /// The folder that holds one folder per book.
  final String root;
  final _items = <String, Item>{};
  final _saved = <String, List<Saved>>{};
  late List<ShelfTab> tabs;
  late List<Session> sessions;

  Item? operator [](String? id) => _items[id];
  Iterable<Item> get everything => _items.values;

  /// One entry per title: a linked audiobook shows up as part of its ebook.
  Iterable<Item> get titles => _items.values.where((i) => !(i.isAudio && i.pair != null && _items.containsKey(i.pair)));

  String path(Item i, [String? name]) => p.join(root, i.id, name ?? i.file);
  String? coverPath(Item i) => i.cover == null ? null : p.join(root, i.id, i.cover);

  Item? audioOf(Item i) => i.isAudio ? i : _items[i.pair];
  Item? textOf(Item i) => i.isAudio ? _items[i.pair] : i;
  Item titleOf(Item i) => i.isAudio ? (_items[i.pair] ?? i) : i;

  void changed() => notifyListeners();

  void save(Item i) {
    _items[i.id] = i;
    store.putItem(i);
    notifyListeners();
  }

  void add(Item i, {List<Chapter> chapters = const [], List<Track> tracks = const []}) {
    store.write(() {
      store.putItem(i);
      if (chapters.isNotEmpty) store.setChapters(i.id, chapters);
      if (tracks.isNotEmpty) store.setTracks(i.id, tracks);
    });
    _items[i.id] = i;
    if (i.isAudio) _sort(i, 'listening');
    notifyListeners();
  }

  /// Puts a book that is in no tab yet into one of its own accord.
  void _sort(Item i, String tab) {
    if (!settings.sortImports || tabs.any((t) => t.items.contains(i.id))) return;
    final t = tabs.where((t) => t.id == tab).firstOrNull;
    if (t == null) return;
    t.items.add(i.id);
    store.setTabs(tabs);
  }

  Future<void> remove(Iterable<String> ids) async {
    for (final id in ids.toList()) {
      final i = _items.remove(id);
      if (i == null) continue;
      final other = _items[i.pair];
      if (other != null) {
        other.pair = null;
        store.putItem(other);
      }
      for (final t in tabs) {
        t.items.remove(id);
      }
      _saved.remove(id);
      store.dropItem(id);
      final dir = Directory(p.join(root, id));
      if (dir.existsSync()) await dir.delete(recursive: true);
    }
    notifyListeners();
  }

  // Tabs

  void _resetTabs() {
    final custom = tabs.where((t) => !const {'all', 'unsorted', 'reading', 'listening'}.contains(t.id)).toList();
    ShelfTab keep(String id, String name, TabKind kind) {
      final old = tabs.where((t) => t.id == id).firstOrNull;
      return ShelfTab(id: id, name: name, kind: kind, pos: 0)..items = old?.items ?? {};
    }

    tabs = [
      keep('all', 'All', TabKind.all),
      keep('unsorted', 'Unsorted', TabKind.unsorted),
      keep('reading', 'Reading', TabKind.custom),
      keep('listening', 'Listening', TabKind.custom),
      ...custom,
    ];
    store.setTabs(tabs);
  }

  void restoreTabs() {
    _resetTabs();
    notifyListeners();
  }

  void saveTabs() {
    store.setTabs(tabs);
    notifyListeners();
  }

  ShelfTab addTab(String name) {
    final t = ShelfTab(id: newId(), name: name, kind: TabKind.custom, pos: tabs.length);
    tabs.add(t);
    saveTabs();
    return t;
  }

  void removeTab(ShelfTab t) {
    tabs.remove(t);
    saveTabs();
  }

  List<Item> inTab(ShelfTab t) => switch (t.kind) {
    TabKind.all => titles.toList(),
    TabKind.unsorted => titles.where((i) => !tabs.any((t) => t.items.contains(i.id))).toList(),
    TabKind.custom => titles.where((i) => t.items.contains(i.id)).toList(),
  };

  /// Returns what is needed to undo it.
  Map<String, Set<String>> placeInTabs(Iterable<String> ids, Set<String> tabIds) {
    final before = {
      for (final t in tabs) t.id: {...t.items},
    };
    for (final t in tabs.where((t) => tabIds.contains(t.id))) {
      t.items.addAll(ids);
    }
    saveTabs();
    return before;
  }

  void undoTabs(Map<String, Set<String>> before) {
    for (final t in tabs) {
      t.items = {...?before[t.id]};
    }
    saveTabs();
  }

  // Places and progress

  void moveTo(Item i, {required Map<String, dynamic> place, required double progress, required int unit, bool quiet = false}) {
    final now = clock(), opened = i.openedAt;
    if (i.startedAt == null && !settings.incognito) _sort(i, i.isAudio ? 'listening' : 'reading');
    i
      ..place = place
      ..progress = progress.clamp(0, 1)
      ..unit = unit
      ..movedAt = now
      ..openedAt = now
      ..startedAt ??= now;
    if (i.progress >= 0.995) {
      if (i.status != Status.finished) i.finishedAt = now;
      i.status = Status.finished;
    } else {
      i.status = Status.reading;
    }
    if (settings.incognito) i.openedAt = opened;
    store.putItem(i);
    if (!quiet) notifyListeners();
  }

  void setStatus(Iterable<Item> list, Status s) {
    store.write(() {
      for (final i in list) {
        i.status = s;
        if (s == Status.finished) {
          i
            ..progress = 1
            ..finishedAt = clock();
        }
        if (s == Status.want) {
          i
            ..progress = 0
            ..place = null
            ..unit = 0
            ..startedAt = null
            ..finishedAt = null;
        }
        store.putItem(i);
      }
    });
    notifyListeners();
  }

  // Highlights, notes, bookmarks

  List<Saved> savedIn(Item i) => _saved[i.id] ?? const [];
  Iterable<Saved> get allSaved => _saved.values.expand((s) => s);

  void putSaved(Saved s) {
    final list = _saved[s.item] ??= [];
    list
      ..removeWhere((x) => x.id == s.id)
      ..add(s)
      ..sort((a, b) => a.at.compareTo(b.at));
    store.putSaved(s);
    notifyListeners();
  }

  void dropSaved(Saved s) {
    _saved[s.item]?.removeWhere((x) => x.id == s.id);
    s.updatedAt = clock();
    store.putSaved(s, deleted: true);
    notifyListeners();
  }

  // Sessions

  void addSession(Session s) {
    if (settings.incognito || s.seconds < 5) return;
    sessions
      ..removeWhere((x) => x.id == s.id)
      ..add(s);
    store.putSession(s);
    notifyListeners();
  }

  void clearSessions() {
    sessions.clear();
    store.clearSessions();
    notifyListeners();
  }

  void mergeSession(Session s) {
    sessions.add(s);
    store.putSession(s);
  }

  // Pairs

  void link(Item text, Item audio) {
    text.pair = audio.id;
    audio.pair = text.id;
    for (final t in tabs) {
      if (t.items.remove(audio.id)) t.items.add(text.id);
    }
    store.write(() {
      store
        ..putItem(text)
        ..putItem(audio)
        ..setTabs(tabs)
        ..dropWords(audio.id);
    });
    notifyListeners();
  }

  void unlink(Item i) {
    final other = _items[i.pair];
    i.pair = null;
    store.putItem(i);
    if (other != null) {
      other.pair = null;
      store.putItem(other);
    }
    notifyListeners();
  }

  int get bytes => _items.values.fold(0, (n, i) => n + i.size);

  String exportMarks(Item i, {required bool csv}) {
    final list = savedIn(i);
    if (csv) {
      String cell(Object? v) => '"${'$v'.replaceAll('"', '""')}"';
      return [
        [t('item.export.type'), t('item.export.position'), t('item.export.text'), t('item.export.note'), t('item.export.created')].map(cell).join(','),
        for (final s in list) [t('item.export.kind.${s.kind.name}'), '${(s.at * 100).toStringAsFixed(1)}%', s.text, s.note, s.createdAt.toIso8601String()].map(cell).join(','),
      ].join('\r\n');
    }
    final out = StringBuffer('# ${i.title}\n\n${i.author}\n');
    for (final s in list) {
      out.write('\n## ${t('item.export.${s.kind.name}At', {'percent': t('fmt.percent', {'n': decimal(s.at * 100, 1)})})}\n\n');
      if (s.text.isNotEmpty) out.write('${s.text.split('\n').map((l) => '> $l').join('\n')}\n');
      if (s.note.isNotEmpty) out.write('\n${s.note}\n');
    }
    return out.toString();
  }
}
