import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import 'small.dart';

final mangaSegmented = Control(
  Style.manga,
  'segmented',
  words: ['shun', 'kyu'],
  skins: [Skin<ChoiceData>(MangaSegmented.new)],
  film: Film(
    (toy) => ChoiceData([Option(t('motion.film.books')), Option(t('motion.film.comics')), Option(t('motion.film.audio'))], toy.index, (i) => toy.index = i, role: toy.role),
    acts: tap(.05, x: .84, hold: .07),
    shots: const [0, .1, .14, .18, .22, .26, .31, .36, .44, .55, .75, 1.1],
    size: const Size(300, 170),
    width: 260,
  ),
);

/// The pill gets a nose and is gone. Three images of it hang in the row, then it is there, digs in its heel, leans back,
/// and the dust rolls on. One step is a flash, a longer way needs brakes.
class MangaSegmented extends StatefulWidget {
  const MangaSegmented(this.data, {super.key});
  final ChoiceData data;
  @override
  State<MangaSegmented> createState() => _MangaSegmentedState();
}

class _MangaSegmentedState extends State<MangaSegmented> with FxControl {
  static const _pad = 4.0;
  final _slots = Slots();
  final _x = Spring(0, 360, 22), _y = Spring(0, 380, 14), _wide = Spring(1, 460, 16), _tall = Spring(1, 460, 14), _lean = Spring(0, 320, 12), _give = Spring(0, 620, 20);
  late int _seat = d.index, _to = d.index;
  int _run = 0, _nose = 0;
  double? _dash;
  int _from = 0;

  ChoiceData get d => widget.data;
  @override
  FxRole get role => d.role;
  RenderObject? get _root => context.findRenderObject();

  @override
  void didUpdateWidget(MangaSegmented old) {
    super.didUpdateWidget(old);
    if (d.index != _to || d.options.length != old.data.options.length) _go(d.index);
  }

  void _rest() {
    _seat = _to;
    _nose = 0;
    _dash = null;
    _x.x = _x.to = _y.x = _y.to = _lean.x = _lean.to = 0;
    _wide.x = _wide.to = _tall.x = _tall.to = 1;
  }

  void _pick(int i) {
    d.onPick(i);
    if (!mounted) return;
    _give.to = 0;
    if (i == _to) {
      _wide.x = 1.06;
      _tall.x = .84;
      Haptic.tick();
    }
    wake();
  }

  void _go(int to) {
    final from = _dash == null ? _seat : _to, a = _slots.of(from, _root), b = _slots.of(to, _root), run = ++_run;
    _to = to;
    final power = a == null || b == null || to < 0 || from < 0 ? 0.0 : strike();
    if (power == 0) {
      setState(_rest);
      return wake();
    }
    a!;
    b!;
    final dir = to > from ? 1.0 : -1.0, far = (to - from).abs() > 1, by = power * (far ? 1 : .84);
    Haptic.tick();
    setState(() {
      _seat = _from = from;
      _dash = null;
      _nose = dir.toInt();
    });
    // It crouches and shoots off, two puffs at its heel.
    _x
      ..x = dir * a.width * .08
      ..to = dir * min(24, a.width * .3);
    _wide
      ..x = 1.12
      ..to = 1.2;
    _tall
      ..x = .74
      ..to = .84;
    _lean.x = _lean.to = _y.x = _y.to = 0;
    wake();
    final heel = Offset(a.center.dx - dir * a.width * .5, a.center.dy);
    for (final side in const [-1.0, 1.0]) {
      front.sized(by / power).puff(heel + Offset(0, side * 11), size: 7.5, n: 3, v: Offset(-dir * 40, side * 12), life: .3);
    }
    final word = power >= 1 && freshWord();
    // On a long way the word of the brakes takes its place.
    if (word) front.sfx('shun', (far ? (a.center + b.center) / 2 : b.center) + Offset(-dir * 8, -56), or: b.center + const Offset(0, 56), size: 74, rot: -.1 * dir, life: .5);
    after(.07, () {
      if (run != _run) return;
      setState(() => _dash = 0);
      wake();
      front.afterimageDash(a.center.dx, b.center.dx, a.center.dy, size: Size(max(a.width, b.width), a.height), steps: 0, life: .2);
    });
    after(.165, () => run == _run ? _brake(a, b, dir, far, by / power, word) : null);
  }

  void _brake(Rect a, Rect b, double dir, bool far, double by, bool word) {
    setState(_rest);
    Haptic.beat();
    // As steep as it can be without leaving the page: a wide pill leans less.
    final steep = min(far ? .8 : .55, asin(min(.8, (far ? 30 : 20) / b.width)));
    _lean.x = dir * steep;
    _y.x = far ? -9 : -5;
    _wide.x = .88;
    _tall.x = 1.12;
    _x.x = dir * (far ? 9 : 5);
    wake();
    shout(b.center);
    final f = front.sized(by), heel = Offset(b.center.dx - dir * b.width * .4, b.center.dy + 8);
    if (!far && !stage.strength.loud) return f.puff(heel, size: 6, v: Offset(-dir * 24, -4), life: .4);
    f.brakeDust(heel, dir: dir, size: far ? .8 : .62, life: far ? .28 : .26);
    f.yutaponCubes(Offset(b.center.dx + dir * (b.width * .48 + 8), b.center.dy), n: far ? 4 : 2, speed: 175, size: far ? 9.5 : 7, life: .5, grav: 240, spread: 22, dir: dir > 0 ? -.4 : pi + .4, arc: 1.3, focal: 155);
    if (word && far) after(.08, () => f.sfx('kyu', b.center + Offset(dir * 6, -46), or: b.center + Offset(dir * 6, 46), size: 88, rot: .08 * dir, life: .6));
    after(.2, () {
      front.kira(Offset(b.center.dx + b.width * .4, b.top - 1), r: far ? 12 : 9, life: .55);
      if (far) after(.06, () => front.kira(Offset(b.center.dx + b.width * .52, b.top - 11), r: 7, life: .5));
    });
  }

