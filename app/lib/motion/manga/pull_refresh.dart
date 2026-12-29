import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';

final mangaPullRefresh = Control(
  Style.manga,
  'pull-refresh',
  words: ['basha'],
  skins: [Skin<PullData>(MangaPullRefresh.new)],
  film: Film(
    (toy) => PullData(toy.value, label: t('motion.film.pull')),
    show: (context, toy) => _Page(toy),
    acts: drag(.05, .5, (.5, .5), (.5, 1.05)),
    pose: (toy) => toy.value = .6,
    shots: const [0, .2, .35, .5, .6, .66, .74, .84, 1, 1.3, 1.62, 1.75, 1.95, 2.3],
    size: const Size(330, 380),
    width: 256,
  ),
);

/// The gap between the bar and a page that is pulled down. Both hang together by a neck that gets thinner; when the hand
/// lets go far enough down it tears, and water flies out at both sides. While the page is looked for anew a drop hops in
/// the gap, if it stays open.
class MangaPullRefresh extends StatefulWidget {
  const MangaPullRefresh(this.data, {super.key});
  final PullData data;
  @override
  State<MangaPullRefresh> createState() => _MangaPullRefreshState();
}

class _MangaPullRefreshState extends State<MangaPullRefresh> with FxControl {
  static const _corner = 14.0;
  final _recoil = Spring(0, 440, 11), _wobble = Spring(0, 210, 7), _drop = Spring(0, 300, 14);
  late bool _torn = d.busy;
  double _hop = 0;

  PullData get d => widget.data;
  @override
  FxRole get role => d.role;
  double get _gap => max(0, d.pull * d.room);

