import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import 'small.dart';

final mangaRadio = Control(
  Style.manga,
  'radio',
  words: ['pon'],
  skins: [Skin<ChoiceData>(MangaRadio.new)],
  film: Film(
    (toy) => ChoiceData([Option(t('motion.film.tablet')), Option(t('motion.film.phone'))], toy.index, (i) => toy.index = i, role: toy.role),
    acts: tap(.05, x: .4, y: .75, hold: .08),
    shots: const [0, .12, .16, .2, .28, .4, .55, .75, 1.1],
    size: const Size(250, 260),
    width: 214,
  ),
);

/// Rows with a ring each. The dot jumps into the one that is picked, a fan of wedges goes off beside it and two puffs
/// drift away.
class MangaRadio extends StatefulWidget {
  const MangaRadio(this.data, {super.key});
  final ChoiceData data;
  @override
  State<MangaRadio> createState() => _MangaRadioState();
}

class _MangaRadioState extends State<MangaRadio> with FxControl {
  static const _r = 11.0;
  final _slots = Slots();
  late int _on = d.index;
  int? _down;
  late var _dots = [for (var i = 0; i < d.options.length; i++) Spring(i == _on ? 1 : 0, 520, 14)], _give = [for (final _ in d.options) Spring(0, 420, 16)];

  ChoiceData get d => widget.data;
  @override
  FxRole get role => d.role;

  @override
  void didUpdateWidget(MangaRadio old) {
    super.didUpdateWidget(old);
    final other = old.data.options.length != d.options.length;
    if (!other && d.index == old.data.index) return;
    _on = d.index;
    if (other) {
      _dots = [for (final _ in d.options) Spring(0, 520, 14)];
      _give = [for (final _ in d.options) Spring(0, 420, 16)];
    }
    _aim();
  }

  /// The dot gathers in the ring under the finger before it is let go.
  void _aim() {
    for (final (i, s) in _dots.indexed) {
      s.to = i == _on ? (i == _down ? .8 : 1) : (i == _down ? .34 : 0);
      _give[i].to = i == _down ? 1 : 0;
    }
    wake();
  }

  void _press(int? i) {
    _down = i;
    _aim();
  }

  // A sheet closes on the pick and never says what is chosen now, so the dot goes there by itself.
  void _pick(int i) {
    _on = i;
    _down = null;
    d.onPick(i);
  }

  void _hit(int i) {
    Haptic.beat();
    _give[i].x = 1.6;
    _aim();
    final r = _slots.of(i, context.findRenderObject()), o = spot, power = r == null || o == null ? 0.0 : strike();
    if (power == 0) return;
    shout(r!.center);
    // The sheet is on its way out already. What is thrown stays where the finger was.
    final at = o! + r.center, f = stage.fx(colors, power * .86);
    f
      ..ticks(at, dir: -2.3 + rnd(-.1, .1), n: 4, r: 17, len: 15, fan: .36, life: .5)
      ..lines(at + const Offset(-20, 14), n: 3, dir: 2.6, len: 26, spread: 6)
      ..puff(at + const Offset(20, -17), size: 8, n: 3, v: const Offset(16, -14), life: .62);
    after(.12, () => f.puff(at + Offset(rnd(32, 42), 20), size: 5.5, n: 3, v: const Offset(18, 2), life: .5));
    if (power >= 1 && freshWord()) f.sized(1.16).sfx('pon', Offset(max(at.dx + 96, o.dx + box!.width - 54), at.dy - 25), or: at + const Offset(96, 40), size: 72, rot: .06, life: .62, look: WordLook.hollow);
  }

  @override
  bool move(double dt) {
    var busy = false;
    for (final s in [..._dots, ..._give]) {
      s.step(dt);
      busy |= !s.rests;
    }
    return busy;
  }

  void _paint(Canvas c, int i) {
    if (i >= _dots.length) return;
    final a = context.c, p = colors, on = i == _on, s = max(0.0, _dots[i].x), g = _give[i].x, r = _r * (1 - .1 * g);
    const mid = Offset(_r + 2, _r + 2);
    c
      ..drawCircle(mid, r, flat(on ? role.box(a) : (a.dark ? a.surface2 : a.surface)))
      ..drawCircle(mid, r, pen(on ? mangaInk(a, p) : a.icon, on ? 2.2 : 2));
    if (s > (on ? .02 : .1)) c.drawCircle(mid, min(_r - .4, 6.4 * s), flat(role.main(a)));
  }

  Widget _row(BuildContext context, int i, Option o) {
    final c = context.c, on = i == _on;
    return Touch(
      selected: on,
      radius: 12,
      onTap: () => _pick(i),
      onDown: (_) => _press(i),
      onCancel: () => _press(null),
      onUp: (_) => _hit(i),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: o.sub == null ? 48 : 70),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(children: [
            CustomPaint(key: _slots[i], size: const Size.square(_r * 2 + 4), painter: _Ring(this, i, on, c, role)),
            const SizedBox(width: 16),
            if (o.icon != null) ...[A4Icon(o.icon!, size: 20, color: on ? role.main(c) : c.icon), const SizedBox(width: 12)],
            Expanded(
              child: ListenableBuilder(
                listenable: frame,
                builder: (context, child) => Transform.translate(offset: Offset(3 * _give[i].x, 0), child: child),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(o.label, style: T.bodyL.copyWith(color: c.text, fontWeight: on ? FontWeight.w600 : null)),
                  if (o.sub != null) ...[const SizedBox(height: 2), Text(o.sub!, style: T.bodyM.copyWith(color: c.text2))],
                ]),
              ),
            ),
            if (o.count != null) ...[const SizedBox(width: 12), Text('${o.count}', style: T.labelM.copyWith(color: c.text3))],
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, o) in d.options.indexed) _row(context, i, o)]);
}

class _Ring extends CustomPainter {
  _Ring(this.s, this.i, this.on, this.a, this.role) : super(repaint: s.frame);
  final _MangaRadioState s;
  final int i;
  final bool on;
  final A4Colors a;
  final FxRole role;
  @override
  void paint(Canvas c, Size size) => s._paint(c, i);
  @override
  bool shouldRepaint(_Ring old) => old.on != on || old.a != a || old.role != role;
}
