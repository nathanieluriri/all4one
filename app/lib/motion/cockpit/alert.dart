import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';
import 'parts.dart';

final cockpitAlert = Control(
  Style.cockpit,
  'alert',
  words: ['bii', 'keiho'],
  leave: .75,
  skins: [Skin<AlarmData>(CockpitAlert.new)],
  film: Film(
    (toy) => toy.count == 0
        ? AlarmData(t('motion.film.nearlyFull'), t('motion.film.nearlyFullBody'), action: t('wait.freeSpace'), onAction: () {}, close: () => toy.count++, role: toy.role)
        : AlarmData(t('motion.film.damaged'), t('motion.film.damagedBody'), action: t('motion.film.anotherFile'), onAction: () {}, close: () => toy.count++),
    acts: [...tap(1.45, x: .55, y: .465, hold: .1), ...tap(4.6, x: .55, y: .465, hold: .1)],
    shots: const [0, .12, .3, .8, 1.52, 1.6, 1.68, 1.85, 2.15, 2.6, 3, 3.3, 4.4, 4.8, 5.1, 5.3],
    size: const Size(364, 350),
    width: 340,
  ),
);

/// A panel that calls. The lamp of its level blinks, the glass writes what is wrong, and a danger strikes the whole panel
/// and sends its missiles across it. What there is to read stays readable, and after a moment all of it stands still. The
/// long bar puts it away at once.
class CockpitAlert extends StatefulWidget {
  const CockpitAlert(this.data, {super.key});
  final AlarmData data;
  @override
  State<CockpitAlert> createState() => _CockpitAlertState();
}

class _CockpitAlertState extends State<CockpitAlert> with FxControl, Painted, Climax {
  static const _high = 955 / 1500, _cut = Cut(y: (.28, .4)), _side = .066, _top = .108, _foot = .118;
  static const _busy = 2.2;
  double _t = 0, _since = 9, _gone = -1, _bar = 0, _go = 0;
  bool _pressed = false, _pushed = false;

  AlarmData get d => widget.data;
  @override
  FxRole get role => d.role;
  @override
  ArtBook get book => ArtBook.cockpit;
  @override
  List<String> get pictures => const ['alert-sheet', 'tri', 'caution', 'alert-panel', 'alert-cutin'];

  /// Which of the three lamps.
  int get _level => switch (role) { FxRole.danger => 0, FxRole.listen => 1, _ => 2 };

  @override
  void arrived() => _call();

  @override
  void didUpdateWidget(CockpitAlert old) {
    super.didUpdateWidget(old);
    if (old.data.title != d.title || old.data.body != d.body || old.data.role != d.role) _call();
  }

  void _call() {
    _gone = -1;
    _since = 0;
    calm();
    wake();
    final s = box;
    if (!lively || s == null) return;
    final from = Offset(s.width * .5, s.width * .035), or = Offset(s.width * .5, s.height - 4);
    if (role == FxRole.danger) {
      climax(() => front.sfx('keiho', from, or: or, size: s.width * .46, rot: -.07 + rnd(-.03, .03), life: 1));
    } else if (strike() > 0) {
      front.sfx('bii', from + Offset(rnd(-8, 8), 0), or: or, size: s.width * .27, rot: -.1 + rnd(-.05, .05), life: .6);
    }
  }

  void _close() {
    d.close();
    if (!mounted) return;
    Haptic.beat();
    calm();
    _pressed = false;
    _gone = 0;
    wake();
    final s = box;
    if (s == null || strike() == 0) return;
    final r = _panel(s.width), at = Offset(r.left + r.width * .57, r.top + r.height * .765);
    front
      ..ticks(at + Offset(r.width * .35, 0), dir: 0, n: 3, r: 5, len: 11, life: .34, fan: .6)
      ..ticks(at - Offset(r.width * .35, 0), dir: pi, n: 3, r: 5, len: 11, life: .34, fan: .6);
  }

  @override
  bool move(double dt) {
    _t += dt;
    _since += dt;
    if (_gone >= 0) _gone += dt;
    if (!lively) {
      _since = 9;
      if (_gone >= 0) _gone = 9;
    }
    double near(double v, bool on) => !lively || (v - (on ? 1 : 0)).abs() < .02 ? (on ? 1 : 0) : v + ((on ? 1 : 0) - v) * (1 - exp(-dt * 40));
    _bar = near(_bar, _pressed);
    _go = near(_go, _pushed);
    final big = climb(dt);
    return big || _since < _busy || (_gone >= 0 && _gone < 1) || (_bar > 0 && _bar < 1) || (_go > 0 && _go < 1);
  }

  Rect _panel(double w) => Rect.fromLTWH(w * _side, w * _top, w * (1 - _side * 2), w * (1 - _side * 2) * 514 / 1100);
  /// Large words need the whole row.
  double _left(double w, double grown) => grown > 1.3 ? 0 : 46 * 224 / 171 + w * .02;
  double _row(double grown) => d.action == null ? 36 : 50 * grown;
  double get _grown => (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 1.8);

