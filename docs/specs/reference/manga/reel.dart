// What is shown while a chapter is turned into sound: the reading buddy runs on a big tape reel
// and winds up the sentences that are ready.
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../buddy/buddy.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'button.dart';
import 'fx.dart';
import 'progress.dart' show StormCloud;

/// The sound that is being made. All times are in seconds.
class ReelJob {
  ReelJob({required this.title, required this.voice, required this.speed, required this.sentence, this.goal = 600});
  final String title, voice, speed;
  final double goal;

  /// Gives the words of the sentence that is worked on next.
  final List<String> Function() sentence;

  /// How much is ready, and how much is made in one second.
  double ready = 0, rate = 0;
}

// ---------------------------------------------------------------- the reel

const _rim = 50.0, _well = 41.0, _hub = 15.0;

/// From the front disc to the one behind it.
const _depth = Offset(3, -9);

/// How far out the tape reaches when a part of it is wound up. Every minute takes the same area.
double _wound(double part) => sqrt(lerp(_hub * _hub, (_well - 2) * (_well - 2), part));

/// The front disc with its three windows. The bars between them are equally wide all along.
final Path _disc = () {
  const bar = 6.0, q = 6.0;
  double half(double r) => pi / 3 - asin(bar / r);
  Offset p(double r, double a) => Offset.fromDirection(a, r);
  final window = Path()..moveTo(p(_well, q / _well - half(_well)).dx, p(_well, q / _well - half(_well)).dy);
  void bend(Offset corner, Offset to) => window.quadraticBezierTo(corner.dx, corner.dy, to.dx, to.dy);
  final a = half(_well), b = half(_hub + 5);
  window.arcTo(Rect.fromCircle(center: Offset.zero, radius: _well), q / _well - a, 2 * (a - q / _well), false);
  bend(p(_well, a), Offset.lerp(p(_well, a), p(_hub + 5, b), .28)!);
  window.lineTo(Offset.lerp(p(_well, a), p(_hub + 5, b), .8)!.dx, Offset.lerp(p(_well, a), p(_hub + 5, b), .8)!.dy);
  bend(p(_hub + 5, b), p(_hub + 5, b - .25));
  window.arcTo(Rect.fromCircle(center: Offset.zero, radius: _hub + 5), b - .25, -2 * (b - .25), false);
  bend(p(_hub + 5, -b), Offset.lerp(p(_well, -a), p(_hub + 5, -b), .8)!);
  window.lineTo(Offset.lerp(p(_well, -a), p(_hub + 5, -b), .28)!.dx, Offset.lerp(p(_well, -a), p(_hub + 5, -b), .28)!.dy);
  bend(p(_well, -a), p(_well, q / _well - a));
  window.close();
  final disc = Path()
    ..fillType = PathFillType.evenOdd
    ..addOval(Rect.fromCircle(center: Offset.zero, radius: _rim));
  for (var i = 0; i < 3; i++) {
    disc.addPath(window, Offset.zero, matrix4: Matrix4.rotationZ(i * tau / 3).storage);
  }
  return disc;
}();

