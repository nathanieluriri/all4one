import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../data/roman.dart';
import 'sentences.dart' show wordsOf;

/// What the voice model is asked to say, and how long each word is.
class Said {
  const Said(this.sounds, this.weights);
  final String sounds;

  /// One number for every word that `wordsOf` finds in the text.
  final List<double> weights;
}

/// Turns written English into the sounds the voice model understands. Words come
/// from its word list, then from their endings, then from spelling rules.
class Lexicon {
  Lexicon(this._words, {this.british = false});
  factory Lexicon.read(String path, {bool british = false}) => Lexicon.parse(File(path).readAsStringSync(), british: british);
  factory Lexicon.parse(String text, {bool british = false}) {
    final words = <String, String>{};
    for (final l in const LineSplitter().convert(text)) {
      final cut = l.indexOf(' ');
      if (cut > 0) words.putIfAbsent(l.substring(0, cut), () => l.substring(cut + 1).replaceAll(' ', ''));
    }
    return Lexicon(words, british: british);
  }

  final Map<String, String> _words;
  final bool british;

  static const _marks = {
    ',': ',', ';': ';', ':': ':', '.': '.', '!': '!', '?': '?', '…': '…', '—': '—', '–': '—', '“': '“', '”': '”', '(': '(', ')': ')', '[': '(', ']': ')', '«': '“', '»': '”', '\n': ',', //
  };

  Said say(String text) {
    final spans = wordsOf(text), out = StringBuffer(), weights = <double>[];
    var at = 0;
    void between(int from, int to, {required bool first}) {
      if (!first) out.write('\u0000');
      final gap = _colon.hasMatch(text.substring(max(0, from - 1), min(text.length, to + 1))) ? '' : text.substring(from, to).replaceAll('--', '—').replaceAll(RegExp(r'\.\s?\.\s?\.'), '…');
      for (final (i, c) in gap.split('').indexed) {
        if (c == '"') {
          final open = i == gap.length - 1 ? to < text.length : (i == 0 ? first : gap[i - 1] == ' ' || gap[i - 1] == '—');
          out.write(open && !(gap.length == 1 && !first) ? '“' : '”');
        } else if (c == '.' && i == 0 && !first && to < text.length && _shortened(text, from)) {
          continue;
        } else if (gap == '–' && _range.hasMatch(text.substring(max(0, from - 1), min(text.length, to + 1)))) {
          out.write(' ');
        } else if (_marks[c] case final m?) {
          out.write(m);
        } else if (c == ' ') {
          out.write(' ');
        }
      }
    }

    final spoken = [for (final (i, w) in spans.indexed) _span(text, spans, i, w)];
    for (final (i, (a, b)) in spans.indexed) {
      final (after, before) = _signs(text, at, a);
      if (i > 0 && after.isNotEmpty) {
        out.write(' $after');
        weights.last += _weigh(after);
      }
      between(at, a, first: i == 0);
      var s = spoken[i];
      final plain = text.substring(a, b).toLowerCase();
      if (i + 1 < spans.length && const {'the', 'to', 'a'}.contains(plain) && text.substring(b, spans[i + 1].$1).trim().isEmpty) {
        final open = RegExp('^[ˈˌ]?[$_vowels]').hasMatch(spoken[i + 1]);
        s = switch (plain) { 'the' => open ? 'ði' : 'ðə', 'to' => open ? 'tʊ' : 'tə', _ => 'ɐ' };
      }
      if (before.isNotEmpty) s = '$before $s';
      out.write(s);
      weights.add(_weigh(s));
      at = b;
    }
    if (_signs(text, at, text.length) case (final after, final before) when spans.isNotEmpty && '$after$before'.isNotEmpty) {
      out.write(' ${'$after $before'.trim()}');
      weights.last += _weigh(after + before);
    }
    between(at, text.length, first: spans.isEmpty);
    final sounds = out
        .toString()
        .replaceAll(RegExp('\u0000(?=[^ ,;:.!?…—“”()])'), ' ')
        .replaceAll('\u0000', '')
        .replaceAll(RegExp(' +'), ' ')
        .replaceAllMapped(RegExp('([ptkbdɡszfvmn])\\1'), (m) => m[1]!)
        .replaceAll(RegExp(' (?=[,;:.!?…”)])'), '')
        .trim();
    return Said(sounds, weights);
  }

