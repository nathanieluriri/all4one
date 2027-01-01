import sys
way = sys.argv[1]
def ed(p, a, b):
    s = open(p).read()
    assert s.count(a) == 1, (p, a, s.count(a))
    open(p, 'w').write(s.replace(a, b))
S = 'lib/ui/splash.dart'
ed(S, "    c.clipRect(Offset.zero & s);\n    if (!_fade)", "    print('FILM ' + film.t.toStringAsFixed(3) + ' home ' + film.home.toStringAsFixed(3) + ' fade ' + _fade.toString() + ' size ' + s.toString());\n    c.clipRect(Offset.zero & s);\n    if (!_fade)")
soap = ('lib/motion/soap/paint.dart', "          _shader = (await ui.FragmentProgram.fromAsset('shaders/soap.frag')).fragmentShader();", "          throw StateError('hunt');")
pixel = ('lib/motion/pixel/paint.dart', "fromAsset('shaders/pixel.frag')", "fromAsset('shaders/none.frag')")
if way in ('no-soap-shader', 'no-shaders'): ed(*soap)
if way in ('no-pixel-shader', 'no-shaders'): ed(*pixel)
if way == 'no-drop': ed('lib/ui/shell.dart', "child: Placed(Place.drop,", "child: true ? const SizedBox.shrink() : Placed(Place.drop,")
if way == 'no-pile': ed('lib/ui/widgets.dart', "if (pile != null)", "if (pile != null && all.isNotEmpty)")
if way == 'no-shell-strip': ed('lib/ui/work_strip.dart', "  Widget build(BuildContext context) {\n", "  Widget build(BuildContext context) {\n    if (arrival.home < 9) return const SizedBox.shrink();\n") if False else None
if way == 'no-library': ed(S, "_down ? null : super.paint(context, offset)", "null")