/// Paints the reel round the origin, turned by [turn] and with a [part] of the tape on it.
void paintReel(Canvas c, FxColors p, {required double turn, required double part}) {
  // A thick line with round ends is the outline of two discs and all between them.
  c
    ..drawLine(Offset.zero, _depth, pen(p.line, _rim * 2 + 5))
    ..drawLine(Offset.zero, _depth, pen(p.deep, _rim * 2));
  for (var i = 0; i < 24; i++) {
    final at = Offset.fromDirection(turn + i * tau / 24, _rim);
    if (at.dx * _depth.dx + at.dy * _depth.dy > 0) c.drawLine(at, at + _depth, pen(p.line, 1.6));
  }
  c
    ..drawCircle(Offset.zero, _well + 2, flat(p.deep))
    ..drawCircle(Offset.zero, _wound(part), flat(p.ink));
  for (var m = 1; m <= part * 10; m++) {
    c.drawCircle(Offset.zero, _wound(m / 10), pen(p.deep, 1.1));
  }
  c
    ..save()
    ..rotate(turn);
  cel(c, _disc, p, lw: 2, light: Offset.fromDirection(-2.2 - turn, 4.5));
  for (var i = 0; i < 3; i++) {
    c.drawCircle(Offset.fromDirection(pi / 3 + i * tau / 3, _rim - 5), 1.7, flat(p.line));
  }
  final cap = Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 10));
  cel(c, cap, p, lw: 1, light: Offset.fromDirection(-2.2 - turn, 3), fill: p.shade, shade: p.deep);
  c.drawCircle(Offset.zero, 3.6, flat(p.line));
  for (var i = 0; i < 3; i++) {
    c.drawLine(Offset.zero, Offset.fromDirection(i * tau / 3, 6.2), pen(p.line, 2.6));
  }
  c.restore();
}

// ---------------------------------------------------------------- the tape

class _Rider {
  _Rider(this.text, this.at, {required this.last});
  final TextPainter text;

  /// From where the reel touches the tape to the near end of the word.
  double at;
  final bool last;
}

/// The words on their way to the reel. They stand on a thin tape.
class _Tape {
  _Tape(this.sentence, {required this.way});
  static const thick = 8.0;
  final List<String> Function() sentence;

  /// 1 when the tape comes from the right and -1 when it comes from the left.
  final double way;
  final _riders = <_Rider>[];
  var _waiting = <String>[];
  double _went = 0;

  /// Pulls the tape in, [by] pixels, and answers whether a sentence has ended.
  bool pull(double by, double length, TextStyle style) {
    _went += by;
    for (final r in _riders) {
      r.at -= by;
    }
    while (_riders.isEmpty || _riders.last.at + _riders.last.text.width < length) {
      final fresh = _waiting.isEmpty;
      if (fresh) _waiting = [...sentence()];
      final text = TextPainter(text: TextSpan(text: _waiting.removeAt(0), style: style), textDirection: TextDirection.ltr)..layout();
      final after = _riders.isEmpty ? 74 : _riders.last.at + _riders.last.text.width + (fresh ? 30 : 6);
      _riders.add(_Rider(text, after.toDouble(), last: _waiting.isEmpty));
    }
    if (_riders.first.at + _riders.first.text.width > 26) return false;
    final gone = _riders.removeAt(0);
    gone.text.dispose();
    return gone.last;
  }

  /// How tall a letter can still be, [d] away from where the reel touches the tape.
  static double _room(double d) => d >= _rim ? 1 : clamp01((_rim - sqrt(_rim * _rim - d * d) - thick) / 15);

  void paint(Canvas c, Offset nip, double length, FxColors p, double t) {
    final band = Rect.fromLTRB(way > 0 ? nip.dx : nip.dx - length, nip.dy - thick, way > 0 ? nip.dx + length : nip.dx, nip.dy);
    c
      ..drawRect(band.inflate(1.6), flat(p.line))
      ..drawRect(band, flat(p.shade))
      ..drawRect(Rect.fromLTRB(band.left, band.bottom - 2.6, band.right, band.bottom), flat(p.deep));
    for (var x = 14 - _went % 14; x < length; x += 14) {
      c.drawCircle(Offset(nip.dx + way * x, nip.dy - thick / 2 - 1), 1.3, flat(p.line));
    }
    for (final (i, r) in _riders.indexed) {
      final w = r.text.width, h = r.text.height, left = way > 0 ? nip.dx + r.at : nip.dx - r.at - w;
      final foot = nip.dy - thick + 1 - max(0, sin(t * 7 + i * 1.9)) * 1.6;
      // Where the reel comes down on a word, it is painted in thin slices, each pressed as flat as it has to be.
      for (var x = 0.0; x < w;) {
        final d = way > 0 ? r.at + x : r.at + w - x, near = d < _rim + 3, wide = near ? 2.0 : w - x, room = near ? _room(d) : 1.0;
        if (room > .06) {
          c
            ..save()
            ..clipRect(Rect.fromLTWH(left + x, nip.dy - 60, wide, 60), doAntiAlias: false)
            ..translate(left, foot)
            ..scale(1, room);
          r.text.paint(c, Offset(0, -h));
          c.restore();
        }
        x += wide;
      }
    }
  }