  static final _colon = RegExp(r'^\d:\d$'), _range = RegExp(r'^\d–\d$');

  /// The signs between two words that are read out: with the word before them, and with the one after.
  (String, String) _signs(String text, int from, int to) {
    final after = <String>[], before = <String>[], gap = text.substring(from, to);
    bool digit(int i) => i >= 0 && i < text.length && RegExp(r'\d').hasMatch(text[i]);
    bool blank(int i) => i < 0 || i >= text.length || RegExp(r'[\s(]').hasMatch(text[i]);
    final sum = text.contains('=');
    for (final (k, c) in gap.split('').indexed) {
      final i = from + k;
      switch (c) {
        case '°':
          after.add('degrees');
        case '+':
          before.add('plus');
        case '=':
          before.add('equals');
        case '&':
          before.add('and');
        case '×':
          before.add('times');
        case '÷':
          before.addAll(['divided', 'by']);
        case '@':
          before.add('at');
        case '§':
          before.add('section');
        case '#' when digit(i + 1):
          before.add('number');
        case '−' || '-' when digit(i + 1) && blank(i - 1) || blank(i + 1) && sum && blank(i - 1):
          before.add('minus');
        case '–' when digit(i - 1) && digit(i + 1):
          before.add(_to);
      }
    }
    return (_join(after), _join(before));
  }

  static bool _shortened(String text, int stop) {
    final w = RegExp(r'[A-Za-z]+$').firstMatch(text.substring(0, stop))?[0] ?? '';
    return const {'mr', 'mrs', 'ms', 'dr', 'st', 'messrs', 'prof', 'capt', 'col', 'gen', 'rev', 'jr', 'sr', 'vol', 'no'}.contains(w.toLowerCase()) || w.length == 1 && w != 'I' && w == w.toUpperCase();
  }

  static double _weigh(String s) {
    var w = .5;
    for (final c in s.split('')) {
      w += switch (c) { 'ˈ' || 'ˌ' => .25, ' ' => .3, 'ː' => .6, 'A' || 'I' || 'O' || 'W' || 'Y' || 'Q' => 1.6, 'ə' || 'ᵊ' || 'ɪ' || 'ᵻ' => .8, _ => 1 };
    }
    return w;
  }

  String _span(String text, List<(int, int)> spans, int i, (int, int) at) {
    final raw = text.substring(at.$1, at.$2);
    final before = at.$1 > 0 ? text[at.$1 - 1] : ' ', after = at.$2 < text.length ? text[at.$2] : ' ';
    final last = i == 0 ? '' : text.substring(spans[i - 1].$1, spans[i - 1].$2).toLowerCase();
    if (RegExp(r'\d').hasMatch(raw)) {
      final next = i + 1 < spans.length ? text.substring(spans[i + 1].$1, spans[i + 1].$2).toLowerCase() : '', joined = i > 0 && at.$1 - spans[i - 1].$2 == 1 && RegExp(r'^\d+$').hasMatch(last);
      // 7:05, 10:00 and 10:00 a.m.
      if (joined && before == ':' && RegExp(r'^[0-5]\d$').hasMatch(raw) && int.parse(last) < 25) {
        if (raw == '00') return const {'am', 'pm', 'a.m', 'p.m'}.contains(next) ? '' : _join(["o'clock"]);
        return _join([if (raw[0] == '0') 'oh', ..._cardinal(int.parse(raw))]);
      }
      if (joined && before == '/' && after != '/') {
        if (_parts['$last/$raw'] case final part?) return _join([part]);
      }
      return _join(_number(raw, _scales.contains(next) ? ' ' : before, after));
    }
    if (_scales.contains(raw.toLowerCase()) && i > 0 && spans[i - 1].$1 > 0) {
      if (_money[text[spans[i - 1].$1 - 1]] case final m? when RegExp(r'^\d').hasMatch(last)) return _join([raw, _many(m)]);
    }
    if (before == '°' && const {'C', 'F'}.contains(raw)) return _join([raw == 'C' ? 'celsius' : 'fahrenheit']);
    if (_odd[raw] case final odd?) return _join(odd.split(' '));
    if (RegExp('^\\p{L}+[²³]\$', unicode: true).hasMatch(raw)) return _join([raw.substring(0, raw.length - 1), raw.endsWith('²') ? 'squared' : 'cubed']);
    if (raw.length <= 6 && RegExp(r'^[IVXLC]+$').hasMatch(raw) && (raw != 'I' || _titled.contains(last)) && (raw.length > 1 || _titled.contains(last))) {
      final n = romanNumber(raw.toLowerCase());
      if (n != null) return _join(_cardinal(n));
    }
    if (raw.toLowerCase() == 'st' && after == '.') {
      final next = i + 1 < spans.length ? text[spans[i + 1].$1] : '';
      return word(next != next.toLowerCase() ? 'saint' : 'street');
    }
    if (raw.toLowerCase() == 'read' && RegExp(r"^(had|has|have|was|were|been|be|is|are|'ve|i've|he'd|she'd|i'd)$").hasMatch(last)) return 'ɹˈɛd';
    if (raw == 'live' && !const {'a', 'the'}.contains(last)) return 'lˈɪv';
    if (raw == 'I') return 'I';
    if (raw.length > 1 && raw.length < 5 && raw == raw.toUpperCase() && RegExp(r'^\p{L}+$', unicode: true).hasMatch(raw) && !known(raw.toLowerCase()) && !RegExp('[AEIOUY]').hasMatch(raw)) {
      return [for (final c in raw.split('')) word(c.toLowerCase())].join(' ');
    }
    return _join(raw.split(RegExp('[-.]')));
  }

