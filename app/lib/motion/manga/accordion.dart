import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';

final mangaAccordion = Control(
  Style.manga,
  'accordion',
  words: ['shu', 'basa', 'pachin'],
  skins: [Skin<FoldData>(MangaAccordion.new)],
  film: Film(
    (toy) => FoldData(t('motion.film.part'), sub: t('common.chapters', {'n': 3}), open: toy.on, onTap: () => toy.on = !toy.on, role: toy.role, child: const _Chapters()),
    acts: [...tap(.05, y: .5, hold: .08), ...tap(1.5, y: .13, hold: .08)],
    shots: const [0, .16, .2, .24, .3, .36, .42, .5, .7, 1, 1.62, 1.7, 1.76, 1.86, 2.1],
    size: const Size(330, 330),
    width: 256,
  ),
);

class _Chapters extends StatelessWidget {
  const _Chapters();
  @override
  Widget build(BuildContext context) => Column(children: [
        for (final (a, b) in const [('1. Down the Rabbit-Hole', 12), ('2. The Pool of Tears', 11), ('3. A Caucus-Race', 9)])
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            child: Row(children: [
              Expanded(child: Text(a, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.labelL.copyWith(color: context.c.text))),
              Text(t('voice.time.bare.minutes', {'n': b}), style: T.bodyS.copyWith(color: context.c.text3)),
            ]),
          ),
      ]);
}

enum _Beat { calm, crack, whip }

/// A card that cracks open at its lower edge, flies up like a cape in the wind and lies down flat, with its rows running
/// in from the side. Shutting it snaps, at the moment the flap meets the head.
class MangaAccordion extends StatefulWidget {
  const MangaAccordion(this.data, {super.key});
  final FoldData data;
  @override
  State<MangaAccordion> createState() => _MangaAccordionState();
}

class _MangaAccordionState extends State<MangaAccordion> with FxControl {
  late final _open = Spring(d.open ? 1 : 0, 340, 17);
  late final _turn = Spring(d.open ? 1 : 0, 420, 16), _rows = Spring(1, 210, 21);
  final _cape = Spring(0, 260, 11), _crack = Spring(0, 420, 14), _lean = Spring(0, 300, 14), _give = Spring(1, 520, 15), _spin = Spring(0, 380, 22);
  final _head = GlobalKey(), _body = GlobalKey();
  _Beat _beat = _Beat.calm;
  bool _snap = false;
  int _go = 0;

  FoldData get d => widget.data;
  @override
  FxRole get role => d.role;

  double get _top => (_head.currentContext?.findRenderObject() as RenderBox?)?.size.height ?? 48;
  double get _full => (_body.currentContext?.findRenderObject() as RenderBox?)?.size.height ?? 0;

  /// How much of the open list is worth throwing things at: a long one ends far below the screen.
  double get _seen => min(_full, 260);

  @override
  void didUpdateWidget(MangaAccordion old) {
    super.didUpdateWidget(old);
    if (d.open != old.data.open) d.open ? _unfold() : _shut();
  }

  void _unfold() {
    final go = ++_go;
    _snap = false;
    _open.to = _turn.to = 1;
    if (!lively) {
      _beat = _Beat.calm;
      _rows.x = _rows.to = 1;
      return wake();
    }
    strike();
    Haptic.tick();
    _beat = _Beat.crack;
    _open.x = max(_open.x, 0);
    _crack.x = _crack.to = 1;
    _spin
      ..x = .3
      ..to = 1;
    _rows.x = _rows.to = 0;
    wake();
    final s = box!, mid = Offset(s.width / 2, _top);
    front
      ..windSpear(mid + const Offset(-14, 6), dir: -1, len: 60 + s.width * .34, thick: 9, life: .13)
      ..windSpear(mid + const Offset(14, 6), len: 60 + s.width * .34, thick: 9, life: .13)
      ..shards(mid + const Offset(0, 14), n: 3, speed: 95, size: 5, dir: pi / 2, arc: .9, grav: 240, life: .16)
      ..sfx('shu', Offset(s.width / 2 - 20, -30), size: 92, rot: -.14, life: .1);
    after(.07, () => go == _go ? _whip(go) : null);
  }

