// Ported from Pixel Worlds (hoard), Copyright (c) 2026 Justin Finkelman, MIT licence.
import 'dart:math';
import 'dart:ui' show Image;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

import '../../data/lang.dart';
import '../kit.dart' hide Image;
import 'hoard_dragon.dart';
import 'paint.dart';
import 'paint_b.dart';

final pixelHoard = Control(
  Style.pixel,
  'hoard',
  skins: [Skin<HoldData>(PixelHoard.new)],
  film: Film(
    (toy) => HoldData(t('motion.film.holdDelete'), () => toy.count++, seconds: 1.7, done: t('motion.film.deleted'), items: const ['Alice\'s Adventures in Wonderland', 'Moby Dick', 'The Time Machine', 'Dracula', 'Emma', 'Middlemarch', 'Ulysses'], role: toy.role == FxRole.read ? FxRole.danger : toy.role),
    acts: [...tap(.9, y: .82, hold: 1), ...tap(3.2, y: .82, hold: 2.1)],
    shots: const [0, 1.05, 1.4, 1.8, 2.05, 2.5, 3.6, 4.2, 4.8, 5.05, 5.3, 5.7, 6.4, 11.5],
    size: const Size(360, 280),
    most: 380,
  ),
);

/// Holds a list of what goes, on parchment, over a button with a dragon asleep in it. Held, he breathes in and his fire
/// crosses the button and climbs the paper. Let go, he swallows it and the paper is whole again.
class PixelHoard extends StatefulWidget {
  const PixelHoard(this.data, {super.key});
  final HoldData data;
  @override
  State<PixelHoard> createState() => _PixelHoardState();
}

/// Where everything lies, in art pixels.
class _Plan {
  _Plan(this.px, this.w, this.titles, this.more, this.says, this.done, this.size, this.face) {
    line = (size * 1.27).round();
    button = max(44, says.length * (face * 1.25).round() + 14);
    top = titles.isEmpty ? 9 : 8 + (titles.length + (more == null ? 0 : 1)) * line + 7;
    h = top + button + 4 + 7;
  }
  final double px, size, face;
  final int w;
  final List<String> titles, says, done;
  final String? more;
  late final int line, button, top, h;
  int get tx => titles.isEmpty ? 0 : 29;
  int get bw => w - 14;
  int get text => bw < 176 ? 72 : 82;
  Size get box => Size(w * px, (h + 6) * px);
  late final rows = capsuleRows(bw, button), hole = capsuleRows(bw, button, inset: 2);
}

class _PixelHoardState extends State<PixelHoard> with FxControl, Pixels {
  final _dragon = Dragon();
  bool _held = false, _alone = false, _again = false, _done = false, _said = false, _over = false, _focus = false, _ring = false;
  double _h = 0, _t = 0, _ta = 0, _smoke = -1, _sulk = 0, _eye = 0, _lid = 0, _next = 2.2, _ember = 0;
  double _front = 0;
  int _seed = 1;
  _Plan? _plan;

  HoldData get d => widget.data;
  @override
  FxRole get role => d.role;
  @override
  PixelPalette get palette => hoardPalette;
  bool get _on => d.onDone != null;
  bool get _waits => d.work != Work.idle && d.work != Work.done;

  @override
  void didUpdateWidget(PixelHoard old) {
    super.didUpdateWidget(old);
    if (d.work != old.data.work) {
      if (d.work == Work.failed) _fail();
      if (_done && d.work == Work.done) wake();
    }
    // What went is another list now: a new sheet of paper.
    if (_done && d.items.isNotEmpty && !listEquals(d.items, old.data.items)) _clear();
  }

  void _clear() {
    _done = _said = false;
    _h = _ta = 0;
    _seed++;
    wake();
  }

  static const _cold = 5.5;

