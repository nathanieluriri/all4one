import 'dart:math';

import '../../data/lang.dart';
import '../../ui/widgets.dart' show openMenu;
import '../kit.dart';

final mangaButton = Control(
  Style.manga,
  'button',
  words: ['don'],
  skins: [Skin<ButtonData>(MangaButton.new), Skin<AddData>(_add)],
  film: Film(
    (toy) => ButtonData(t('motion.film.keepReading'), () => toy.count++, look: switch (toy.role) { FxRole.listen => Look.listen, FxRole.danger => Look.danger, _ => Look.filled }),
    acts: tap(.05),
    shots: const [0, .15, .22, .25, .35, .45, .55, .75, .95, 1.3],
    size: const Size(300, 320),
  ),
);

Widget _add(AddData d) => Builder(builder: (context) => MangaButton(ButtonData(d.label, () => openMenu(context, d.items), icon: A4Icons.plus)));

/// Gives way under the finger. Letting go of a filled one sets off a burst behind it, stones, clouds and one word; the
/// quiet ones only spring back with a puff and some ticks.
class MangaButton extends StatefulWidget {
  const MangaButton(this.data, {super.key});
  final ButtonData data;
  @override
  State<MangaButton> createState() => _MangaButtonState();
}

class _MangaButtonState extends State<MangaButton> with FxControl {
  final _squash = Spring(1, 520, 15), _pop = Spring(1, 300, 12), _tilt = Spring(0, 260, 10);
  bool _struck = false;
  int _hits = 0;

  ButtonData get d => widget.data;
  @override
  FxRole get role => d.look.role;
  double get _wide => d.look.loud ? .24 : .12;

  @override
  bool move(double dt) {
    for (final s in [_squash, _pop, _tilt]) {
      s.step(dt);
    }
    return !(_squash.rests && _pop.rests && _tilt.rests);
  }

  void _press(Offset _) {
    _squash.to = d.look.loud ? .5 : .74;
    wake();
    if (!d.look.loud) return;
    final s = context.size!, y = s.height / 2;
    front
      ..ticks(Offset(s.width / 2, -6), dir: -pi / 2, r: 4, len: 14, fan: .5)
      ..wob(Offset(-6, y), dir: -1, r: 10, life: .3)
      ..wob(Offset(s.width + 6, y), r: 10, life: .3)
      ..lines(Offset(s.width / 2, s.height + 10), n: 3, dir: 0, len: 16, spread: .1, life: .25);
  }

  void _cancel() {
    _squash.to = 1;
    wake();
  }

  void _strike(Offset _) {
    Haptic.beat();
    final power = strike(), s = context.size!, mid = s.center(Offset.zero), hit = ++_hits, way = _hits.isOdd ? 1 : -1;
    _squash
      ..x = min(_squash.x, d.look.loud ? .6 : .8)
      ..to = 1;
    wake();
    if (power == 0) return;
    if (!d.look.loud || front.calm) return _nudge(s);
    _pop.x = 1 + .24 * min(1, power);
    _tilt.x = -rnd(4, 6) * way * power;
    if (stage.strength.loud) {
      setState(() => _struck = true);
      after(.11, () => setState(() => _struck = false));
    }
    shout(mid);
    rear.burst(mid, r: 98, spikes: 15 + stage.random.nextInt(5), life: .48);
    front.shards(mid, n: 11, speed: 260, size: 9, life: .95, arc: tau, grav: 300);
    for (final (x, y) in const [(-1, -.5), (1, -1), (-1, .9), (1, 1)]) {
      front.puff(mid + Offset(x * (s.width / 2 + 6), y * 26 + rnd(-4, 4)), size: rnd(12, 16), v: Offset(x * 46, y * 30 - 6), life: rnd(.75, 1.05));
    }
    front
      ..ticks(mid + const Offset(-96, -70), dir: -2.4, n: 2, r: 4, len: 22, life: .45)
      ..ticks(mid + const Offset(110, -60), dir: -.7, n: 2, r: 4, len: 22, life: .45)
      ..sfx('don', mid + const Offset(10, -84), or: mid + const Offset(10, 84), size: 176, life: 1.05);
    after(.2, () => hit == _hits ? _recoil(mid, s) : null);
  }

  /// The second beat: it springs up tall, rings of smoke leave it and the last chips fall.
  void _recoil(Offset mid, Size s) {
    _squash.x = 1.22;
    wake();
    front
      ..wob(Offset(-8, mid.dy), dir: -1)
      ..wob(Offset(s.width + 8, mid.dy))
      ..donut(mid + const Offset(6, -44), r: 30, v: const Offset(22, -52), life: 1.25);
    for (final x in const [-30.0, 34.0]) {
      front.shards(mid + Offset(x, 30), n: 2, speed: 20, size: 6, dir: pi / 2, arc: 1, grav: 380);
    }
    after(.09, () => front.donut(mid + const Offset(54, -50), r: 18, v: const Offset(34, -40), life: 1.1));
    after(.17, () => front.donut(mid + const Offset(86, -46), r: 10, v: const Offset(40, -30), life: .95));
  }

  void _nudge(Size s) {
    front
      ..ticks(Offset(s.width - 8, -2), dir: -1.05, r: 5, len: 13, fan: .36, life: .45)
      ..puff(Offset(4, s.height - 2), size: 5.5, n: 3, v: const Offset(-26, -4), life: .5)
      ..puff(Offset(s.width - 4, s.height - 2), size: 5.5, n: 3, v: const Offset(26, -4), life: .5);
  }

  @override
  Widget build(BuildContext context) => Touch(
        label: d.label,
        radius: 22,
        onTap: d.onTap,
        onDown: _press,
        onCancel: _cancel,
        onUp: _strike,
        child: staged(ListenableBuilder(
          listenable: frame,
          builder: (context, child) => Transform(
            transform: Matrix4.rotationZ(_tilt.x * pi / 180)..scaleByDouble((1 + (1 - _squash.x) * _wide) * _pop.x, _squash.x * _pop.x, 1, 1),
            alignment: Alignment.center,
            child: child,
          ),
          child: _face(context),
        )),
      );

  Widget _face(BuildContext context) {
    final c = context.c, p = colors, on = d.onTap != null, loud = d.look.loud && on;
    var (fill, ink) = d.paint(c);
    // The impact frame: light and dark change places.
    if (_struck) (fill, ink) = c.dark ? (p.fill, p.ink) : (p.ink, p.fill);
    final edge = loud ? Border.all(color: mangaInk(c, p), width: 2) : (d.look == Look.outline ? Border.all(color: c.lineStrong) : null);
    return Container(
      height: 44,
      padding: EdgeInsets.only(left: d.left, right: d.right),
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(22), border: edge, boxShadow: loud && !_struck ? [BoxShadow(color: c.dark ? p.deep : p.shade, offset: const Offset(2.5, 3.5))] : null),
      child: Row(
        mainAxisSize: d.expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (d.icon != null) ...[A4Icon(d.icon!, size: 18, color: ink), const SizedBox(width: 8)],
          Flexible(child: Text(d.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.labelL.copyWith(color: ink, fontWeight: loud ? FontWeight.w700 : null))),
        ],
      ),
    );
  }
}
