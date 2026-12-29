import 'dart:math';

import '../data/models.dart';
import '../data/settings.dart';
import 'sentences.dart' show wordsOf;

/// How the reader wants words to be said, like "Hermione" as "her my oh nee": for one book, or for all of them.
class SayLike {
  const SayLike(this.settings);
  final Settings settings;
  static const _key = 'sayLike';

  static Map<String, String> _of(Object? raw) => {for (final e in (raw as Map? ?? const {}).entries) '${e.key}': '${e.value}'};
  Map<String, String> get everywhere => _of(settings.raw(_key));
  static Map<String, String> inBook(Item book) => _of(book.extra[_key]);

  /// What counts for [book]. Its own come first.
  Map<String, String> of(Item? book) => {...everywhere, if (book != null) ...inBook(book)};

  /// Keeps [how] for [word], or forgets it when that is null. Without a [book] it is for all of them.
  void set(String word, String? how, {Item? book}) {
    final all = book == null ? everywhere : inBook(book), name = plain(word);
    all.removeWhere((w, _) => _known(w) == _known(name));
    if (how != null) all[name] = how.trim();
    if (book == null) return settings.set(_key, all.isEmpty ? null : all);
    all.isEmpty ? book.extra.remove(_key) : book.extra[_key] = all;
  }

  /// How [word] is said in one of the lists above, whatever its capital letters are.
  static String? look(Map<String, String> ways, String word) => ways.entries.where((e) => _known(e.key) == _known(word)).firstOrNull?.value;

  /// A word without its signs and its 's, the way it is kept.
  static String plain(String word) => word.replaceAll(RegExp(r"^[^\p{L}\p{N}]+|(['’]s)?[^\p{L}\p{N}]*$", unicode: true), '');

  static RegExp _find(Iterable<String> words) =>
      RegExp('(?<![\\p{L}\\p{M}\\p{N}])(?:${(words.map((w) => RegExp.escape(w).replaceAll("'", "['’]").replaceAll(RegExp(r'\s+'), r'\s+')).toList()..sort((a, b) => b.length - a.length)).join('|')})(?![\\p{L}\\p{M}\\p{N}])', caseSensitive: false, unicode: true);

  /// [text] as it is given to the voice.
  static String apply(String text, Map<String, String> ways) => ways.isEmpty ? text : text.replaceAllMapped(_find(ways.keys), (m) => look(ways, m[0]!) ?? m[0]!);
  static String _known(String s) => s.replaceAll('’', "'").replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  /// The voice tells how long each word of what it was given is. This is the same for the words on the page.
  static List<double>? weigh(String text, Map<String, String> ways, List<double>? weights) {
    if (weights == null || ways.isEmpty) return weights;
    final said = StringBuffer(), swaps = <(int from, int end, int to)>[];
    var at = 0;
    for (final m in _find(ways.keys).allMatches(text)) {
      said.write(text.substring(at, m.start));
      final from = said.length;
      said.write(look(ways, m[0]!) ?? m[0]!);
      swaps.add((from, said.length, m.start));
      at = m.end;
    }
    if (swaps.isEmpty) return weights;
    said.write(text.substring(at));
    final whole = '$said', now = wordsOf(whole), page = wordsOf(text);
    if (now.length != weights.length) return null;
    // Counted from the end, every place after a swap lies as far from it as it does on the page.
    int back(int o) {
      var shift = text.length - whole.length;
      for (final (from, end, to) in swaps.reversed) {
        if (o >= end) return o + shift;
        if (o >= from) return to;
        shift = to - from;
      }
      return o;
    }

    final out = List.filled(page.length, 0.0);
    for (final (i, w) in now.indexed) {
      final o = back(w.$1), k = page.lastIndexWhere((p) => p.$1 <= o);
      out[max(0, k)] += weights[i];
    }
    return out.any((w) => w == 0) ? null : out;
  }
}