  @override
  bool move(double dt) {
    _t += dt;
    final was = _h;
    if (!lively) {
      // Still, it says how far it is, and that it is done.
      _eye = _held ? 1 : 0;
      _smoke = -1;
      _sulk = 0;
    }
    if (_held) {
      _h = min(1, _h + stage.passed / max(.2, d.seconds * (_alone ? 2 : 1)));
      if ((was * 8).floor() != (_h * 8).floor()) Haptic.tick();
      if (_again && _h >= .16) {
        _again = false;
        _seed++;
      }
      if (lively) _spit(dt);
      if (_h >= 1) _burn();
    } else if (!_done && _h > 0) {
      _h = lively ? max(0, _h - dt / .4) : 0;
    }
    if (_done) {
      _ta = lively ? _ta + dt : _cold + 1;
      if (!_said && _ta > .45 && !_waits) setState(() => _said = true);
    }
    if (_smoke >= 0 && (_smoke += dt) > 1.5) _smoke = -1;
    _sulk = max(0, _sulk - dt);
    final busy = _held || _h > 0 && !_done, up = _done ? _ta < 1.6 || _waits : _over || _focus || busy || _sulk > 0;
    if (lively) _eye += ((up ? 1 : 0) - _eye).clamp(-dt / .2, dt / .09);
    _lid += ((_done ? .5 : (busy ? .4 : (_sulk > 0 ? .55 : 0))) - _lid).clamp(-dt / .25, dt / .15);
    if ((_next -= dt) < 0) _next = rnd(2.6, 5.6);
    // The eye that watches you blinks for a while. Then he lies still, and so does the clock.
    final looks = lively && up && !busy && _look < 6;
    _look = up ? _look + dt : 0;
    return busy || _smoke >= 0 || _sulk > 0 || looks || lively && (_done && (_ta < _cold || _waits && _ta < 30) || _eye > 0 && !up || _eye < 1 && up);
  }

  double _look = 0;
  Rect get _here => Offset.zero & Size(_plan!.bw * _plan!.px + 6, (_plan!.button + 4) * _plan!.px + 6);

  void _start({bool alone = false}) {
    if (!_on || _held) return;
    // Pressed once more after it burned, the paper only heals while he breathes in.
    _again = _done;
    if (_done) {
      _done = _said = false;
      _h = _ta = 0;
    }
    setState(() {
      _held = true;
      _alone = alone;
    });
    wake();
  }

  /// Let go: the fire goes back, he blows one ring and keeps an eye on you.
  void _stop() {
    if (!_held) return;
    if (_again) {
      _again = false;
      _done = _said = true;
      _h = 1;
      _ta = _cold + 1;
    } else if (_h > .05) {
      _swallow();
    }
    setState(() => _held = _alone = false);
    wake();
  }

  void _swallow() {
    if (!lively) return;
    _smoke = 0;
    _sulk = 2.4;
  }

  /// A short tap burns nothing. He opens an eye, and a breath of warm air says what it wants.
  void _refuse() {
    if (_done) return;
    if (lively) _h = max(_h, .13);
    _swallow();
    wake();
  }

  /// It could not be done, so the paper is whole again.
  void _fail() {
    if (_done) _h = lively ? .8 : 0;
    _done = _said = false;
    _ta = 0;
    _swallow();
    wake();
  }

  void _burn() {
    _held = _again = false;
    d.onDone!();
    if (!mounted) return;
    Haptic.beat();
    setState(() {
      _alone = false;
      _done = true;
      _said = !lively && !_waits;
      _h = 1;
      _ta = 0;
    });
    wake();
    final p = _plan;
    if (strike() == 0 || p == null) return;
    shout(Offset(p.w * p.px * .6, p.top * p.px));
    final n = front.some(34), at = context.size!;
    for (var i = 0; i < n; i++) {
      _fly(Offset(rnd(at.width * .3, at.width - 10), rnd(6, at.height * .7)), big: i % 5 == 0);
    }
  }