  void _whip(int go) {
    final s = box!, mid = s.width / 2, low = _top + _seen, u = min(1.0, 200 / max(120, low));
    Haptic.beat();
    _beat = _Beat.whip;
    _crack.x = _crack.to = _spin.to = 0;
    _open
      ..x = .9
      ..v = 3;
    _cape.x = 1.45;
    _lean.x = -20 * u;
    wake();
    shout(Offset(mid, 0));
    for (final side in const [-1.0, 1.0]) {
      // Below the last row: its words come while the air still turns.
      front.capeVortex(Offset(mid + side * (mid - 54), low + 24), dir: side, size: .92, life: .22);
    }
    _wedges(mid, low);
    front.sfx('basa', Offset(mid + 6, -38), or: Offset(mid + 6, low + 40), size: 148, rot: -.06, life: .36);
    after(.12, () => go == _go ? _settle(go) : null);
  }

  /// Heavy wedges that shoot off the corners of the cape.
  void _wedges(double mid, double low) {
    final by = front.scale, tone = colors.accent, jig = rnd(-.07, .07);
    final all = [
      for (final side in const [-1.0, 1.0]) ...[
        (at: Offset(mid + side * (mid - 6), 20), a: -pi / 2 + side * (.71 + jig), l: 54.0, w: 15.0),
        (at: Offset(mid + side * (mid - 2), 42), a: -pi / 2 + side * (1.05 - jig), l: 36.0, w: 10.0),
        (at: Offset(mid + side * 34, low + 12), a: pi / 2 - side * .48, l: 36.0, w: 11.0),
      ],
    ];
    front.add(.24, (c, k, t) {
      final s = back(clamp01(t / .06)) * fall(k, .5) * by;
      if (s < .08) return;
      for (final q in all) {
        final tip = q.at + polar(q.a, q.l * s), side = polar(q.a + pi / 2, q.w * .5 * s);
        c.drawPath(poly([q.at, tip + side, tip - side]), flat(tone));
      }
    }, loud: true);
  }

  void _settle(int go) {
    final s = box!, w = s.width, top = _top, low = top + _seen, rows = _items;
    _beat = _Beat.calm;
    _cape.to = 0;
    _rows.to = 1;
    wake();
    front
      ..puff(Offset(w + 14, top + 6), size: 9, n: 3, v: const Offset(22, -8), life: .34)
      ..puff(Offset(w + 18, low - 26), size: 10.5, n: 3, v: const Offset(28, 4), life: .36)
      ..puff(Offset(w - 4, low + 14), size: 7.5, n: 2, v: const Offset(16, 12), life: .34);
    final n = min(6, rows == null ? (_seen / 42).round() : rows.length), step = n == 0 ? 0.0 : _seen / n;
    for (var i = 0; i < n; i++) {
      after(i * .032, () {
        if (go != _go) return;
        final y = top + step * (i + .5);
        front
          ..lines(Offset(6, y), n: 4, len: 70, spread: 7, life: .2)
          ..lines(Offset(w - 6, y), n: 3, dir: 0, len: 56, spread: 7, life: .2);
      });
    }
    after(.22, () {
      if (go != _go) return;
      front
        ..kira(const Offset(-8, 4), r: 13, life: .78, edge: colors.ink)
        ..kira(Offset(w + 8, 18), r: 10, life: .72, edge: colors.ink)
        ..kira(Offset(w + 8, low - 4), r: 16, life: .88, edge: colors.ink);
      after(.06, () => front.kira(Offset(w - 10, low + 14), r: 8.5, life: .64, edge: colors.ink));
    });
  }

  void _shut() {
    _go++;
    _beat = _Beat.calm;
    _open.to = _turn.to = 0;
    _crack.to = _spin.to = 0;
    _rows.to = 1;
    if (lively) {
      strike();
      _cape.x = -.35;
      _open.v = -5;
      _snap = true;
    }
    wake();
  }

  /// The flap has met the head.
  void _clap() {
    _snap = false;
    Haptic.beat();
    _give.x = .78;
    final w = box!.width, top = _top;
    shout(Offset(w / 2, top));
    front
      ..donut(Offset(w / 2, top + 10), r: 24, v: const Offset(0, 16), life: .7, tilt: 0)
      ..ticks(Offset(w + 4, top / 2), dir: 0, n: 3, r: 6, len: 12, fan: .45, life: .34)
      ..ticks(Offset(-4, top / 2), dir: pi, n: 3, r: 6, len: 12, fan: .45, life: .34)
      ..puff(Offset(8, top + 2), size: 7, n: 3, v: const Offset(-26, -4), life: .5)
      ..puff(Offset(w - 8, top + 2), size: 7, n: 3, v: const Offset(26, -4), life: .5)
      ..sfx('pachin', Offset(w / 2 + 6, -26), or: Offset(w / 2 + 6, top + 44), size: 96, rot: -.06, life: .5);
  }

