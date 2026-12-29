import 'dart:math';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart' show FilteringTextInputFormatter, TextInputType;

import '../../data/lang.dart';
import '../../ui/widgets.dart' show InputDecoration, TextField;
import '../kit.dart';

final mangaOtp = Control(
  Style.manga,
  'otp',
  words: ['ka', 'bachi', 'don'],
  skins: [Skin<PinData>(MangaOtp.new)],
  film: Film(
    (toy) => PinData(toy.text.text, state: PinState.values[toy.index], label: t('settings.privacy.pin'), onChanged: (v) {
      toy.text.text = v;
      toy.index = v == '4720' ? 2 : 0;
    }),
    acts: [
      for (final (i, n) in const ['4', '47', '471', '4711'].indexed) (.05 + i * .22, (f) => _typed(f, n, 0)),
      (1.1, (f) => _typed(f, '', 1)),
      for (final (i, n) in const ['4', '47', '472', '4720'].indexed) (1.9 + i * .22, (f) => _typed(f, n, i == 3 ? 2 : 0)),
    ],
    start: (toy) => toy
      ..text.clear()
      ..index = 0,
    pose: (toy) => toy.text.text = '47',
    shots: const [0, .1, .22, .32, .55, .8, 1.15, 1.25, 1.5, 2.4, 2.6, 2.68, 2.78, 3, 3.3],
    size: const Size(300, 300),
    width: 240,
  ),
);

void _typed(Finger f, String text, int state) {
  f.toy.text.text = text;
  f.toy.index = state;
}

class _Cell {
  final squash = Spring(1, 480, 13), pop = Spring(1, 340, 12), here = Spring(0, 420, 16), x = Spring(0, 380, 24);

  /// How far its digit has turned into a dot, and how much of either there is.
  final dot = Spring(0, 420, 18), ink = Spring(0, 520, 17);
  String digit = '';
  double shown = 0;
  Iterable<Spring> get all => [squash, pop, here, x, dot, ink];
}

/// A box for each digit, four at first and one more for each further one. Every digit strikes its box, the later ones
/// harder and with lightning from the box before. All go off together when the PIN is right; when it's wrong the row
/// shakes and the digits fall to pieces.
class MangaOtp extends StatefulWidget {
  const MangaOtp(this.data, {super.key});
  final PinData data;
  @override
  State<MangaOtp> createState() => _MangaOtpState();
}

class _MangaOtpState extends State<MangaOtp> with FxControl {
  static const _high = 62.0;
  late final _text = TextEditingController(text: d.value);
  final _focus = FocusNode();
  final _cells = <_Cell>[];
  final _wide = Spring(46, 380, 24), _shake = Spring(0, 1100, 13), _seal = Spring(0, 440, 12), _full = Spring(0, 300, 26);
  bool _bad = false;
  int _go = 0;