  @override
  void initState() {
    super.initState();
    if (d.busy) _drop.x = _drop.to = 1;
    if (d.busy) WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  @override
  void didUpdateWidget(MangaPullRefresh old) {
    super.didUpdateWidget(old);
    final was = old.data;
    if (d.pull >= 1 && was.pull < 1 && !d.busy && !_torn) {
      Haptic.tick();
      if (lively) front.ticks(Offset(box!.width / 2 - 22, _gap * .5), dir: pi, n: 3, r: 4, len: 9, life: .3);
    }
    if (!_torn) _wobble.v += (d.pull - was.pull) * 260;
    if (d.busy && !was.busy) _tear(was.pull * was.room);
    if (d.done && !was.done || was.busy && !d.busy) _shine();
    if (!d.busy && d.pull <= .02) _torn = false;
    _drop.to = d.busy ? 1 : 0;
    if (was.pull != d.pull || d.busy != was.busy || d.done != was.done) wake();
  }

  void _tear(double gap) {
    _torn = true;
    _hop = 0;
    _recoil
      ..x = 13
      ..v = -160;
    Haptic.beat();
    final s = box;
    if (strike() == 0 || s == null) return;
    // The fountains stand at the edges of the card, or a little inside those of the screen.
    final x = s.width / 2, half = min(x + 2, max(90.0, stage.size.width / 2 - 62)), mid = Offset(x, gap * .5);
    shout(Offset(x, 0));
    front
      ..liquidBurst(Offset(x, 8), halfW: half, topH: 48, life: .56)
      ..drops(mid, n: 6, dir: -pi / 2, fan: 1.2, v: (90, 170), r: (3, 5), grav: 420, life: .42, line: colors.ink)
      ..ticks(mid, dir: pi, n: 3, r: 16, len: 14, fan: .5, life: .3)
      ..ticks(mid, dir: 0, n: 3, r: 16, len: 14, fan: .5, life: .3)
      ..sfx('basha', Offset(x + 4, -64), or: Offset(x + 4, gap + 76), size: 126, rot: -.1, life: .6);
  }

  void _shine() {
    final s = box;
    if (s == null) return;
    Haptic.tick();
    if (!lively) return;
    front.drops(Offset(s.width / 2, 2), n: 4, fan: 1, v: (70, 120), r: (2, 3.4), grav: 340, life: .36, line: colors.ink);
    final x = min(s.width - 10, stage.size.width - 22);
    front
      ..kira(Offset(x, 14), r: 14, life: .78, edge: colors.ink)
      ..ticks(Offset(x + 4, 0), dir: -.7, n: 2, r: 12, len: 10);
    after(.07, () => front.kira(Offset(x - 20, 2), r: 8, life: .6, edge: colors.ink));
  }

  @override
  bool move(double dt) {
    for (final s in [_recoil, _wobble, _drop]) {
      s.step(dt);
    }
    final hops = d.busy && lively && _gap > 26;
    if (hops) {
      final was = _hop;
      _hop += dt / .52;
      if (was.floor() != _hop.floor()) front.drops(Offset(box!.width / 2, _gap), n: 3, fan: .9, v: (50, 90), r: (1.6, 2.8), grav: 300, life: .3);
    }
    return hops || !_recoil.rests || !_wobble.rests || !_drop.rests;
  }

  /// Only the holes beside the neck are painted. The neck itself is the page.
  void _paint(Canvas c, Size size) {
    behind(c);
    final gap = _gap;
    if (gap < .5) return;
    final a = context.c, p = colors, w = size.width, m = w / 2;
    // Both cards have round corners as far as there is room between them.
    final r = _corner * clamp01(gap / 18), rec = _recoil.x * clamp01(gap / 30);
    if (_torn) {
      final edge = Path()
        ..moveTo(1, -r)
        ..quadraticBezierTo(1, 0, r + 1, 0)
        ..quadraticBezierTo(m, rec * 1.4, w - r - 1, 0)
        ..quadraticBezierTo(w - 1, 0, w - 1, -r);
      final low = Path()
        ..moveTo(w - 1, gap + r)
        ..quadraticBezierTo(w - 1, gap, w - r - 1, gap)
        ..quadraticBezierTo(m, gap - rec * 2, r + 1, gap)
        ..quadraticBezierTo(1, gap, 1, gap + r);
      _hole(c, a, p, size, Path.from(edge)..extendWithPath(low, Offset.zero), [edge, low]);
      return _paintDrop(c, p, w, gap);
    }
    // From the bar it runs together, and widens again into the page.
    final t = clamp01(gap / 84), k = (w / 256).clamp(.8, 1.35), mid = gap * .51, cx = m + (_wobble.x * .05).clamp(-5, 5), top = lerp(100, 88, t) * k, low = lerp(96, 84, t) * k, neck = lerp(46, 12.5, pow(t, 1.18).toDouble()) * (d.pull > 1 ? max(.55, 1.6 - d.pull * .6) : 1), waist = gap * .25;
    for (final side in const [-1.0, 1.0]) {
      final x = side < 0 ? 1.0 : w - 1;
      final edge = Path()
        ..moveTo(x, -r)
        ..quadraticBezierTo(x, 0, x - side * r, 0)
        ..lineTo(m + side * top, 0)
        ..cubicTo(m + side * top * .44, 0, cx + side * neck, mid - waist, cx + side * neck, mid)
        ..cubicTo(cx + side * neck, mid + waist, m + side * low * .44, gap, m + side * low, gap)
        ..lineTo(x - side * r, gap)
        ..quadraticBezierTo(x, gap, x, gap + r);
      if (side > 0) {
        // The shaded side of the water, thin at both ends.
        final band = min(9.5, neck * .42 + 3);
        c.drawPath(
            Path()
              ..moveTo(m + top, 0)
              ..cubicTo(m + top * .44, 0, cx + neck, mid - waist, cx + neck, mid)
              ..cubicTo(cx + neck, mid + waist, m + low * .44, gap, m + low, gap)
              ..cubicTo(m + low * .44 - band * .5, gap, cx + neck - band, mid + waist * .92, cx + neck - band, mid)
              ..cubicTo(cx + neck - band, mid - waist * .92, m + top * .44 - band * .5, 0, m + top, 0),
            flat(p.shade));
      }
      _hole(c, a, p, size, edge, [edge], from: side < 0 ? 0 : 5);
    }
  }

  /// What is seen behind the page, with the shadow that the page throws on it.
  /// It falls in from above, and [from] the left only where the neck stands there: the screen itself throws none.
  void _hole(Canvas c, A4Colors a, FxColors p, Size size, Path hole, List<Path> edges, {double from = 0}) {
    final wide = Path.from(hole)..close();
    c
      ..save()
      ..clipRect(Rect.fromLTRB(0, -_corner, size.width, size.height * 3))
      ..drawPath(wide, flat(a.dark ? p.deep : p.shade))
      ..clipPath(wide)
      ..drawPath(wide.shift(Offset(from, 6)), flat(role.box(a)))
      ..restore();
    for (final e in edges) {
      c.drawPath(e, pen(mangaInk(a, p), 2.4, round: false));
    }
  }

  void _paintDrop(Canvas c, FxColors p, double w, double gap) {
    final s = min(10.0, gap * .22) * max(0, _drop.x);
    if (gap < 26 || s < 1) return;
    final u = lively ? _hop - _hop.floor() : .5, high = 4 * u * (1 - u), touch = clamp01(1 - high * 4.5), y = lerp(gap - s - 1, min(s * 2 + 4, gap - s), high), way = u < .5 ? 1.0 : -1.0;
    c.drawOval(Rect.fromCenter(center: Offset(w / 2, gap - 3), width: s * (3 - high * 1.6), height: 4), flat(p.deep));
    final even = 1 - touch * .38, tail = (1 - touch) * (1 - high) * 1.6;
    c
      ..save()
      ..translate(w / 2, y + s * (1 - even))
      ..scale(2 - even, even * way);
    // A ball that trails a tip behind it, up or down.
    final tip = s * (1 + tail), wide = s * .55 * (1 - min(1, tail)), path = Path()
      ..moveTo(0, tip)
      ..cubicTo(wide, tip, s, s * .55, s, 0)
      ..arcToPoint(Offset(-s, 0), radius: Radius.circular(s), clockwise: false)
      ..cubicTo(-s, s * .55, -wide, tip, 0, tip)
      ..close();
    cel(c, path, p, lw: 1.8, light: Offset(-s * .3, -s * .34 * way), line: p.ink);
    c.restore();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, gap = _gap;
    return Semantics(
      liveRegion: d.busy || d.done,
      label: gap > 0 || d.busy ? d.label : null,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: SizedBox(
            height: d.room,
            child: CustomPaint(
              painter: FxPainter(_paint, frame),
              child: d.label == null || gap < 34
                  ? const SizedBox(width: double.infinity)
                  : LayoutBuilder(builder: (context, size) {
                      final half = size.maxWidth / 2, from = half + (_torn ? 26 : 36);
                      return Stack(children: [
                        Positioned(
                          left: from,
                          right: 10,
                          top: 4,
                          height: gap - 8,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Transform.scale(
                              scale: back(clamp01((gap - 34) / 16)).clamp(0, 1.2),
                              alignment: Alignment.centerLeft,
                              child: Text(d.label!, maxLines: gap > 56 ? 2 : 1, overflow: TextOverflow.ellipsis, style: T.labelM.copyWith(color: role.onBox(c), fontWeight: FontWeight.w700)),
                            ),
                          ),
                        ),
                      ]);
                    }),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small page to pull on, for the film and the gallery.
class _Page extends StatefulWidget {
  const _Page(this.toy);
  final Toy toy;
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> with FxControl {
  final _pull = Spring(0, 380, 26);
  bool _held = false, _busy = false, _done = false;
  @override
  FxRole get role => widget.toy.role;

  @override
  void initState() {
    super.initState();
    _pull.x = _pull.to = widget.toy.value;
  }

  @override
  bool move(double dt) {
    if (!_held) _pull.step(dt);
    setState(() {});
    return !_held && !_pull.rests;
  }

  void _drag(DragUpdateDetails e) {
    _held = true;
    _pull.x = _pull.to = max(0, _pull.x + e.delta.dy / 84 * (_pull.x > 1 ? .4 : .9));
    setState(() => _done = false);
  }

  void _drop() {
    _held = false;
    if (_pull.x < 1 || _busy) {
      _pull.to = _busy ? .62 : 0;
      return wake();
    }
    setState(() => _busy = true);
    _pull.to = .62;
    wake();
    after(1.1, () {
      setState(() {
        _busy = false;
        _done = true;
      });
      _pull.to = 0;
      wake();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, ink = mangaInk(c, colors);
    Widget row(String a, String b) => Container(
          height: 34,
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 7),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(9)),
          child: Row(children: [Expanded(child: Text(a, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.labelL.copyWith(color: c.text))), Text(b, style: T.bodyS.copyWith(color: c.text2))]),
        );
    final now = PullData(_pull.x, busy: _busy, done: _done, label: _busy ? t('motion.film.looking') : (_pull.x >= 1 ? t('motion.film.letGo') : t('motion.film.pullDown')), role: role);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: _drag,
      onVerticalDragEnd: (_) => _drop(),
      onVerticalDragCancel: _drop,
      child: LayoutBuilder(
        builder: (context, size) => SizedBox(
          height: min(size.maxHeight, 236),
          child: Container(
            foregroundDecoration: _Frame(ink, 44, _pull.x * now.room),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: ColoredBox(
                color: c.canvas,
                child: Stack(children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 44 + _pull.x * now.room,
                    child: Column(children: [
                      Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 8), child: Row(children: [Text(t('motion.film.library'), style: T.titleM.copyWith(color: c.text)), const Spacer(), if (_done) Text(t('motion.film.justNow'), style: T.bodyS.copyWith(color: c.text2))])),
                      row('Alice in Wonderland', '12%'),
                      row('The Time Machine', t('motion.film.new')),
                    ]),
                  ),
                  Positioned(left: 0, right: 0, top: 44, child: MangaPullRefresh(now)),
                  SizedBox(height: 42, child: Row(children: [const SizedBox(width: 14), A4Icon(A4Icons.list, size: 20, color: c.icon), const Spacer(), A4Icon(A4Icons.search, size: 20, color: c.icon), const SizedBox(width: 14)])),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The outline of the bar and of the page under it.
class _Frame extends Decoration {
  const _Frame(this.ink, this.bar, this.gap);
  final Color ink;
  final double bar, gap;
  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _FramePainter(this);
}

class _FramePainter extends BoxPainter {
  _FramePainter(this.f);
  final _Frame f;
  @override
  void paint(Canvas c, Offset at, ImageConfiguration on) {
    final s = on.size!, all = RRect.fromRectAndRadius((at & s).deflate(1), const Radius.circular(15)), cut = 14.0 * clamp01(f.gap / 18);
    c
      ..save()
      ..clipPath(Path()
        ..addRect(Rect.fromLTRB(at.dx - 4, at.dy - 4, at.dx + s.width + 4, at.dy + f.bar - cut))
        ..addRect(Rect.fromLTRB(at.dx - 4, at.dy + f.bar + max(0, f.gap) + cut, at.dx + s.width + 4, at.dy + s.height + 4)))
      ..drawRRect(all, pen(f.ink, 2.4))
      ..restore();
  }
}
