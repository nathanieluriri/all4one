import 'dart:math';

import 'package:flutter/widgets.dart';

import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import '../ui/widgets.dart' show A4Icon2;
import 'soap.dart';

class Scene {
  const Scene(this.size, this.moments, this.build);
  final Size size;

  /// Seconds at which a picture is taken.
  final List<double> moments;
  final Widget Function(SoapClock clock, A4Colors c) build;
}

final scenes = <String, Scene>{
  'nav': Scene(const Size(390, 270), const [.2, .55, .68, .8, 2.2], nav),
  'add': Scene(const Size(390, 340), const [.2, .42, .5, .6, 1.8, 2.62], add),
  'hold': Scene(const Size(390, 340), const [.2, .75, 1.3, 1.92, 2.06, 2.18], hold),
  'slider': Scene(const Size(390, 270), const [.2, .5, .68, 1.0, 2.4], slider),
  'dial': Scene(const Size(390, 340), const [.2, .7, 1.1, 1.5, 3.0], dial),
  'look': Scene(const Size(420, 330), const [1.0, 3.5], look),
  'tear': Scene(const Size(560, 330), const [1.0], tear),
};

/// Pictures are taken at 2, the app passes MediaQuery.devicePixelRatioOf(context).
const pixelRatio = 2.0;

double ease(double t) => t <= 0 ? 0 : (t >= 1 ? 1 : t * t * (3 - 2 * t));
double mix(double a, double b, double t) => a + (b - a) * t;

/// 0 to 1 from a standstill, with a little overshoot.
double spring(double t, {double damp = 8, double speed = 10}) => t <= 0 ? 0 : 1 - exp(-damp * t) * (cos(speed * t) + damp / speed * sin(speed * t));

/// The wobble of a bubble that was let go at time 0.
double ring(double t, double size) => t <= 0 ? 0 : size * exp(-4.5 * t) * cos(21 * t);

Color readTint(A4Colors c) => const Color(0xFFA98BFF);
Color listenTint(A4Colors c) => c.listen;

/// Off for the contrast check, which compares each picture with the same one without labels.
bool labels = true;

Widget at(Offset center, Widget child, {double width = 160, double height = 40}) =>
    Positioned(left: center.dx - width / 2, top: center.dy - height / 2, width: width, height: height, child: Center(child: child));

Widget icon(IconPaths i, Offset center, Color color, {double size = 22, double turn = 0, double shown = 1}) => at(
  center,
  Opacity(
    opacity: labels ? shown.clamp(0, 1) : 0,
    child: Transform.rotate(angle: turn, child: A4Icon2(i, color, size: size)),
  ),
);

Widget text(String s, TextStyle style, Color color) => Text(s, maxLines: 1, overflow: TextOverflow.visible, softWrap: false, style: style.copyWith(color: labels ? color : const Color(0x00000000)));

Widget _film(SoapClock clock, List<SoapFilm> films, {List<SoapSpray> sprays = const []}) => Positioned.fill(
  child: CustomPaint(
    painter: SoapPainter(films, clock: clock, pixelRatio: pixelRatio, sprays: sprays),
  ),
);