  PinData get d => widget.data;
  bool get _right => d.state == PinState.right;
  @override
  FxRole get role => _bad ? FxRole.danger : FxRole.read;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_look);
    _count();
    for (final (i, ch) in d.value.characters.indexed) {
      _cells[i]
        ..digit = ch
        ..ink.x = 1
        ..ink.to = 1
        ..dot.x = d.secret ? 1 : 0
        ..dot.to = d.secret ? 1 : 0;
    }
    if (_right) _seal.x = _seal.to = _full.x = _full.to = 1;
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _look() => setState(() {});

  @override
  void didUpdateWidget(MangaOtp old) {
    super.didUpdateWidget(old);
    final was = old.data.value, now = d.value, wrong = d.state == PinState.wrong;
    if (_text.text != now) _text.value = TextEditingValue(text: now, selection: TextSelection.collapsed(offset: now.length));
    if (wrong && _bad && now.isEmpty) return;
    if (wrong && (old.data.state != PinState.wrong || (now.isEmpty && was.length >= d.length))) return _miss();
    if (was == now && old.data.state == d.state) return;
    if (_bad) _clean();
    final fresh = <int>[];
    for (var i = 0; i < max(_cells.length, now.length); i++) {
      final ch = i < now.length ? now[i] : '';
      if (i >= _cells.length) _cells.add(_Cell());
      final c = _cells[i];
      if (c.digit == ch && (ch.isEmpty || c.ink.to == 1)) continue;
      if (ch.isEmpty) {
        c.ink.to = 0;
        c.squash.x = .9;
        continue;
      }
      if (c.digit != ch || c.ink.to == 0) fresh.add(i);
      c
        ..digit = ch
        ..shown = 0
        ..ink.x = .8
        ..ink.to = 1
        ..dot.x = 0
        ..dot.to = d.secret && !_peek ? 1 : 0;
      if (d.secret && !_peek) c.dot.x = 1;
    }
    _count();
    _seal.to = _full.to = _right ? 1 : 0;
    wake();
    if (_right && old.data.state != PinState.right) {
      _seal.to = 0;
      return _finish();
    }
    final go = ++_go;
    for (final (n, i) in fresh.indexed) {
      n == 0 || !lively ? _hit(i) : after(n * .09, () => go == _go ? _hit(i) : null);
    }
    if (fresh.isEmpty && lively && now.length < was.length) front.puff(_mid(now.length) + const Offset(0, 22), size: 6, n: 3, v: const Offset(14, -4), life: .4);
  }

  /// Phones show the last digit for a moment, if their owner wants that.
  bool get _peek => lively && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS) && WidgetsBinding.instance.platformDispatcher.brieflyShowPassword;

  /// Sees to it that there are as many boxes as are needed.
  void _count() {
    final n = max(d.length, d.value.length);
    while (_cells.length < n) {
      _cells.add(_Cell());
    }
    for (final (i, c) in _cells.indexed) {
      final to = i < n ? 1.0 : 0.0;
      if (to == 1 && c.here.to == 0 && i >= d.length) c.x.x = double.nan;
      c.here.to = to;
      if (i < d.length) c.here.x = 1;
    }
  }

  void _clean() {
    _bad = false;
    for (final c in _cells) {
      c
        ..digit = ''
        ..ink.x = 0
        ..ink.to = 0;
    }
  }

  (double wide, double gap, int n) _grid(double w) {
    final n = max(1, _cells.where((c) => c.here.to == 1).length), gap = n <= 5 ? 10.0 : max(3.0, 10 - (n - 5) * 1.2);
    return (min(46, (w - 8 - gap * (n - 1)) / n), gap, n);
  }

  Offset _mid(int i) {
    final w = box?.width ?? 0;
    final (wide, gap, n) = _grid(w);
    return Offset(w / 2 + (i - (n - 1) / 2) * (wide + gap), _high / 2);
  }

  /// The first two are stamped in with lines and dust, from the third on lightning links them.
  void _hit(int i) {
    if (i >= _cells.length) return;
    Haptic.tick();
    final c = _cells[i], heat = i < 2 ? 0 : 1;
    c
      ..squash.x = heat == 0 ? .72 : .66
      ..pop.x = heat == 0 ? 1.18 : 1.22;
    wake();
    if (!lively || box == null) return;
    if (i == 0) strike('hit');
    final at = _mid(i), u = _grid(box!.width).$1 / 46;
    if (heat == 0) {
      rear.focusLines(at, rx: 46 * u, ry: 48, outer: 158, n: 26, life: .19);
      for (final (x, y) in const [(-1.0, -1.0), (1.0, -1.0), (-1.0, 1.0), (1.0, 1.0)]) {
        front.puff(at + Offset(x * 30 * u, y * 32), size: 9 * max(.7, u), n: 3, v: Offset(x * 18, y * 13), life: .24);
      }
      if (i == 1) front.sfx('ka', at + const Offset(-6, -62), or: at + const Offset(-6, 62), size: 96, rot: -.08, life: .24);
      return;
    }
    final prev = _mid(i - 1), way = i.isEven ? 1.0 : -1.0;
    front
      ..animeBolt(prev + Offset(-16 * u, 22 * way), at + Offset(18 * u, -24 * way), width: 12 * max(.7, u), hot: true, life: .24)
      ..ticks(at + const Offset(-4, -34), dir: -pi / 2, r: 8, len: 16, fan: .85, life: .22)
      ..ticks(at + const Offset(-4, 34), dir: pi / 2, r: 8, len: 16, fan: .85, life: .22);
    if (i > 2) return front.shards(at + Offset(0, 30 * way), n: 3, speed: 130, size: 6, dir: pi / 2 * way, arc: 1.6, grav: 260, life: .36);
    for (final y in const [-1.0, 1.0]) {
      front.yutaponCubes(at + Offset(-8, y * 44), n: 3, speed: 155, size: 12.5, life: .3, grav: 210, spread: 34, dir: y * 1.55, arc: 1.4, focal: 180);
    }
    front.sfx('bachi', (prev + at) / 2 + const Offset(4, -66), or: (prev + at) / 2 + const Offset(4, 68), size: 112, rot: -.08, life: .24);
  }

  /// It was right: the whole row goes off, and is sealed.
  void _finish() {
    Haptic.beat();
    final go = ++_go, n = d.value.length;
    for (final c in _cells) {
      c
        ..squash.x = .68
        ..pop.x = 1.18;
    }
    wake();
    if (!lively || box == null) {
      _seal.to = 1;
      return;
    }
    final mid = box!.center(Offset.zero), first = _mid(0), last = _mid(max(0, n - 1)), half = max(100.0, (last.dx - first.dx) / 2 + 34);
    shout(mid);
    rear.inkBurst(mid, r: half * 1.24, spikes: 14, life: .34, twice: true);
    front.animeBolt(first + const Offset(-24, 26), last + const Offset(24, -28), width: 15, hot: true, life: .26);
    for (final (x, y, dir) in const [(-.36, -52.0, -2.05), (.4, 46.0, .85)]) {
      front.yutaponCubes(mid + Offset(x * half, y), n: 3, speed: 190, size: 13.5, life: .5, grav: 220, spread: 36, dir: dir, arc: 1.1, focal: 180);
    }
    front
      ..shards(mid, n: 7, speed: 230, size: 7, arc: tau, life: .6)
      ..sfx('don', mid + const Offset(4, -80), or: mid + const Offset(4, 82), size: 152, rot: -.07, life: .5);
    after(.3, () {
      if (go != _go || !_right) return;
      _seal
        ..x = .2
        ..to = 1;
      Haptic.tick();
      wake();
      front
        ..kira(first + const Offset(-20, -40), r: 17, life: .85, edge: colors.ink)
        ..kira(last + const Offset(-6, -46), r: 11, life: .78, edge: colors.ink)
        ..kira(first + const Offset(-18, 40), r: 11, life: .76, edge: colors.ink);
      after(.055, () => front.kira(last + const Offset(20, 40), r: 15, life: .82, edge: colors.ink));
    });
  }

  /// It was wrong: it shakes its head, and the digits break and drop out.
  void _miss() {
    Haptic.beat();
    final go = ++_go;
    if (d.value.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => mounted && d.state == PinState.wrong && d.value.isNotEmpty ? d.onChanged('') : null);
    if (!lively || box == null) {
      _clean();
      _count();
      _seal.to = _full.to = 0;
      return wake();
    }
    _bad = true;
    _seal.to = _full.to = 0;
    _shake.v = 760;
    for (final c in _cells) {
      if (c.digit.isEmpty) continue;
      c
        ..ink.x = 1
        ..ink.to = 1
        ..squash.x = .86;
    }
    strike('full');
    final s = box!, n = _cells.where((c) => c.digit.isNotEmpty).length, first = _mid(0), last = _mid(max(0, n - 1));
    front
      ..wob(first - const Offset(38, 0), dir: -1, life: .5)
      ..wob(last + const Offset(38, 0), life: .5)
      ..ticks(first + const Offset(-14, -30), dir: -2.3, r: 6, len: 15, life: .36)
      ..ticks(last + const Offset(14, -30), dir: -.8, r: 6, len: 15, life: .36)
      ..sfx('bachi', s.center(const Offset(0, -66)), or: s.center(const Offset(0, 68)), size: 104, rot: .06, life: .42);
    for (var i = 0; i < n; i++) {
      after(.26 + i * .04, () {
        if (go != _go) return;
        final at = _mid(i);
        _cells[i]
          ..ink.to = 0
          ..squash.x = 1.1;
        wake();
        front
          ..shards(at + const Offset(0, 6), n: 3, speed: 70, size: 5.5, dir: pi / 2, arc: 2, grav: 520, life: .55)
          ..puff(at + const Offset(0, 26), size: 5, n: 3, v: const Offset(0, 8), life: .4);
      });
    }
    after(.34 + n * .04, () {
      if (go != _go) return;
      _count();
      wake();
    });
    wake();
  }

  @override
  bool move(double dt) {
    var busy = false;
    final w = box?.width ?? 300;
    final (wide, gap, n) = _grid(w);
    _wide
      ..to = wide
      ..step(dt);
    for (final (i, c) in _cells.indexed) {
      final to = w / 2 + (i - (n - 1) / 2) * (wide + gap);
      if (c.x.x.isNaN || c.x.x == 0) c.x.x = to;
      c.x.to = to;
      if (c.digit.isNotEmpty && c.dot.to == 0 && d.secret) {
        c.shown += dt;
        if (c.shown > .55 || !lively || i < d.value.length - 1 && c.shown > .16 || _right) c.dot.to = 1;
      }
      for (final s in c.all) {
        s.step(dt);
      }
      busy |= c.all.any((s) => !s.rests) || (c.digit.isNotEmpty && c.dot.to == 0 && d.secret);
    }
    if (!lively) _shake.v = 0;
    for (final s in [_shake, _seal, _full]) {
      s.step(dt);
      busy |= !s.rests;
    }
    if (!busy && _cells.length > n) _cells.removeRange(n, _cells.length);
    return busy || !_wide.rests;
  }

  void _paint(Canvas c, Size size) {
    final a = context.c, p = colors, ink = mangaInk(a, p);
    final (wide, gap, n) = _grid(size.width);
    final next = _focus.hasFocus && !_right && d.value.length < n ? d.value.length : -1;
    behind(c);
    c.translate(_shake.x, 0);
    for (final (i, q) in _cells.indexed) {
      if (q.here.x < .02) continue;
      final x = q.x.x == 0 || q.x.x.isNaN ? size.width / 2 + (i - (n - 1) / 2) * (wide + gap) : q.x.x, w = min(_wide.x, wide * 1.4), h = min(54.0, max(38.0, w * 1.17));
      final face = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: w, height: h), Radius.circular(min(13, w * .28))), has = q.digit.isNotEmpty && q.ink.to == 1;
      c
        ..save()
        ..translate(x, size.height / 2)
        ..rotate(_shake.x * .004 * (i.isEven ? 1 : -1))
        ..scale((1 + (1 - q.squash.x) * .24) * q.pop.x * q.here.x, q.squash.x * q.pop.x * q.here.x)
        ..drawRRect(face.shift(const Offset(3, 3.8)), flat(a.dark ? p.deep : p.shade))
        ..drawRRect(face, flat(has ? role.box(a) : (a.dark ? a.surface3 : a.surface)));
      // Seen from the first box on, the colour of the open lock runs through the row.
      final flood = clamp01(_full.x * (1 + _cells.length * .18) - i * .18);
      if (flood > .01) {
        c
          ..save()
          ..clipRRect(face)
          ..drawRect(Rect.fromLTRB(-w / 2, h / 2 - h * flood, w / 2, h / 2), flat(role.main(a)))
          ..restore();
      }
      final sign = flood > .5 ? role.onMain(a) : (has ? role.onBox(a) : a.text), s = max(0.0, q.ink.x);
      if (q.digit.isNotEmpty && s > .02) {
        final dot = clamp01(q.dot.x);
        if (dot > .02) c.drawCircle(Offset.zero, w * .15 * dot * s, flat(sign));
        if (dot < .98) {
          final t = _digit(q.digit, sign, min(26, w * .6));
          c
            ..save()
            ..scale(s * (1 - dot));
          t.paint(c, Offset(-t.width / 2, -t.height / 2));
          c.restore();
        }
      }
      if (i == next) c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(0, h * .24), width: w * .36, height: 3), const Radius.circular(2)), flat(role.main(a)));
      c
        ..drawRRect(face, pen(_bad ? role.main(a) : (i == next ? role.main(a) : ink), i == next ? 2.8 : 2.2))
        ..restore();
    }
    if (_seal.x > .02) _paintSeal(c, a, p, size, n, wide, gap);
  }

  void _paintSeal(Canvas c, A4Colors a, FxColors p, Size size, int n, double wide, double gap) {
    c
      ..translate(size.width / 2 + (n - 1) / 2 * (wide + gap) + wide / 2 - 1, size.height / 2 - min(54.0, max(38.0, wide * 1.17)) / 2 + 1)
      ..scale(_seal.x)
      ..drawCircle(Offset.zero, 13, flat(p.fill))
      ..drawCircle(Offset.zero, 13, pen(p.ink, 2.4))
      ..drawPath(
          Path()
            ..moveTo(-5.4, .4)
            ..lineTo(-1.6, 4.4)
            ..lineTo(5.6, -4.2),
          pen(role.main(a.dark ? A4Colors.day : a), 3.4));
  }

  static final _digits = <(String, Color, double), TextPainter>{};
  static TextPainter _digit(String s, Color color, double size) {
    if (_digits.length > 60) _digits.clear();
    return _digits[(s, color, size)] ??= TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: s, style: T.headline.copyWith(color: color, fontSize: size, fontWeight: FontWeight.w800, height: 1)))..layout();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: _high,
        child: Stack(fit: StackFit.expand, children: [
          IgnorePointer(child: CustomPaint(painter: FxPainter(_paint, frame), isComplex: true)),
          Semantics(
            label: d.label,
            child: TextField(
              controller: _text,
              focusNode: _focus,
              autofocus: d.auto,
              obscureText: d.secret,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: d.onChanged,
              onEditingComplete: d.onSubmit ?? () {},
              onTapOutside: (_) {},
              showCursor: false,
              enableInteractiveSelection: false,
              expands: false,
              textAlign: TextAlign.center,
              style: T.headline.copyWith(color: context.c.text.withValues(alpha: 0), height: _high / 24),
              decoration: const InputDecoration.collapsed(hintText: null),
            ),
          ),
        ]),
      );
}