  /// A spark of the fire that leaves the paper, in whole art pixels.
  void _fly(Offset at, {bool big = false}) {
    final px = _plan!.px, v = Offset(rnd(-26, 34), -rnd(40, 120)), side = rnd(2, 7), ph = rnd(tau), a = big ? 2 : 1;
    final colors = [for (final v in const [0xFFFBE88A, 0xFFF89A38, 0xFFE0641E, 0xFF7C1E12]) flat(Color(v))..isAntiAlias = false];
    front.add(rnd(.7, 1.5), (c, k, t) {
      final x = at.dx + v.dx * t + sin(t * 6 + ph) * side, y = at.dy + v.dy * t * (1 - k * .35);
      c.drawRect(Rect.fromLTWH((x / px).round() * px, (y / px).round() * px, px * (k < .7 ? a : 1), px * (k < .7 ? a : 1)), colors[(k * 4).floor().clamp(0, 3)]);
    }, loud: !big);
  }

  void _spit(double dt) {
    final p = _plan;
    if (p == null || _h < .25) return;
    for (_ember += dt * 26 * _h * stage.strength.count; _ember > 1; _ember--) {
      _fly(Offset((7 + rnd(70, max(72, _front))) * p.px, (p.top - rnd(0, 40) * _h) * p.px));
    }
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (!_on || (e.logicalKey != LogicalKeyboardKey.enter && e.logicalKey != LogicalKeyboardKey.space)) return KeyEventResult.ignored;
    if (e is KeyDownEvent) d.seconds == 0 ? _burn() : _start();
    if (e is KeyUpEvent) _stop();
    return KeyEventResult.handled;
  }

  // ---------------------------------------------------------------- drawing

  _Plan _lay(BuildContext context, double width) {
    final wide = min(width, 430.0), px = artSize(wide), w = (wide / px).floor(), size = letters(context, 14, px), face = letters(context, 15, px);
    const show = 5;
    final all = d.items, rest = all.length > show ? all.length - show + 1 : 0, room = w - 29.0 - 10, say = (w - 14 - (w - 14 < 176 ? 72 : 82) - 12).toDouble();
    return _Plan(px, w, [for (final t in all.take(rest > 0 ? show - 1 : show)) wrapped(t, size, room, most: 1).firstOrNull ?? ''], rest > 0 ? '+ $rest' : null, wrapped(d.label, face, say, most: 4), wrapped(d.done ?? d.label, face, say, most: 4), size, face);
  }

  /// How far the burn has come: it follows the fire, and eats the rest once it is done.
  double get _grown {
    final fire = clamp01((_h - .16) / .84);
    if (_again) return 1.27 * (1 - smooth(0, .15, _h));
    if (!_done) return .78 * pow(fire, 1.15);
    return lerp(.78, 1.27, out(clamp01(_ta / 1.2)));
  }