  static const _scales = {'hundred', 'thousand', 'million', 'billion', 'trillion'};
  static const _parts = {'1/2': 'half', '1/3': 'third', '1/4': 'quarter', '2/3': 'thirds', '3/4': 'quarters'};
  static const _odd = {'½': 'one half', '¼': 'one quarter', '¾': 'three quarters', '⅓': 'one third', '⅔': 'two thirds'};
  static const _money = {r'$': 'dollar', '£': 'pound', '€': 'euro', '₦': 'naira', '¥': 'yen', '₹': 'rupee'};
  static String _many(String money) => const {'naira', 'yen'}.contains(money) ? money : '${money}s';

  static const _titled = {'chapter', 'book', 'part', 'volume', 'letter', 'act', 'scene', 'canto', 'section', 'king', 'henry', 'louis', 'george', 'edward', 'charles', 'james', 'richard', 'william'};

  /// As in "from three to five", already a sound.
  static const _to = 'tə';
  String _join(List<String> parts) => [for (final p in parts) if (p.isNotEmpty) p == _to ? p : word(p)].join(' ');

  // Numbers

  static const _ones = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen'];
  static const _tens = ['', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty', 'ninety'];
  static const _nth = {'one': 'first', 'two': 'second', 'three': 'third', 'five': 'fifth', 'eight': 'eighth', 'nine': 'ninth', 'twelve': 'twelfth'};

  static List<String> _cardinal(int n) {
    if (n < 0) return ['minus', ..._cardinal(-n)];
    if (n < 20) return [_ones[n]];
    if (n < 100) return [_tens[n ~/ 10], if (n % 10 > 0) _ones[n % 10]];
    if (n < 1000) return [_ones[n ~/ 100], 'hundred', if (n % 100 > 0) ...['and', ..._cardinal(n % 100)]];
    for (final (size, name) in const [(1000000000, 'billion'), (1000000, 'million'), (1000, 'thousand')]) {
      if (n >= size) return [..._cardinal(n ~/ size), name, if (n % size > 0) ...[if (n % size < 100) 'and', ..._cardinal(n % size)]];
    }
    return [for (final c in '$n'.split('')) _ones[int.parse(c)]];
  }

  static List<String> _year(int n) {
    final a = n ~/ 100, b = n % 100;
    if (n >= 2000 && n < 2010 || b == 0 && a % 10 == 0) return _cardinal(n);
    if (b == 0) return [..._cardinal(a), 'hundred'];
    return [..._cardinal(a), if (b < 10) 'oh', ..._cardinal(b)];
  }

  List<String> _number(String raw, String before, String after) {
    final m = RegExp(r'^(\d[\d,]*)(?:\.(\d+))?(.*)$').firstMatch(raw);
    if (m == null) {
      return [for (final x in RegExp(r'\d+|[^\d]+').allMatches(raw)) ...(RegExp(r'^\d').hasMatch(x[0]!) ? _cardinal(int.tryParse(x[0]!) ?? 0) : [x[0]!.toLowerCase()])];
    }
    final digits = m[1]!.replaceAll(',', ''), tail = m[3]!.toLowerCase();
    final n = int.tryParse(digits);
    if (n == null || digits.length > 12) return [for (final c in digits.split('')) _ones[int.parse(c)]];
    final money = _money[before];
    List<String> out;
    if (m[2] != null) {
      out = money != null && m[2]!.length == 2
          ? [..._cardinal(n), _many(money), 'and', ..._cardinal(int.parse(m[2]!)), money == 'pound' ? 'pence' : 'cents']
          : [..._cardinal(n), 'point', for (final c in m[2]!.split('')) _ones[int.parse(c)], if (money != null) _many(money)];
    } else if (tail.startsWith(RegExp('(st|nd|rd|th)')) && tail.length == 2) {
      out = _cardinal(n);
      final end = out.last;
      out.last = _nth[end] ?? (end.endsWith('y') ? '${end.substring(0, end.length - 1)}ieth' : '${end}th');
      return out;
    } else if (money != null) {
      out = [..._cardinal(n), n == 1 ? money : _many(money)];
    } else if (digits.length == 4 && !m[1]!.contains(',') && n >= 1100 && n < 2100) {
      out = _year(n);
      if (tail == 's') out.last = out.last.endsWith('y') ? '${out.last.substring(0, out.last.length - 1)}ies' : '${out.last}s';
      if (tail == 's') return out;
    } else {
      out = _cardinal(n);
    }
    if (after == '%') out.add('percent');
    if (RegExp(r'^-\d+$').hasMatch(tail)) {
      // Pages 3-5, but a phone number is only told.
      return [...out, if (digits.length < 4 && tail.length < 5) _to, ..._cardinal(int.parse(tail.substring(1)))];
    }
    for (final x in RegExp(r'\d+|[^-.,\d]+').allMatches(tail)) {
      out.addAll(RegExp(r'^\d').hasMatch(x[0]!) ? (x[0]!.length < 10 ? _cardinal(int.parse(x[0]!)) : [for (final c in x[0]!.split('')) _ones[int.parse(c)]]) : [x[0]!]);
    }
    return out;
  }

  // Words

  static const _vowels = 'AIOQWYaiuæɑɐɒɔəɚɛɜɪʊʌᵊᵻ';
  bool known(String w) => _words.containsKey(w);

  String word(String raw) {
    final w = _plain(raw.toLowerCase());
    if (w.isEmpty) return '';
    if (w == 'a' && raw.length == 1) return british ? 'ˈA' : 'ˈA';
    return _words[w] ?? _ending(w) ?? _halves(w) ?? spell(w);
  }

  static const _plainOf = {
    'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', 'æ': 'ae', 'ç': 'ch', 'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', //
    'ñ': 'ny', 'ò': 'o', 'ó': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', 'ø': 'o', 'œ': 'e', 'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ý': 'y', 'ß': 'ss', '’': "'", '‘': "'", //
  };
  static String _plain(String w) => [for (final c in w.split('')) _plainOf[c] ?? c].join().replaceAll(RegExp("[^a-z']"), '').replaceAll(RegExp(r"^'+(?=[a-z]{3})|'+$"), '');

  String? _base(String w) => _words[w] ?? _ending(w, deep: false);

  String? _ending(String w, {bool deep = true}) {
    String cut(int n) => w.substring(0, w.length - n);
    String? find(String x) => deep ? _base(x) : _words[x];
    final many = british ? 'ɪ' : 'ᵻ';
    if (w.length > 2 && w.endsWith('s') && !w.endsWith('ss')) {
      final stem = (w.endsWith("'s") ? find(cut(2)) ?? (deep ? _halves(cut(2)) ?? spell(cut(2)) : null) : find(cut(1))) ??
          (w.length > 4 && w.endsWith('ies') ? find('${cut(3)}y') : null) ??
          (w.length > 4 && w.endsWith('es') ? find(cut(2)) : null);
      if (stem != null) {
        final c = stem[stem.length - 1];
        return stem + ('ptkfθ'.contains(c) ? 's' : 'szʃʒʧʤ'.contains(c) ? '${many}z' : 'z');
      }
    }
    if (w.length > 3 && w.endsWith('d')) {
      final stem = (w.endsWith('dd') ? null : find(cut(1))) ??
          (w.endsWith('ied') ? find('${cut(3)}y') : null) ??
          (w.length > 4 && w.endsWith('ed') && !w.endsWith('eed') ? find(cut(2)) ?? (w[w.length - 3] == w[w.length - 4] ? find(cut(3)) : null) : null);
      if (stem != null && w.endsWith('ed')) return _past(stem, many);
    }
    if (w.length > 4 && w.endsWith('ing')) {
      final stem = find(cut(3)) ?? find('${cut(3)}e') ?? (w.length > 5 && w[w.length - 4] == w[w.length - 5] ? find(cut(4)) : null);
      if (stem != null) return '${_soft(stem)}ɪŋ';
    }
    if (w.length > 4 && w.endsWith("in'")) return _ending('${cut(1)}g', deep: deep);
    for (final (end, sound, extra) in const [
      ('ly', 'li', ['', 'le']), ('ness', 'nəs', ['', 'y']), ('less', 'ləs', ['']), ('ful', 'fᵊl', ['']), ('ment', 'mənt', ['']), ('er', 'əɹ', ['', 'e', 'y']), //
      ('est', 'əst', ['', 'e', 'y']), ('ish', 'ɪʃ', ['', 'e']), ('like', 'lˌIk', ['']), ('ship', 'ʃˌɪp', ['']), ('hood', 'hˌʊd', ['']), ('able', 'əbᵊl', ['', 'e']), ('y', 'i', ['', 'e']), //
    ]) {
      if (!w.endsWith(end) || w.length < end.length + 3) continue;
      final head = cut(end.length);
      for (final x in extra) {
        final stem = find(x == 'y' ? (head.endsWith('i') ? '${head.substring(0, head.length - 1)}y' : '?') : head + x);
        if (stem == null) continue;
        final joined = end == 'ly' && stem.endsWith('l') ? stem.substring(0, stem.length - 1) : stem;
        final s = british && end == 'er' ? 'ə' : sound;
        return (end == 'er' || end == 'est' || end == 'y' || end == 'able' || end == 'ish' ? _soft(joined) : joined) + s;
      }
      if (head.length > 3 && head[head.length - 1] == head[head.length - 2] && 'aeiy'.contains(end[0])) {
        final stem = find(head.substring(0, head.length - 1));
        if (stem != null) return '${_soft(stem)}${british && end == 'er' ? 'ə' : sound}';
      }
    }
    if (!deep) return null;
    for (final (head, sound) in const [
      ('un', 'ˌʌn'), ('over', 'ˌOvəɹ'), ('under', 'ˌʌndəɹ'), ('out', 'ˌWt'), ('inter', 'ˌɪntəɹ'), ('non', 'nˌɑn'), ('dis', 'dɪs'), ('mis', 'mɪs'), ('re', 'ɹi'), ('fore', 'fɔɹ'), ('in', 'ɪn'), ('up', 'ʌp'), //
    ]) {
      if (!w.startsWith(head) || w.length < head.length + 4) continue;
      final rest = _base(w.substring(head.length));
      if (rest != null) return (british ? _british(sound) : sound) + rest;
    }
    return null;
  }

  static String _past(String stem, String many) {
    final c = stem[stem.length - 1];
    if ('pkfθʃsʧ'.contains(c)) return '${stem}t';
    if (c == 'd') return '$stem${many}d';
    if (c != 't') return '${stem}d';
    return '${_soft(stem)}${many}d';
  }

  /// American English says "waiting" with a quick d.
  static final _quick = RegExp('[AIOWYiuæɑəɛɪɹʊʌ]t\$');
  static String _soft(String s) => _quick.hasMatch(s) ? '${s.substring(0, s.length - 1)}ɾ' : s;

  /// Two known words written as one, like "whaleboat".
  String? _halves(String w) {
    if (w.length < 6 || w.contains("'")) return null;
    for (var i = w.length - 3; i >= 3; i--) {
      final a = _words[w.substring(0, i)], b = _base(w.substring(i));
      if (a != null && b != null) return a + b.replaceFirst('ˈ', 'ˌ');
    }
    return null;
  }

  static String _british(String s) => s
      .replaceAll('O', 'Q')
      .replaceAll('ɾ', 't')
      .replaceAllMapped(RegExp('([ɑɔɜə])ɹ(?![$_vowels])'), (m) => m[1] == 'ə' ? 'ə' : '${m[1]}ː')
      .replaceAll(RegExp('ɑ(?!ː)'), 'ɒ');

  /// Spelling rules for names and invented words.
  String spell(String raw) {
    final w = raw.replaceAll("'", '');
    if (w.isEmpty) return '';
    final out = <String>[];
    var i = 0;
    while (i < w.length) {
      var hit = false;
      for (final (r, sound) in _rules[w[i]] ?? const <(RegExp, String)>[]) {
        final m = r.matchAsPrefix(w, i);
        if (m == null || m.end == i) continue;
        out.add(sound);
        i = m.end;
        hit = true;
        break;
      }
      if (!hit) i++;
    }
    final parts = [for (final s in out) if (s.isNotEmpty) s];
    final beats = [for (final (n, s) in parts.indexed) if (RegExp('[$_vowels]').hasMatch(s)) n];
    if (beats.isNotEmpty) {
      final late = RegExp('(tion|sion|ic|ical|ity|ian)s?\$').hasMatch(w);
      final n = beats[beats.length < 3 ? 0 : beats.length - (late ? 2 : 3)];
      parts[n] = parts[n].replaceFirstMapped(RegExp('[$_vowels]'), (m) => 'ˈ${m[0]}');
    }
    final s = parts.join();
    return british ? _british(s) : s;
  }

  static final _rules = () {
    const table = {
      'a': [('are\$', 'ɛɹ'), ('air', 'ɛɹ'), ('a[iy]', 'A'), ('augh', 'ɔ'), ('a[uw]', 'ɔ'), ('all', 'ɔl'), ('al(?=k)', 'ɔ'), ('able\$', 'əbᵊl'), ('(?<=.[^aeiou])age\$', 'ɪʤ'), ('ar(?![aeiouyr])', 'ɑɹ'), ('ae', 'i'), ('aa', 'ɑ'), ('ah(?![aeiou])', 'ɑ'), ('(?<=.)a\$', 'ə'), ('a(?=h[aeiou])', 'A'), ('a(?=[^aeiouywxr](?:e\$|e[sd]\$|i[aou]|ing))', 'A'), ('a', 'æ')],
      'b': [('bb?', 'b')],
      'c': [('ch(?=[rl])', 'k'), ('ch', 'ʧ'), ('ck', 'k'), ('cc(?=[eiy])', 'ks'), ('ci(?=[aou])', 'ʃ'), ('c(?=[eiy])', 's'), ('cc?', 'k')],
      'd': [('dge?', 'ʤ'), ('dd?', 'd')],
      'e': [('eigh', 'A'), ('eer', 'ɪɹ'), ('ear(?=[^aeiou])', 'ɜɹ'), ('ear', 'ɪɹ'), ('e[ea]', 'i'), ('(?<=.)ey\$', 'i'), ('e[iy]', 'A'), ('(?<=[bcfghkmpv])e[uw]', 'ju'), ('e[uw]', 'u'), ('er(?![aeiou])', 'əɹ'), ('(?<=[aeiouy].*)e\$', ''), ('(?<=[aeiouy].*[tdr])ed\$', 'ᵻd'), ('(?<=[aeiouy].*)ed\$', 'd'), ('(?<=[szxh])es\$', 'ᵻz'), ('(?<=[aeiouy].*)es\$', 'z'), ('e\$', 'i'), ('e(?=qu)', 'i'), ('e(?=[^aeiouywxr]e\$)', 'i'), ('(?<=^[^aeiou]?)e(?=o)', 'i'), ('e(?=[lnm]\$)', 'ə'), ('e', 'ɛ')],
      'f': [('ff?', 'f')],
      'g': [('(?<=^)gn', 'n'), ('gn\$', 'n'), ('(?<=^)gh', 'ɡ'), ('gh', ''), ('gg', 'ɡ'), ('gue\$', 'ɡ'), ('gu(?=[ei])', 'ɡ'), ('g(?=[iy]|e(?![rt]))', 'ʤ'), ('g', 'ɡ')],
      'h': [('h(?=[aeiouy])', 'h'), ('h', '')],
      'i': [('igh', 'I'), ('ign\$', 'In'), ('ie\$', 'i'), ('i(?=nd\$|ld\$)', 'I'), ('ie(?=[^aeiourt])', 'i'), ('ir(?![aeiou])', 'ɜɹ'), ('i(?=[^aeiouywxr](?:e\$|es\$|ed\$))', 'I'), ('i(?=[aou])', 'i'), ('i\$', 'i'), ('i', 'ɪ')],
      'j': [('j', 'ʤ')],
      'k': [('(?<=^)kn', 'n'), ('kh', 'k'), ('kk?', 'k')],
      'l': [('(?<=[^aeiouylr])le\$', 'ᵊl'), ('ll?', 'l')],
      'm': [('mb\$', 'm'), ('mm?', 'm')],
      'n': [('ng(?![aeiou])', 'ŋ'), ('n(?=[kqx])', 'ŋ'), ('nn?', 'n')],
      'o': [('ook', 'ʊk'), ('oor', 'ɔɹ'), ('oo', 'u'), ('oar', 'ɔɹ'), ('oa', 'O'), ('o[iy]', 'Y'), ('ough', 'O'), ('ould', 'ʊd'), ('ous\$', 'əs'), ('our', 'ɔɹ'), ('ou', 'W'), ('ow\$', 'O'), ('ow', 'W'), ('oe\$', 'O'), ('(?<=.[^aeiou])or\$', 'əɹ'), ('or', 'ɔɹ'), ('oh', 'O'), ('o\$', 'O'), ('(?<=.[^aeiou])on\$', 'ən'), ('o(?=[^aeiouywx][aeiouy])', 'O'), ('o', 'ɑ')],
      'p': [('ph', 'f'), ('(?<=^)p(?=[sn])', ''), ('pp?', 'p')],
      'q': [('que\$', 'k'), ('qu', 'kw'), ('q', 'k')],
      'r': [('rr?h?', 'ɹ')],
      's': [('(?<=[aeiou])sion', 'ʒən'), ('ssion|sion', 'ʃən'), ('sch', 'sk'), ('sh', 'ʃ'), ('sc(?=[eiy])', 's'), ('ss', 's'), ('(?<=[aeioubdglmnrvwy])s\$', 'z'), ('(?<=[aeiou])s(?=[aeiou])', 'z'), ('s(?=m\$)', 'z'), ('s', 's')],
      't': [('tion', 'ʃən'), ('ture\$', 'ʧəɹ'), ('ti(?=[ao])', 'ʃ'), ('tch', 'ʧ'), ('th', 'θ'), ('tt?', 't')],
      'u': [('ue\$', 'u'), ('ui', 'u'), ('ur(?![aeiou])', 'ɜɹ'), ('(?<=^)u(?=[^aeiou][aeiou])', 'ju'), ('u(?=[^aeiouywx][aeiou])', 'u'), ('u\$', 'u'), ('u', 'ʌ')],
      'v': [('vv?', 'v')],
      'w': [('wh(?=o)', 'h'), ('wh', 'w'), ('wr', 'ɹ'), ('w(?=[aeiouy])', 'w'), ('w', '')],
      'x': [('(?<=^)x', 'z'), ('x', 'ks')],
      'y': [('(?<=^)y', 'j'), ('(?<=[aeiouy].*)y\$', 'i'), ('y\$', 'I'), ('y(?=[aeiou])', 'j'), ('y(?=[^aeiou]e\$)', 'I'), ('y', 'ɪ')],
      'z': [('zz?', 'z')],
    };
    return {for (final e in table.entries) e.key: [for (final (r, s) in e.value) (RegExp(r), s)]};
  }();
}
