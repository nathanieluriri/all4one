import 'dart:math';

import '../kit.dart';
import 'reel.dart';

/// What a buddy does on the reel besides running. Each has its own.
abstract class Stunt {
  Stunt(this.s);
  final ReelStage s;
  double get u => s.u;

  /// How far it ran round the rim, where it is when it isn't on the reel, and what lies in its light.
  double around = 0;
  Offset? get at => null;
  double get tilt => 0;
  bool get rests => true;
  (double, double)? get beam => null;
  void step(double dt) {}

  /// Painted between the tape and the reel, and over everything.
  void under(Canvas c, FxColors p) {}
  void over(Canvas c, FxColors p) {}
  void sentence() {}
  void minute() {}
  void end() {}
  void dispose() {}
}

/// Spins its thread into the tape.
class SilkAct extends Stunt {
  SilkAct(super.s);
  double _bead = 1, _out = 0;
  bool _cut = false;

  @override
  void step(double dt) {
    _bead = min(1, _bead + dt / .55);
    _out = _cut ? max(0, _out - dt / .2) : min(1, _out + dt / .5);
    if (_bead < 1 && _bead + dt / .55 >= 1) s.front.kira(_end - Offset(0, 4 * u), r: 7 * u, life: .4);
  }

  Offset get _end => s.nip + Offset(64 * u, -8 * u);

  Offset _at(double k) {
    final a = s.on(Offset(s.looks > 0 ? .26 : .44, -.36)), d = _end, b = a + Offset(34, -10) * u, c = d + Offset(20, -46) * u, q = 1 - k;
    final p = a * (q * q * q) + b * (3 * q * q * k) + c * (3 * q * k * k) + d * (k * k * k);
    final loose = sin(k * pi) * (2.2 + s.rimSpeed / 70) * u;
    return p + Offset(sin(k * 11 - s.t * 9) * loose, cos(k * 8 - s.t * 7) * loose * .5);
  }

  @override
  void sentence() => _bead = 0;
  @override
  void end() => _cut = true;

  @override
  void over(Canvas c, FxColors p) {
    if (_out == 0 || !s.aboard) return;
    final thread = Path(), n = 22;
    for (var i = 0; i <= n * _out; i++) {
      final at = _at(i / n);
      i == 0 ? thread.moveTo(at.dx, at.dy) : thread.lineTo(at.dx, at.dy);
    }
    if (_out == 1) {
      // Sewn in, stitch by stitch, up to where the reel takes it.
      final top = s.nip.dy - 7 * u, step = 9 * u, from = s.nip.dx + 14 * u;
      final stitches = Path()..moveTo(_end.dx, _end.dy);
      var up = (s.tape.went / step).floor().isEven;
      for (var x = _end.dx - s.tape.went % step; x > from; x -= step) {
        stitches.lineTo(x, top + (up ? 0 : 5.4 * u));
        up = !up;
      }
      c
        ..drawPath(stitches, pen(p.line, 3.2 * u))
        ..drawPath(stitches, pen(p.fill, 1.5 * u));
    }
    c
      ..drawPath(thread, pen(p.line, 3.6 * u))
      ..drawPath(thread, pen(p.fill, 1.8 * u));
    if (_bead < 1 && _out == 1) {
      final at = _at(Curves.easeIn.transform(_bead));
      c
        ..drawCircle(at, 4.6 * u, flat(p.line))
        ..drawCircle(at, 3.2 * u, flat(p.fill));
    }
  }
}

/// Runs all the way round the rim now and then, and the reel hops over it.
class PipAct extends Stunt {
  PipAct(super.s);
  double _wait = 3.2, _k = 0;

