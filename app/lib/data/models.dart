import 'dart:convert';

DateTime Function() clock = DateTime.now;

enum Kind { ebook, comic, pdf, audio }

enum Status { want, reading, finished }

const fileKinds = {
  'epub': Kind.ebook, 'mobi': Kind.ebook, 'azw3': Kind.ebook, 'azw': Kind.ebook, 'prc': Kind.ebook, 'fb2': Kind.ebook,
  'docx': Kind.ebook, 'txt': Kind.ebook, 'md': Kind.ebook, 'pdf': Kind.pdf, 'cbz': Kind.comic, 'cbr': Kind.comic,
  'cb7': Kind.comic, 'cbt': Kind.comic, 'm4b': Kind.audio, 'm4a': Kind.audio, 'mp3': Kind.audio, 'aac': Kind.audio,
  'ogg': Kind.audio, 'opus': Kind.audio, 'flac': Kind.audio, 'wav': Kind.audio, //
};

class Item {
  Item({
    required this.id,
    required this.kind,
    required this.fmt,
    required this.title,
    this.author = '',
    required this.addedAt,
  });

  final String id;
  final Kind kind;

  /// The real file extension, shown on the cover.
  final String fmt;
  String title, author;
  String? series, language, description;
  double? seriesNo;
  int? year;
  List<String> tags = [];
  int units = 0;
  int durationMs = 0;
  int size = 0;

  double progress = 0;

  /// `{"s": section, "o": offset}` for ebooks, a page for PDFs and comics,
  /// milliseconds for audio.
  Map<String, dynamic>? place;
  int unit = 0;
  Status status = Status.want;
  DateTime addedAt;
  DateTime? openedAt, startedAt, finishedAt;
  DateTime? movedAt;

  String file = '';
  String? cover;
  String hash = '';

  /// On an ebook, the audiobook it is linked to. On that audiobook, the ebook.
  String? pair;
  Map<String, dynamic> extra = {};

  bool get isAudio => kind == Kind.audio;
  bool get hasSound => isAudio || pair != null;
  bool get finished => status == Status.finished;

  Map<String, Object?> toRow() => {
        'id': id,
        'kind': kind.name,
        'fmt': fmt,
        'title': title,
        'author': author,
        'series': series,
        'series_no': seriesNo,
        'year': year,
        'language': language,
        'description': description,
        'tags': jsonEncode(tags),
        'units': units,
        'duration_ms': durationMs,
        'size': size,
        'progress': progress,
        'place': place == null ? null : jsonEncode(place),
        'unit': unit,
        'status': status.name,
        'added_at': addedAt.millisecondsSinceEpoch,
        'opened_at': openedAt?.millisecondsSinceEpoch,
        'started_at': startedAt?.millisecondsSinceEpoch,
        'finished_at': finishedAt?.millisecondsSinceEpoch,
        'moved_at': movedAt?.millisecondsSinceEpoch,
        'file': file,
        'cover': cover,
        'hash': hash,
        'pair': pair,
        'extra': jsonEncode(extra),
      };

  static Item fromRow(Map<String, Object?> r) {
    DateTime? at(String k) => r[k] == null ? null : DateTime.fromMillisecondsSinceEpoch(r[k]! as int);
    return Item(
      id: r['id']! as String,
      kind: Kind.values.byName(r['kind']! as String),
      fmt: r['fmt']! as String,
      title: r['title']! as String,
      author: r['author']! as String,
      addedAt: at('added_at')!,
    )
      ..series = r['series'] as String?
      ..seriesNo = (r['series_no'] as num?)?.toDouble()
      ..year = r['year'] as int?
      ..language = r['language'] as String?
      ..description = r['description'] as String?
      ..tags = (jsonDecode(r['tags']! as String) as List).cast<String>()
      ..units = r['units']! as int
      ..durationMs = r['duration_ms']! as int
      ..size = r['size']! as int
      ..progress = (r['progress']! as num).toDouble()
      ..place = r['place'] == null ? null : jsonDecode(r['place']! as String) as Map<String, dynamic>
      ..unit = r['unit']! as int
      ..status = Status.values.byName(r['status']! as String)
      ..openedAt = at('opened_at')
      ..startedAt = at('started_at')
      ..finishedAt = at('finished_at')
      ..movedAt = at('moved_at')
      ..file = r['file']! as String
      ..cover = r['cover'] as String?
      ..hash = r['hash']! as String
      ..pair = r['pair'] as String?
      ..extra = jsonDecode(r['extra']! as String) as Map<String, dynamic>;
  }
}

/// A chapter. For ebooks [a] is the section and [b] the offset in it; for audio
/// they are the start and the end in milliseconds.
class Chapter {
  const Chapter(this.title, this.a, this.b, {this.depth = 0});
  final String title;
  final int a, b, depth;
}

class Track {
  const Track(this.file, this.startMs, this.durationMs);
  final String file;
  final int startMs, durationMs;
}

class ShelfTab {
  ShelfTab({required this.id, required this.name, required this.kind, required this.pos});
  final String id;
  String name;
  final TabKind kind;
  int pos;
  Set<String> items = {};
  bool get auto => kind != TabKind.custom;
}

enum TabKind { all, unsorted, custom }

enum MarkKind { highlight, note, bookmark }

class Saved {
  Saved({
    required this.id,
    required this.item,
    required this.kind,
    required this.place,
    required this.at,
    this.text = '',
    this.note = '',
    this.color = 0,
    required this.createdAt,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? createdAt;

  final String id, item;
  final MarkKind kind;

  /// Ebook: `{"s", "o", "e", "cfi"}`. PDF: `{"page", "from", "to"}`. Audio: `{"ms"}`.
  final Map<String, dynamic> place;

  /// How far into the book it is, from 0 to 1, for sorting.
  final double at;
  final String text;
  String note;
  int color;
  final DateTime createdAt;
  DateTime updatedAt;
}

enum Act { read, listen }

class Session {
  const Session({
    required this.id,
    required this.item,
    required this.fmt,
    required this.act,
    required this.start,
    required this.seconds,
    required this.from,
    required this.to,
    this.device = '',
  });
  final String id, item, fmt, device;
  final Act act;
  final DateTime start;
  final int seconds;
  final double from, to;
}
