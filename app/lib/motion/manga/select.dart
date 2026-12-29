import 'dart:math';

import '../kit.dart';
import '../routes.dart';
import 'beside.dart';

final Control mangaSelect = Control(
  Style.manga,
  'select',
  words: ['shupa', 'patapata', 'pachin'],
  leave: .26,
  skins: [Skin<MenuData>(MangaSelect.new)],
  film: Film(
    (_) => 0,
    acts: [...tap(.05, y: .11, hold: .05), ...tap(1.6, y: .7, hold: .05)],
    shots: const [0, .12, .15, .19, .24, .3, .4, .6, 1.4, 1.68, 1.78, 1.84, 1.95, 2.15],
    size: const Size(320, 350),
    show: (context, toy) => Padding(
      padding: const EdgeInsets.only(bottom: 150),
      child: Opener('Sort by', (context, from) => Navigator.of(context, rootNavigator: true).push(SkinMenuRoute(context: context, skin: mangaSelect, from: from, role: toy.role, items: [MenuItem('Last opened', A4Icons.clock, () {}), MenuItem('Title', A4Icons.type, () {}), MenuItem('Delete', A4Icons.trash2, () {}, danger: true)]))),
    ),
  ),
);

/// A cut along the edge of what was pressed opens the menu, and its lines flap down one after the other. The one that is
/// picked flashes, and the menu claps shut with a ring of smoke.
class MangaSelect extends StatefulWidget {
  const MangaSelect(this.data, {super.key});
  final MenuData data;
  @override
  State<MangaSelect> createState() => _MangaSelectState();
}

class _MangaSelectState extends State<MangaSelect> with FxControl {
  final _card = GlobalKey();
  final _high = Spring(1, 420, 18);
  late final _lines = [for (final _ in d.items) Spring(0, 380, 17)];
  late final _keys = [for (final _ in d.items) GlobalKey()];
  late final _wait = [for (final _ in d.items) 0.0];
  MenuItem? _picked;
  bool _begun = false, _shut = false, _seen = true, _clapped = false;
  double _t = 0;

  MenuData get d => widget.data;
  @override
  FxRole get role => _picked?.danger ?? false ? FxRole.danger : d.role;

  @override
  void initState() {
    super.initState();
    d.leaving.addListener(_leave);
    if (!lively) return;
    _seen = false;
    wake();
  }

  @override
  void dispose() {
    d.leaving.removeListener(_leave);
    super.dispose();
  }

  Rect? get _rect {
    final b = _card.currentContext?.findRenderObject(), all = context.findRenderObject();
    return b is RenderBox && b.hasSize && all != null ? b.localToGlobal(Offset.zero, ancestor: all) & b.size : null;
  }

  bool _above(Rect r) => r.bottom <= d.from.top + 1;

  @override
  bool move(double dt) {
    if (!lively) {
      _seen = !_shut;
      _wait.fillRange(0, _wait.length, 0);
      for (final s in _lines) {
        s.step(dt);
      }
      _high.step(dt);
      return false;
    }
    _t += dt;
    if (!_begun) {
      final r = _rect;
      if (r == null) return true;
      _begun = true;
      _t = 0;
      _cut(r);
    }
    if (!_seen && !_shut && _t >= .03) _flap();
    for (final (i, s) in _lines.indexed) {
      if (_wait[i] > 0 && (_wait[i] -= dt) <= 0) _fall(i);
      if (_wait[i] <= 0) s.step(dt);
    }
    if (_shut) {
      final from = _picked == null ? .0 : .09;
      if (_t >= from && !_clapped) _clap();
      _high.x = 1 - inn(clamp01((_t - from) / .08));
      if (_t > from + .08) _seen = false;
      return _seen;
    }
    _high.step(dt);
    return !_seen || !_high.rests || _wait.any((w) => w > 0) || _lines.any((s) => !s.rests);
  }

  void _cut(Rect r) {
    if (strike() == 0) return;
    Haptic.beat();
    final up = _above(r), side = up ? -1.0 : 1.0, edge = up ? r.bottom + 8 : r.top - 8, at = Offset(r.center.dx, edge), f = up ? Mirrored(front, edge) : front;
    f.seamSlash(at - Offset(0, up ? -14 : 14), w: r.width + 20, life: .16);
    front
      ..shards(Offset(r.left + 8, edge + 14 * side), n: 4, speed: 145, size: 5.2, dir: pi + .7 * side, arc: 1.3, life: .34)
      ..shards(Offset(r.right - 4, edge - 4 * side), n: 4, speed: 155, size: 5.2, dir: -.5 * side, arc: 1.3, life: .34)
      ..sfx('shupa', Offset(d.from.left - 44, d.from.center.dy), or: Offset(d.from.center.dx, edge - (d.from.height + 34) * side), size: 92, rot: -.14, life: .32);
    shout(at, true);
  }