  void _paint(Canvas c, _Plan p, A4Colors a) {
    snap(c, p.box);
    final px = p.px, shake = _done && _ta < .16 && lively ? Offset(((_ta * 60).floor().isOdd ? 1 : -1) * stage.strength.size, 2) : Offset.zero;
    c
      ..save()
      ..scale(px)
      ..translate(shake.dx, shake.dy);
    c.drawImage(small(p.w, p.h + 6, ('paper', p.titles.isEmpty, p.button), (s) => paper(s, p.w, p.h, dark: a.dark, sealed: p.titles.isNotEmpty), as: 'paper', crush: false), Offset.zero, nearest);
    for (final (i, t) in p.titles.indexed) {
      word(t, size: p.size).draw(c, Offset(p.tx.toDouble(), 7.0 + i * p.line - (p.size * .1).roundToDouble()), const Color(0xFF26221C));
    }
    if (p.more != null) word(p.more!, size: p.size).draw(c, Offset(p.tx.toDouble(), 7.0 + p.titles.length * p.line - (p.size * .1).roundToDouble()), const Color(0xFF6A5232));
    if (_grown > 0) {
      _scorch(c, p);
    } else if (_held) {
      // While he breathes in there is time to work out how it will burn, a bit in each frame.
      _field(p, (_h * 60).floor() % 6);
    }

    // The button, with the scene in its hole.
    c.translate(7, p.top.toDouble());
    final down = _held || _said;
    capsule(c, p.rows, _said ? const Color(0xFF6A5642) : const Color(0xFF26221C), shade: const Color(0xFF14100E), down: down, ring: _ring ? a.accent : null);
    c.translate(0, down ? 4 : 0);
    final w = p.bw - 4, h = p.button - 4, asleep = !_held && !_done && _h == 0 && _eye == 0 && _smoke < 0;
    final image = small(w, h, asleep ? 'asleep' : (beat(_t), _h == 0, _held, _done, _said, _smoke < 0, _eye.round(), _ta >= _cold, _seed), (s) {
      s.c.clipPath(rowsPath(p.hole, const Offset(-2, -2)), doAntiAlias: false);
      _front = _dragon.scene(s, w, h, Breath(time: asleep ? 0 : beat(_t), h: _h, eye: _eye, lid: _lid, blink: _next < .13 && !_held && _h == 0, ring: _smoke, done: _done, ta: _ta, waits: _waits, sparks: stage.strength.count),
          cave: small(w, h, 'cave', (s) => _dragon.cave(s, w, h), as: 'cave', crush: false), coins: small(w, h, 'coins', (s) => _dragon.coins(s, w, h), as: 'coins', crush: false));
    }, as: 'scene');
    c.drawImage(image, const Offset(2, 2), nearest);
    _label(c, p, w, h, a);
    c.restore();
  }

  Scorch? _burnt;
  Object? _burntFor;
  Image _field(_Plan p, int kind) {
    final key = (_seed, p.w, p.h);
    if (key != _burntFor) {
      _burntFor = key;
      _burnt = Scorch(p.w, p.h, p.top + p.button / 2, p.button / 2, 67, _seed);
    }
    return small(p.w, p.h, _seed, (s) => _burnt!.field(s, kind), as: 'field$kind', crush: false);
  }

  /// Char from the button outward, a live edge that cools, and a singed band in the 4 by 4 pattern.
  void _scorch(Canvas c, _Plan p) {
    final g = _grown, cool = _done ? smooth(1.4, _cold - .4, _ta) : 0.0, b = ((_ta >= _cold ? 0 : _t) * 7).floor() % 3;
    void burnt(int kind, double upTo, int color) {
      if (upTo <= 0) return;
      c.drawImage(
          _field(p, kind),
          Offset.zero,
          Paint()
            ..filterQuality = FilterQuality.none
            ..colorFilter = ColorFilter.matrix([0, 0, 0, 0, (color >> 16 & 255) * 1.0, 0, 0, 0, 0, (color >> 8 & 255) * 1.0, 0, 0, 0, 0, (color & 255) * 1.0, 0, 0, 0, 40, -40 * 255 * max(.02, 1 - scorchScale * upTo) + 127]));
    }

    burnt(1, g, 0xFFB89A64);
    burnt(1, g * .9, 0xFF8A6230);
    burnt(1, g * .79, 0xFF5E3B0F);
    burnt(0, g * .665, 0xFF8C2412);
    burnt(2 + b, g * .65 * (1 - .012 * cool), cool > .6 ? 0xFF5A1410 : 0xFFE0641E);
    if (cool < .75) burnt(2 + (b + 1) % 3, g * (.637 - .04 * cool), 0xFFF89A38);
    if (cool < .4) burnt(2 + (b + 2) % 3, g * (.618 - .06 * cool), 0xFFFBE88A);
    burnt(0, g * .61, 0xFF5A1410);
    burnt(2, g * .6, 0xFF2A1A10);
    burnt(1, g * .5, 0xFF14100E);
    burnt(5, g * .54, 0xFF4A4038);
  }