  void _paint(Canvas c, Size size, FxColors p, double grown) {
    final art = this.art;
    if (art == null) return;
    final deck = Deck(c, art, 'alert', size.width), all = Offset.zero & size, f = twelfth(_t), hot = role == FxRole.danger && _gone < 0, live = _since < _busy, panel = _panel(size.width), unit = size.width / 1500;
    c.save();
    if (hot && _since > .168 && _since < 1.4) {
      final off = shake(_t, 2.6);
      c.translate(off.dx, off.dy);
    }
    impactFrames(c, all.inflate(8), hit, p, () {
      stretch(c, art, 'alert-sheet', all, unit, _cut, shadow: 2.5);
      _signs(deck, all, unit);
      deck.mount('alert-panel', on: panel);
      final lamps = deck.spots('alert-panel', 'lamps', on: panel), blink = !live || (hot ? f.isEven : f % 6 < 4);
      if (_gone >= 0) {
        lamp(c, Offset.zero, 0, FxRole.done.light, cell: lamps.last);
      } else if (blink) {
        lamp(c, Offset.zero, 0, role.light, cell: lamps[_level]);
      }
      _glass(c, deck.spot('alert-panel', 'glass', on: panel), f, hot, live, grown);
      _okay(c, deck.spot('alert-panel', 'button', on: panel));
      _signals(c, deck, size, f, hot, live, grown);
    });
    c.restore();
    final high = panel.height * .66;
    bandOf(c, art, 'alert-cutin', Rect.fromLTWH(0, panel.top + panel.height * .03, size.width, high));
  }

  void _signs(Deck deck, Rect all, double unit) {
    final natural = Rect.fromLTWH(0, 0, all.width, all.width * _high);
    deck
      ..write('alert-sheet', 'alert', Signs.of('alert'), on: natural)
      ..write('alert-sheet', 'number', '06', on: natural);
  }

  void _signals(Canvas c, Deck deck, Size size, int f, bool hot, bool live, double grown) {
    final w = size.width, row = _row(grown), low = size.height - w * _foot - 2, high = d.action == null ? 34.0 : 46.0, tri = d.action == null ? Rect.fromLTWH(w * .53, low - high, high * 224 / 171, high) : Rect.fromLTWH(w * .085, low - row / 2 - high / 2, high * 224 / 171, high);
    c
      ..save()
      ..clipRect(Rect.fromLTWH(w * .06, 0, w * .88, size.height - w * .06));
    if (d.action == null || grown <= 1.3) beacon(deck, tri, _gone < 0 && (!live || f % 6 < 3) ? (hot ? FxRole.danger.light : FxRole.listen.light) : null);
    c.restore();
    if (d.action != null) return _action(c, Rect.fromLTRB(w * .09 + _left(w, grown), low - row, w * .92, low), grown);
    final wide = w * .92 - tri.right - w * .03, plate = Rect.fromLTWH(tri.right + w * .03, tri.center.dy - wide * 153 / 520 / 2, wide, wide * 153 / 520);
    deck
      ..mount('caution', on: plate)
      ..caution(on: plate);
    if (hot && live && f % 4 < 2) glow(c, plate.inflate(6), FxRole.danger.light, strong: .8);
  }

  void _action(Canvas c, Rect r, double grown) {
    final face = keycap(c, r, press: _go, light: role.light, seed: 4), s = 5.5 * min(1.3, grown), at = Offset(face.right - 12 * min(1.3, grown), face.center.dy);
    c.drawPath(
        Path()
          ..moveTo(at.dx - s * 1.6, at.dy)
          ..lineTo(at.dx + s * .6, at.dy)
          ..moveTo(at.dx - s * .3, at.dy - s * .9)
          ..lineTo(at.dx + s * .6, at.dy)
          ..lineTo(at.dx - s * .3, at.dy + s * .9),
        pen(steelInk, 2.4 * min(1.3, grown)));
  }

  void _okay(Canvas c, Rect r) {
    if (_bar > .02) lit(c, r, Color.lerp(const Color(0xFFFFFFFF), role.light, _bar)!, round: .3);
    final s = r.height * .24, x = r.center.dx, y = r.center.dy;
    letter(c, t('motion.ok'), Offset(x + s * 1.5, y) & Size.zero, size: r.height * .5, room: Size(r.width * .4, r.height), color: const Color(0xFF2B2622), style: Deck.sign, least: 4);
    c.drawPath(
        Path()
          ..moveTo(x - s * 3.4, y)
          ..lineTo(x - s * 2.6, y + s * .85)
          ..lineTo(x - s * 1.1, y - s),
        pen(const Color(0xFF2B2622), s * .5));
  }

