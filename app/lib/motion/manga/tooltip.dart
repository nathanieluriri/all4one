import 'dart:math';

import '../../data/lang.dart';
import '../../ui/widgets.dart' show IconBtn;
import '../kit.dart';
import 'small.dart';

final mangaTooltip = Control(
  Style.manga,
  'tooltip',
  words: ['kachi'],
  leave: .22,
  skins: [Skin<TipData>(MangaTooltip.new)],
  film: Film(
    (_) => 0,
    acts: tap(.05, hold: .75),
    shots: const [0, .58, .62, .66, .72, .82, 1, 1.3, 2.33, 2.4],
    size: const Size(300, 300),
    show: (context, toy) => IconBtn(A4Icons.bookmark, t('common.markPage'), () {}, box: 48),
  ),
);

/// A balloon that springs out of what it explains, with a ring off it and puffs on both sides. It stands above, or below
/// when there is no room, and its tail always points at the thing.
class MangaTooltip extends StatefulWidget {
  const MangaTooltip(this.data, {super.key});
  final TipData data;
  @override
  State<MangaTooltip> createState() => _MangaTooltipState();
}

class _MangaTooltipState extends State<MangaTooltip> with FxControl {
  final _pop = Spring(0, 460, 15), _shut = Spring(1, 460, 34);
  Rect _box = Rect.zero;

  TipData get d => widget.data;
  @override
  FxRole get role => FxRole.read;

  @override
  void initState() {
    super.initState();
    d.leaving.addListener(_turn);
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _open() : null);
  }

  @override
  void dispose() {
    d.leaving.removeListener(_turn);
    super.dispose();
  }

  void _turn() {
    _shut.to = d.leaving.value ? 0 : 1;
    wake();
  }

  bool get _over => _box.bottom <= d.from.top;

  void _open() {
    _pop.to = 1;
    wake();
    if (strike() == 0) return;
    after(.09, () {
      if (d.leaving.value) return;
      final b = _box, up = _over ? -1.0 : 1.0, root = Offset(d.from.center.dx.clamp(b.left + 14, b.right - 14), _over ? d.from.top - 1 : d.from.bottom + 1), f = front.sized(.8), dust = front.sized(1.05);
      Haptic.tick();
      dust
        ..puff(Offset(b.left - 14, b.center.dy - 6), size: 8, n: 4, v: const Offset(-16, -10), life: .8)
        ..puff(Offset(b.right + 16, b.center.dy + 6), size: 8, n: 4, v: const Offset(16, -6), life: .8);
      f
        ..puff(Offset(b.left - 10, b.bottom - 2), size: 5, n: 3, v: const Offset(-12, 4), life: .5)
        ..ticks(Offset(b.right + 2, b.top - 5), dir: -.95, r: 5, len: 15, fan: .36, life: .48)
        ..ring(root, rx: 22, ry: 5, life: .45, w: 3);
      // The hint is there to be read, so the word needs a place of its own.
      final room = up < 0 ? b.top - stage.safe.top : stage.size.height - stage.safe.bottom - b.bottom;
      if (room > 58 && freshWord()) front.sfx('kachi', Offset(b.center.dx + 8, up < 0 ? b.top - 33 : b.bottom + 34), size: 70, rot: -.08, life: .6, look: WordLook.hollow);
    });
  }

  @override
  bool move(double dt) {
    _pop.step(dt);
    _shut.step(dt);
    return !_pop.rests || !_shut.rests;
  }

  void _paint(Canvas c, Size s) {
    final a = context.c, p = colors, x = (d.from.center.dx - _box.left).clamp(18.0, max(18.0, s.width - 18)), over = _over, y = over ? s.height : 0.0, dir = over ? 1.0 : -1.0;
    final shape = Path.combine(
        PathOperation.union,
        Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(12))),
        // It bends a little, as if drawn by hand.
        Path()
          ..moveTo(x - 9, y - dir * 3)
          ..quadraticBezierTo(x - 3, y + dir * 3, x - 1, y + dir * 11)
          ..quadraticBezierTo(x + 6, y + dir * 6, x + 9, y - dir * 3)
          ..close());
    c
      ..drawPath(shape.shift(const Offset(3, 3.5)), flat(a.dark ? p.deep : p.shade))
      ..drawPath(shape, flat(a.dark ? a.surface3 : a.surface))
      ..drawPath(shape, pen(mangaInk(a, p), 2));
  }

  @override
  Widget build(BuildContext context) => CustomSingleChildLayout(
        delegate: _Beside(d.from, MediaQuery.paddingOf(context), (r) => _box = r),
        child: ListenableBuilder(
          listenable: frame,
          builder: (context, child) {
            final s = max(0.0, _pop.x) * max(0.0, _shut.x);
            // From the tip of its tail.
            final x = _box.width == 0 ? 0.0 : ((d.from.center.dx - _box.left) / _box.width * 2 - 1).clamp(-.9, .9);
            return Transform.rotate(
              angle: (min(1.15, _pop.x) - 1) * .17,
              alignment: Alignment(x, _over ? 1.5 : -1.5),
              child: Transform.scale(scale: s < .01 ? 0 : s, alignment: Alignment(x, _over ? 1.5 : -1.5), child: child),
            );
          },
          child: CustomPaint(
            painter: FxPainter((c, s) => _paint(c, s), frame),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 9, 14, 10),
              child: Text(d.text, textAlign: TextAlign.center, style: T.labelL.copyWith(color: mangaInk(context.c, colors), fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      );
}

/// Above [from] if there is room, else below, and always on the screen.
class _Beside extends SingleChildLayoutDelegate {
  _Beside(this.from, this.safe, this.tell);
  final Rect from;
  final EdgeInsets safe;
  final ValueChanged<Rect> tell;
  static const _gap = 14.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints box) => BoxConstraints(maxWidth: min(250, box.maxWidth - 24), maxHeight: box.maxHeight - 24);

  @override
  Offset getPositionForChild(Size size, Size child) {
    final x = (from.center.dx - child.width / 2).clamp(12.0, max(12.0, size.width - child.width - 12)).toDouble(), over = from.top - _gap - child.height;
    final at = Offset(x, over >= safe.top + 6 ? over : min(from.bottom + _gap, size.height - safe.bottom - child.height - 8));
    tell(at & child);
    return at;
  }

  @override
  bool shouldRelayout(_Beside old) => old.from != from || old.safe != safe;
}
