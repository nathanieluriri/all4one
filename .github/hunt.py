import sys
way = sys.argv[1]
def ed(p, a, b):
    s = open(p).read()
    assert s.count(a) == 1, (p, a, s.count(a))
    open(p, 'w').write(s.replace(a, b))
S = 'lib/ui/splash.dart'
ed(S, "    c.clipRect(Offset.zero & s);\n    if (!_fade)", "    print('FILM ' + film.t.toStringAsFixed(3) + ' home ' + film.home.toStringAsFixed(3) + ' fade ' + _fade.toString() + ' size ' + s.toString());\n    c.clipRect(Offset.zero & s);\n    if (!_fade)")
if way == 'no-rise': ed(S, "    if (!_on) {\n      layer = null;\n      return super.paint", "    if (true) {\n      layer = null;\n      return super.paint")
if way == 'no-film-paint': ed(S, "return film.paint(c, s);", "return;")
if way == 'no-fade': ed(S, "    if (dusk && t < .1) _dusk(c, at, z);", "")
if way == 'no-word': ed(S, "if (letters > .02 && !flash) _word(", "if (false) _word(")
if way == 'no-sitter': ed(S, "if (_pop >= 0 && home < .55) _sitter(", "if (false) _sitter(")
if way == 'no-nook': ed('lib/ui/nook.dart', "  Widget build(BuildContext context) {", "  Widget build(BuildContext context) {\n    if (arrival.playing) return const SizedBox.shrink();")
if way == 'no-words': ed(S, "      word.paint(c, wide, s, _fx.p);", "")
