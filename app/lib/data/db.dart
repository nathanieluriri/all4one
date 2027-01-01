import 'dart:convert';

import 'package:sqlite3/sqlite3.dart' hide Session;

import 'models.dart';

const _schema = [
  '''
  CREATE TABLE items(id TEXT PRIMARY KEY, kind TEXT NOT NULL, fmt TEXT NOT NULL, title TEXT NOT NULL, author TEXT NOT NULL,
    series TEXT, series_no REAL, year INTEGER, language TEXT, description TEXT, tags TEXT NOT NULL, units INTEGER NOT NULL,
    duration_ms INTEGER NOT NULL, size INTEGER NOT NULL, progress REAL NOT NULL, place TEXT, unit INTEGER NOT NULL,
    status TEXT NOT NULL, added_at INTEGER NOT NULL, opened_at INTEGER, started_at INTEGER, finished_at INTEGER,
    moved_at INTEGER, file TEXT NOT NULL, cover TEXT, hash TEXT NOT NULL, pair TEXT, extra TEXT NOT NULL);
  CREATE TABLE chapters(item TEXT NOT NULL, idx INTEGER NOT NULL, title TEXT NOT NULL, a INTEGER NOT NULL, b INTEGER NOT NULL,
    depth INTEGER NOT NULL, PRIMARY KEY(item, idx)) WITHOUT ROWID;
  CREATE TABLE tracks(item TEXT NOT NULL, idx INTEGER NOT NULL, file TEXT NOT NULL, start_ms INTEGER NOT NULL,
    duration_ms INTEGER NOT NULL, PRIMARY KEY(item, idx)) WITHOUT ROWID;
  CREATE TABLE tabs(id TEXT PRIMARY KEY, name TEXT NOT NULL, kind TEXT NOT NULL, pos INTEGER NOT NULL);
  CREATE TABLE tab_items(tab TEXT NOT NULL, item TEXT NOT NULL, PRIMARY KEY(tab, item)) WITHOUT ROWID;
  CREATE TABLE saved(id TEXT PRIMARY KEY, item TEXT NOT NULL, kind TEXT NOT NULL, place TEXT NOT NULL, at REAL NOT NULL,
    text TEXT NOT NULL, note TEXT NOT NULL, color INTEGER NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL,
    deleted INTEGER NOT NULL DEFAULT 0);
  CREATE TABLE sessions(id TEXT PRIMARY KEY, item TEXT NOT NULL, fmt TEXT NOT NULL, act TEXT NOT NULL, start INTEGER NOT NULL,
    seconds INTEGER NOT NULL, p0 REAL NOT NULL, p1 REAL NOT NULL, device TEXT NOT NULL);
  CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL) WITHOUT ROWID;
  CREATE TABLE words(item TEXT NOT NULL, chapter INTEGER NOT NULL, source TEXT NOT NULL, data TEXT NOT NULL,
    PRIMARY KEY(item, chapter)) WITHOUT ROWID;
  CREATE INDEX saved_item ON saved(item);
  CREATE INDEX sessions_item ON sessions(item);
  ''',
  '''
  CREATE TABLE spoken(item TEXT NOT NULL, voice TEXT NOT NULL, lang TEXT NOT NULL, rules TEXT NOT NULL, total INTEGER NOT NULL,
    ready INTEGER NOT NULL, ms INTEGER NOT NULL, bytes INTEGER NOT NULL, parts TEXT NOT NULL, lines TEXT NOT NULL DEFAULT '',
    PRIMARY KEY(item, voice, lang));
  CREATE TABLE conversions(item TEXT NOT NULL, voice TEXT NOT NULL, lang TEXT NOT NULL, pos INTEGER NOT NULL,
    paused INTEGER NOT NULL DEFAULT 0, done INTEGER NOT NULL DEFAULT 0, mate TEXT, PRIMARY KEY(item, voice));
  CREATE TABLE mates(id TEXT PRIMARY KEY, name TEXT NOT NULL, secret TEXT NOT NULL, paired_at INTEGER NOT NULL, seen_at INTEGER,
    share TEXT NOT NULL);
  CREATE TABLE theirs(mate TEXT NOT NULL, book TEXT NOT NULL, hash TEXT NOT NULL, title TEXT NOT NULL, name TEXT NOT NULL,
    author TEXT NOT NULL, progress REAL NOT NULL, unit INTEGER NOT NULL, units INTEGER NOT NULL, chapter TEXT NOT NULL,
    status TEXT NOT NULL, moved_at INTEGER NOT NULL, marks TEXT NOT NULL, PRIMARY KEY(mate, book));
  ''',
];