  @override
  void step(double dt) {
    if (_k == 0) {
      _wait -= dt;
      if (_wait > 0 || s.over || s.hop < 1 || s.looks > 0 || s.speed < 12 * u) return;
      _k = 1e-6;
      s.squash.v = 6;
      s.front
        ..puff(s.on(const Offset(.6, 0)), size: 8 * u, n: 4, v: const Offset(46, -8), life: .5)
        ..lines(s.on(const Offset(.7, -.3)), n: 3, dir: 0, len: 34 * u, spread: 10 * u);
    }
    _k = min(1, _k + dt / 1.9);
    final before = around;
    around = Curves.easeInOutSine.transform(_k) * tau;
    final low = clamp01(1 - (around - pi).abs() / 1.05);
    s.lift = sin(low * pi / 2) * 17 * u;
    bool past(double a) => before < a && around >= a;
    if (past(pi - .5)) s.front.puff(s.nip + Offset(-20 * u, -3 * u), size: 6 * u, n: 4, v: const Offset(-30, -14), life: .5);
    if (past(pi + .9)) {
      s.jolt.v = 5;
      s.front
        ..puff(s.nip + Offset(-22 * u, -4 * u), size: 7 * u, n: 4, v: const Offset(-34, -10), life: .5)
        ..ticks(s.nip + Offset(-34 * u, -14 * u), dir: pi + .6, r: 6 * u, len: 10 * u);
    }
    if (_k < 1) return;
    _k = around = s.lift = 0;
    s.squash.v = 5;
    _wait = rnd(6.5, 9);
  }

  @override
  void end() {
    // Whatever is left of the round it takes in the air.
    _k = around = s.lift = 0;
    _wait = 99;
  }
}

/// Eats a letter now and then, and burps a full stop.
class InkoAct extends Stunt {
  InkoAct(super.s);
  double _wait = 2.6, _t = -1;
  Offset _from = Offset.zero;
  TextPainter? _letter;
  bool _dot = false;
  static const _fly = .62, _burp = 1.75, _land = 2.5;

  Offset get _mouth => s.on(const Offset(-.4, -.24));

  @override
  void step(double dt) {
    if (_t < 0) {
      _wait -= dt;
      if (_wait <= 0 && !s.over && s.hop >= 1 && s.looks == 0) _bite();
      return;
    }
    final was = _t;
    _t += dt;
    bool at(double x) => was < x && _t >= x;
    if (at(_fly)) {
      _letter?.dispose();
      _letter = null;
      for (var i = 0; i < 3; i++) {
        s.after(i * .15, () {
          s.squash.v = 6;
          s.front.sized(.8).drops(_mouth, n: 2, dir: pi + .4, fan: .6, v: (40, 80), r: (1.4, 2.4), grav: 300, life: .35);
        });
      }
      s.front.ticks(_mouth, dir: pi + .3, r: 6 * u, len: 8 * u, life: .3);
    }
    if (_t > 1.35 && _t < _burp) s.puffed = min(.2, s.puffed + dt * 1.6);
    if (at(_burp)) {
      _dot = true;
      _from = _mouth;
      s.puffed = 0;
      s.squash.v = -8;
      s.front
        ..ring(_mouth - Offset(9 * u, 0), rx: 8 * u, ry: 10 * u, life: .32, w: 2.6)
        ..puff(_mouth + Offset(-8 * u, -3 * u), size: 5 * u, n: 3, v: const Offset(-26, -18), life: .5);
    }
    if (at(_land)) {
      _dot = false;
      s.tape.dots.add(_far);
      s.front.ticks(s.nip + Offset(_far, -14 * u), dir: -pi / 2, r: 3 * u, len: 7 * u, fan: .6, life: .3);
    }
    if (_t > _land + .3) {
      _t = -1;
      _wait = rnd(3.5, 6);
    }
  }

  double get _far => min(s.length - 30 * u, 128 * u);

  void _bite() {
    final hit = s.tape.riders.where((r) => r.at > 70 * u && r.at + r.wide < s.length - 6 && r.word.length > 3 && r.eaten == null).firstOrNull;
    if (hit == null) return;
    // A thin letter in the air is only a line.
    final fat = [for (var i = 1; i < hit.word.length - 1; i++) if (!'iljtfr1.,;:!()\'’“”-'.contains(hit.word[i])) i];
    if (fat.isEmpty) return;
    final i = fat[stage.random.nextInt(fat.length)], b = hit.letter(i);
    hit.eaten = i;
    _from = s.nip + Offset(hit.at + b.center.dx, -8 * u - hit.tall / 2);
    _letter = TextPainter(text: TextSpan(text: hit.word[i], style: s.tape.style.copyWith(fontSize: s.tape.style.fontSize! * 1.25, fontWeight: FontWeight.w800)), textDirection: TextDirection.ltr)..layout();
    _t = 0;
    s.front.ticks(_from, dir: -pi / 2, r: 6 * u, len: 8 * u, life: .3);
  }

