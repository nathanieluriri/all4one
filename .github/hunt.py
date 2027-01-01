import sys
way = sys.argv[1]
def ed(p, a, b):
    s = open(p).read()
    assert s.count(a) == 1, (p, a, s.count(a))
    open(p, 'w').write(s.replace(a, b))
S = 'lib/ui/splash.dart'
ed(S, "    c.clipRect(Offset.zero & s);\n    if (!_fade)", "    print('FILM ' + film.t.toStringAsFixed(3) + ' home ' + film.home.toStringAsFixed(3) + ' fade ' + _fade.toString() + ' size ' + s.toString());\n    c.clipRect(Offset.zero & s);\n    if (!_fade)")
R = 'lib/ui/nook_room.dart'
if way == 'no-room': ed(R, "        Positioned.fill(child: CustomPaint(painter: _Room(c, _lit, hour >= 6 && hour < 19))),", "")
if way == 'no-clip': ed(R, "      ..clipPath(room)\n", "")
if way == 'no-edge': ed(R, "            ..strokeWidth = 9);", "            ..strokeWidth = 9\n            ..color = const Color(0x00000000));")
if way == 'no-buddy': ed(R, "child: HomeBuddy(60 * k, hops: 2)", "child: const SizedBox.shrink()")
if way == 'no-bubble': ed(R, "child: _Bubble(t('home.hello'), k)", "child: const SizedBox.shrink()")
if way == 'no-fab': ed('lib/ui/library_screen.dart', "if (!isWide(context) && _picked.isEmpty && Motion.of(context).at(Place.add) != null)", "if (_picked.length > 999)")
if way == 'no-empty': ed('lib/ui/library_screen.dart', "const Expanded(child: Rise(far: 120, child: _EmptyLibrary()))", "const Expanded(child: SizedBox.shrink())")
