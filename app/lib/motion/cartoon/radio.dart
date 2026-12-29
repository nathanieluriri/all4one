import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import '../manga/small.dart' show Slots, freshWord;
import 'paint.dart';

final cartoonRadio = Control(
  Style.cartoon,
  'radio',
  words: ['pon'],
  skins: [Skin<ChoiceData>(CartoonRadio.new)],
  film: Film(
    (toy) => ChoiceData([Option(t('motion.film.tablet')), Option(t('motion.film.phone'))], toy.index, (i) => toy.index = i, role: toy.role),
    acts: [...tap(.05, x: .4, y: .75, hold: .12), ...tap(2.4, x: .4, y: .25, hold: .08)],
    shots: const [0, .14, .2, .24, .3, .4, .55, .8, 1.3, 2.3, 2.5, 2.56, 2.8],
    size: const Size(260, 220),
    width: 220,
  ),
);

/// Rows with a round fellow each, all dozing but one. The one that is picked pops awake, the last one nods off again,
/// and whoever is awake keeps an eye on your finger.
class CartoonRadio extends StatefulWidget {
  const CartoonRadio(this.data, {super.key});
  final ChoiceData data;
  @override
  State<CartoonRadio> createState() => _CartoonRadioState();
}

class _CartoonRadioState extends State<CartoonRadio> with FxControl, Painted {
  static const _u = .68, _page = Size(72, 72), _wide = 62.0, _over = 56.0;
  final _slots = Slots(), _gaze = Gaze();
  late int _on = d.index;
  int _was = -1;
  int? _down;
  double _k = _over, _seed = 0, _big = 1;
  late var _give = [for (final _ in d.options) Spring(0, 520, 17)];

  ChoiceData get d => widget.data;
  @override
  FxRole get role => d.role;
  @override
  ArtBook get book => ArtBook.cartoon;
  @override
  List<String> get pictures => const ['radio-0', 'radio-1'];

  @override
  void didUpdateWidget(CartoonRadio old) {
    super.didUpdateWidget(old);
    if (old.data.options.length != d.options.length) _give = [for (final _ in d.options) Spring(0, 520, 17)];
    if (d.index != old.data.index && d.index != _on) _turn(d.index);
  }

  void _turn(int i) {
    _was = _on;
    _on = i;
    _seed = rnd(1000);
    _k = lively ? 0 : _over;
    _gaze.rest();
    wake();
  }

  /// He looks at the row that a finger or the mouse is on.
  void _look(int? i) {
    if (!lively) return;
    final me = _slots.of(_on, context.findRenderObject()), it = i == null ? null : _slots.of(i, context.findRenderObject());
    it == null || me == null || i == _on ? _gaze.rest() : _gaze.watch(me.center, it.center + const Offset(14, 0), 40);
    wake();
  }

  void _press(int? i) {
    _down = i;
    for (final (j, s) in _give.indexed) {
      s.to = j == i ? 1 : 0;
    }
    _look(i);
    wake();
  }

  // A sheet closes on the pick and never says what is chosen now, so he wakes by himself.
  void _pick(int i) {
    if (i != _on) setState(() => _turn(i));
    d.onPick(i);
  }

  void _pop(int i) {
    Haptic.beat();
    _press(null);
    _k = lively ? 0 : _over;
    final r = _slots.of(i, context.findRenderObject()), o = spot, power = r == null || o == null ? 0.0 : strike();
    if (power == 0) return;
    _big = power;
    shout(r!.center);
    // The sheet is on its way out already, so the word belongs to the page and not to the row.
    final at = o! + r.center;
    if (freshWord() || power > 1) stage.fx(colors, power * .9).sfx('pon', Offset(max(at.dx + 120, o.dx + box!.width - 50), at.dy - 18), or: at + const Offset(120, 40), size: 78, rot: .07 + rnd(-.06, .06), life: .6);
  }

  @override
  bool move(double dt) {
    if (!lively) _k = _over;
    _k = min(_over, _k + dt * fps);
    _gaze.step(dt);
    if (_k > 28 && _k - dt * fps <= 28) _gaze.blink();
    var busy = _k < _over || !_gaze.rests;
    for (final s in _give) {
      s.step(dt);
      busy |= !s.rests;
    }
    return busy;
  }

  void _draw(Toon t, int i) {
    if (i >= _give.length) return;
    final on = i == _on, k = _k, still = k >= _over, calm = still ? 0.0 : 1 - span(k, 36, _over), time = k / fps, give = _give[i].x, bob = beat(time, .5) * calm;
    const x = 36.0, y = 38.0;
    if (on) {
      final pop = still ? 0.0 : ringing(k, 12), s = 1 + .32 * pop * min(1.2, _big) + .03 * bob, sx = s * (1 - .02 * bob + .07 * give), sy = s * (1 - .1 * give), foot = y + _wide / 2 - bob * 4;
      t
        ..place('radio-0', x, foot, _wide, sx: sx, sy: sy)
        ..eyes('radio-0', x, foot, _wide, _gaze, sx: sx, sy: sy);
      if (k < 9) t.ticks(x, y, 9, 38 + k, 42 + (4 + k * 2.2) * _big, a0: .75, a1: tau - .75, seed: _seed + k ~/ 2);
      return;
    }
    // Asleep: he breathes, sinks when he has just nodded off, and under a finger he shrinks before he jumps up.
    final nod = i == _was && !still ? max(0.0, ringing(k, 8, 1.2, 2.4)) : 0.0, breath = still ? 0.0 : .02 * sin(time * 2.2 + i) * calm, s = .94 - breath;
    t
      ..place('radio-1', x + (give > .05 && _down == i ? sin(give * 20) * .8 : 0), y + _wide / 2, _wide, sx: s * (1 + .1 * nod + .08 * give), sy: s * (1 - .16 * nod - .16 * give), rot: (i.isOdd ? 1 : -1) * .06)
      ..snore(x + 23, y - 22, time + hash(i * 1.7) * 2, size: 10, far: 27, still: still);
  }

  Widget _row(BuildContext context, int i, Option o) {
    final c = context.c, on = i == _on;
    return MouseRegion(
      onEnter: (_) => _look(i),
      onExit: (_) => _look(null),
      child: Touch(
        selected: on,
        radius: 14,
        onTap: () => _pick(i),
        onDown: (_) => _press(i),
        onCancel: () => _press(null),
        onUp: (_) => _pop(i),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: o.sub == null ? 56 : 72),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 20, 4),
            child: Row(children: [
              CustomPaint(key: _slots[i], size: _page * _u, painter: FxPainter((canvas, size) {
                final art = this.art;
                if (art == null) return;
                canvas.scale(_u);
                Toon.draw(canvas, art, dark: c.dark, draw: (t) => _draw(t, i));
              }, frame)),
              const SizedBox(width: 18),
              if (o.icon != null) ...[A4Icon(o.icon!, size: 20, color: on ? role.main(c) : c.icon), const SizedBox(width: 12)],
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(o.label, style: T.bodyL.copyWith(color: c.text, fontWeight: on ? FontWeight.w700 : null)),
                  if (o.sub != null) ...[const SizedBox(height: 2), Text(o.sub!, style: T.bodyM.copyWith(color: c.text2))],
                ]),
              ),
              if (o.count != null) ...[const SizedBox(width: 12), Text('${o.count}', style: T.labelM.copyWith(color: c.text3))],
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, o) in d.options.indexed) _row(context, i, o)]);
}