  void dispose() {
    for (final r in _riders) {
      r.text.dispose();
    }
  }
}

// ---------------------------------------------------------------- the panel

class ReelPanel extends StatefulWidget {
  const ReelPanel(this.job, {super.key, required this.buddy, required this.onStart, required this.onLater, required this.onLeap, this.fromLeft = false});
  final ReelJob job;
  final Species buddy;
  final VoidCallback onStart, onLater;

  /// Gets the buddy when it jumps off the reel, with its feet at a place on the front sheet.
  final void Function(Walker buddy, Offset at) onLeap;

  /// Which way the tape comes. A sentence is only in order on it when it moves against the reading direction.
  final bool fromLeft;
  @override
  State<ReelPanel> createState() => _ReelPanelState();
}

class _ReelPanelState extends State<ReelPanel> with FxControl {
  static const _tall = 330.0, _folded = 131.0, _stage = 152.0, _ground = 146.0;
  late final double _way = widget.fromLeft ? -1 : 1;
  late final _tape = _Tape(widget.job.sentence, way: _way);
  late final _buddy = Walker(widget.buddy, listens: true)..size = 46;
  final _cloud = StormCloud();
  final _drop = Spring(-70, 260, 17), _jolt = Spring(0, 420, 13), _fold = Spring(0, 150, 21), _mark = Spring(1, 420, 13);
  final _words = ValueNotifier(('', ''));
  double _t = 0, _ran = 0, _speed = 0, _torn = 0, _wide = 412;
  int _minutes = 0;
  bool _landed = false, _over = false, _gone = false, _struck = false;

  ReelJob get job => widget.job;

  @override
  FxRole get role => FxRole.listen;

  @override
  void initState() {
    super.initState();
    for (final w in const ['pon', 'kira', 'zuza', 'don']) {
      Word(w);
    }
    _drop.to = 0;
    stage.wake();
  }

  @override
  void dispose() {
    _tape.dispose();
    _words.dispose();
    super.dispose();
  }

  Offset get _nip => Offset(_way > 0 ? 126 : _wide - 126, _ground);
  Offset get _axle => _nip - const Offset(0, _rim);

  /// A place of the stage on the front sheet.
  Offset _on(Offset at) => stage.spot(context, Alignment.topLeft) + const Offset(0, 52) + at;

  /// As fast as the feet can go: they take at most three rounds of steps a second.
  double get _top => 2.9 * max(.3, widget.buddy.stride) * (buddyShelf.of(widget.buddy)?.unit ?? .4) * _buddy.size;

  @override
  bool move(double dt) {
    _t += dt;
    _wide = context.size!.width;
    for (final s in [_drop, _jolt, _fold, _mark]) {
      s.step(dt);
    }
    if (!_landed && _drop.x > -3) _land();
    _run(dt);
    final part = clamp01(job.ready / job.goal);
    _cloud.step(dt, _over || !_landed ? 0 : 7 + 5 * sqrt(part), _speed / 300);
    if (job.ready ~/ 60 > _minutes) {
      _minutes = job.ready ~/ 60;
      _mark.x = 1.7;
      if (!_over && job.ready < job.goal) _minute();
    }
    if (!_over && job.ready >= job.goal) _brake();
    _words.value = _say();
    return !_gone || !_fold.still;
  }

