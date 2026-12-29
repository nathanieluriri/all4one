import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import '../manga/small.dart' show Slots, freshWord;
import 'paint.dart';

final cartoonTabs = Control(
  Style.cartoon,
  'tabs',
  words: ['pon'],
  skins: [Skin<ChoiceData>(CartoonTabs.new)],
  film: Film(
    (toy) => ChoiceData([Option(t('motion.film.library'), icon: A4Icons.libraryBig), Option(t('motion.film.history'), icon: A4Icons.history), Option(t('motion.film.stats'), icon: A4Icons.chartLine), Option(t('motion.film.more'), icon: A4Icons.ellipsis)], toy.index, (i) => toy.index = i, role: toy.role),
    acts: [...tap(.05, x: .62, hold: .08), ...tap(1.7, x: .88, hold: .08)],
    shots: const [0, .1, .17, .21, .25, .32, .45, .7, 1.2, 1.6, 1.84, 1.9, 2.4],
    size: const Size(350, 210),
    width: 320,
  ),
);

/// Folders on a rail, and the open one is alive. Pick another and he drops back into the rail while the new one stands
/// up with his fists in the air, his legs kicking below if there is room for them. When the pages are swiped he sinks
/// with the finger, and the next one comes up.
class CartoonTabs extends StatefulWidget {
  const CartoonTabs(this.data, {super.key});
  final ChoiceData data;
  @override
  State<CartoonTabs> createState() => _CartoonTabsState();
}

/// How high things are: the bar with icons, with or without legs, and the strip of names in the library.
class _Size {
  const _Size(this.high, this.rail, this.awake, this.asleep, {this.legs = false, this.bar = true});

  /// Of all, from the bottom edge up to the top of the rail, and the two cards.
  final double high, rail, awake, asleep;
  final bool legs, bar;
  static const bar_ = _Size(76, 9, 63, 50), kicks = _Size(112, 45, 63, 50, legs: true), strip = _Size(48, 2, 43, 33, bar: false);
}

class _CartoonTabsState extends State<CartoonTabs> with FxControl, Painted {
  static const _over = 58.0;
  final _slots = Slots(), _inner = GlobalKey(), _scroll = ScrollController(), _gaze = Gaze(), _press = Spring(0, 520, 18);
  late int _on = d.index;
  int _was = -1;
  int? _down;
  double _k = _over, _seed = 0, _big = 1, _sunk = 0;
  bool _way = false, _said = true;
  _Size _s = _Size.bar_;

  ChoiceData get d => widget.data;
  @override
  FxRole get role => d.role;
  @override
  ArtBook get book => ArtBook.cartoon;
  @override
  List<String> get pictures => const ['tab-0', 'tab-1', 'puff', 'fist', 'shoe'];
  bool get _bar => d.options.any((o) => o.icon != null);

