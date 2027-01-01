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
F = 'lib/ui/flight.dart'
ed(F, "          final t = animation.value, home = from;\n          if (home == null)", "          final t = animation.value, home = from;\n          debugPrint('STEP flight $t');\n          if (home == null)")
if way == 'no-flight': ed(F, "  final from = _moves(context) ? Standing._find(item.id) : null;\n  return from == null ? MaterialPageRoute<V>", "  final _StandingState? from = null;\n  return from == null ? MaterialPageRoute<V>")
if way == 'no-lid': ed(F, "child: _Lid(item, home.width, open, radius)", "child: const SizedBox()")
if way == 'lid-flat': ed(F, "        ..setEntry(3, 2, .0009)\n", "")
if way == 'lid-no-clip': ed(F, "      child: ClipRRect(\n        borderRadius: BorderRadius.circular(radius),\n        child: Stack(fit: StackFit.expand", "      child: SizedBox(\n        child: Stack(fit: StackFit.expand")
if way == 'no-window': ed(F, "              child: ClipRRect(\n                clipper: _Window(rect, radius),", "              child: SizedBox(")
if way == 'no-landing': ed('lib/ui/landing.dart', "_new ? _Drop(child: widget.child) : widget.child", "widget.child")
if way == 'no-homecard': ed('lib/ui/library_screen.dart', "child: const HomeCard()", "child: const SizedBox()")