  Offset _arc(Offset a, Offset b, double k, double high) => Offset.lerp(a, b, k)! - Offset(0, sin(k * pi) * high);

  @override
  void over(Canvas c, FxColors p) {
    if (_letter case final l?) {
      final k = _t / _fly, at = _arc(_from, _mouth, Curves.easeIn.transform(k) * .4 + k * .6, 74 * u);
      c
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(-k * 9)
        ..scale(lerp(1.15, .7, k));
      l.paint(c, Offset(-l.width / 2, -l.height / 2));
      c.restore();
    }
    if (_dot) {
      final k = clamp01((_t - _burp) / (_land - _burp)), at = _arc(_from, s.nip + Offset(_far, -11 * u), k, 62 * u), r = (3.5 + sin(k * pi) * 2.5) * u;
      c
        ..drawCircle(at, r + 1.4, flat(p.line))
        ..drawCircle(at, r, flat(p.fill));
    }
  }

  @override
  void end() {
    _letter?.dispose();
    _letter = null;
    _dot = false;
    _t = -1;
    _wait = 99;
  }

  @override
  void dispose() => _letter?.dispose();
}

class _Strip {
  _Strip(this.i);
  final int i;
  String text = '';
  TextPainter? word;
  final grown = Spring(0, 380, 15);
}

/// Juggles four sentences.
class TakoAct extends Stunt {
  TakoAct(super.s);
  final _strips = [for (var i = 0; i < 4; i++) _Strip(i)];
  int _next = 0, _count = 0;
  double _k = 0, _gone = 0;
  bool _over = false;

  void _write(_Strip x) {
    final all = s.d.coming;
    if (all.isEmpty) return;
    final words = all[_count++ % all.length].split(RegExp(r'\s+')), at = stage.random.nextInt(max(1, words.length - 1));
    var text = words[at];
    if (at + 1 < words.length && text.length + words[at + 1].length < 9) text = '$text ${words[at + 1]}';
    if (text.length > 10) text = '${text.substring(0, 9)}…';
    x
      ..text = text
      ..word?.dispose()
      ..word = (TextPainter(text: TextSpan(text: text, style: T.labelS.copyWith(fontSize: 9.5 * u, height: 1.1, letterSpacing: 0, color: s.colors.ink)), textDirection: TextDirection.ltr)..layout());
  }

  @override
  void step(double dt) {
    _k += dt * (.42 + min(.2, s.rimSpeed / 600));
    if (_over) _gone = min(1, _gone + dt / .3);
    for (final x in _strips) {
      if (x.word == null) _write(x);
      x.grown
        ..to = 1
        ..step(dt);
    }
  }

  @override
  void sentence() {
    final x = _strips[_next++ % 4];
    _write(x);
    x.grown.x = 1.5;
  }

  @override
  void end() => _over = true;

  // From hand to hand it goes behind its back.
  @override
  void under(Canvas c, FxColors p) => _paint(c, p, false);
  @override
  void over(Canvas c, FxColors p) => _paint(c, p, true);

  void _paint(Canvas c, FxColors p, bool front) {
    if (_gone == 1 || !s.aboard) return;
    for (final x in _strips) {
      final word = x.word;
      if (word == null) continue;
      final q = (_k + x.i / 4) % 1, hand = -.52;
      if ((q < .74) != front) continue;
      Offset at;
      double turn;
      if (q < .74) {
        final k = q / .74;
        at = s.on(Offset(lerp(.72, -.72, k), hand - 4 * k * (1 - k) * .66));
        turn = lerp(.5, -.5, k);
      } else {
        final k = (q - .74) / .26;
        at = s.on(Offset(lerp(-.72, .72, k), hand + 4 * k * (1 - k) * .16));
        turn = lerp(-.5, .5, k);
      }
      // They stay where they are when it hops, off the title.
      at += Offset(0, s.air * .8);
      var by = x.grown.x;
      if (_gone > 0) {
        at = Offset.lerp(at, s.axle, inn(_gone))!;
        by *= 1 - inn(_gone);
      }
      if (by < .05) continue;
      final paper = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: word.width + 9 * u, height: 14 * u), Radius.circular(2.5 * u));
      c
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(turn + sin(s.t * 5 + x.i) * .1)
        ..scale(by)
        ..drawRRect(paper.inflate(1.5), flat(p.line))
        ..drawRRect(paper, flat(p.fill))
        ..drawRect(Rect.fromLTRB(paper.left + 1, paper.bottom - 3 * u, paper.right - 1, paper.bottom - 1), flat(p.shade));
      word.paint(c, Offset(-word.width / 2, -word.height / 2 - u));
      c.restore();
    }
  }

  @override
  void dispose() {
    for (final x in _strips) {
      x.word?.dispose();
    }
  }
}