  /// The menu springs open and its lines drop in.
  void _flap() {
    _seen = true;
    _high.x = .62;
    final r = _rect;
    if (r == null) return;
    final up = _above(r), side = up ? -1.0 : 1.0, near = up ? r.bottom : r.top, far = up ? r.top : r.bottom, gap = min(.03, .16 / max(1, _lines.length));
    for (var i = 0; i < _lines.length; i++) {
      final n = up ? _lines.length - 1 - i : i;
      _lines[i].x = -54 * side;
      _wait[i] = n * gap + .001;
    }
    front
      ..puff(Offset(r.left - 16, near - 6 * side), size: 10, n: 4, v: Offset(-22, -14 * side), life: .42)
      ..puff(Offset(r.right + 14, near - 6 * side), size: 8.5, n: 3, v: Offset(22, -14 * side), life: .42)
      ..sfx('patapata', Offset(r.center.dx, far + 32 * side), or: Offset(r.center.dx, near - (d.from.height + 50) * side), size: 104, rot: rnd(.02, .08), life: .55, look: WordLook.hollow);
    after(_lines.length * gap + .06, () {
      if (_shut) return;
      Haptic.tick();
      front
        ..puff(Offset(r.left - 8, far + 4 * side), size: 11, n: 4, v: Offset(-24, 8 * side), life: .45)
        ..puff(Offset(r.right + 8, far + 4 * side), size: 11, n: 4, v: Offset(24, 8 * side), life: .45);
    });
  }

  void _fall(int i) {
    final r = _rect;
    if (r == null) return;
    final up = _above(r), side = up ? -1.0 : 1.0, y = r.top + r.height * (i + .5) / _lines.length;
    _lines[i].v = 600 * side;
    // The streaks run beside the words and not across them.
    for (final x in [r.left - 5, r.right + 6]) {
      front.lines(Offset(x, y - 16 * side), n: 2, dir: side * pi / 2, len: 40, spread: 5, life: .2);
    }
  }

  void _leave() {
    if (!d.leaving.value || _shut) return;
    _shut = true;
    _t = 0;
    wake();
  }

  void _pick(MenuItem m, Rect line) {
    setState(() => _picked = m);
    d.onPick(m);
    if (strike() == 0) return;
    Haptic.beat();
    front
      ..ticks(line.centerRight + const Offset(8, 0), dir: 0, n: 3, r: 4, len: 15, fan: .48, life: .42)
      ..ticks(line.centerLeft - const Offset(8, 0), dir: pi, n: 3, r: 4, len: 12, fan: .48, life: .36);
  }

  void _clap() {
    _clapped = true;
    final r = _rect;
    if (r == null) return;
    final up = _above(r), side = up ? -1.0 : 1.0, near = up ? r.bottom : r.top, at = Offset(r.center.dx, near + 14 * side), chosen = _picked != null, f = chosen ? front : front.sized(.7);
    f
      ..ring(at, rx: r.width * .56, ry: 20, life: .42, w: 9)
      ..donut(at + Offset(0, 6 * side), r: 32, v: Offset(0, 14 * side), tilt: 0, life: .6);
    // What was picked may open a dialog, so the word stays up here at the button and is soon gone.
    if (chosen) front.sfx('pachin', at + Offset(8, 36 * side), size: 104, rot: -.06, life: .6);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, p = d.role.colors(c), media = MediaQuery.of(context), n = d.items.length;
    return Stack(children: [
      Positioned.fill(child: IgnorePointer(child: staged(const SizedBox.expand()))),
      Positioned.fill(
        child: CustomSingleChildLayout(
          delegate: Beside(d.from, media.padding + media.viewInsets, gap: d.from.isEmpty ? 2 : 6),
          child: ListenableBuilder(
            listenable: frame,
            builder: (context, child) {
              final r = _high.rests && _high.x == 1 ? null : _rect;
              return Visibility.maintain(
                visible: _seen,
                child: Transform(
                  transform: Matrix4.diagonal3Values(1 + (1 - _high.x) * .06, max(.001, _high.x), 1),
                  alignment: r != null && _above(r) ? Alignment.bottomCenter : Alignment.topCenter,
                  transformHitTests: false,
                  child: child,
                ),
              );
            },
            child: Container(
              key: _card,
              decoration: mangaCard(c, p, line: 2.4, shadow: const Offset(4, 5)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(11.5),
                child: SingleChildScrollView(
                  child: d.child == null
                      ? IntrinsicWidth(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (var i = 0; i < n; i++) _line(i)]))
                      : Padding(padding: const EdgeInsets.all(14), child: d.child),
                ),
              ),
            ),
          ),
        ),
      ),
    ]);
  }

  Widget _line(int i) {
    final m = d.items[i], key = _keys[i];
    return ListenableBuilder(
      key: key,
      listenable: frame,
      builder: (context, child) {
        final s = _lines[i], tall = 1.0 + min(.45, s.v.abs() * .00055);
        return Transform(
          transform: Matrix4.translationValues(0, s.x, 0)..scaleByDouble(1 / sqrt(tall), tall, 1, 1),
          alignment: Alignment.center,
          transformHitTests: false,
          child: child,
        );
      },
      // Opaque, since each line falls over the ones before it.
      child: ColoredBox(
        color: context.c.dark ? context.c.surface3 : context.c.surface,
        child: MenuLine(
          m, role: d.role, rule: i > 0, picked: identical(m, _picked),
          onTap: _picked != null || _shut
              ? null
              : () {
                  final b = key.currentContext!.findRenderObject()! as RenderBox;
                  _pick(m, b.localToGlobal(Offset.zero, ancestor: context.findRenderObject()) & b.size);
                },
        ),
      ),
    );
  }
}
