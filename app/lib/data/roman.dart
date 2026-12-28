int? romanNumber(String t) {
  final s = t.toLowerCase();
  if (!RegExp(r'^[ivxlc]+$').hasMatch(s)) return null;
  const v = {'i': 1, 'v': 5, 'x': 10, 'l': 50, 'c': 100};
  var out = 0;
  for (var i = 0; i < s.length; i++) {
    final a = v[s[i]]!, b = i + 1 < s.length ? v[s[i + 1]]! : 0;
    out += a < b ? -a : a;
  }
  return out > 0 ? out : null;
}
