import sys
way = sys.argv[1]
def ed(p, a, b):
    s = open(p).read()
    assert s.count(a) == 1, (p, a, s.count(a))
    open(p, 'w').write(s.replace(a, b))
T = 'integration_test/app_test.dart'
ed(T, "    await shot('01-empty');", "    debugPrint('STEP empty seen');\n    await shot('01-empty');")
ed(T, "    await shot('02-library');", "    debugPrint('STEP imported');\n    await wait(3000);\n    debugPrint('STEP library seen');\n    await shot('02-library');")
ed(T, "      final before = jsonEncode(i.place);", "      final before = jsonEncode(i.place);\n      debugPrint('STEP opens ${i.fmt}');")
ed(T, "      await wait(1500);\n      if (i.kind == Kind.ebook)", "      await wait(1500);\n      debugPrint('STEP is open');\n      if (i.kind == Kind.ebook)")
P = 'lib/motion/pixel/paint.dart'
R = 'lib/motion/pixel/round.dart'
if way == 'no-tavern': ed('lib/ui/work_strip.dart', "[if (widget.roomy) const _Many(), _strip(context)]", "[_strip(context)]")
if way == 'tavern-empty': ed(P, "(c) => empty ? null : draw(Soft(c))", "(c) => null")
if way == 'tavern-once': ed(P, "if (old != null && old.key == all) return old.image;", "if (old != null) return old.image;")
if way == 'no-shine': ed(P, "void Function(Soft s)? more}) {\n", "void Function(Soft s)? more}) {\n    if (ambient != 1) return;\n")
if way == 'no-rim': ed(P, "{ui.Image? hidden, Rect? box}) {\n", "{ui.Image? hidden, Rect? box}) {\n    if (dx < 9999) return;\n")
if way == 'no-clear': ed(R, "Paint()..blendMode = BlendMode.clear", "Paint()..color = const Color(0x00000000)")
if way == 'no-plus': ed(P, "    if (add) p.blendMode = BlendMode.plus;\n", "")
if way == 'no-gradients': ed(P, "Paint _paint(Object what) => switch (what) { final Shader s => Paint()..shader = s,", "Paint _paint(Object what) => switch (what) { final Shader _ => Paint()..color = const Color(0x44888888),")