  /// Turns the reel. The rim is the ground the buddy runs on, so its feet cannot slide.
  void _run(double dt) {
    final pace = job.rate <= 0 || !_landed || _t < .7 ? 0.0 : lerp(.45, 1, clamp01(job.rate / 5));
    _speed += ((_over ? 0 : pace * _top) - _speed) * (1 - exp(-dt * (_over ? 9 : 4)));
    _ran += _speed * dt;
    final style = T.titleM.copyWith(height: 1.1, color: context.c.dark ? colors.fill : colors.ink);
    if (_tape.pull(_speed * dt, _wide - 126 + 40, style)) _sentence();
    if (_gone) return;
    // It follows a little behind its target, and that is made up for here.
    _buddy.step(dt, Offset(-_way * (_ran + 2 * _speed / 11), 0));
    if (_speed < 20) return;
    for (_torn += dt * _speed / 26; _torn > 1; _torn--) {
      final heel = _on(_axle + Offset(_way * 30, -_rim - rnd(2, 26)));
      if (rnd(1) < .6) {
        front.lines(heel, n: 1, dir: _way > 0 ? 0 : pi, len: 34, spread: 2);
      } else {
        front.puff(heel + const Offset(0, 6), size: rnd(2.5, 4.5), n: 2, v: Offset(_way * rnd(26, 50), rnd(-14, -2)), life: rnd(.35, .6));
      }
    }
  }

  void _land() {
    _landed = true;
    _jolt.v = 5;
    _buddy
      ..place(Offset.zero)
      ..appear(Offset.zero);
    for (final d in const [-1.0, 1.0]) {
      front
        ..puff(_on(_nip + Offset(d * 34, -5)), size: 11, v: Offset(d * 46, -10), life: .7)
        ..puff(_on(_nip + Offset(d * 48, -2)), size: 6, n: 3, v: Offset(d * 60, -4), life: .5)
        ..ticks(_on(_nip + Offset(d * 40, -16)), dir: d > 0 ? -.5 : pi + .5, r: 12, len: 11);
    }
  }

  void _sentence() {
    final at = _on(_nip + Offset(_way * 34, -6));
    front
      ..puff(at, size: 7, n: 4, v: Offset(_way * 16, -26), life: .6)
      ..ticks(at + const Offset(0, -6), n: 1, dir: -pi / 2 + _way * .5, r: 12, len: 12, life: .45);
  }

  void _minute() {
    final half = _minutes * 60 == job.goal / 2, at = _on(_axle + Offset(_way * 104, -44));
    _buddy.cheer(high: .3);
    _jolt.v = 4;
    stage.later(.55, () => _jolt.v = 3);
    front
      ..sfx(half ? 'kira' : 'pon', at, size: half ? 112 : 88, rot: half ? -.1 : .06, life: 1, look: WordLook.hollow)
      ..ticks(_on(_axle + Offset(_way * 50, -62)), dir: _way > 0 ? -.7 : pi + .7, r: 6, len: 13);
    if (half) front.kira(at + const Offset(66, -22), r: 13, life: .8);
  }

  void _brake() {
    _over = true;
    final at = _on(_nip);
    front
      ..sfx('zuza', at + Offset(_way * 92, -52), size: 92, rot: -.08, life: .55, look: WordLook.dotted)
      ..lines(at + Offset(-_way * 26, -3), n: 5, dir: _way > 0 ? pi : 0, len: 44, spread: 4, life: .5);
    for (var i = 0; i < 4; i++) {
      stage.later(i * .07, () => front.puff(at + Offset(-_way * (24 + i * 13), -5), size: 12 - i * 1.8, v: Offset(-_way * 40, -16), life: .7));
    }
    stage
      ..later(.42, _blast)
      ..later(1.75, () => _fold.to = 1);
  }

