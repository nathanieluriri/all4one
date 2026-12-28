import 'dart:async';
import 'dart:ui' as ui;

import '../data/library.dart';
import '../data/models.dart';
import '../data/roman.dart';
import '../formats/book.dart';
import '../formats/open_book.dart';
import 'layout.dart';

/// An open ebook with its sections loaded as they are needed. The reader and
/// the narrator each hold one.
class Document {
  Document._(this.item, RawBook this._book, this.lens, this.chapters, this.all);

  /// For files that aren't made of sections, such as a PDF.
  Document.bare(this.item, this.lens, this.chapters)
      : _book = null,
        all = chapters;

  static Future<Document> open(Library lib, Item item) async {
    final book = await openBook(lib.path(item), item.fmt);
    final all = lib.store.chapters(item.id);
    return Document._(item, book, ((item.extra['lens'] as List?) ?? const []).cast<int>(), [for (final c in all) if (c.depth >= 0) c], all);
  }

  final Item item;
  final RawBook? _book;
  RawBook get book => _book!;
  final List<int> lens;

  /// Chapters that hold text, and the whole contents with its groups.
  final List<Chapter> chapters, all;
  final _docs = <int, Future<SectionDoc>>{};
  final _pictures = <int, Map<String, ui.Image>>{};

  int get sections => _book?.sections.length ?? lens.length;
  late final int total = lens.fold(0, (a, b) => a + b);
  late final List<int> _starts = () {
    var at = 0;
    return [for (final l in lens) (at += l) - l];
  }();

  Future<SectionDoc> doc(int s) {
    if (_docs.length > 12) _docs.remove(_docs.keys.firstWhere((k) => (k - s).abs() > 3, orElse: () => _docs.keys.first));
    return _docs[s] ??= loadSection(book, s);
  }

  Future<Map<String, ui.Image>> pictures(int s) async {
    final done = _pictures[s];
    if (done != null) return done;
    final loaded = await loadPictures(book, s, await doc(s));
    for (final far in _pictures.keys.where((k) => (k - s).abs() > 2).toList()) {
      _pictures.remove(far);
    }
    return _pictures[s] = loaded;
  }

  int global(int s, int o) => _starts.isEmpty ? 0 : _starts[s.clamp(0, _starts.length - 1)] + o;
  double progress(int s, int o) => total == 0 ? 0 : (global(s, o) / total).clamp(0, 1);

  (int, int) at(double progress) {
    final g = (total * progress).round().clamp(0, total > 0 ? total - 1 : 0);
    var s = 0;
    while (s + 1 < _starts.length && _starts[s + 1] <= g) {
      s++;
    }
    return (s, _starts.isEmpty ? 0 : g - _starts[s]);
  }

  int chapterAt(int s, int o) {
    var hit = 0;
    for (final (i, c) in chapters.indexed) {
      if (c.a < s || (c.a == s && c.b <= o)) hit = i;
    }
    return hit;
  }

  /// Where chapter [i] stops: a section and an offset.
  (int, int) endOf(int i) => i + 1 < chapters.length ? (chapters[i + 1].a, chapters[i + 1].b) : (sections - 1, lens.isEmpty ? 0 : lens.last);

  double partOf(int chapter, int s, int o) {
    if (chapters.isEmpty) return 0;
    final (es, eo) = endOf(chapter);
    final a = global(chapters[chapter].a, chapters[chapter].b), b = global(es, eo);
    return b <= a ? 0 : ((global(s, o) - a) / (b - a)).clamp(0, 1);
  }

  /// How a place is kept, and which chapter or page the library shows for it.
  Map<String, dynamic> placeAt(int s, int o) => {'s': s, 'o': o};
  int unitAt(int s, int o) => chapterAt(s, o);
  double readAt(int s, int o) => progress(s, o);
  (int, int) spotOf(Map<String, dynamic>? place) => (place?['s'] as int? ?? 0, place?['o'] as int? ?? 0);

  Future<void> close() async => _book?.close();
}

/// "Chapter 1. Loomings." becomes "Chapter 1 · Loomings".
String chapterName(String t, int n) {
  final m = RegExp(r'^\s*(chapter|letter|part|book)\s+(\d+|[ivxlc]+)\b\s*[.:·—–-]*\s*(.*)$', caseSensitive: false).firstMatch(t);
  if (m == null) return t;
  final no = int.tryParse(m[2]!) ?? romanNumber(m[2]!) ?? n + 1;
  final kind = m[1]!.toLowerCase();
  final rest = m[3]!.trim().replaceFirst(RegExp(r'(?<![.])\.$'), '');
  return '${kind[0].toUpperCase()}${kind.substring(1)} $no${rest.isEmpty ? '' : ' · $rest'}';
}
