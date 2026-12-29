import 'dart:math';

import 'models.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String span(int seconds) {
  final m = (seconds / 60).round();
  if (m < 1) return seconds > 0 ? '${seconds}s' : '0m';
  if (m < 60) return '${m}m';
  return '${m ~/ 60}h ${(m % 60).toString().padLeft(2, '0')}m';
}

String timer(int ms) {
  final s = ms ~/ 1000;
  String two(int n) => n.toString().padLeft(2, '0');
  return s >= 3600 ? '${s ~/ 3600}:${two(s ~/ 60 % 60)}:${two(s % 60)}' : '${s ~/ 60}:${two(s % 60)}';
}

String dayName(DateTime d) => '${_days[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';

String date(DateTime d, [String pattern = 'd MMM y']) => switch (pattern) {
  'MMM d, y' => '${_months[d.month - 1]} ${d.day}, ${d.year}',
  'y-MM-dd' => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
  'dd/MM/y' => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}',
  _ => '${d.day} ${_months[d.month - 1]} ${d.year}',
};

String when(DateTime d, [String pattern = 'd MMM y']) {
  final now = clock();
  final gap = DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inHours / 24;
  if (gap.round() == 0) return 'Today';
  if (gap.round() == 1) return 'Yesterday';
  return date(d, pattern);
}

String ago(DateTime d) {
  final g = clock().difference(d);
  if (g.inMinutes < 1) return 'just now';
  if (g.inMinutes < 60) return '${g.inMinutes} min ago';
  if (g.inHours < 24) return '${g.inHours} h ago';
  return when(d).toLowerCase();
}

String many(int n, String one, [String? more]) => '$n ${n == 1 ? one : more ?? '${one}s'}';

String percent(double p) => '${(p * 100).floor().clamp(p > 0 ? 1 : 0, 100)}%';

/// With [fine] it also moves on a slow line.
String bytes(int n, {bool fine = false}) {
  if (n < 1 << 20) return '${(n / 1024).ceil()} KB';
  if (n < 1 << 30) return '${(n / (1 << 20)).toStringAsFixed(fine || n < 10 << 20 ? 1 : 0)} MB';
  return '${(n / (1 << 30)).toStringAsFixed(1)} GB';
}

String speed(double s) => '${s.toStringAsFixed(s * 10 % 1 == 0 ? 1 : 2)}x';

extension ItemWords on Item {
  String get badge => fmt == 'mp3' ? 'MP3' : fmt.toUpperCase();

  /// The small count on the cover: chapters, pages or running time.
  String get count => switch (kind) {
    Kind.audio => span(durationMs ~/ 1000),
    Kind.ebook => '$units ch',
    _ => extra['issues'] == null ? '$units p' : '${extra['issues']} ch',
  };

  String get place$ => switch (kind) {
    Kind.audio || Kind.ebook => 'Chapter ${unit + 1} of $units',
    _ => 'Page ${unit + 1} of $units',
  };

  String get unitsLong => kind == Kind.ebook || kind == Kind.audio ? many(units, 'chapter') : many(units, 'page');
}

const formatNames = {
  'epub': ('EPUB ebooks', 'book'), 'mobi': ('MOBI ebooks', 'book'), 'azw3': ('AZW3 ebooks', 'book'),
  'azw': ('AZW ebooks', 'book'), 'prc': ('PRC ebooks', 'book'), 'fb2': ('FB2 ebooks', 'book'),
  'docx': ('DOCX documents', 'file'), 'txt': ('TXT files', 'file'), 'md': ('Markdown files', 'file'),
  'pdf': ('PDF documents', 'file'), 'cbz': ('CBZ comics', 'comic'), 'cbr': ('CBR comics', 'comic'),
  'cb7': ('CB7 comics', 'comic'), 'cbt': ('CBT comics', 'comic'), 'm4b': ('M4B audiobooks', 'audiobook'),
  'm4a': ('M4A audiobooks', 'audiobook'), 'mp3': ('MP3 audiobooks', 'audiobook'), //
};
(String, String) formatName(String fmt) => formatNames[fmt] ?? ('${fmt.toUpperCase()} audio', 'audiobook');

/// The words before and after a search result, cut between words.
(String, String) around(String text, int from, int to) {
  final space = RegExp(r'\s');
  var a = max(0, from - 40), z = min(text.length, to + 70);
  if (a > 0) a = min(from, text.indexOf(space, a) + 1);
  if (z < text.length) z = max(to, text.lastIndexOf(space, z));
  return ('${a > 0 ? '…' : ''}${text.substring(a, from)}', '${text.substring(to, z)}${z < text.length ? '…' : ''}');
}
