import 'library.dart';
import 'models.dart';

class DayStat {
  DayStat(this.day);
  final DateTime day;
  int read = 0, listen = 0;
  int get total => read + listen;
}

class FormatStat {
  FormatStat(this.fmt);
  final String fmt;
  int seconds = 0, files = 0;
  bool get audio => fileKinds[fmt] == Kind.audio;
}

DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

class Stats {
  Stats(this.lib) {
    final today = dayOf(clock());
    days = [for (var i = 0; i < 7; i++) DayStat(DateTime(today.year, today.month, today.day - i))];
    final by = {for (final d in days) d.day: d};
    final active = <DateTime>{};
    for (final s in lib.sessions) {
      final day = dayOf(s.start);
      active.add(day);
      s.act == Act.read ? read += s.seconds : listen += s.seconds;
      final d = by[day];
      if (d != null) s.act == Act.read ? d.read += s.seconds : d.listen += s.seconds;
      (formats[s.fmt] ??= FormatStat(s.fmt)).seconds += s.seconds;
      final item = lib[s.item];
      if (item != null) {
        final key = lib.titleOf(item).id;
        books[key] = (books[key] ?? 0) + s.seconds;
      }
    }
    for (final i in lib.everything) {
      (formats[i.fmt] ??= FormatStat(i.fmt)).files++;
    }
    daysThisWeek = days.where((d) => active.contains(d.day)).length;
    var d = active.contains(today) ? today : DateTime(today.year, today.month, today.day - 1);
    while (active.contains(d)) {
      streak++;
      d = DateTime(d.year, d.month, d.day - 1);
    }
    finishedThisMonth = lib.titles.where((i) {
      final f = i.finishedAt;
      return i.finished && f != null && f.year == today.year && f.month == today.month;
    }).length;
  }

  final Library lib;
  int read = 0, listen = 0, streak = 0, finishedThisMonth = 0, daysThisWeek = 0;
  late final List<DayStat> days;
  final formats = <String, FormatStat>{};
  final books = <String, int>{};

  int get total => read + listen;
  List<FormatStat> get used => formats.values.where((f) => f.seconds > 0).toList()..sort((a, b) => b.seconds - a.seconds);
  List<FormatStat> get unused => formats.values.where((f) => f.seconds == 0 && f.files > 0).toList();
  List<(Item, int)> get top {
    final list = [for (final e in books.entries) (lib[e.key]!, e.value)]..sort((a, b) => b.$2 - a.$2);
    return list.take(3).toList();
  }

  Session? get last => lib.sessions.isEmpty
      ? null
      : lib.sessions.reduce((a, b) => a.start.add(Duration(seconds: a.seconds)).isAfter(b.start.add(Duration(seconds: b.seconds))) ? a : b);

  /// Shares that add up to 100, by largest remainder.
  Map<String, int> get shares {
    if (total == 0) return {};
    final exact = {for (final f in used) f.fmt: f.seconds * 100 / total};
    final out = {for (final e in exact.entries) e.key: e.value.floor()};
    var left = 100 - out.values.fold(0, (a, b) => a + b);
    for (final k in exact.keys.toList()..sort((a, b) => (exact[b]! % 1).compareTo(exact[a]! % 1))) {
      if (left-- <= 0) break;
      out[k] = out[k]! + 1;
    }
    return out;
  }
}

class BookStats {
  BookStats(Library lib, this.item) {
    final audio = lib.audioOf(item);
    final ids = {item.id, ?audio?.id};
    for (final s in lib.sessions.where((s) => ids.contains(s.item))) {
      s.act == Act.read ? read += s.seconds : listen += s.seconds;
      final gain = s.to - s.from;
      if (gain > 0) s.act == Act.read ? readGain += gain : listenGain += gain;
      sessions++;
      last = last == null || s.start.isAfter(last!.start) ? s : last;
    }
    final saved = [...lib.savedIn(item), if (audio != null && audio != item) ...lib.savedIn(audio)];
    highlights = saved.where((s) => s.kind == MarkKind.highlight).length;
    notes = saved.where((s) => s.note.isNotEmpty).length;
    bookmarks = saved.where((s) => s.kind == MarkKind.bookmark).length;
    if (audio != null) {
      soundMs = audio.durationMs;
      leftListenMs = (audio.durationMs * (1 - item.progress)).round();
      speed = (audio.extra['speed'] as num?)?.toDouble() ?? lib.settings.speed;
    }
  }

  final Item item;
  int read = 0, listen = 0, sessions = 0, highlights = 0, notes = 0, bookmarks = 0, soundMs = 0, leftListenMs = 0;
  double readGain = 0, listenGain = 0, speed = 1;
  Session? last;

  int get total => read + listen;
  int get average => sessions == 0 ? 0 : (total / sessions).round();
  int get pagesLeft => (item.units - (item.unit + 1)).clamp(0, item.units);

  /// Seconds left at the pace so far, once there is a pace to go by.
  int? get leftReading {
    if (read < 60) return null;
    if (item.kind == Kind.pdf || item.kind == Kind.comic) {
      return item.unit < 1 ? null : (read / (item.unit + 1) * pagesLeft).round();
    }
    final part = readGain > 0 ? readGain : item.progress;
    return part < 0.003 ? null : (read / part * (1 - item.progress)).round();
  }

  /// How much of the bar belongs to reading and how much to listening.
  (double, double) get split {
    final all = readGain + listenGain;
    if (all <= 0) return item.isAudio ? (0, item.progress) : (item.progress, 0);
    return (item.progress * readGain / all, item.progress * listenGain / all);
  }
}
