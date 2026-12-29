import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import 'small.dart';

final mangaTabs = Control(
  Style.manga,
  'tabs',
  skins: [Skin<ChoiceData>(MangaTabs.new)],
  film: Film(
    (toy) => ChoiceData([Option(t('motion.film.library'), icon: A4Icons.libraryBig), Option(t('motion.film.history'), icon: A4Icons.history), Option(t('motion.film.stats'), icon: A4Icons.chartLine), Option(t('motion.film.more'), icon: A4Icons.ellipsis)], toy.index, (i) => toy.index = i, role: toy.role),
    acts: tap(.05, x: .62, hold: .07),
    shots: const [0, .14, .18, .22, .27, .33, .4, .5, .7, 1.1],
    size: const Size(330, 170),
    width: 300,
  ),
);

/// One line of ink runs along the bar and climbs over the tab that is open. When another one is picked the raised part
/// itself slides there, stretched by its speed, and lands with wedges above it and dust at the foot it came from. With a
/// finger on the pages it follows the finger.
class MangaTabs extends StatefulWidget {
  const MangaTabs(this.data, {super.key});
  final ChoiceData data;
  @override
  State<MangaTabs> createState() => _MangaTabsState();
}

class _MangaTabsState extends State<MangaTabs> with FxControl {
  final _slots = Slots(), _inner = GlobalKey(), _scroll = ScrollController();
  late final _at = Spring(d.index.toDouble(), 320, 23);
  final _hop = Spring(0, 420, 13);
  bool _way = false, _hurt = false;
  double _dir = 1, _from = 0;
  int? _down;

  ChoiceData get d => widget.data;
  @override
  FxRole get role => d.role;
  int get _n => d.options.length;
  bool get _bar => d.options.any((o) => o.icon != null);

