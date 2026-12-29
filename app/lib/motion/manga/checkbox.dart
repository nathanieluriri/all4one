import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import 'small.dart';

final mangaCheckbox = Control(
  Style.manga,
  'checkbox',
  words: ['zuza'],
  skins: [Skin<CheckData>(MangaCheckbox.new), Skin<TagsData>(MangaTags.new)],
  film: Film(
    (toy) => CheckData(toy.on, onChanged: (v) => toy.on = v, label: t('motion.film.remember'), role: toy.role),
    pose: (toy) => toy.on = true,
    acts: [...tap(.05, hold: .08), ...tap(1.5, hold: .08)],
    shots: const [0, .12, .18, .22, .28, .36, .46, .6, .8, 1.62, 1.72, 1.9],
    size: const Size(190, 170),
  ),
);

/// Two crescents cut across the box, the colour comes in behind the blade, chips fly, and the tick is laid down with a
/// brush. Taking it back is quiet: the tick is wiped off and a little dust is left.
class MangaCheckbox extends StatefulWidget {
  const MangaCheckbox(this.data, {super.key});
  final CheckData data;
  @override
  State<MangaCheckbox> createState() => _MangaCheckboxState();
}

class _MangaCheckboxState extends State<MangaCheckbox> with FxControl {
  static const _size = Size(32, 32), _mid = Offset(16, 16), _half = 11.0;
  final _squash = Spring(1, 600, 13);
  late double _fill = widget.data.on ? 1 : 0, _tick = _fill;
  double _wiped = 0;
  int _turn = 1;
  ValueNotifier<bool>? _row;

  CheckData get d => widget.data;
  @override
  FxRole get role => d.role;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final row = d.onChanged == null ? Pressed.of(context) : null;
    if (row == _row) return;
    _row?.removeListener(_pressed);
    _row = row?..addListener(_pressed);
  }

  void _pressed() => _press(_row!.value);
  void _press(bool down) {
    _squash.to = down && !d.dim ? .8 : 1;
    wake();
  }

  @override
  void didUpdateWidget(MangaCheckbox old) {
    super.didUpdateWidget(old);
    if (old.data.on == d.on) return;
    _wiped = 0;
    _squash
      ..x = min(_squash.x, .68)
      ..to = 1;
    wake();
    d.on ? _cut() : _wipe();
  }

  void _cut() {
    Haptic.beat();
    final power = strike();
    if (power == 0) return;
    _turn = -_turn;
    shout(_mid, true);
    final f = front.sized(.66), lean = rnd(-.12, .12);
    f
      ..slash(_mid + const Offset(5, 1), len: 150, ang: -.42 + lean, thick: 14, life: .42)
      ..slash(_mid + const Offset(-4, 8), len: 112, ang: 2.72 + lean, thick: 8, life: .46)
      ..lines(_mid + const Offset(-20, 16), n: 6, dir: 2.75, len: 62, spread: 12)
      ..shards(_mid, n: 6, speed: 290, size: 7.5, arc: tau, grav: 260, life: .7);
    if (!stage.strength.loud) front.ticks(_mid, dir: -.8, r: 15, len: 10);
    after(.38, () => d.on ? front.kira(_mid + const Offset(15, -14), r: 8) : null);
    if (power >= 1 && freshWord()) front.sfx('zuza', _mid + const Offset(22, -36), or: _mid + const Offset(22, 40), size: 78, life: .7, look: WordLook.dotted);
  }

  void _wipe() {
    Haptic.tick();
    if (strike() == 0) return;
    front
      ..puff(_mid + const Offset(9, 5), size: 5, n: 3, v: const Offset(20, -8), life: .42)
      ..puff(_mid + const Offset(-8, 7), size: 3.6, n: 3, v: const Offset(-18, -4), life: .36);
  }

  @override
  bool move(double dt) {
    _squash.step(dt);
    final on = d.on, was = (_fill, _tick, _wiped);
    if (!lively) {
      _fill = _tick = on ? 1 : 0;
      _wiped = 0;
    } else if (on) {
      _fill = min(1, _fill + dt / .13);
      // The blade goes first, then the brush, quick into the bend and out of it.
      if (_fill > .4) _tick = min(1, _tick + dt / .2);
    } else {
      _wiped = min(1, _wiped + dt / .12);
      if (_wiped >= 1) _tick = 0;
      _fill = max(0, _fill - dt / .16);
    }
    return !_squash.rests || was != (_fill, _tick, _wiped);
  }

  @override
  void dispose() {
    _row?.removeListener(_pressed);
    super.dispose();
  }

  void _paint(Canvas c, Size size) {
    behind(c);
    final a = context.c, p = colors, s = _squash.x;
    c
      ..translate(_mid.dx, _mid.dy)
      ..rotate((1 - s) * .35 * _turn)
      ..scale(s);
    final box = RRect.fromRectAndRadius(Rect.fromCircle(center: Offset.zero, radius: _half), const Radius.circular(6)), full = d.dim ? a.surface3 : role.main(a);
    if (!d.dim) c.drawRRect(box.shift(const Offset(1.8, 2.3)).inflate(1), flat(a.dark ? p.deep : p.shade));
    c.drawRRect(box, flat(a.dark ? a.surface2 : a.surface));
    if (_fill >= 1) {
      c.drawRRect(box, flat(full));
    } else if (_fill > 0) {
      // The colour follows the cut, from the lower left to the upper right.
      const r = _half * 2.2;
      c
        ..save()
        ..clipRRect(box)
        ..rotate(-.6)
        ..drawRect(Rect.fromLTRB(-r, -r, lerp(-r, r, _fill), r), flat(full))
        ..restore();
    }
    c.drawRRect(box, pen(d.dim ? a.lineStrong : mangaInk(a, p), 2));
    if (_tick > 0) brushTick(c, const Rect.fromLTWH(-7, -6.6, 14.5, 12.4), _tick, d.dim ? a.text3 : role.onMain(a), from: _wiped);
  }

  @override
  Widget build(BuildContext context) {
    final change = d.onChanged, art = CustomPaint(size: _size, painter: FxPainter((c, size) => _paint(c, size), frame));
    if (change == null) return art;
    return Touch(onTap: () => change(!d.on), onDown: (_) => _press(true), onCancel: () => _press(false), onUp: (_) => _press(false), label: d.label, toggled: d.on, button: false, radius: 10, child: Padding(padding: const EdgeInsets.all(8), child: art));
  }
}

