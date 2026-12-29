import 'dart:math';

import '../../data/lang.dart';
import '../../ui/widgets.dart' show IconBtn;
import '../kit.dart';
import '../manga/small.dart' show freshWord;
import 'paint.dart';

final cartoonTooltip = Control(
  Style.cartoon,
  'tooltip',
  words: ['tweet'],
  leave: .2,
  skins: [Skin<TipData>(CartoonTooltip.new)],
  film: Film(
    (_) => 0,
    acts: tap(.05, hold: .75),
    shots: const [0, .56, .6, .64, .68, .74, .82, .95, 1.2, 1.6, 2.33, 2.37, 2.41],
    size: const Size(260, 230),
    show: (context, toy) => IconBtn(A4Icons.bookmark, t('common.markPage'), () {}, box: 48),
  ),
);

/// A bluebird brings the hint on a balloon. It comes out of what it explains and never lies on it: above, or below when
/// there is no room, and the bird flies on the side where there is some. He lands after a moment and keeps still.
class CartoonTooltip extends StatefulWidget {
  const CartoonTooltip(this.data, {super.key});
  final TipData data;
  @override
  State<CartoonTooltip> createState() => _CartoonTooltipState();
}

class _CartoonTooltipState extends State<CartoonTooltip> with FxControl, Painted {
  static const _bird = 42.0, _over = 44.0, _paper = Color(0xFFFCE9C0), _shade = Color(0xFFF0CB8A);
  Rect _box = Rect.zero;

  /// The side of the bird: 1 right, -1 left, 0 when there is room on neither and he sits on top.
  int _side = 1;
  double _k = 0, _out = -1;
  Path? _cloud, _light;
  Size _made = Size.zero;

  TipData get d => widget.data;
  @override
  FxRole get role => FxRole.read;
  @override
  ArtBook get book => ArtBook.cartoon;
  @override
  List<String> get pictures => const ['bird-0', 'bird-1'];