  void _blast() {
    final mid = _on(_axle);
    _gone = true;
    _jolt.v = 9;
    setState(() => _struck = true);
    stage.later(.07, () => mounted ? setState(() => _struck = false) : null);
    rear
      ..burst(_axle + const Offset(0, 52), r: 122, spikes: 19, life: .62)
      ..burst(_axle + const Offset(0, 52), r: 70, life: .36);
    front.cubes(mid, size: 15, speed: 250);
    for (var i = 0; i < 9; i++) {
      final a = i / 9 * tau + rnd(.4);
      front.puff(mid + Offset(cos(a) * 74, sin(a) * 56), size: rnd(9, 15), v: Offset(cos(a) * 60, sin(a) * 40 - 10), life: rnd(.7, 1.1));
    }
    front
      ..sfx('don', mid + Offset(_way * 124, -16), size: 214, life: 1.3)
      ..kira(mid + Offset(_way * 226, -74), r: 15, life: 1);
    widget.onLeap(_buddy, mid + const Offset(0, -_rim - 4.5));
  }

  (String, String) _say() {
    final s = min(job.ready, job.goal), left = (job.goal - s) / max(.01, job.rate);
    final time = '${s ~/ 60}:${(s ~/ 1 % 60).toString().padLeft(2, '0')}';
    if (_over) return (time, 'ready');
    if (job.rate <= 0) return (time, 'starting');
    return (time, left < 10 ? 'a few seconds left' : 'about ${left < 90 ? '${(left / 10).ceil() * 10} s' : '${(left / 60).round()} min'} left');
  }

  // ---- painting

  void _paintStage(Canvas c, Size size) {
    final p = colors, m = clamp01(_fold.x), play = Offset(size.width / 2, 37);
    if (m < 1) {
      c.drawLine(Offset(16, _ground + 2.4), Offset(size.width - 16, _ground + 2.4), pen(context.c.lineStrong, 2));
      if (!_over) _tape.paint(c, _nip, size.width - 126, p, _t);
    }
    final at = Offset.lerp(_axle + Offset(0, _drop.x), play, m)!, squeeze = _jolt.x * .5;
    c
      ..save()
      ..translate(at.dx, at.dy + _rim)
      ..scale((1 + squeeze) * lerp(1, .6, m), (1 - squeeze) * lerp(1, .6, m))
      ..translate(0, -_rim);
    paintReel(c, p, turn: _way * (_ran / _rim + m * 4), part: clamp01(job.ready / job.goal));
    if (_landed && !_gone) _paintBuddy(c);
    c.restore();
  }

  /// The buddy on top of the reel. Its picture was made on flat ground, so it is bent to follow the rim,
  /// in slices that lean against each other.
  void _paintBuddy(Canvas c) {
    const slice = 6.0;
    final idle = buddyShelf.of(widget.buddy)?.box('idle');
    if (idle == null) return;
    final up = _buddy.at.dy + idle.bottom * _buddy.size - _buddy.bounds.bottom, bend = clamp01(1 - up / 8);
    double drop(double x) => bend * (_rim - sqrt(max(0, _rim * _rim - x * x)));
    c
      ..rotate((_buddy.at.dx + _way * _ran) / _rim)
      ..translate(0, -_rim + _depth.dy / 2);
    for (var x = -48.0; x < 48; x += slice) {
      final k = (drop(x + slice) - drop(x)) / slice;
      c
        ..save()
        ..clipRect(Rect.fromLTRB(x, -90, x + slice, 60), doAntiAlias: false)
        ..translate(0, drop(x) - k * x)
        ..skew(0, k)
        ..translate(-_buddy.at.dx, 0);
      _buddy.paint(c, day: !context.c.dark);
      c.restore();
    }
  }