  void _label(Canvas c, _Plan p, int w, int h, A4Colors a) {
    final lines = _said ? p.done : p.says, high = (p.face * 1.25).round(), top = (h - lines.length * high) / 2 + 2 - p.face * .12;
    final fired = _h > .16 && !(_done && _ta > .3) ? (_front - 5).roundToDouble() : 0.0;
    for (final (i, line) in lines.indexed) {
      final t = word(line, size: p.face), at = Offset((p.text + (w - p.text - 8 - t.width) / 2 + 2).roundToDouble(), (top + i * high).roundToDouble());
      if (_said) {
        t.draw(c, at, const Color(0xFFB4B1C2));
        continue;
      }
      final pale = _on ? const Color(0xFFF2F1F6) : const Color(0xFF8A8699);
      void part(Rect clip, void Function() draw) {
        c
          ..save()
          ..clipRect(clip, doAntiAlias: false);
        draw();
        c.restore();
      }

      part(Rect.fromLTRB(fired, 0, w + 4, h + 4), () {
        t
          ..draw(c, at + const Offset(1, 1), const Color(0xFF090B15))
          ..draw(c, at, pale);
      });
      if (fired > at.dx) part(Rect.fromLTRB(0, 0, fired, h + 4), () => t.draw(c, at, const Color(0xFF26221C)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = _on, quick = d.seconds == 0, a = context.c;
    void end(Offset at) => quick && _held && _here.contains(at) ? _burn() : _stop();
    final button = Semantics(
      container: true,
      button: true,
      enabled: on,
      liveRegion: _said,
      label: _said && d.done != null ? d.done : d.label,
      // Nobody can hold it with a screen reader's double tap, so that starts it, slower, and a second one stops it.
      onTap: on ? () => quick ? _burn() : (_held ? _stop() : _start(alone: true)) : null,
      onLongPress: on ? _burn : null,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: _key,
        child: FocusableActionDetector(
          enabled: on,
          mouseCursor: on ? SystemMouseCursors.click : MouseCursor.defer,
          onShowHoverHighlight: (v) {
            _over = v;
            wake();
          },
          onShowFocusHighlight: (v) => setState(() => _ring = v),
          onFocusChange: (v) {
            _focus = v && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
            if (!v && !_alone) _stop();
            wake();
          },
          child: RawGestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            gestures: !on
                ? const {}
                : {
                    // It wins against a list that wants to scroll only once the finger has rested on it for a moment.
                    LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                      () => LongPressGestureRecognizer(duration: const Duration(milliseconds: 110)),
                      (g) => g
                        ..onLongPressDown = ((_) => _start())
                        ..onLongPressCancel = _stop
                        ..onLongPressMoveUpdate = ((e) => _here.inflate(44).contains(e.localPosition) ? null : _stop())
                        ..onLongPressEnd = ((e) => end(e.localPosition)),
                    ),
                    TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(TapGestureRecognizer.new, (g) => g..onTap = () => quick ? _burn() : _refuse()),
                  },
          ),
        ),
      ),
    );
    return LayoutBuilder(builder: (context, room) {
      final p = _plan = _lay(context, room.maxWidth.isFinite ? room.maxWidth : 330), px = p.px;
      return Center(
        widthFactor: 1,
        heightFactor: 1,
        child: SizedBox.fromSize(
          size: p.box,
          child: staged(CustomPaint(
            painter: FxPainter((c, _) => _paint(c, p, a), frame),
            child: Stack(children: [
              if (d.items.isNotEmpty) Positioned(left: 0, right: 0, top: 0, height: p.top * px, child: Semantics(container: true, label: d.items.join(', '))),
              Positioned(left: 7 * px - 3, width: p.bw * px + 6, top: p.top * px - 3, height: (p.button + 4) * px + 6, child: button),
            ]),
          )),
        ),
      );
    });
  }
}
