import 'dart:math';

import 'package:flutter/services.dart';

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';
import 'parts.dart';

final cockpitStepper = Control(
  Style.cockpit,
  'stepper',
  words: ['pipi', 'juden'],
  skins: [Skin<AmountData>(CockpitStepper.new)],
  film: Film(
    (toy) => AmountData(toy.value + 60, min: 5, max: 90, steps: 17, label: t('narration.sleep.title'), say: (v) => t('voice.time.bare.minutes', {'n': v.round()}), onChanged: (v) => toy.value = v - 60, role: toy.role),
    acts: [...tap(.05, x: .46, hold: .07), ...tap(1, x: .46, hold: 1), ...tap(4.1, x: .14, hold: .07)],
    shots: const [0, .08, .14, .3, .7, 1.75, 1.87, 1.96, 2.1, 2.35, 2.9, 3.4, 4.2],
    size: const Size(364, 190),
    width: 340,
  ),
);

/// Two keys, a number between them, and ten cells that are charged one by one. A key goes down under the finger, the
/// glass flashes, the last cell flares. When the most is reached the whole panel is struck and the cable comes out.
class CockpitStepper extends StatefulWidget {
  const CockpitStepper(this.data, {super.key});
  final AmountData data;
  @override
  State<CockpitStepper> createState() => _CockpitStepperState();
}

class _CockpitStepperState extends State<CockpitStepper> with FxControl, Painted, Climax {
  static const _sheet = 423 / 1500, _keys = 366 / 631;
  late double _v = d.value;
  double _since = 9, _wait = 0, _t = 0, _press = 0, _wall = 9;
  int _side = 1, _held = 0, _ran = 0;
  bool _ring = false;

  AmountData get d => widget.data;
  @override
  FxRole get role => d.role;
  @override
  ArtBook get book => ArtBook.cockpit;
  @override
  List<String> get pictures => const ['stepper-sheet', 'stepper-strip', 'tri', 'caution', 'stepper-buttons', 'stepper-cutin'];
  bool _can(int by) => d.onChanged != null && d.next(by, _v) != _v;

  @override
  void didUpdateWidget(CockpitStepper old) {
    super.didUpdateWidget(old);
    _v = d.value;
  }

  @override
  bool move(double dt) {
    _t += dt;
    _since += dt;
    _wall += dt;
    if (_held != 0) _run(dt);
    final to = _held != 0 ? 1.0 : 0.0;
    _press = lively && _since > .07 ? _press + (to - _press) * (1 - exp(-dt * 40)) : (_held != 0 || (lively && _since < .07) ? 1 : 0);
    if ((_press - to).abs() < .02) _press = to;
    final big = climb(dt);
    if (!lively) _since = _wall = 9;
    return big || _held != 0 || _press != to || _since < 1.3 || _wall < .6;
  }

  void _down(int by) {
    calm();
    _side = _held = by;
    _ran = 0;
    _wait = .42;
    _press = 1;
    wake();
  }

  void _let() {
    if (_ran > 0) d.onEnd?.call(_v);
    _held = _ran = 0;
    wake();
  }

  void _run(double dt) {
    for (_wait -= dt; _wait <= 0 && _held != 0;) {
      if (!_can(_held)) return _let();
      _ran++;
      // Long ways, like the pages of a book, go in tens after a while.
      final far = _ran > 14 && (d.steps ?? 20) > 100;
      _wait += far ? .09 : max(.07, .15 - _ran * .008);
      _step(_held * (far ? 10 : 1));
    }
  }

  void _tapped(int by) {
    final ran = _ran > 0;
    _let();
    if (!ran) _key(by);
  }

  void _key(int by) {
    if (!_can(by)) return _stop(by.sign);
    _step(by);
    d.onEnd?.call(_v);
  }

  /// It can't go on: the sign lights up and the panel gives a short shake.
  void _stop(int by) {
    _side = by;
    _wall = 0;
    calm();
    Haptic.beat();
    wake();
  }

  void _step(int by) {
    final to = d.next(by, _v), top = by > 0 && to > _v && to >= d.max - d.step * .01;
    _v = to;
    d.onChanged!(to);
    if (!mounted) return;
    Haptic.tick();
    calm();
    _side = by.sign;
    _since = 0;
    wake();
    final s = box;
    if (s == null || !lively) return;
    if (top) {
      climax(() => front.sized(swell).sfx('juden', Offset(s.width * .7, s.height * .14), or: Offset(s.width * .7, s.height * .9), size: min(150, s.width * .36), rot: -.08 + rnd(-.03, .03), life: .95));
      return;
    }
    if (strike() == 0) return;
    final (_, keys) = _place(s);
    final x = keys.left + keys.width * (by > 0 ? .814 : .206);
    if (_ran % 3 == 0) front.sfx('pipi', Offset(x + rnd(-3, 3), keys.top - 3), or: Offset(x, keys.bottom + 12), size: min(64, keys.width * .34), rot: -.12 * by.sign + rnd(-.06, .06), life: .46);
  }