  void _paintBar(Canvas c, Size size) {
    final p = colors, dark = context.c.dark, ink = dark ? p.fill : p.ink, edge = 3 + (size.width - 6) * clamp01(job.ready / job.goal);
    final bar = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2));
    c
      ..drawRRect(bar, flat(ink))
      ..drawRRect(bar.deflate(2.6), flat(dark ? context.c.surface3 : context.c.surface))
      ..save()
      ..clipRRect(bar.deflate(2.6))
      ..drawRect(Rect.fromLTRB(0, 0, edge, size.height), flat(context.c.listen));
    for (var m = 1; m < 10; m++) {
      final x = 3 + (size.width - 6) * m / 10, tall = (m == 5 ? 8.0 : 5.0) * (m == _minutes ? _mark.x : 1);
      c.drawLine(Offset(x, size.height), Offset(x, size.height - 2 - tall), pen(x < edge ? p.line : context.c.track, 2));
    }
    c.restore();
    _cloud.paint(c, Offset(edge, size.height / 2), p);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final row = Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ListenableBuilder(
            listenable: frame,
            builder: (_, _) => Text(_fold.x > .5 ? 'NARRATING · ON DEVICE' : (_over ? 'READY' : 'GETTING READY'), style: T.labelS.copyWith(color: c.listenText)),
          ),
          const SizedBox(height: 2),
          Text(job.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.titleS.copyWith(color: c.text)),
        ]),
      ),
      const SizedBox(width: 12),
      _Pill(job.voice, icon: A4Icons.headphones),
      const SizedBox(width: 12),
      _Pill(job.speed),
    ]);
    final buttons = Row(children: [
      FxButton(role: role, onTap: widget.onStart, child: _Round('Start now', c.listen, A4Colors.night.inverse)),
      const SizedBox(width: 8),
      Expanded(child: FxButton(role: role, onTap: widget.onLater, word: 'pon', child: _Round('Tell me when it\'s ready', c.listenBox, c.onListenBox))),
    ]);
    final numbers = ValueListenableBuilder(
      valueListenable: _words,
      builder: (_, say, _) => Row(children: [
        Text.rich(TextSpan(text: say.$1, style: T.timer.copyWith(color: c.text, fontWeight: FontWeight.w700), children: [
          TextSpan(text: ' of ${job.goal ~/ 60} min ready', style: TextStyle(color: c.text2, fontWeight: FontWeight.w500)),
        ])),
        const Spacer(),
        Text(say.$2, style: T.timer.copyWith(color: c.listenText)),
      ]),
    );
    final panel = ImageFiltered(
      enabled: _struck,
      imageFilter: impact(colors),
      child: DecoratedBox(
        decoration: BoxDecoration(color: c.surface2, borderRadius: const BorderRadius.vertical(top: Radius.circular(20))),
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(child: CustomPaint(painter: FxPainter(behind.paint, behind))),
          Positioned(left: 20, right: 16, top: 15, child: row),
          Positioned(left: 20, right: 20, top: 214, height: 18, child: CustomPaint(painter: FxPainter(_paintBar, frame))),
          Positioned(left: 20, right: 20, top: 242, child: numbers),
          Positioned(left: 16, right: 16, top: 270, child: buttons),
          Positioned(left: 0, right: 0, top: 52, height: _stage, child: CustomPaint(painter: FxPainter(_paintStage, frame))),
        ]),
      ),
    );
    return SizedBox(
      height: _tall,
      child: ListenableBuilder(
        listenable: frame,
        builder: (_, child) => Transform.translate(offset: Offset(0, _fold.x * (_tall - _folded)), child: child),
        child: panel,
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.label, {this.icon});
  final String label;
  final IconPaths? icon;

  @override
  Widget build(BuildContext context) {
    final c = context.c, on = icon != null;
    return Container(
      height: 28,
      padding: EdgeInsets.only(left: on ? 10 : 12, right: 12),
      decoration: BoxDecoration(
        color: on ? c.listenBox : null,
        border: on ? null : Border.all(color: c.lineStrong),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, spacing: 6, children: [
        if (icon case final i?) A4Icon(i, size: 16, color: c.onListenBox),
        Text(label, style: T.labelM.copyWith(color: on ? c.onListenBox : c.text)),
      ]),
    );
  }
}

class _Round extends StatelessWidget {
  const _Round(this.label, this.color, this.ink);
  final String label;
  final Color color, ink;

  @override
  Widget build(BuildContext context) => Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(22)),
        child: Text(label, maxLines: 1, style: T.labelL.copyWith(color: ink)),
      );
}
