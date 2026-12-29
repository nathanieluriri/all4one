import 'dart:math';
import 'dart:ui' as ui;

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';
import 'sigil_stone.dart';

final pixelSigil = Control(
  Style.pixel,
  'sigil',
  leave: 1.2,
  skins: [Skin<ProgressData>(PixelSigil.new)],
  film: Film(
    (toy) => ProgressData(toy.index == 0 ? null : toy.value, label: t('motion.film.lookingUp'), height: 120, failed: toy.index == 2, role: toy.role),
    acts: [
      (2.4, (f) => f.toy.index = 1),
      ...run(2.5, 1, 0, .42),
      ...run(5.6, 1, .42, 1),
      (12, (f) => f.toy
        ..index = 0
        ..value = 0),
      (13, (f) => f.toy
        ..value = .55
        ..index = 1),
      (14, (f) => f.toy.index = 2),
    ],
    start: (toy) => toy
      ..index = 0
      ..value = 0,
    pose: (toy) => toy
      ..index = 1
      ..value = .42,
    shots: const [.3, 1.3, 2.6, 3.4, 5, 6.3, 6.75, 7, 7.25, 7.5, 7.62, 7.8, 8.2, 9.2, 11, 13.8, 14.2, 14.7, 16],
    size: const Size(140, 140),
  ),
);

/// A circle cut into stone, with a will-o'-wisp for a light. It goes round while nobody knows how long it takes, or is the
/// head of an arc that fills. At the end the circle flares and somebody climbs out to hold the light, and when it fails the
/// stone cracks. It is as large as the smaller side of its box, or as [ProgressData.height] says, from 24 to 160 points.
class PixelSigil extends StatefulWidget {
  const PixelSigil(this.data, {super.key});
  final ProgressData data;
  @override
  State<PixelSigil> createState() => _PixelSigilState();
}

class _PixelSigilState extends State<PixelSigil> with FxControl {
  final _circle = SigilState();
  SigilPainter? _painter;
  ui.Vertices? _picture;
  Object? _key;
  double _quiet = 0;
  bool _said = false;

  ProgressData get d => widget.data;
  double? get _value => d is WaitData && (d as WaitData).over ? 1 : d.value;
  @override
  FxRole get role => d.role;

  @override
  void initState() {
    super.initState();
    _circle.want = _value;
    // What was over before it came needs no story.
    if (d.failed || (_value ?? 0) >= 1) {
      _circle.settle(broken: d.failed);
      _said = true;
      _quiet = 99;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  @override
  void dispose() {
    _picture?.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(PixelSigil old) {
    super.didUpdateWidget(old);
    final v = _value;
    if (v == _circle.want && d.failed == _circle.failed) return;
    if (_circle.failed && !d.failed || _circle.done && (v ?? 0) < 1) {
      _circle.reset();
      _said = false;
    }
    _circle.want = v;
    if (d.failed && !_circle.failed) {
      _circle.fail();
      Haptic.beat();
    }
    _quiet = 0;
    wake();
  }

  @override
  bool move(double dt) {
    if (!lively) {
      _circle.settle(broken: d.failed);
      _said = true;
      _quiet = 99;
      return false;
    }
    _circle.step(dt);
    if (!_said && _circle.done && _circle.ta >= SigilState.blast) {
      _said = true;
      Haptic.beat();
      if (strike() > 0) shout(box!.center(Offset.zero));
    }
    // Afterwards it is still a little alive, but not for ever.
    _quiet += dt;
    if (_circle.failed) return _quiet < 5;
    if (_circle.done) return _circle.ta < SigilState.settled + 4;
    return !_circle.led || _quiet < 10;
  }

  void _paint(Canvas c, Size size) {
    // About 97 pixels across, as the original, but none smaller than half a point where a screen has more than one.
    final dpr = stage.dpr, all = (size.shortestSide * dpr + .01).floor(), k = max(1, max((all / 97).round(), (dpr * .5).round())), n = min(128, all ~/ k), t = (_circle.time * 30).floor(), look = context.c, key = (n, t, role, look.dark, _circle.failed, _circle.done, _circle.p, _circle.want);
    if (_key != key) {
      _key = key;
      _picture?.dispose();
      if (_painter?.n != n) _painter = SigilPainter(n);
      _picture = _painter!.paint(_circle, role, look);
    }
    if (_picture == null) return;
    final px = k / dpr, at = ((size.shortestSide - n * px) / 2 * dpr).round() / dpr;
    c
      ..translate(at + (size.width - size.shortestSide) / 2, at)
      ..scale(px)
      ..drawVertices(_picture!, BlendMode.dst, nearest);
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: d.label,
        value: d.value == null ? null : '${(d.value! * 100).floor()}%',
        child: LayoutBuilder(builder: (context, room) {
          final wish = d.height < 24 ? 48.0 : d.height, side = min(wish, min(room.maxWidth, room.maxHeight)).clamp(24.0, 160.0);
          return Center(widthFactor: 1, heightFactor: 1, child: RepaintBoundary(child: CustomPaint(size: Size.square(side), painter: FxPainter(_paint, frame))));
        }),
      );
}