/// Flies ahead and lights the words.
class LumenAct extends Stunt {
  LumenAct(super.s);
  Offset? _at;
  Offset _v = Offset.zero;
  double _loop = 1, _glow = 0;
  bool _over = false;

  @override
  Offset get at {
    final a = _loop < 1 ? Curves.easeInOut.transform(_loop) * tau : 0.0;
    return _where + Offset(-sin(a), cos(a) - 1) * (17 * u) + Offset(0, sin(s.t * 3.1) * 3 * u);
  }

  Offset get _where => _at ?? s.axle - Offset(0, s.rim + 24 * u);

  @override
  (double, double)? get beam => _glow < .1 ? null : (_foot - 44 * u * _glow, _foot + 44 * u * _glow);
  double get _foot => _where.dx + (4 - _v.dx * .05) * u;

  @override
  void step(double dt) {
    final far = s.length;
    // It looks out for the next beginning and brings it in.
    final begin = s.tape.riders.where((r) => r.first && r.at > 118 * u && r.at < far - 34 * u).firstOrNull;
    if (s.d.failed) return _wait(dt);
    final x = s.nip.dx + (begin == null ? 150 * u + sin(s.t * .9) * 26 * u : min(far - 46 * u, begin.at + 30 * u));
    final to = _over ? s.axle - Offset(0, s.rim + 14 * u) : Offset(min(x, s.wide - 46 * u), s.nip.dy - 62 * u);
    final p = _where, k = _over ? 90.0 : 26.0;
    _v += ((to - p) * k - _v * (2 * sqrt(k) * .85)) * dt;
    _at = p + _v * dt;
    _loop = min(1, _loop + dt / .75);
    _glow += ((_over ? 0 : 1) - _glow) * (1 - exp(-dt * 6));
    if (s.looks == 0 && !_over) {
      if (_v.dx > 55 * u) s.turnTo(1);
      if (_v.dx < 18 * u) s.turnTo(-1);
    }
  }

  /// Nothing comes any more, so it hangs low beside the reel, off the title, and looks at the reader.
  void _wait(double dt) {
    final to = Offset(s.axle.dx + s.rim + 42 * u, s.nip.dy - 24 * u), p = _where;
    _v = (to - p) * 5;
    _at = p + (to - p) * (1 - exp(-dt * 5));
    if (rests) _at = to;
    _loop = 1;
    _glow *= exp(-dt * 6);
  }

  @override
  bool get rests => _v.distance < 3;

  @override
  void minute() => _loop = 0;
  @override
  void end() => _over = true;

  @override
  void under(Canvas c, FxColors p) {
    if (_glow < .02 || !s.aboard) return;
    final from = s.lamp, y = s.nip.dy, half = 44 * u * _glow;
    void ray(double by, double alpha) => c.drawPath(
          Path()
            ..moveTo(from.dx - 5 * u, from.dy)
            ..lineTo(from.dx + 5 * u, from.dy)
            ..lineTo(_foot + half * by, y)
            ..lineTo(_foot - half * by, y)
            ..close(),
          flat((p.night ? p.shade : p.deep).withValues(alpha: alpha)),
        );
    ray(1, p.night ? .16 : .24);
    ray(.66, p.night ? .16 : .24);
  }

  @override
  double get tilt => _loop < 1 ? Curves.easeInOut.transform(_loop) * tau : (_v.dx / (900 * u)).clamp(-.3, .3);
  @override
  void over(Canvas c, FxColors p) => s.paintFlier(c, at);
}