class Store {
  Store(String path) : db = path == ':memory:' ? sqlite3.openInMemory() : sqlite3.open(path) {
    db.execute('PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL;');
    for (var v = db.userVersion; v < _schema.length; v++) {
      db.execute('BEGIN; ${_schema[v]} PRAGMA user_version = ${v + 1}; COMMIT;');
    }
  }
  final Database db;

  void write(void Function() body) {
    if (!db.autocommit) return body();
    db.execute('BEGIN');
    try {
      body();
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void _put(String table, Map<String, Object?> row) {
    final keys = row.keys.toList();
    db.execute('INSERT OR REPLACE INTO $table(${keys.join(', ')}) VALUES(${List.filled(keys.length, '?').join(', ')})', row.values.toList());
  }

  List<Item> items() => [for (final r in db.select('SELECT * FROM items')) Item.fromRow(r)];
  void putItem(Item i) => _put('items', i.toRow());
  void dropItem(String id) => write(() {
    for (final t in ['chapters', 'tracks', 'tab_items', 'words', 'saved', 'spoken', 'conversions']) {
      db.execute('DELETE FROM $t WHERE item = ?', [id]);
    }
    db.execute('DELETE FROM items WHERE id = ?', [id]);
  });

  List<Chapter> chapters(String item) => [
    for (final r in db.select('SELECT * FROM chapters WHERE item = ? ORDER BY idx', [item]))
      Chapter(r['title'] as String, r['a'] as int, r['b'] as int, depth: r['depth'] as int),
  ];
  void setChapters(String item, List<Chapter> list) => write(() {
    db.execute('DELETE FROM chapters WHERE item = ?', [item]);
    for (final (i, c) in list.indexed) {
      _put('chapters', {'item': item, 'idx': i, 'title': c.title, 'a': c.a, 'b': c.b, 'depth': c.depth});
    }
  });

  List<Track> tracks(String item) => [
    for (final r in db.select('SELECT * FROM tracks WHERE item = ? ORDER BY idx', [item]))
      Track(r['file'] as String, r['start_ms'] as int, r['duration_ms'] as int),
  ];
  void setTracks(String item, List<Track> list) => write(() {
    db.execute('DELETE FROM tracks WHERE item = ?', [item]);
    for (final (i, t) in list.indexed) {
      _put('tracks', {'item': item, 'idx': i, 'file': t.file, 'start_ms': t.startMs, 'duration_ms': t.durationMs});
    }
  });

  List<ShelfTab> tabs() {
    final out = [
      for (final r in db.select('SELECT * FROM tabs ORDER BY pos'))
        ShelfTab(id: r['id'] as String, name: r['name'] as String, kind: TabKind.values.byName(r['kind'] as String), pos: r['pos'] as int),
    ];
    final by = {for (final t in out) t.id: t};
    for (final r in db.select('SELECT * FROM tab_items')) {
      by[r['tab']]?.items.add(r['item'] as String);
    }
    return out;
  }

  void setTabs(List<ShelfTab> tabs) => write(() {
    db.execute('DELETE FROM tabs');
    db.execute('DELETE FROM tab_items');
    for (final (i, t) in tabs.indexed) {
      t.pos = i;
      _put('tabs', {'id': t.id, 'name': t.name, 'kind': t.kind.name, 'pos': i});
      for (final item in t.items) {
        _put('tab_items', {'tab': t.id, 'item': item});
      }
    }
  });

  static Saved _saved(Map<String, Object?> r) => Saved(
    id: r['id']! as String,
    item: r['item']! as String,
    kind: MarkKind.values.byName(r['kind']! as String),
    place: jsonDecode(r['place']! as String) as Map<String, dynamic>,
    at: (r['at']! as num).toDouble(),
    text: r['text']! as String,
    note: r['note']! as String,
    color: r['color']! as int,
    createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(r['updated_at']! as int),
  );
  List<Saved> saved() => [for (final r in db.select('SELECT * FROM saved WHERE deleted = 0 ORDER BY at')) _saved(r)];
  void putSaved(Saved s, {bool deleted = false}) => _put('saved', {
    'id': s.id,
    'item': s.item,
    'kind': s.kind.name,
    'place': jsonEncode(s.place),
    'at': s.at,
    'text': s.text,
    'note': s.note,
    'color': s.color,
    'created_at': s.createdAt.millisecondsSinceEpoch,
    'updated_at': s.updatedAt.millisecondsSinceEpoch,
    'deleted': deleted ? 1 : 0,
  });
  Map<String, int> deletedSaved() => {
    for (final r in db.select('SELECT id, updated_at FROM saved WHERE deleted = 1')) r['id'] as String: r['updated_at'] as int,
  };

  List<Session> sessions() => [
    for (final r in db.select('SELECT * FROM sessions ORDER BY start'))
      Session(
        id: r['id'] as String,
        item: r['item'] as String,
        fmt: r['fmt'] as String,
        act: Act.values.byName(r['act'] as String),
        start: DateTime.fromMillisecondsSinceEpoch(r['start'] as int),
        seconds: r['seconds'] as int,
        from: (r['p0'] as num).toDouble(),
        to: (r['p1'] as num).toDouble(),
        device: r['device'] as String,
      ),
  ];
  void putSession(Session s) => _put('sessions', {
    'id': s.id,
    'item': s.item,
    'fmt': s.fmt,
    'act': s.act.name,
    'start': s.start.millisecondsSinceEpoch,
    'seconds': s.seconds,
    'p0': s.from,
    'p1': s.to,
    'device': s.device,
  });

  Map<String, Object?> settings() => {for (final r in db.select('SELECT * FROM settings')) r['key'] as String: jsonDecode(r['value'] as String)};
  void setSetting(String key, Object? value) =>
      value == null ? db.execute('DELETE FROM settings WHERE key = ?', [key]) : _put('settings', {'key': key, 'value': jsonEncode(value)});

  (String, List<dynamic>)? words(String item, int chapter) {
    final r = db.select('SELECT source, data FROM words WHERE item = ? AND chapter = ?', [item, chapter]).firstOrNull;
    return r == null ? null : (r['source'] as String, jsonDecode(r['data'] as String) as List<dynamic>);
  }

  void setWords(String item, int chapter, String source, List<Object?> data) =>
      _put('words', {'item': item, 'chapter': chapter, 'source': source, 'data': jsonEncode(data)});
  String? wordSource(String item, int chapter) => db.select('SELECT source FROM words WHERE item = ? AND chapter = ?', [item, chapter]).firstOrNull?['source'] as String?;

  /// Every chapter whose words come from [source].
  List<(String item, int chapter)> wordsFrom(String source) => [
    for (final r in db.select('SELECT item, chapter FROM words WHERE source = ? ORDER BY item, chapter', [source])) (r['item'] as String, r['chapter'] as int),
  ];
  void dropWords(String item) => db.execute('DELETE FROM words WHERE item = ?', [item]);
  int wordChapters(String item) => db.select('SELECT count(*) AS n FROM words WHERE item = ?', [item]).first['n'] as int;

  static const _sums = 'item, voice, lang, rules, total, ready, ms, bytes, parts';
  List<Map<String, Object?>> spoken(String item) => [for (final r in db.select('SELECT $_sums FROM spoken WHERE item = ?', [item])) {...r}];
  String? spokenLines(String item, String voice, String lang) => db.select('SELECT lines FROM spoken WHERE item = ? AND voice = ? AND lang = ?', [item, voice, lang]).firstOrNull?['lines'] as String?;

  /// Without [lines] only the sums are written again.
  void putSpoken(Map<String, Object?> row, [String? lines]) => lines != null
      ? _put('spoken', {...row, 'lines': lines})
      : db.execute('UPDATE spoken SET ready = ?, ms = ?, bytes = ?, parts = ? WHERE item = ? AND voice = ? AND lang = ?', [for (final k in ['ready', 'ms', 'bytes', 'parts', 'item', 'voice', 'lang']) row[k]]);
  void dropSpoken(String item, [String? voice, String? lang]) =>
      voice == null ? db.execute('DELETE FROM spoken WHERE item = ?', [item]) : db.execute('DELETE FROM spoken WHERE item = ? AND voice = ? AND lang = ?', [item, voice, lang]);
  void emptySpoken() => db.execute('DELETE FROM spoken');

  List<Map<String, Object?>> conversions() => [for (final r in db.select('SELECT * FROM conversions ORDER BY pos')) {...r}];
  void setConversions(List<Map<String, Object?>> rows) => write(() {
    db.execute('DELETE FROM conversions');
    for (final r in rows) {
      _put('conversions', r);
    }
  });

  List<Map<String, Object?>> mates() => [for (final r in db.select('SELECT * FROM mates ORDER BY paired_at')) {...r}];
  void putMate(Map<String, Object?> row) => _put('mates', row);
  void dropMate(String id) => write(() {
    db.execute('DELETE FROM mates WHERE id = ?', [id]);
    db.execute('DELETE FROM theirs WHERE mate = ?', [id]);
  });
  List<Map<String, Object?>> theirs() => [for (final r in db.select('SELECT * FROM theirs')) {...r}];

  /// What [mate] shares now takes the place of what was shared before.
  void setTheirs(String mate, List<Map<String, Object?>> rows) => write(() {
    db.execute('DELETE FROM theirs WHERE mate = ?', [mate]);
    for (final r in rows) {
      _put('theirs', r);
    }
  });

  void clearSessions() => db.execute('DELETE FROM sessions');

  void close() => db.close();
}