  @override
  bool move(double dt) {
    if (!lively) {
      _beat = _Beat.calm;
      _snap = false;
    }
    if (_beat != _Beat.crack) _open.step(dt);
    var rests = _open.rests && _beat == _Beat.calm;
    if (_open.x < 0 && _open.to == 0) {
      _open
        ..x = 0
        ..v = 0;
      if (_snap) _clap();
    }
    for (final s in [_turn, _cape, _crack, _lean, _give, _spin, _rows]) {
      s.step(dt);
      rests &= s.rests;
    }
    return !rests;
  }

  /// The outline: calm at rest, bent while it cracks open, a cape while it flies.
  Path _shape(Size s, double by) {
    final w = s.width, h = s.height + by * 8, cp = _cape.x.clamp(-.5, 1.5) * clamp01((s.height - _top) / 85), cr = _crack.x.clamp(0.0, 1.2), mx = w / 2, r = 14.0;
    if (cr > .15 && cp.abs() < .15) {
      final low = 10 * cr;
      return Path()
        ..moveTo(r, 0)
        ..quadraticBezierTo(mx, 5 * cr, w - r, 0)
        ..quadraticBezierTo(w, 0, w, r)
        ..lineTo(w, h - r)
        ..quadraticBezierTo(w, h, w - r, h + low * .4)
        ..quadraticBezierTo(mx, h + low, r, h + low * .4)
        ..quadraticBezierTo(0, h, 0, h - r)
        ..lineTo(0, r)
        ..quadraticBezierTo(0, 0, r, 0)
        ..close();
    }
    final tl = -12 * cp, tr = w + 12 * cp, bl = 6 * cp, br = w + 12 * cp, sl = 22 * cp, sr = 26 * cp;
    return Path()
      ..moveTo(tl + r, 0)
      ..quadraticBezierTo(mx, 7 * cp, tr - r, 0)
      ..quadraticBezierTo(tr, 0, tr, r)
      ..cubicTo(tr - sr * .65, h * .34, br + sr * .45, h * .7, br, h - r)
      ..quadraticBezierTo(br, h, br - r, h)
      ..quadraticBezierTo(mx, h + 16 * cp, bl + r, h)
      ..quadraticBezierTo(bl, h, bl, h - r)
      ..cubicTo(bl + sl * .45, h * .68, tl + sl * .95, h * .36, tl, r)
      ..quadraticBezierTo(tl, 0, tl + r, 0)
      ..close();
  }

  double get _over => max(0, _open.x - 1) * 6;

  void _paint(Canvas c, Size s) {
    final a = context.c, p = colors, path = _shape(s, _over), top = _top, cp = max(0.0, _cape.x) * clamp01((s.height - top) / 85);
    behind(c);
    c
      ..drawPath(path.shift(const Offset(3.5, 4.5)), flat(a.dark ? p.deep : p.shade))
      ..drawPath(path, flat(a.dark ? a.surface3 : a.surface))
      ..save()
      ..clipPath(path);
    if (_on) {
      final hy = top + 4 * cp, w = s.width;
      c.drawPath(
          Path()
            ..moveTo(-20, -10)
            ..lineTo(w + 20, -10)
            ..lineTo(w + 20, hy)
            ..quadraticBezierTo(w / 2, hy - 9 * cp, -20, hy)
            ..close(),
          flat(role.main(a)));
      if (cp > .12) {
        final fold = Path()
          ..moveTo(-12 * cp, hy - 2)
          ..quadraticBezierTo(33 * cp, s.height * .55, 42 * cp, s.height + 6)
          ..lineTo(-12, s.height + 6)
          ..close();
        c
          ..drawPath(fold, flat(p.shade))
          ..drawPath(fold, pen(p.ink, 2.2));
      }
    }
    c.restore();
  }

  /// The head is filled until the flap has snapped shut.
  bool get _on => (d.open || _open.x > 0) && _beat != _Beat.crack;

  void _ink(Canvas c, Size s) {
    final a = context.c, p = colors, ink = mangaInk(a, p), top = _top;
    final path = _shape(s, _over);
    if (s.height > top + 3 && _beat != _Beat.crack) {
      c
        ..save()
        ..clipPath(path)
        ..drawLine(Offset(-20, top), Offset(s.width + 20, top), pen(ink, 1.8 * clamp01((s.height - top) / 12)))
        ..restore();
    }
    c.drawPath(path, pen(ink, 2.2));
    if (_crack.x > .15) {
      final x = s.width / 2, y = s.height + 5 * _crack.x, zig = Path()
        ..moveTo(x - 12, y - 13)
        ..lineTo(x + 2, y - 2)
        ..lineTo(x - 8, y + 5)
        ..lineTo(x + 7, y + 17);
      c
        ..drawPath(zig, pen(a.dark ? p.deep : p.shade, 6))
        ..drawPath(zig, pen(ink, 2.8));
    }
  }