  void _glass(Canvas c, Rect glass, int f, bool hot, bool live, double grown) {
    if (_gone >= 0) return _off(c, glass);
    final flash = hot && lively && _since > .168 && _since < 1.35 && f % 4 < 2;
    Screen.draw(c, glass, wide: 262, color: role.light, flash: flash, round: .12, draw: (s) {
      if (hot && live && lively) s.c.translate(((hash(f * 1.3) - .5) * 3).roundToDouble(), 0);
      final head = grown < 1.3, h = s.size.height;
      if (head) {
        s
          ..warn(const Offset(46, 14), 8.5, on: true)
          ..text(Signs.of(role == FxRole.read ? 'alert' : 'caution'), 60, 14.5, size: 9, room: 132);
        for (var i = 0; i < 3; i++) {
          s.block(Rect.fromLTWH(210 + i * 14, 6 + (2 - i) * 4.5, 10, 8 + i * 4.5), on: i <= 2 - _level, lean: 0);
        }
        s.c.drawRect(Rect.fromLTWH(12, 27.5, 238, 1), flat(s.soft));
      }
      spell(s, d.title, Rect.fromLTRB(14, head ? 31 : 9, 250, h - (head ? 5 : 8)), want: 20, shown: lively ? (_since * 30).floor() : null, cursor: f.isOdd);
    });
  }

  /// Seen: a tick in green, then the tube goes out in a line and a dot.
  void _off(Canvas c, Rect glass) {
    final k = _gone, light = FxRole.done.light;
    if (k < .34 || !lively) {
      return Screen.draw(c, glass, wide: 262, color: light, flash: lively && k < .09, round: .12, draw: (s) {
        final m = s.size.center(Offset.zero);
        s.line(
            Path()
              ..moveTo(m.dx - 22, m.dy)
              ..lineTo(m.dx - 7, m.dy + 16)
              ..lineTo(m.dx + 24, m.dy - 18),
            w: 8);
      });
    }
    final q = twelfth(k - .34) / 4;
    if (q >= 1) return;
    final wide = glass.width * (q < .5 ? .84 : .2), high = q < .25 ? 5.0 : 2.0;
    glow(c, Rect.fromCenter(center: glass.center, width: wide, height: high * 6), light);
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: glass.center, width: wide, height: high), const Radius.circular(3)), flat(const Color(0xFFF1FFF8)));
  }

  @override
  Widget build(BuildContext context) {
    final p = colors, grown = _grown;
    return LayoutBuilder(builder: (context, room) {
      final w = min(room.maxWidth.isFinite ? room.maxWidth : 340.0, 460.0), panel = _panel(w), row = _row(grown), bar = panel.top + panel.height * .6;
      final face = SizedBox(
        width: w,
        child: CustomPaint(
          painter: FxPainter((c, s) => _paint(c, s, p, grown), frame),
          child: Stack(children: [
            Padding(
              padding: EdgeInsets.fromLTRB(w * .09, panel.bottom + 1, w * .09, w * _foot + 2),
              child: Struck(() => hit, frame, p, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.body, style: T.bodyM.copyWith(color: stencil, fontWeight: FontWeight.w500)),
                const SizedBox(height: 8),
                if (d.action case final action?)
                  Padding(
                    padding: EdgeInsets.only(left: _left(w, grown)),
                    child: Touch(
                      label: action,
                      radius: 8,
                      ring: const Color(0xFFFFFFFF),
                      onTap: d.onAction,
                      onDown: (_) => _push(true),
                      onUp: (_) => _push(false),
                      onCancel: () => _push(false),
                      child: SizedBox(
                        height: row,
                        width: double.infinity,
                        child: ListenableBuilder(
                          listenable: frame,
                          builder: (context, child) => Transform.translate(offset: Offset(0, _go * 2.6), child: child),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(16, 2, 30 * min(1.3, grown), 9),
                            child: Align(alignment: Alignment.centerLeft, child: Text(action, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.labelL.copyWith(color: steelInk, height: 1.1, fontWeight: FontWeight.w800))),
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  SizedBox(height: row),
              ])),
            ),
            Positioned(
              left: panel.left + panel.width * .22,
              width: panel.width * .7,
              top: bar,
              height: max(44, panel.height * .27),
              child: Touch(
                label: t('common.close'),
                radius: 10,
                ring: const Color(0xFFFFFFFF),
                onTap: _close,
                onDown: (_) {
                  _pressed = true;
                  wake();
                },
                onCancel: () {
                  _pressed = false;
                  wake();
                },
                child: const SizedBox.expand(),
              ),
            ),
          ]),
        ),
      );
      return FittedBox(fit: BoxFit.scaleDown, child: Semantics(container: true, explicitChildNodes: true, liveRegion: true, label: d.title, child: face));
    });
  }

  void _push(bool on) {
    _pushed = on;
    wake();
  }
}