  @override
  void initState() {
    super.initState();
    d.leaving.addListener(_turn);
    if (!lively) _k = _over;
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _open() : null);
  }

  @override
  void dispose() {
    d.leaving.removeListener(_turn);
    super.dispose();
  }

  void _turn() {
    _out = d.leaving.value ? 0 : -1;
    wake();
  }

  void _open() {
    wake();
    if (strike() == 0) return;
    after(.26, () {
      if (d.leaving.value || _side == 0) return;
      Haptic.tick();
      final mouth = _nest + Offset(_side * 8, -_bird * .75);
      // At the edge of the screen it stands over the bird, not on the words.
      final tight = mouth.dx < 40 || mouth.dx > stage.size.width - 40, at = tight ? Offset(mouth.dx, min(mouth.dy - 14, _box.top - 16)) : mouth + Offset(_side * 12, -12);
      if (freshWord()) front.sfx('tweet', at, or: mouth + Offset(_side * 12, 44), size: 50, rot: .06, life: .5);
    });
  }

  @override
  bool move(double dt) {
    _k = lively ? min(_over, _k + dt * fps) : _over;
    if (_out >= 0) _out += dt * fps;
    return _k < _over || (_out >= 0 && _out < 6);
  }

  bool get _above => _box.bottom <= d.from.top;

  /// Where the bird is, in the end.
  Offset get _nest => switch (_side) {
        0 => Offset(_box.right - 30, _box.top - _bird * .3),
        _ => Offset(_side > 0 ? _box.right + _bird * .42 : _box.left - _bird * .42, _above ? d.from.top - 1 - _bird * .5 : _box.bottom - 6),
      };

  /// How far it has come, from 0 to 1 and a little more.
  double get _come => _out >= 0 ? 1 - inn(clamp01(_out / 4.4)) : back(clamp01(_k / 5));
  double get _calm => _k >= _over ? 0 : 1 - span(_k, 24, _over);

  /// From what it explains to its place.
  Matrix4 get _way {
    final e = _come, s = lerp(.12, 1, e), c = _box.center, from = d.from.center, at = Offset.lerp(from, c, e)!;
    final sway = (_k >= _over ? 0.0 : max(0, 1 - _k / 14) * sin(_k * .9) * .09 + sin(_k / fps * 2.6) * .02 * _calm) * (_side == 0 ? .5 : -_side);
    return Matrix4.translationValues(at.dx, at.dy + _hover * .5, 0)
      ..rotateZ(sway * min(1, 150 / max(1, _box.width)))
      ..scaleByDouble(s, s, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
  }

  double get _hover => _k >= _over ? 0 : sin(_k / fps * 5.2) * 3 * _calm;

  /// A cloud round the words, its bumps about as wide as those in the painting whatever its size.
  void _shape(Size size) {
    if (size == _made) return;
    _made = size;
    Path cloud(double by, double bump) {
      final r = Rect.fromCenter(center: Offset.zero, width: size.width - by * 2, height: size.height - by * 2), ring = (Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(min(26, r.height / 2))))).computeMetrics().first;
      final n = max(8, (ring.length / 29).round()), from = ring.length * .02;
      Offset at(int i) => ring.getTangentForOffset((from + ring.length * (i % n + (hash(i % n * 1.7 + n) - .5) * .28) / n) % ring.length)!.position;
      final path = Path()..moveTo(at(0).dx, at(0).dy);
      for (var i = 1; i <= n; i++) {
        final a = at(i - 1), b = at(i), way = b - a, mid = (a + b) / 2, up = Offset(way.dy, -way.dx) / way.distance * bump;
        path.cubicTo(lerp(a.dx, mid.dx, .34) + up.dx, lerp(a.dy, mid.dy, .34) + up.dy, lerp(b.dx, mid.dx, .34) + up.dx, lerp(b.dy, mid.dy, .34) + up.dy, b.dx, b.dy);
      }
      return path..close();
    }

    _cloud = cloud(5, 7.5);
    _light = cloud(8.5, 6.5);
  }

  void _paint(Canvas c, Size size, A4Colors theme) {
    if (_box.isEmpty || _come < .03) return;
    _shape(_box.size);
    final mid = _box.center, knot = Offset(mid.dx + _side * min(_box.width * .12, 20), _box.bottom - 2), nest = _nest + Offset(0, _hover), art = this.art, flying = _k < _over && _calm > .15, edge = 1.7;
    final tie = Path()
      ..moveTo(knot.dx - 3, knot.dy - 2)
      ..lineTo(knot.dx - 5.5, knot.dy + 6)
      ..quadraticBezierTo(knot.dx, knot.dy + 8.5, knot.dx + 5.5, knot.dy + 6)
      ..lineTo(knot.dx + 3, knot.dy - 2)
      ..close();
    final cloud = _cloud!.shift(mid);
    c
      ..save()
      ..transform(_way.storage);
    if (theme.dark) {
      c
        ..drawPath(cloud, pen(Art.cream, 2.2 + edge * 2))
        ..drawPath(tie, pen(Art.cream, 1.8 + edge * 2));
    }
    if (_side != 0) {
      final feet = nest + Offset(_side * 1, _bird * .38), string = Path()
        ..moveTo(knot.dx, knot.dy + 6)
        ..quadraticBezierTo(lerp(knot.dx, feet.dx, .5), max(knot.dy, feet.dy) + 8, feet.dx, feet.dy);
      if (theme.dark) c.drawPath(string, pen(Art.cream, 1.8 + edge * 2));
      c.drawPath(string, pen(toonInk, 1.8));
    }
    c
      ..drawPath(tie, flat(_shade))
      ..drawPath(tie, pen(toonInk, 1.8))
      ..drawPath(cloud, flat(_shade))
      ..drawPath(_light!.shift(mid + const Offset(-.6, -1.4)), flat(_paper))
      ..drawPath(cloud, pen(toonInk, 2.2));
    if (art != null) {
      final up = flying && (_k ~/ 3).isEven;
      Toon.draw(c, art, dark: theme.dark, edge: edge, draw: (t) => t.place(up ? 'bird-0' : 'bird-1', nest.dx, nest.dy + (up ? -2 : 2), _bird, flip: _side < 0, rot: flying ? -.08 * _side * sin(_k * .5) : 0));
    }
    c.restore();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.c;
    return CustomPaint(
      painter: FxPainter((c, size) => _paint(c, size, theme), frame),
      child: CustomSingleChildLayout(
        delegate: _Aloft(d.from, MediaQuery.paddingOf(context), min(330, MediaQuery.textScalerOf(context).scale(250)), (r, side) {
          _box = r;
          _side = side;
        }),
        child: ListenableBuilder(
          listenable: frame,
          builder: (context, child) => Transform(transform: _box.isEmpty ? Matrix4.identity() : (Matrix4.translationValues(-_box.left, -_box.top, 0)..multiply(_way)..translateByDouble(_box.left, _box.top, 0, 1)), child: child),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
            child: Text(d.text, textAlign: TextAlign.center, style: T.labelL.copyWith(color: toonInk, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
    );
  }
}

/// Above [from] if there is room, else below, always on the screen, and with room for a bird on one side if it can.
class _Aloft extends SingleChildLayoutDelegate {
  _Aloft(this.from, this.safe, this.wide, this.tell);
  final double wide;
  final Rect from;
  final EdgeInsets safe;
  final void Function(Rect box, int side) tell;
  static const _gap = 15.0, _room = _CartoonTooltipState._bird * .95;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints box) => BoxConstraints(maxWidth: min(wide, box.maxWidth - 16 - (box.maxWidth > 240 ? _room : 0)), maxHeight: box.maxHeight - 24);

  @override
  Offset getPositionForChild(Size size, Size child) {
    final free = size.width - child.width - 16, bird = free >= _room, side = !bird ? 0 : (from.center.dx > size.width * .62 ? -1 : 1);
    final least = 8 + (side < 0 ? _room : 0), most = size.width - child.width - 8 - (side > 0 ? _room : 0);
    // The two together stand over the middle of the thing.
    final x = (from.center.dx - child.width / 2 - side * _room * .35).clamp(least, max(least, most)).toDouble(), over = from.top - _gap - child.height, head = side == 0 ? 26 : 6;
    final at = Offset(x, over >= safe.top + head ? over : min(from.bottom + _gap - 3 + (side == 0 ? 20 : 0), size.height - safe.bottom - child.height - 12));
    tell(at & child, side);
    return at;
  }

  @override
  bool shouldRelayout(_Aloft old) => old.from != from || old.safe != safe || old.wide != wide;
}