  @override
  void initState() {
    super.initState();
    d.along?.addListener(_swiped);
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _show(false) : null);
  }

  @override
  void didUpdateWidget(CartoonTabs old) {
    super.didUpdateWidget(old);
    if (old.data.along != d.along) {
      old.data.along?.removeListener(_swiped);
      d.along?.addListener(_swiped);
    }
    if (old.data.options.length != d.options.length) {
      _on = d.index;
      _was = -1;
      _k = _over;
      _sunk = 0;
      wake();
    } else if (d.index != old.data.index) {
      if (d.index != _on) _turn(d.index);
      _show(true);
    }
  }

  @override
  void dispose() {
    d.along?.removeListener(_swiped);
    _scroll.dispose();
    super.dispose();
  }

  void _swiped() {
    final v = d.along!.value;
    // While the pages run to a tab that was tapped, he is up already.
    if (_way) {
      _way = (v - _on).abs() > .001;
      return;
    }
    final i = v.round().clamp(0, d.options.length - 1);
    if (i != _on) setState(() => _turn(i, by: .6));
    _sunk = clamp01((v - i).abs() * 2);
    wake();
  }

  void _turn(int i, {double by = 1}) {
    _was = _on;
    _on = i;
    _sunk = 0;
    _seed = rnd(1000);
    _said = false;
    _k = lively ? 0 : _over;
    _gaze.rest();
    _big = lively ? strike() * by : 1;
    wake();
  }

  void _show(bool roll) {
    if (_bar || !_scroll.hasClients || !_scroll.position.hasContentDimensions) return;
    final r = _slots.of(d.index, _inner.currentContext?.findRenderObject()), p = _scroll.position;
    if (r == null) return;
    final to = (r.center.dx - p.viewportDimension / 2).clamp(p.minScrollExtent, p.maxScrollExtent);
    if ((to - p.pixels).abs() < 1) return;
    roll && lively ? _scroll.animateTo(to, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic) : _scroll.jumpTo(to);
  }

  void _pick(int i) {
    final same = i == _on;
    if (!same) {
      _way = d.along != null;
      setState(() => _turn(i));
    }
    d.onPick(i);
    if (!mounted) return;
    Haptic.tick();
    _hold(null);
    // He is up already, so he only jumps.
    if (same && lively) {
      _big = strike();
      _k = 3;
      wake();
    }
  }

  void _hold(int? i) {
    _down = i;
    _press.to = i == null ? 0 : 1;
    _look(i);
    wake();
  }

  void _look(int? i) {
    if (!lively) return;
    final root = _inner.currentContext?.findRenderObject(), me = _slots.of(_on, root), it = i == null || i == _on ? null : _slots.of(i, root);
    it == null || me == null ? _gaze.rest() : _gaze.watch(me.center, it.center, 50);
    wake();
  }

  void _pop() {
    Haptic.beat();
    final r = _slots.of(_on, context.findRenderObject());
    if (r == null || !lively) return;
    shout(r.topCenter);
    if (_s.bar && _big >= 1 && freshWord()) front.sfx('pon', Offset(r.center.dx, _s.high - _s.rail - 96), or: Offset(r.center.dx, _s.high + 30), size: 84, rot: -.06, life: .55);
  }

  @override
  bool move(double dt) {
    if (!lively) _k = _over;
    _k = min(_over, _k + dt * fps);
    if (!_said && _k >= 3) {
      _said = true;
      _pop();
    }
    if (_k > 30 && _k - dt * fps <= 30) _gaze.blink();
    _press.step(dt);
    _gaze.step(dt);
    return _k < _over || !_press.rests || !_gaze.rests;
  }

  double get _calm => _k >= _over ? 0 : 1 - span(_k, 36, _over);
  double get _bob => beat(_k / fps, .3) * _calm;
  double get _hit => _k >= _over ? 0 : ringing(_k - 3, 12) * min(1.2, _big);

  /// How high a card stands now, beside its usual height.
  double _tall(int i) {
    final give = _down == i ? 1 - .09 * _press.x : 1.0;
    if (i == _on) return (.45 + .55 * clamp01(_k / 3)) * (1 - .3 * _sunk) * (1 + (_s.bar ? .2 : .1) * _hit + .025 * _bob) * give;
    return (1 + (i == _was && _k < _over ? .14 * max(0, ringing(_k, 8, 1.2, 2.4)) : 0)) * give;
  }

  /// A card as wide as its name: its corners and the bump in the middle keep their shape, only the flat shoulders between
  /// them get longer.
  void _card(Toon t, String name, double x, double bottom, double width, double high, {double sx = 1, double sy = 1}) {
    final d = t.art.drawing(name), own = high * d.aspect;
    if (width <= own * 1.06) return t.place(name, x, bottom, own, sx: sx * width / own, sy: sy);
    const cap = .115, flat = .17;
    final c = t.c, more = width - own, left = x - width / 2, edge = t.edge;
    void slice(double from, double to, double x0, double x1) {
      final s = (x1 - x0) / (own * (to - from));
      c
        ..save()
        ..clipRect(Rect.fromLTRB(from == 0 ? x0 - edge - 1 : x0, bottom - high * sy * 1.2 - edge, to == 1 ? x1 + edge + 1 : x1, bottom + edge + 1), doAntiAlias: false)
        ..translate(x0 - own * from * s, bottom)
        ..scale(s, 1);
      t.place(name, 0, 0, own, sy: sy, ax: 0);
      c.restore();
    }

    final a = left + own * cap, b = a + own * (flat - cap) + more / 2, e = left + width - own * cap, f = e - own * (flat - cap) - more / 2;
    slice(0, cap, left, a);
    slice(cap, flat, a, b);
    slice(flat, 1 - flat, b, f);
    slice(1 - flat, 1 - cap, f, e);
    slice(1 - cap, 1, e, left + width);
  }

  void _draw(Toon t, Size size, List<Rect> cells, FxColors p, A4Colors theme) {
    final s = _s, rail = size.height - s.rail, k = _k, still = k >= _over, kick = sin(k / fps * pi * 2.1) * _calm, me = cells[_on.clamp(0, cells.length - 1)], x = me.center.dx, up = clamp01(k / 3) * (1 - .6 * _sunk);
    double wide(Rect r, double high, String name) => s.bar ? min(r.width - (name == 'tab-0' ? -2 : 6), high * t.art.drawing(name).aspect) : r.width - 3;
    if (s.legs) {
      for (final way in const [-1.0, 1.0]) {
        final q = max(0.0, kick * -way);
        t.leg(x + way * 11, rail - 4, x + way * (17 + q * 10), rail + 31 - q * 7, sag: way * 4, dir: way, w: 25, rot: q * .5);
      }
    }
    for (final (i, r) in cells.indexed) {
      if (i != _on) _card(t, 'tab-1', r.center.dx, rail + 2, wide(r, s.asleep, 'tab-1'), s.asleep, sy: _tall(i));
    }
    // The rail, over the feet of the sleepers and under the arms of the one who is up.
    if (s.bar) {
      final bar = s.legs ? RRect.fromRectAndRadius(Rect.fromLTRB(1.5, rail, size.width - 1.5, rail + 9), const Radius.circular(4.5)) : RRect.fromLTRBR(-20, rail, size.width + 20, rail + s.rail + 40, Radius.zero);
      t.shape(Path()..addRRect(bar), p.night ? p.deep : p.shade, lw: 2.2);
    } else {
      t.over(() => t.c.drawLine(Offset(-20, rail + 1), Offset(size.width + 20, rail + 1), pen(t.mark, 2)));
    }
    final high = s.awake, sy = _tall(_on), sx = 1 - .1 * _hit * (s.bar ? 1 : .3), w = wide(me, high, 'tab-0'), top = rail + 2 - high * sy;
    if (s.bar) {
      for (final way in const [-1.0, 1.0]) {
        final far = (x + way * (w / 2 + 8)).clamp(9.0, size.width - 9);
        t.arm('fist', x + way * w * .26 * sx, top + high * sy * .5, far, top + 4 - _bob * 4 + (1 - up) * 24, sag: way * 6, w: 19, turn: -way * .25, lw: 4.6);
      }
    }
    _card(t, 'tab-0', x, rail + 2, w, high, sx: sx, sy: sy);
    t.eyes('tab-0', x, rail + 2, high * t.art.drawing('tab-0').aspect, _gaze, sx: sx * (w <= high * 1.28 * 1.06 ? w / (high * t.art.drawing('tab-0').aspect) : 1), sy: sy);
    if (still) return;
    final big = s.bar ? 1.0 : .55;
    t.burst('puff', x, rail + 2, (k - 2) / 10, 2, r0: w * .56, r1: w * .8, size: 24 * big * _big, a0: -pi * .95, a1: -pi * .05, seed: _seed, spin: .3);
    if (_was >= 0 && _was < cells.length) t.burst('puff', cells[_was].center.dx, rail - s.asleep * .8, k / 8, 1, r0: 4, r1: 14, size: 19 * big, a0: -1.7, a1: -1.4, seed: 2);
  }

  Widget _tab(BuildContext context, int i, Option o) {
    final on = i == _on, bar = _bar;
    // On painted paper the letters are ink in every theme.
    final label = T.labelM.copyWith(color: toonInk, fontWeight: on ? FontWeight.w800 : FontWeight.w600);
    final Widget face = bar
        ? Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (!on) ...[A4Icon(o.icon!, size: 17, color: toonInk), const SizedBox(height: 1)],
              SizedBox(height: on ? 26 : 17, child: FittedBox(fit: BoxFit.scaleDown, child: Text(o.label, maxLines: 1, style: on ? label.copyWith(fontSize: 14) : label))),
            ]),
          )
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: SizedBox(
              height: on ? 22 : 24,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (o.icon != null) ...[A4Icon(o.icon!, size: 16, color: toonInk), const SizedBox(width: 5)],
                  Text(o.label, style: T.titleS.copyWith(color: toonInk, fontWeight: on ? FontWeight.w800 : FontWeight.w600)),
                  if (o.count != null) ...[const SizedBox(width: 6), Text('${o.count}', style: T.labelM.copyWith(color: toonInk.withValues(alpha: .75)))],
                ]),
              ),
            ),
          );
    return MouseRegion(
      onEnter: (_) => _look(i),
      onExit: (_) => _look(null),
      child: Touch(
        key: _slots[i],
        label: o.count == null ? o.label : '${o.label}, ${o.count}',
        selected: i == d.index,
        radius: 12,
        onTap: () => _pick(i),
        onDown: (_) => _hold(i),
        onCancel: () => _hold(null),
        child: SizedBox(
          height: double.infinity,
          width: bar ? double.infinity : null,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: bar ? 0 : 64),
            child: Align(
              widthFactor: bar ? null : 1,
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: EdgeInsets.only(bottom: _s.rail + (bar ? (on ? 6 : 4) : (on ? 3 : 1))),
                child: ListenableBuilder(
                  listenable: frame,
                  builder: (context, child) => Transform.translate(offset: Offset(0, (1 - _tall(i)) * (on ? _s.awake * .3 : _s.asleep * .45)), child: child),
                  child: face,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.c, p = colors;
    return LayoutBuilder(builder: (context, room) {
      _s = !_bar ? _Size.strip : (room.maxHeight < _Size.kicks.high ? _Size.bar_ : _Size.kicks);
      final tabs = [for (final (i, o) in d.options.indexed) _tab(context, i, o)];
      Widget line(Widget child) => CustomPaint(
            key: _inner,
            painter: FxPainter((c, size) {
              final art = this.art, root = _inner.currentContext?.findRenderObject(), cells = [for (var i = 0; i < d.options.length; i++) ?_slots.of(i, root)];
              if (art == null || cells.length < d.options.length) return;
              Toon.draw(c, art, dark: theme.dark, edge: 1.7, draw: (t) => _draw(t, size, cells, p, theme));
            }, frame),
            child: child,
          );
      return SizedBox(
        height: min(room.maxHeight, _s.high),
        child: _bar
            ? line(Row(children: [for (final t in tabs) Expanded(child: t)]))
            : SingleChildScrollView(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                child: line(ConstrainedBox(constraints: BoxConstraints(minWidth: room.hasBoundedWidth ? room.maxWidth : 0), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 7), child: Row(children: tabs)))),
              ),
      );
    });
  }
}
