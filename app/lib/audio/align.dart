import 'dart:math';

/// Lines up the words that were heard with the words of the book. Returns pairs
/// of positions in the two lists, both rising.
List<(int, int)> align(List<String> heard, List<String> text) {
  final out = <(int, int)>[];
  _between(heard, text, 0, heard.length, 0, text.length, 4, out);
  return out;
}

void _between(List<String> a, List<String> b, int a0, int a1, int b0, int b1, int gram, List<(int, int)> out) {
  if (a1 <= a0 || b1 <= b0) return;
  if ((a1 - a0) * (b1 - b0) <= 60000) {
    _exact(a, b, a0, a1, b0, b1, out);
    return;
  }
  final pairs = gram > 0 ? _rare(a, b, a0, a1, b0, b1, gram) : const <(int, int)>[];
  if (pairs.isEmpty) {
    if (gram > 1) _between(a, b, a0, a1, b0, b1, gram - 1, out);
    return;
  }
  var i = a0, j = b0;
  for (final (x, y) in pairs) {
    _between(a, b, i, x, j, y, gram, out);
    out.add((x, y));
    i = x + 1;
    j = y + 1;
  }
  _between(a, b, i, a1, j, b1, gram, out);
}

/// Runs of [n] words that appear once on each side, kept in rising order.
List<(int, int)> _rare(List<String> a, List<String> b, int a0, int a1, int b0, int b1, int n) {
  Map<String, int> once(List<String> s, int from, int to) {
    final at = <String, int>{};
    for (var i = from; i + n <= to; i++) {
      final k = s.getRange(i, i + n).join(' ');
      at[k] = at.containsKey(k) ? -1 : i;
    }
    return at;
  }

  final left = once(a, a0, a1), right = once(b, b0, b1);
  final hits = [
    for (final e in left.entries)
      if (e.value >= 0 && (right[e.key] ?? -1) >= 0) (e.value, right[e.key]!),
  ]..sort((x, y) => x.$1.compareTo(y.$1));
  if (hits.isEmpty) return hits;
  final tails = <int>[], back = List.filled(hits.length, -1);
  for (var i = 0; i < hits.length; i++) {
    var lo = 0, hi = tails.length;
    while (lo < hi) {
      final m = (lo + hi) ~/ 2;
      hits[tails[m]].$2 < hits[i].$2 ? lo = m + 1 : hi = m;
    }
    if (lo > 0) back[i] = tails[lo - 1];
    lo == tails.length ? tails.add(i) : tails[lo] = i;
  }
  final chain = <(int, int)>[];
  for (var i = tails.last; i >= 0; i = back[i]) {
    chain.add(hits[i]);
  }
  return chain.reversed.toList();
}

bool _close(String x, String y) {
  if (x == y) return true;
  if (x.length < 5 || y.length < 5 || (x.length - y.length).abs() > 2) return false;
  var i = 0;
  while (i < min(x.length, y.length) && x[i] == y[i]) {
    i++;
  }
  return i >= max(x.length, y.length) * .7;
}

void _exact(List<String> a, List<String> b, int a0, int a1, int b0, int b1, List<(int, int)> out) {
  final n = a1 - a0, m = b1 - b0, w = m + 1;
  final best = List.filled((n + 1) * w, 0);
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      best[i * w + j] = _close(a[a0 + i], b[b0 + j]) ? best[(i + 1) * w + j + 1] + 1 : max(best[(i + 1) * w + j], best[i * w + j + 1]);
    }
  }
  for (var i = 0, j = 0; i < n && j < m;) {
    if (_close(a[a0 + i], b[b0 + j]) && best[i * w + j] == best[(i + 1) * w + j + 1] + 1) {
      out.add((a0 + i++, b0 + j++));
    } else if (best[(i + 1) * w + j] >= best[i * w + j + 1]) {
      i++;
    } else {
      j++;
    }
  }
}

const _units = ['zero', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen'];

/// The form in which words are compared.
String plainWord(String w) {
  final s = w.toLowerCase().replaceAll('’', "'").replaceAll(RegExp(r"[^\p{L}\p{N}']", unicode: true), '').replaceAll(RegExp(r"^'+|'+$"), '');
  final n = int.tryParse(s);
  return n != null && n < 20 ? _units[n] : s;
}