  double get _grown => (MediaQuery.textScalerOf(context).scale(20) / 20).clamp(1.0, 1.6);

  /// The sheet behind and the block with the keys; without a sheet where there is only room for the block.
  (Rect?, Rect) _place(Size size) {
    if (size.width < 236) return (null, Offset.zero & Size(size.width, size.width * _keys));
    final wide = size.width * _part, high = wide * _keys, sheet = size.width * _sheet, all = max(high, sheet);
    return (Rect.fromLTWH(0, (all - sheet) / 2, size.width, sheet), Rect.fromLTWH(size.width * .035, (all - high) / 2, wide, high));
  }

  double get _part => lerp(.52, .66, (_grown - 1) / .6);

  void _paint(Canvas c, Size size, FxColors p) {
    final art = this.art;
    if (art == null) return;
    final (sheet, keys) = _place(size);
    final deck = Deck(c, art, 'stepper', size.width);
    c.save();
    if (_wall < .3 && lively) {
      final off = shake(_t, 5);
      c.translate(off.dx, 0);
    }
    impactFrames(c, (Offset.zero & size).inflate(8), hit, p, () {
      if (sheet != null) _panel(c, deck, sheet, keys);
      _block(c, deck, keys);
    });
    c.restore();
    bandOf(c, art, 'stepper-cutin', Rect.fromLTWH(0, size.height * .13, size.width, size.height * .74));
  }

  void _panel(Canvas c, Deck deck, Rect sheet, Rect keys) {
    deck
      ..mount('stepper-sheet', on: sheet)
      ..write('stepper-sheet', 'number', '12', on: sheet);
    final left = keys.right + sheet.width * .018, right = sheet.left + sheet.width * .925, wide = right - left;
    final strip = Rect.fromLTWH(left, sheet.top + sheet.height * .25, wide, wide * 183 / 1066);
    deck.mount('stepper-strip', on: strip);
    final part = d.part.clamp(0.0, 1.0), n = d.value >= d.max ? 10 : max(d.value > d.min ? 1 : 0, (part * 10).floor()), full = n == 10, f = twelfth(_t), blink = full && hit >= 0 && f.isOdd;
    for (final (i, r) in deck.spots('stepper-strip', 'lamps', on: strip).indexed) {
      if (i >= n || blink) continue;
      final flare = i == n - 1 && _side > 0 && _since < .17 && lively;
      lamp(c, r.center, 0, flare ? Color.lerp(role.light, const Color(0xFFFFFFFF), .7)! : role.light, cell: flare ? r.inflate(r.width * .22) : r);
    }
    final low = sheet.top + sheet.height * .79, top = strip.bottom + sheet.height * .05, high = low - top, tri = Rect.fromLTWH(left + wide * .04, top, high * 224 / 171, high), sign = min(wide - tri.width - wide * .12, high * 520 / 153 * .92), plate = Rect.fromLTWH(tri.right + wide * .05, top + (high - sign * 153 / 520) / 2, sign, sign * 153 / 520);
    final room = sign > 42;
    if (room) {
      deck
        ..mount('caution', on: plate)
        ..caution(on: plate);
    }
    beacon(deck, room ? tri : tri.shift(Offset(left + wide / 2 - tri.center.dx, 0)), _wall < .6 && f % 4 < 2 ? FxRole.listen.light : null);
    if (room && _wall < .6 && f % 4 >= 2) glow(c, plate.inflate(6), role.light, strong: .8);
  }