/// Names with a box each, of which any number may be ticked.
class MangaTags extends StatelessWidget {
  const MangaTags(this.data, {super.key});
  final TagsData data;
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 4, children: [
        for (final (i, o) in data.options.indexed) _Tag(o, data.picked.contains(i), () => data.onTap(i), data.role),
      ]);
}

class _Tag extends StatefulWidget {
  const _Tag(this.option, this.on, this.onTap, this.role);
  final Option option;
  final bool on;
  final VoidCallback onTap;
  final FxRole role;
  @override
  State<_Tag> createState() => _TagState();
}

class _TagState extends State<_Tag> {
  final _down = ValueNotifier(false);

  @override
  void dispose() {
    _down.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, o = widget.option, on = widget.on, role = widget.role, ink = on ? role.onBox(c) : c.text;
    return Pressed(
      down: _down,
      child: Touch(
        label: o.count == null ? o.label : '${o.label}, ${o.count}',
        selected: on,
        radius: 12,
        onTap: widget.onTap,
        onDown: (_) => _down.value = true,
        onCancel: () => _down.value = false,
        onUp: (_) => _down.value = false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Container(
            constraints: const BoxConstraints(minHeight: 38),
            padding: const EdgeInsets.fromLTRB(5, 2, 13, 2),
            decoration: BoxDecoration(color: on ? role.box(c) : null, borderRadius: BorderRadius.circular(12), border: Border.all(color: on ? mangaInk(c, role.colors(c)) : c.lineStrong, width: 1.5)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              MangaCheckbox(CheckData(on, role: role)),
              const SizedBox(width: 5),
              Flexible(child: Text(o.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.labelL.copyWith(color: ink))),
              if (o.count != null) ...[const SizedBox(width: 6), Text('${o.count}', style: T.labelM.copyWith(color: on ? ink : c.text3))],
            ]),
          ),
        ),
      ),
    );
  }
}