  void _chevron(Canvas c, Size s) {
    final a = context.c, p = colors, tone = _on ? role.onMain(a) : mangaInk(a, p);
    c.translate(s.width / 2, s.height / 2);
    final spin = _spin.x;
    if (spin > .05) {
      c
        ..save()
        ..rotate(stage.now * 9)
        ..drawArc(Rect.fromCircle(center: Offset.zero, radius: 17 * spin), .5, 4.7, false, pen(p.accent, 4 * spin))
        ..save()
        ..rotate(.5)
        ..translate(17 * spin, 0)
        ..drawPath(poly([Offset(-8 * spin, 1), Offset(8 * spin, 1), Offset(-1, -11 * spin)]), flat(p.accent))
        ..restore()
        ..restore();
    }
    c
      ..rotate(_turn.x * pi)
      ..drawPath(
          Path()
            ..moveTo(-5.4, -2.6)
            ..lineTo(0, 2.8)
            ..lineTo(5.4, -2.6),
          pen(tone, 3));
  }

  /// The rows, if they can be told apart: then they run in one by one.
  List<Widget>? get _items => switch (d.child) { Column(:final children) => children, _ => null };

  Widget _cascade(Widget child, int i, int n) => ListenableBuilder(
        listenable: frame,
        builder: (context, child) {
          final wait = min(i, 8) * .09, k = _rows.rests ? 1.0 : clamp01((_rows.x * 1.75 - wait) / 1);
          return Visibility.maintain(
            visible: _rows.x > .01 && _rows.x * 1.75 >= wait || _rows.rests && _rows.x == 1,
            child: Transform.translate(offset: Offset(-(1 - back(k)) * 46, 0), child: child),
          );
        },
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final head = Touch(
      key: _head,
      radius: 14,
      onTap: d.onTap,
      onDown: (_) {
        _give.to = .94;
        wake();
      },
      onCancel: () {
        _give.to = 1;
        wake();
      },
      onUp: (_) {
        _give.to = 1;
        wake();
      },
      label: d.sub == null ? d.title : '${d.title}, ${d.sub}',
      child: ListenableBuilder(
        listenable: frame,
        builder: (context, _) {
          final ink = _on ? role.onMain(c) : c.text;
          return ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 7, 12, 7),
              child: Row(children: [
                Expanded(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.title, maxLines: 3, overflow: TextOverflow.ellipsis, style: T.titleM.copyWith(color: ink, fontWeight: FontWeight.w700)),
                    if (d.sub != null) Text(d.sub!, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.bodyS.copyWith(color: _on ? ink : c.text2)),
                  ]),
                ),
                const SizedBox(width: 8),
                CustomPaint(size: const Size(28, 28), painter: FxPainter(_chevron, frame)),
              ]),
            ),
          );
        },
      ),
    );
    final items = _items;
    final rows = items == null ? _cascade(d.child, 0, 1) : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, w) in items.indexed) i < 14 ? _cascade(w, i, items.length) : w]);
    return ListenableBuilder(
      listenable: frame,
      builder: (context, _) {
        final f = _beat == _Beat.crack ? 0.0 : clamp01(_open.x);
        return Transform(
          transform: (_lean.x == 0 ? Matrix4.identity() : (Matrix4.identity()
            ..setEntry(3, 2, 1 / 580)
            ..rotateX(_lean.x * pi / 180)))
            ..scaleByDouble(1 + (1 - _give.x) * .06, _give.x, 1, 1),
          alignment: Alignment.topCenter,
          transformHitTests: false,
          child: CustomPaint(
            painter: FxPainter(_paint, frame),
            foregroundPainter: FxPainter(_ink, frame),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              MergeSemantics(child: Semantics(expanded: d.open, child: head)),
              if (d.open || f > 0)
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(12.5)),
                  child: Align(alignment: Alignment.topCenter, heightFactor: f, child: ExcludeSemantics(excluding: !d.open, child: ExcludeFocus(excluding: !d.open, child: KeyedSubtree(key: _body, child: rows)))),
                ),
            ]),
          ),
        );
      },
    );
  }
}