  @override
  void initState() {
    super.initState();
    d.along?.addListener(_swiped);
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _show(false) : null);
  }

  @override
  void didUpdateWidget(MangaTabs old) {
    super.didUpdateWidget(old);
    if (old.data.along != d.along) {
      old.data.along?.removeListener(_swiped);
      d.along?.addListener(_swiped);
    }
    if (old.data.options.length != _n) {
      _at.x = _at.to = d.index.toDouble();
      _at.v = 0;
      _way = false;
      wake();
    } else if (d.index != old.data.index && _at.to != d.index) {
      // The pages were swiped: the raised part is on its way there under the finger already.
      if (d.along != null && !_way && (d.along!.value - d.index).abs() > .001) return _show(true);
      _go(d.index);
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
    // While it runs to a tab that was tapped, the pages come after it.
    if (_way) return;
    if ((v - _at.x).abs() < .0005) return;
    _at.v = ((v - _at.x) * 14).clamp(-4, 4);
    _dir = (v - _at.x).sign;
    _at.to = v;
    if (v != v.roundToDouble()) _at.x = v;
    wake();
  }

  void _go(int i) {
    _dir = i < _at.x ? -1 : 1;
    _from = _at.x;
    _at.to = i.toDouble();
    _way = _hurt = true;
    _hop.x = -4;
    wake();
    _show(true, i);
  }

  /// Rolls a long row so that the open tab and a bit of its neighbours are seen.
  void _show(bool roll, [int? to]) {
    if (_bar || !_scroll.hasClients || !_scroll.position.hasContentDimensions) return;
    final r = _slots.of(to ?? d.index, _inner.currentContext?.findRenderObject()), p = _scroll.position;
    if (r == null) return;
    final at = (r.center.dx - p.viewportDimension / 2).clamp(p.minScrollExtent, p.maxScrollExtent);
    if ((at - p.pixels).abs() < 1) return;
    roll && lively ? _scroll.animateTo(at, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic) : _scroll.jumpTo(at);
  }

  void _pick(int i) {
    final same = i == d.index;
    if (!same) _go(i);
    d.onPick(i);
    if (!mounted) return;
    Haptic.tick();
    _down = null;
    if (same) {
      _hop.x = -4;
      wake();
      if (strike() != 0) _wedges(.7);
    }
  }

  void _wedges(double by) {
    final r = _slots.at(_at.to, _n, context.findRenderObject());
    if (r != null) front.sized(by).ticks(Offset(r.center.dx, _top - 1), dir: -pi / 2 + rnd(-.1, .1), r: 5, len: 14, fan: .5, life: .42);
  }

  /// The upper edge of the raised part, in our own box.
  double get _top => _bar ? 3 : 5;

  void _land() {
    Haptic.beat();
    _hop.x = -5;
    if (strike() == 0) return;
    final r = _slots.at(_at.to, _n, context.findRenderObject());
    if (r == null) return;
    // Under names it stays low and small, so that the neighbour can still be read.
    final bar = _bar, dir = _dir, foot = Offset(r.center.dx - dir * (r.width / 2 + 7), bar ? 12 : r.bottom - 1), far = min(1.25, .8 + (_at.to - _from).abs() * .15), f = front.sized(bar ? far : far * .72);
    _wedges(far);
    f
      ..puff(foot, size: 8, n: 4, v: Offset(-dir * 24, bar ? -10 : -1), life: .6)
      ..lines(Offset(r.center.dx - dir * r.width / 2, bar ? 13 : r.bottom - 5), n: bar ? 4 : 3, dir: dir > 0 ? pi : 0, len: 36, spread: bar ? 5 : 3);
    after(.09, () => f.puff(foot + Offset(-dir * 11, bar ? 0 : 2), size: 5.4, n: 3, v: Offset(-dir * 18, bar ? -4 : 2), life: .5));
  }

  @override
  bool move(double dt) {
    final x = _at.step(dt);
    _hop.step(dt);
    if (_hurt && (x - _at.to).abs() < .03) {
      _hurt = false;
      if (lively) _land();
    }
    if (_way && !_hurt && (d.along == null || (d.along!.value - _at.to).abs() < .001)) _way = false;
    return !_at.rests || !_hop.rests;
  }

  /// How much of the raised part stands under tab [i].
  double _up(int i) => clamp01(1 - (_at.x - i).abs());

  /// Whether it is the bar at the bottom of the app, which goes on to the edges of the screen. Elsewhere it is a card.
  bool _docked(Size size) {
    final o = spot, wide = stage.size;
    return o != null && !wide.isEmpty && o.dx < 20 && o.dy + size.height + stage.safe.bottom > wide.height - 2;
  }

  void _paint(Canvas c, Size size) {
    final root = _inner.currentContext?.findRenderObject(), r = _slots.at(_at.x, _n, root), first = _slots.of(0, root), last = _slots.of(_n - 1, root);
    if (r == null || first == null || last == null) return;
    final a = context.c, p = colors, ink = mangaInk(a, p), tab = flat(role.box(a)), v = _at.v * r.width, more = min(46.0, v.abs() * .07), bar = _bar, card = bar && !_docked(size), gap = card ? 1.0 : (bar ? 3.0 : 1.0);
    // It gets longer behind, but never past the ends of the row.
    final left = max(first.left, r.left - (v > 0 ? more : 0)) + gap, right = min(last.right, r.right + (v < 0 ? more : 0)) - gap, top = _top + min(0, _hop.x * .7) + max(0, _hop.x * .5);
    if (card) {
      final box = RRect.fromLTRBR(1, 13, size.width - 1, size.height - 1, const Radius.circular(12)), up = RRect.fromLTRBAndCorners(left, top, right, size.height - 1, topLeft: Radius.circular(left < 6 ? 12 : 9), topRight: Radius.circular(right > size.width - 6 ? 12 : 9), bottomLeft: Radius.circular(left < 6 ? 12 : 0), bottomRight: Radius.circular(right > size.width - 6 ? 12 : 0));
      final all = Path.combine(PathOperation.union, Path()..addRRect(box), Path()..addRRect(up));
      c
        ..drawPath(all.shift(const Offset(3, 3.5)), flat(a.dark ? p.deep : p.shade))
        ..drawPath(all, flat(a.dark ? a.surface3 : a.surface))
        ..drawRRect(up, tab)
        ..drawPath(all, pen(ink, 2));
      return;
    }
    // The line lies on top of the bar at the bottom of the app, and under the names in the library.
    final base = bar ? 13.0 : size.height - 1, q = min(11.0, (base - top) * .55), foot = min(6.0, (base - top) * .4);
    final hump = Path()
      ..moveTo(left - foot, base)
      ..quadraticBezierTo(left, base, left, base - foot)
      ..lineTo(left, top + q)
      ..quadraticBezierTo(left, top, left + q, top)
      ..lineTo(right - q, top)
      ..quadraticBezierTo(right, top, right, top + q)
      ..lineTo(right, base - foot)
      ..quadraticBezierTo(right, base, right + foot, base);
    if (bar) c.drawRect(Rect.fromLTRB(left, base - 1, right, size.height + stage.safe.bottom), tab);
    c
      ..drawPath(Path.from(hump)..close(), tab)
      ..drawPath(hump, pen(ink, 2));
    // In the library it is one stroke of the pen that runs out thin at both ends of what can be seen of the row.
    final roll = !bar && _scroll.hasClients ? _scroll.position : null, from = bar ? -20.0 : roll?.pixels ?? 0, to = bar ? size.width + 20 : from + (roll?.viewportDimension ?? size.width);
    void run(double foot, double end) {
      final long = (end - foot).abs(), thin = bar ? 0.0 : min(long, 44.0), knee = foot + (end - foot).sign * (long - thin);
      c.drawPath(poly([Offset(foot, base - 1), Offset(knee, base - 1), Offset(end, base - (bar ? 1 : 0)), if (bar) Offset(end, base + 1), Offset(knee, base + 1), Offset(foot, base + 1)]), flat(ink));
    }

    if (left - foot > from) run(left - foot, from);
    if (right + foot < to) run(right + foot, to);
  }

  Widget _tab(BuildContext context, int i, Option o) {
    final c = context.c, on = i == d.index, bar = _bar;
    final face = bar
        ? Column(mainAxisSize: MainAxisSize.min, children: [
            A4Icon(o.icon!, color: on ? role.onBox(c) : c.text2),
            const SizedBox(height: 3),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 5), child: FittedBox(fit: BoxFit.scaleDown, child: Text(o.label, maxLines: 1, style: T.labelM.copyWith(color: on ? role.onBox(c) : c.text2, fontWeight: on ? FontWeight.w700 : null)))),
          ])
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (o.icon != null) ...[A4Icon(o.icon!, size: 18), const SizedBox(width: 6)],
              Text(o.label, style: T.titleS.copyWith(color: on ? role.onBox(c) : c.text2)),
              if (o.count != null) ...[const SizedBox(width: 6), Text('${o.count}', style: T.labelM.copyWith(color: on ? role.onBox(c) : c.text3))],
            ]),
          );
    return Touch(
      key: _slots[i],
      label: o.count == null ? o.label : '${o.label}, ${o.count}',
      selected: on,
      radius: 12,
      gap: -3,
      onTap: () => _pick(i),
      onDown: (_) {
        _down = i;
        _hop.x = i == d.index ? 2 : _hop.x;
        wake();
      },
      onCancel: () {
        _down = null;
        wake();
      },
      child: SizedBox(
        height: double.infinity,
        child: ListenableBuilder(
          listenable: frame,
          builder: (context, child) => Transform.translate(offset: Offset(0, (bar ? 9 : 3) - _up(i) * (bar ? 5 : 1.5) + _up(i) * _hop.x * .6 + (_down == i ? 1.5 : 0)), child: child),
          child: Center(child: face),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bar = _bar, tabs = [for (final (i, o) in d.options.indexed) _tab(context, i, o)];
    Widget line(Widget child) => CustomPaint(key: _inner, painter: FxPainter((c, size) => _paint(c, size), Listenable.merge([frame, _scroll])), child: child);
    return LayoutBuilder(
      builder: (context, room) => SizedBox(
        height: room.hasBoundedHeight && room.maxHeight < 100 ? room.maxHeight : (bar ? 76 : 48),
        child: bar
            ? line(Row(children: [for (final t in tabs) Expanded(child: t)]))
            : SingleChildScrollView(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                child: line(ConstrainedBox(constraints: BoxConstraints(minWidth: room.hasBoundedWidth ? room.maxWidth : 0), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 7), child: Row(children: tabs)))),
              ),
      ),
    );
  }
}