  @override
  bool move(double dt) {
    if (!lively && (_nose != 0 || _dash != null)) {
      _run++;
      _rest();
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() {}) : null);
    }
    if (_dash != null) _dash = _dash! + dt / .105;
    var busy = _dash != null;
    for (final s in [_x, _y, _wide, _tall, _lean, _give]) {
      s.step(dt);
      busy |= !s.rests;
    }
    return busy;
  }

  static Path _pill(Rect r, int nose) {
    if (nose == 0) return Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)));
    final h = r.height, q = h / 2, long = min(r.width * .44, 38.0), dir = nose.toDouble(), back = nose > 0 ? r.left : r.right, tip = nose > 0 ? r.right : r.left, body = tip - dir * long;
    return Path()
      ..moveTo(back + dir * q, r.top)
      ..lineTo(body, r.top)
      ..quadraticBezierTo(tip - dir * long * .28, r.top + 1, tip, r.center.dy)
      ..quadraticBezierTo(tip - dir * long * .28, r.bottom - 1, body, r.bottom)
      ..lineTo(back + dir * q, r.bottom)
      ..arcToPoint(Offset(back + dir * q, r.top), radius: Radius.circular(q), clockwise: nose > 0)
      ..close();
  }

  /// How the pill lies on its place, for itself and for the words on it.
  Matrix4 _pose(Rect r) {
    final dir = _lean.x >= 0 ? 1.0 : -1.0, foot = Offset(r.center.dx + dir * r.width * .3, r.bottom);
    return Matrix4.translationValues(foot.dx + _x.x, foot.dy + _y.x, 0)
      ..rotateZ(_lean.x)
      ..translateByDouble(-foot.dx, -foot.dy, 0, 1)
      ..translateByDouble(r.center.dx, r.center.dy, 0, 1)
      ..scaleByDouble(_wide.x, _tall.x * (1 - .1 * _give.x), 1, 1)
      ..translateByDouble(-r.center.dx, -r.center.dy, 0, 1);
  }

  void _paint(Canvas c, Size size) {
    final a = context.c, p = colors, ink = mangaInk(a, p), bar = RRect.fromRectAndRadius((Offset.zero & size).deflate(1), Radius.circular(size.height / 2)), main = role.main(a);
    behind(c);
    c
      ..drawRRect(bar.shift(const Offset(2.5, 3.5)), flat(a.dark ? p.deep : p.shade))
      ..drawRRect(bar, flat(a.dark ? a.surface3 : a.surface))
      ..drawRRect(bar, pen(ink, 2));
    if (_dash case final t?) {
      final from = _slots.of(_from, _root), to = _slots.of(_to, _root), thin = 1 - pow(max(0.0, t - .72) / .28, 2).toDouble();
      if (from == null || to == null || thin < .08) return;
      for (final (u, tone) in [(0.0, .25), (.5, .55), (1.0, .85)]) {
        final r = Rect.lerp(from, to, u)!, w = r.width, h = r.height * thin;
        c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: r.center, width: w, height: h), Radius.circular(h / 2)), flat(Color.lerp(role.box(a), main, tone)!));
      }
      return;
    }
    final r = _slots.of(_seat, _root);
    if (r == null) return;
    c
      ..save()
      ..transform(_pose(r).storage)
      ..drawPath(_pill(r, _nose), flat(main));
    if (_lean.x.abs() > .02) c.drawPath(_pill(r, 0), pen(ink, 2 * min(1, _lean.x.abs() * 5)));
    c.restore();
  }

  Widget _segment(BuildContext context, int i, Option o) {
    final c = context.c, on = i == d.index, lit = _dash == null && _seat == i;
    final color = lit ? role.onMain(c) : (on ? c.text : c.text2);
    return Expanded(
      child: Touch(
        key: _slots[i],
        label: o.count == null ? o.label : '${o.label}, ${o.count}',
        selected: on,
        radius: 16,
        onTap: () => _pick(i),
        onDown: (_) {
          _give.to = 1;
          wake();
        },
        onCancel: () {
          _give.to = 0;
          wake();
        },
        child: ListenableBuilder(
          listenable: frame,
          builder: (context, child) {
            final r = lit && !_lean.rests ? _slots.of(i, _root) : null;
            // The words lean with the pill.
            return Transform(transform: r == null ? Matrix4.identity() : (Matrix4.translationValues(-r.left, -r.top, 0)..multiply(_pose(r))..translateByDouble(r.left, r.top, 0, 1)), child: child);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (o.icon != null) ...[A4Icon(o.icon!, size: 18, color: color), const SizedBox(width: 6)],
                  Text(o.label, maxLines: 1, style: T.labelL.copyWith(color: color, fontWeight: on ? FontWeight.w700 : null)),
                  if (o.count != null) ...[const SizedBox(width: 6), Text('${o.count}', style: T.labelM.copyWith(color: color))],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: FxPainter((c, size) => _paint(c, size), frame),
        child: SizedBox(height: 44, child: Padding(padding: const EdgeInsets.all(_pad), child: Row(children: [for (final (i, o) in d.options.indexed) _segment(context, i, o)]))),
      );
}