class _Book extends StatelessWidget {
  const _Book(this.title, this.where, this.done, this.cover, {this.listen = false});
  final String title, where;
  final double done;
  final Color cover;
  final bool listen;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
    child: Row(
      children: [
        Container(
          width: 42,
          height: 58,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: cover, borderRadius: BorderRadius.circular(6)),
          child: text(title.split(' ').map((w) => w[0]).join(), T.badge, const Color(0xFFF2E6D0)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              text(title, T.titleM, context.c.text),
              text(where, T.bodyS, context.c.text2),
              const SizedBox(height: 8),
              Stack(
                children: [
                  Container(height: 3, color: context.c.surface3),
                  FractionallySizedBox(widthFactor: done, child: Container(height: 3, color: listen ? context.c.listen : context.c.accent)),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// 1. The navigation row: the size of the chosen bubble flows to the next one, along the row.
Widget nav(SoapClock clock, A4Colors c) {
  const names = ['Library', 'History', 'Stats', 'More'];
  const icons = [A4Icons.libraryBig, A4Icons.history, A4Icons.chartLine, A4Icons.ellipsis];
  const small = 21.0, large = 31.0, y = 206.0, tap = .4, travel = .55;
  double x(num i) => 48.75 + 97.5 * i;
  final t = clock.now - tap, s = (t / travel).clamp(0.0, 1.0), flow = sin(pi * s);
  final leaves = ease(t / .35), arrives = spring(t - travel * .75);
  final radii = [mix(large, small, leaves), small + 5 * flow, mix(small, large, arrives), small];
  final chosen = [1 - leaves, 0.0, arrives.clamp(0.0, 1.0), 0.0];
  return Stack(
    children: [
      Positioned(
        left: 0,
        right: 0,
        top: 14,
        child: const Column(
          children: [
            _Book('Moby Dick', 'Chapter 41 · 6 h 10 min left', .38, Dye.navy),
            _Book('The Time Machine', 'Listening · 48 min left', .71, Dye.vermilion, listen: true),
          ],
        ),
      ),
      Positioned(left: 0, right: 0, top: 158, bottom: 0, child: ColoredBox(color: c.surface)),
      Positioned(left: 0, right: 0, top: 158, height: 1, child: ColoredBox(color: c.line)),
      _film(clock, [
        SoapFilm(
          [
            for (var i = 0; i < 4; i++)
              SoapShape.circle(
                Offset(x(i), y),
                radii[i],
                glow: mix(.25, 1, chosen[i]),
                nm: const [0.0, 110.0, -60.0, 60.0][i],
                wobble: i == 0 ? ring(t - .3, 2.2) : (i == 2 ? ring(t - travel, 2.6) : 0),
              ),
            if (flow > .02) SoapShape.circle(Offset(x(2 * ease(s)), y), 18 * sqrt(flow), glow: .8),
          ],
          night: c.dark,
          tint: readTint(c),
          blend: 1 + 40 * flow,
        ),
      ]),
      for (var i = 0; i < 4; i++) ...[
        icon(icons[i], Offset(x(i), y), Color.lerp(c.text2, c.text, chosen[i])!, size: mix(20, 26, chosen[i])),
        at(Offset(x(i), y + 47), text(names[i], chosen[i] > .5 ? T.labelM.copyWith(fontWeight: FontWeight.w700) : T.labelM, chosen[i] > .5 ? c.text : c.text2)),
      ],
    ],
  );
}

/// 2. The add button: four buds pinch off the hub, which gets smaller by as much as they take.
Widget add(SoapClock clock, A4Colors c) {
  const names = ['Files', 'Folder', 'From a link', 'Paste text'];
  const icons = [A4Icons.fileText, A4Icons.folderPlus, A4Icons.link, A4Icons.stickyNote];
  const turns = [-160.0, -114.0, -66.0, -20.0];
  const hub = Offset(195, 268), tap = .3, choose = 2.3;
  final t = clock.now - tap, open = ease(t / .5);
  final out = [for (var i = 0; i < 4; i++) spring(t - .025 * (1.5 - i).abs(), damp: 7, speed: 7)];
  final buds = [
    for (var i = 0; i < 4; i++) hub + Offset(cos(turns[i] * pi / 180) * 128, sin(turns[i] * pi / 180) * 112) * out[i],
  ];
  final late = clock.now - choose, swell = ease(late / .24), pop = ((late - .24) / .16).clamp(0.0, 1.0);
  final link = SoapShape.circle(buds[2], mix(27, 32, swell), glow: mix(.5, 1, swell), nm: 40, wobble: ring(t - .5, 2));
  final films = [
    SoapFilm(
      [
        SoapShape.circle(hub, mix(36, 25, open), glow: mix(1, .3, open), wobble: ring(t, 3)),
        if (t > 0)
          for (var i = 0; i < 4; i++)
            if (i != 2 || late < 0) SoapShape.circle(buds[i], mix(20, 27, ease(t / .3)), glow: .5, nm: const [0.0, 120.0, 40.0, -80.0][i], wobble: ring(t - .4 - .03 * i, 2.4)),
      ],
      night: c.dark,
      tint: readTint(c),
      // The reach grows while they leave, which draws out necks, and lets go all at once.
      blend: mix(6, 74, ease(t / .16) - ease((t - .2) / .1)),
    ),
    if (late >= 0 && pop < 1) SoapFilm([link], night: c.dark, tint: readTint(c), pop: pop, popAt: buds[2] + const Offset(8, -12), popReach: 46),
  ];
  return Stack(
    children: [
      Positioned(left: 20, top: 18, child: text('Library', T.headline, c.text)),
      Positioned(left: 20, top: 50, child: text('Nothing here yet. Add your first book.', T.bodyM, c.text2)),
      _film(clock, films, sprays: [SoapSpray(buds[2], 32, buds[2] + const Offset(8, -12), late - .24, night: c.dark, tint: readTint(c), lasts: .16, count: 36)]),
      icon(A4Icons.plus, hub, c.text, size: mix(28, 22, open), turn: open * pi / 4),
      for (var i = 0; i < 4; i++) ...[
        icon(icons[i], buds[i], c.text, size: 22, shown: i == 2 && pop > 0 ? 0 : (t - .24) * 6),
        at(buds[i] + const Offset(0, 40), Opacity(opacity: ((t - .5) * 4).clamp(0, 1), child: text(names[i], T.labelM, c.text))),
      ],
    ],
  );
}

/// 3. Hold to confirm: the film swells out of the button, its neck pinches, and it tears.
Widget hold(SoapClock clock, A4Colors c) {
  const button = Offset(195, 284), half = Size(122, 26), press = .35, full = 1.65;
  final t = clock.now - press, held = (t / full).clamp(0.0, 1.0), burst = t - full, done = burst > 0;
  final grow = ease(held * .5) * 2, r = mix(14, 74, sqrt(held)) * min(1, grow * 12), lift = mix(-8, 58, held);
  final shake = 1.4 * ease((held - .7) / .3) * sin(clock.now * 47);
  final orb = SoapShape.circle(button - Offset(0, half.height + lift), max(r, .1), glow: 1, wobble: shake + .18 * r * ease(1 - held * 1.7) - 1.5 * held);
  final hole = orb.center + const Offset(-22, -34);
  final pill = SoapShape(button, half, half.height, glow: done ? .8 : .35, nm: done ? 80 * exp(-4 * burst) : 0);
  final pop = (burst / .2).clamp(0.0, 1.0);
  final tint = done ? Color.lerp(readTint(c), c.success, ease(burst / .3))! : readTint(c);
  final quiet = Rect.fromCenter(center: button, width: 206, height: 30);
  return Stack(
    children: [
      Positioned(left: 20, top: 18, child: text('The end', T.headline, c.text)),
      Positioned(left: 20, top: 50, child: text('Frankenstein, Mary Shelley. 7 h 12 min of reading.', T.bodyM, c.text2)),
      _film(clock, [
        SoapFilm(done || held == 0 ? [pill] : [pill, orb], night: c.dark, tint: tint, blend: mix(30, 9, ease((held - .82) / .18)), quiet: quiet, grain: 58),
        if (done && pop < 1) SoapFilm([orb], night: c.dark, tint: readTint(c), pop: pop, popAt: hole, popReach: 124, grain: 58),
      ], sprays: [SoapSpray(orb.center, 74, hole, burst, night: c.dark, tint: readTint(c), seed: 5)]),
      at(
        button,
        width: 240,
        done
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [A4Icon2(A4Icons.check, c.text, size: 20), const SizedBox(width: 8), text('Finished', T.titleM, c.text)],
              )
            : text(held == 0 ? 'Hold to mark as finished' : 'Keep holding · ${(held * 100).round()}%', T.titleM, c.text),
      ),
    ],
  );
}

/// 4. The slider: the filled part is film and ends in a bubble, the thumb. Dragged fast, both stretch.
Widget slider(SoapClock clock, A4Colors c) {
  final t = clock.now;
  double value(double t) => mix(mix(.24, .78, ease((t - .3) / .5)), .64, ease((t - .8) / .3));
  Widget one(double top, String name, String shown, IconPaths i, double value, double speed, double shake, Color tint) {
    const left = 20.0, right = 370.0, thumb = 24.0;
    final x = mix(left + thumb, right - thumb, value), y = top + 62, tug = max(0.0, speed) * 11, end = x - max(6, tug);
    return Stack(
      children: [
        Positioned(left: left, top: top, child: text(name, T.titleM, c.text)),
        Positioned(right: left, top: top, child: text(shown, T.titleM, c.text2)),
        Positioned.fromRect(
          rect: Rect.fromLTRB(left, y - 17, right, y + 17),
          child: DecoratedBox(
            decoration: BoxDecoration(color: c.dark ? c.surface2 : c.surface3, border: Border.all(color: c.lineStrong), borderRadius: BorderRadius.circular(17)),
          ),
        ),
        _film(clock, [
          SoapFilm(
            [
              SoapShape(Offset((left + 3 + end) / 2, y), Size((end - left - 3) / 2, 14), 14, glow: 1),
              SoapShape.circle(Offset(x - tug / 2, y), thumb, glow: 1, nm: 130, wobble: shake - min(0, speed) * 3),
            ],
            night: c.dark,
            tint: tint,
            blend: 14,
            pull: Offset(tug, 0),
            pullAt: Offset(x - tug / 2, y),
            pullRadius: thumb,
          ),
        ]),
        icon(i, Offset(x, y), c.text),
      ],
    );
  }

  return Stack(
    children: [
      Positioned.fill(
        child: one(24, 'Brightness', '${(value(t) * 100).round()}%', A4Icons.sun, value(t), (value(t + .01) - value(t - .01)) / .02, ring(t - 1.05, 2.5), readTint(c)),
      ),
      Positioned.fill(child: one(148, 'Narration speed', '1.25×', A4Icons.gauge, .42, 0, 0, listenTint(c))),
    ],
  );
}

/// 5. The dial: turning it drags the film round, the bead is a bubble stuck to the rim.
Widget dial(SoapClock clock, A4Colors c) {
  const middle = Offset(195, 186), r = 84.0;
  double value(double t) => mix(15, 45, ease((t - .4) / 1));
  final t = clock.now, minutes = value(t), speed = value(t + .02) - value(t - .02);
  double angle(double m) => (135 + 270 * m / 60) * pi / 180;
  Offset on(double m, double radius) => middle + Offset(cos(angle(m)), sin(angle(m))) * radius;
  return Stack(
    children: [
      Positioned(left: 20, top: 18, child: text('Sleep timer', T.headline, c.text)),
      Positioned.fill(child: CustomPaint(painter: _Ticks(minutes, on, middle, angle, c))),
      _film(clock, [
        SoapFilm(
          [SoapShape.circle(middle, r, glow: 1, wobble: speed * .9), SoapShape.circle(on(minutes, r + 5), 13, glow: .6, nm: 120)],
          night: c.dark,
          tint: listenTint(c),
          blend: 12,
          swirl: (minutes - 15) * .05 + speed * .5,
          center: middle,
          grain: 60,
          quiet: Rect.fromCenter(center: middle, width: 96, height: 72),
        ),
      ]),
      Positioned.fromRect(
        rect: Rect.fromCircle(center: on(minutes, r + 5), radius: 3),
        child: DecoratedBox(
          decoration: BoxDecoration(color: c.listenText, shape: BoxShape.circle),
        ),
      ),
      at(middle - const Offset(0, 7), text('${minutes.round()}', T.display.copyWith(fontSize: 46, height: 1), c.text), height: 60),
      at(middle + const Offset(0, 25), text('minutes', T.labelM, c.text)),
      at(const Offset(195, 312), text('The narrator stops at 23:${12 + minutes.round()}', T.bodyM, c.text2), width: 300),
    ],
  );
}

class _Ticks extends CustomPainter {
  _Ticks(this.minutes, this.on, this.middle, this.angle, this.c);
  final double minutes;
  final Offset Function(double minutes, double radius) on;
  final Offset middle;
  final double Function(double) angle;
  final A4Colors c;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..strokeCap = StrokeCap.round;
    for (var m = 0; m <= 60; m += 5) {
      final big = m % 15 == 0;
      canvas.drawLine(
        on(m.toDouble(), 113),
        on(m.toDouble(), big ? 122 : 119),
        p
          ..strokeWidth = big ? 2 : 1.4
          ..color = m <= minutes ? c.listenText : c.track,
      );
    }
    canvas.drawArc(
      Rect.fromCircle(center: middle, radius: 106),
      angle(0),
      angle(minutes) - angle(0),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = c.listenText.withValues(alpha: .7),
    );
  }

  @override
  bool shouldRepaint(_Ticks old) => old.minutes != minutes || old.c != c;
}

/// Tuning boards, not part of the demonstrations.
Widget look(SoapClock clock, A4Colors c) {
  SoapFilm film(List<SoapShape> s, {double blend = 1, Offset pull = Offset.zero, Offset at = Offset.zero, double pop = 0, double reach = 0, Color? tint, double lean = .4}) =>
      SoapFilm(s, night: c.dark, tint: tint ?? readTint(c), lean: lean, blend: blend, pull: pull, pullAt: at, pop: pop, popAt: at, popReach: reach);
  return Stack(
    children: [
      _film(clock, [
        film([SoapShape.circle(const Offset(90, 90), 70, glow: 1)]),
        film([SoapShape.circle(const Offset(190, 45), 26, nm: 90)]),
        film([SoapShape.circle(const Offset(190, 115), 26, nm: 220)], tint: c.listen),
        film([const SoapShape(Offset(320, 40), Size(84, 24), 24)]),
        film([const SoapShape(Offset(318, 106), Size(80, 32), 14, glow: .9)]),
        film([for (final (x, y, r) in const [(80.0, 265.0, 30.0), (34.0, 220.0, 20.0), (80.0, 205.0, 20.0), (130.0, 226.0, 20.0)]) SoapShape.circle(Offset(x, y), r)], blend: 26),
        film([SoapShape.circle(const Offset(215, 220), 40)], pop: .4, at: const Offset(200, 205), reach: 80),
        film([SoapShape.circle(const Offset(300, 210), 34)], pull: const Offset(26, 18), at: const Offset(300, 210), tint: c.listen),
        film([SoapShape.circle(const Offset(230, 295), 24)], lean: 0),
        film([SoapShape.circle(const Offset(290, 295), 24)], lean: .8),
        film([SoapShape.circle(const Offset(350, 295), 24)], lean: .8, tint: c.listen),
      ]),
    ],
  );
}

Widget tear(SoapClock clock, A4Colors c) => Stack(
  children: [
    _film(
      clock,
      [
        for (var i = 0; i < 4; i++)
          SoapFilm(
            [SoapShape.circle(Offset(75.0 + 137 * i, 85), 60, glow: 1)],
            night: c.dark,
            tint: readTint(c),
            pop: const [.08, .28, .5, .75][i],
            popAt: Offset(60.0 + 137 * i, 60),
            popReach: 95,
          ),
        for (var i = 0; i < 4; i++)
          SoapFilm(
            [
              SoapShape(Offset(75.0 + 137 * i, 285), const Size(60, 22), 22),
              SoapShape.circle(Offset(75.0 + 137 * i, const [265.0, 250.0, 235.0, 220.0][i]), const [16.0, 26.0, 38.0, 46.0][i], glow: 1),
            ],
            night: c.dark,
            tint: c.listen,
            blend: 26,
            quiet: Rect.fromCenter(center: Offset(75.0 + 137 * i, 285), width: 100, height: 24),
          ),
      ],
      sprays: [for (var i = 0; i < 4; i++) SoapSpray(Offset(75.0 + 137 * i, 85), 60, Offset(60.0 + 137 * i, 60), const [.02, .07, .12, .4][i], night: c.dark, tint: readTint(c))],
    ),
  ],
);