  void _block(Canvas c, Deck deck, Rect keys) {
    deck.mount('stepper-buttons', on: keys);
    final glass = deck.spot('stepper-buttons', 'glass', on: keys);
    for (final (by, name) in const [(-1, 'less'), (1, 'more')]) {
      final down = by == _side ? _press : 0.0, r = deck.spot('stepper-buttons', name, on: keys);
      if (down > .02) _sink(c, deck.art, keys, by, down);
      if (!_can(by)) c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(r.width * .16)), flat(const Color(0x73241848)));
    }
    final flash = lively && (_since < .085 || hit > .168 && hit < 1.1 && twelfth(_t) % 4 < 2);
    Screen.draw(c, glass, wide: 120, color: role.light, flash: flash, t: null, draw: (s) {
      final h = s.size.height, slip = lively && _since >= .085 && _since < .25 ? (_since < .17 ? 7.0 : 2.5) * _side : 0.0;
      final m = RegExp(r'^([\d.,:]+)\s+(\S.*)$').firstMatch(d.tell(_v));
      if (m == null) return spell(s, d.tell(_v), Rect.fromLTWH(7, 6 + slip, 106, h - 10), want: 36, align: TextAlign.center);
      s
        ..text(m.group(1)!, 7, h * .42 + slip, size: 32, room: 106, align: TextAlign.center)
        ..text(m.group(2)!, 7, h * .83, size: 11.5, room: 106, align: TextAlign.center);
    });
  }

  /// The cap goes down into its socket and is lit through its paint.
  void _sink(Canvas c, Art art, Rect keys, int by, double k) {
    final from = Rect.fromLTWH(by < 0 ? .117 : .7325, .341, .162, .364), cap = Rect.fromLTWH(keys.left + from.left * keys.width, keys.top + from.top * keys.height, from.width * keys.width, from.height * keys.height), off = keys.height * .024 * k;
    c
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(cap, Radius.circular(cap.width * .16)))
      ..drawRect(cap, flat(steelInk));
    final to = Rect.fromLTRB(cap.left + off * .4, cap.top + off * 1.5, cap.right - off * .4, cap.bottom + off * .3);
    piece(c, art, 'stepper-buttons', from, to);
    lit(c, to, role.light);
    c.restore();
  }

  @override
  Widget build(BuildContext context) {
    final p = colors, on = d.onChanged != null;
    return LayoutBuilder(builder: (context, room) {
      var w = min(room.maxWidth.isFinite ? room.maxWidth : 340.0, 440.0);
      double high(double w) => w < 236 ? w * _keys : w * max(_part * _keys, _sheet);
      if (w < 236) w = min(w, 190 * _grown);
      if (room.maxHeight < high(w)) w = room.maxHeight / (w < 236 ? _keys : max(_part * _keys, _sheet));
      final size = Size(w, high(w)), keys = _place(size).$2, a = keys.left + keys.width * .3, b = keys.left + keys.width * .715;
      Widget side(int by) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: on ? (_) => _down(by) : null,
            onTapCancel: on ? _let : null,
            onTap: on ? () => _tapped(by) : null,
            child: MouseRegion(cursor: _can(by) ? SystemMouseCursors.click : MouseCursor.defer),
          );
      return Center(
        heightFactor: 1,
        child: Semantics(
          container: true,
          slider: true,
          enabled: on,
          label: d.label,
          value: d.tell(_v),
          increasedValue: _can(1) ? d.tell(d.next(1, _v)) : null,
          decreasedValue: _can(-1) ? d.tell(d.next(-1, _v)) : null,
          onIncrease: _can(1) ? () => _key(1) : null,
          onDecrease: _can(-1) ? () => _key(-1) : null,
          onTap: on ? d.onAsk : null,
          excludeSemantics: true,
          child: FocusableActionDetector(
            enabled: on,
            onShowFocusHighlight: (v) => setState(() => _ring = v),
            shortcuts: const {
              SingleActivator(LogicalKeyboardKey.arrowRight): _By(1),
              SingleActivator(LogicalKeyboardKey.arrowUp): _By(1),
              SingleActivator(LogicalKeyboardKey.arrowLeft): _By(-1),
              SingleActivator(LogicalKeyboardKey.arrowDown): _By(-1),
              SingleActivator(LogicalKeyboardKey.pageUp): _By(10),
              SingleActivator(LogicalKeyboardKey.pageDown): _By(-10),
            },
            actions: {
              _By: CallbackAction<_By>(onInvoke: (i) => _key(i.by)),
              if (d.onAsk != null) ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => d.onAsk!()),
            },
            child: CustomPaint(
              painter: FxPainter((c, s) => _paint(c, s, p), frame),
              foregroundPainter: _ring ? _Ring(keys, p.night ? const Color(0xFFFFFFFF) : context.c.accent) : null,
              child: SizedBox.fromSize(
                size: size,
                child: Stack(children: [
                  Positioned(left: 0, top: 0, bottom: 0, width: a, child: side(-1)),
                  if (d.onAsk != null && on) Positioned(left: a, top: 0, bottom: 0, width: b - a, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: d.onAsk, child: const MouseRegion(cursor: SystemMouseCursors.text))),
                  Positioned(left: b, top: 0, bottom: 0, width: min(size.width - b, keys.right - b + 14), child: side(1)),
                ]),
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _By extends Intent {
  const _By(this.by);
  final int by;
}

class _Ring extends CustomPainter {
  _Ring(this.at, this.color);
  final Rect at;
  final Color color;
  @override
  void paint(Canvas c, Size size) => c.drawRRect(RRect.fromRectAndRadius(at.inflate(1), const Radius.circular(18)), pen(color, 2.5));
  @override
  bool shouldRepaint(_Ring old) => old.at != at || old.color != color;
}
