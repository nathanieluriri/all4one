import 'dart:math';

import 'lang.dart';
import 'models.dart';

/// Languages that write 1,5 and not 1.5.
const _comma = {'fr', 'es', 'pt', 'de', 'id'};

String _two(int n) => n.toString().padLeft(2, '0');

String decimal(double n, int digits) {
  final s = n.toStringAsFixed(digits);
  return _comma.contains(Lang.code) ? s.replaceFirst('.', ',') : s;
}

String span(int seconds) {
  final m = (seconds / 60).round();
  if (m < 1) return seconds > 0 ? t('fmt.seconds', {'n': seconds}) : t('fmt.minutes', {'n': 0});
  if (m < 60) return t('fmt.minutes', {'n': m});
  return t('fmt.hoursMinutes', {'h': m ~/ 60, 'mm': _two(m % 60)});
}

String timer(int ms) {
  final s = ms ~/ 1000;
  return s >= 3600 ? '${s ~/ 3600}:${_two(s ~/ 60 % 60)}:${_two(s % 60)}' : '${s ~/ 60}:${_two(s % 60)}';
}

String _month(DateTime d) => t('fmt.month.${_two(d.month)}');

String dayName(DateTime d) => t('fmt.dayDate', {'day': t('fmt.day.${d.weekday}'), 'd': d.day, 'month': _month(d)});

/// The two with a month in words are written the way of the language.
String date(DateTime d, [String pattern = 'd MMM y']) => switch (pattern) {
  'y-MM-dd' => '${d.year}-${_two(d.month)}-${_two(d.day)}',
  'dd/MM/y' => '${_two(d.day)}/${_two(d.month)}/${d.year}',
  'MMM d, y' => t('fmt.dateMonthFirst', {'d': d.day, 'month': _month(d), 'y': d.year}),
  _ => t('fmt.date', {'d': d.day, 'month': _month(d), 'y': d.year}),
};

String clockTime(DateTime d) => t('fmt.time', {'hh': _two(d.hour), 'mm': _two(d.minute)});

int _daysSince(DateTime d) {
  final now = clock();
  return (DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inHours / 24).round();
}

/// Stands by itself. Inside a sentence it is [ago].
String when(DateTime d, [String pattern = 'd MMM y']) => switch (_daysSince(d)) {
  0 => t('fmt.today'),
  1 => t('fmt.yesterday'),
  _ => date(d, pattern),
};

String ago(DateTime d) {
  final g = clock().difference(d);
  if (g.inMinutes < 1) return t('fmt.justNow');
  if (g.inMinutes < 60) return t('fmt.minutesAgo', {'n': g.inMinutes});
  if (g.inHours < 24) return t('fmt.hoursAgo', {'n': g.inHours});
  return _daysSince(d) == 1 ? t('fmt.yesterdayInside') : date(d);
}

/// 1,240 or 1.240, the way the language writes it.
String whole(int n) => '$n'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+$)'), (_) => switch (Lang.code) { 'fr' => '\u202f', 'es' || 'pt' || 'de' || 'id' => '.', _ => ',' });

String many(int n, String one, [String? more]) => '$n ${n == 1 ? one : more ?? '${one}s'}';

String percent(double p) => t('fmt.percent', {'n': (p * 100).floor().clamp(p > 0 ? 1 : 0, 100)});

/// With [fine] it also moves on a slow line.
String bytes(int n, {bool fine = false}) {
  if (n < 1 << 20) return t('fmt.kb', {'n': (n / 1024).ceil()});
  if (n < 1 << 30) return t('fmt.mb', {'n': decimal(n / (1 << 20), fine || n < 10 << 20 ? 1 : 0)});
  return t('fmt.gb', {'n': decimal(n / (1 << 30), 1)});
}

String speed(double s) => t('fmt.speed', {'n': decimal(s, s * 10 % 1 == 0 ? 1 : 2)});

extension ItemWords on Item {
  String get badge => fmt == 'mp3' ? 'MP3' : fmt.toUpperCase();

  /// The small count on the cover: chapters, pages or running time.
  String get count => switch (kind) {
    Kind.audio => span(durationMs ~/ 1000),
    Kind.ebook => t('fmt.chaptersShort', {'n': units}),
    _ => extra['issues'] == null ? t('fmt.pagesShort', {'n': units}) : t('fmt.chaptersShort', {'n': extra['issues'] as int}),
  };

  String get place$ => t(kind == Kind.audio || kind == Kind.ebook ? 'fmt.chapterOf' : 'fmt.pageOf', {'n': unit + 1, 'all': units});

  String get unitsLong => t(kind == Kind.ebook || kind == Kind.audio ? 'common.chapters' : 'common.pages', {'n': units});
}

extension TabWords on ShelfTab {
  /// The tabs that came with the app keep their English name in the library until the reader gives them another.
  String get title => switch ((id, name)) {
    ('all', 'All') => t('tabs.all'),
    ('unsorted', 'Unsorted') => t('tabs.unsorted'),
    ('reading', 'Reading') => t('tabs.reading'),
    ('listening', 'Listening') => t('tabs.listening'),
    _ => name,
  };
}

String formatName(String fmt) => t(switch (fmt) {
  'epub' || 'mobi' || 'azw3' || 'azw' || 'prc' || 'fb2' => 'fmt.format.ebooks',
  'docx' || 'pdf' => 'fmt.format.documents',
  'txt' || 'md' => 'fmt.format.files',
  'cbz' || 'cbr' || 'cb7' || 'cbt' => 'fmt.format.comics',
  'm4b' || 'm4a' || 'mp3' => 'fmt.format.audiobooks',
  _ => 'fmt.format.audio',
}, {'format': fmt == 'md' ? 'Markdown' : fmt.toUpperCase()});

/// "3 books", "1 comic"
String formatCount(String fmt, int n) => t(switch (fileKinds[fmt]) {
  Kind.audio || null => 'common.audiobooks',
  Kind.comic => 'common.comics',
  _ => const {'docx', 'pdf', 'txt', 'md'}.contains(fmt) ? 'common.files' : 'common.books',
}, {'n': n});

/// The words before and after a search result, cut between words, or anywhere in writing that has no spaces.
(String, String) around(String text, int from, int to) {
  final space = RegExp(r'\s');
  var a = max(0, from - 40), z = min(text.length, to + 70);
  if (a > 0) {
    final cut = text.indexOf(space, a);
    a = cut >= 0 && cut < min(from, a + 24) ? cut + 1 : _whole(text, a);
  }
  if (z < text.length) {
    final cut = text.lastIndexOf(space, z);
    z = cut > max(to, z - 24) ? cut : _whole(text, z);
  }
  return ('${a > 0 ? '…' : ''}${text.substring(a, from)}', '${text.substring(to, z)}${z < text.length ? '…' : ''}');
}

/// Not in the middle of a letter that takes two places.
int _whole(String text, int at) => at < text.length && text.codeUnitAt(at) & 0xfc00 == 0xdc00 ? at + 1 : at;
