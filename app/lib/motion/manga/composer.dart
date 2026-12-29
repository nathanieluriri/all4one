import 'dart:math';

import 'package:flutter/services.dart' show LogicalKeyboardKey, TextInputAction, TextInputType;

import '../../data/lang.dart';
import '../../ui/widgets.dart' show InputDecoration, TextField;
import '../kit.dart';

final mangaComposer = Control(
  Style.manga,
  'composer',
  words: ['katakata', 'doon'],
  skins: [Skin<FieldData>(MangaComposer.new)],
  film: Film(
    (toy) => FieldData(toy.text, hint: t('motion.film.note'), lines: 4, role: toy.role, onSubmit: (_) {
      toy.count++;
      toy.text.clear();
    }),
    acts: [
      ...typing(.05, 5, () => t('motion.film.typedNote')),
      ...tap(1, x: .905, y: .5, hold: .1),
    ],
    start: (toy) => toy.text.clear(),
    shots: const [0, .1, .25, .6, 1.13, 1.2, 1.28, 1.36, 1.46, 1.6, 1.8, 2.1],
    size: const Size(300, 330),
    width: 264,
  ),
);

/// A field that rattles while somebody types, with a button that takes off on a beam. The note is sent before that; the
/// beam flies on even if the field is gone by then.
class MangaComposer extends StatefulWidget {
  const MangaComposer(this.data, {super.key});
  final FieldData data;
  @override
  State<MangaComposer> createState() => _MangaComposerState();
}

enum _Stage { rest, lit, gone }

class _MangaComposerState extends State<MangaComposer> with FxControl {
  static const _socket = 40.0;
  final _bar = Spring(1, 520, 16), _down = Spring(0, 320, 14), _wide = Spring(1, 480, 14), _high = Spring(1, 480, 14), _size = Spring(1, 460, 15);
  final _button = GlobalKey();
  late final FocusNode _own = FocusNode();
  late String _was = d.controller.text;
  _Stage _step = _Stage.rest;
  double _said = -9, _last = -9, _rate = 0;
  int _go = 0;

  FieldData get d => widget.data;
  FocusNode get _focus => d.focus ?? _own;
  @override
  FxRole get role => d.role;

  @override
  void initState() {
    super.initState();
    d.controller.addListener(_typed);
    _focus.addListener(_look);
  }

  @override
  void didUpdateWidget(MangaComposer old) {
    super.didUpdateWidget(old);
    if (old.data.controller != d.controller) {
      old.data.controller.removeListener(_typed);
      d.controller.addListener(_typed);
      _was = d.controller.text;
    }
    if (old.data.focus != d.focus) {
      (old.data.focus ?? _own).removeListener(_look);
      _focus.addListener(_look);
    }
  }

  @override
  void dispose() {
    d.controller.removeListener(_typed);
    _focus.removeListener(_look);
    _own.dispose();
    super.dispose();
  }

  void _look() => setState(() {});

  @override
  bool move(double dt) {
    var rests = true;
    for (final s in [_bar, _down, _wide, _high, _size]) {
      s.step(dt);
      rests &= s.rests;
    }
    return !rests;
  }

  Offset? get _spot {
    final b = _button.currentContext?.findRenderObject(), me = context.findRenderObject();
    return b is RenderBox && b.attached ? b.localToGlobal(b.size.center(Offset.zero), ancestor: me) : null;
  }

  void _typed() {
    final now = d.controller.text, more = now.length > _was.length;
    if (now == _was) return;
    _was = now;
    if (now.isEmpty || !mounted) return;
    // The faster the keys, the more they rattle.
    final gap = stage.now - _last;
    _rate = gap > .8 ? .35 : min(1, _rate * .6 + .4 * (.16 / max(.04, gap)));
    _last = stage.now;
    _bar.x = more ? .955 - .025 * _rate : .97;
    if (more) _size.x = 1.05 + .07 * _rate;
    wake();
    final at = lively ? _spot : null;
    if (at == null || !more) return;
    final f = front.sized(.7 + .5 * _rate);
    f
      ..ticks(at + const Offset(20, -14), dir: -.65, n: 2, r: 5, len: 11, fan: .5, life: .24, color: colors.shade)
      ..ticks(at + const Offset(18, 18), dir: .75, n: 2, r: 5, len: 11, fan: .5, life: .24, color: colors.shade);
    // A key jumps off the board now and then.
    if (rnd(1) < .25 + _rate * .45) _key(Offset(rnd(26, max(30, box!.width - 70)), 0), 5 + 3 * _rate);
    if (stage.now - _said > .75) {
      _said = stage.now;
      front.sfx('katakata', Offset(box!.width / 2 - 14, -26), size: 80, rot: -.07, life: .3);
    }
  }

  void _key(Offset at, double r) {
    final p = colors, vx = rnd(-26, 26), up = rnd(120, 175), turn = rnd(-.5, .5), size = r * front.scale;
    front.add(.42, (c, k, t) {
      final s = size * back(clamp01(t / .06)) * fall(k, .6);
      if (s < .6) return;
      c
        ..translate(at.dx + vx * t, at.dy - up * t + 460 * t * t)
        ..rotate(turn + turn * 9 * onTwos(t));
      final low = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(0, s * .28), width: s * 2.1, height: s * 1.9), Radius.circular(s * .4)), top = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(0, -s * .1), width: s * 1.6, height: s * 1.35), Radius.circular(s * .32));
      c
        ..drawRRect(low, flat(p.shade))
        ..drawRRect(low, pen(p.ink, 1.5))
        ..drawRRect(top, flat(p.fill))
        ..drawRRect(top, pen(p.ink, 1.1));
    });
  }

  /// Whether its button is on its way.
  @visibleForTesting
  bool get away => _step == _Stage.gone;

  void _send() {
    final at = _spot, corner = spot, tones = colors, face = (role.main(context.c), role.onMain(context.c));
    d.onSubmit?.call(d.controller.text);
    _was = d.controller.text;
    if (at == null || corner == null) return;
    // An empty field is lower than a full one, so the button may have moved.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final now = mounted ? _spot : null, edge = spot;
      now == null || edge == null ? _launch(at, corner + at, tones, face) : _launch(now, edge + now, tones, face);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  /// [at] is the button in the field, [here] in the app: what flies belongs to the page and not to the field.
  void _launch(Offset at, Offset here, FxColors tones, (Color, Color) face) {
    Haptic.beat();
    final power = strike();
    if (power == 0) return;
    final go = ++_go, sky = Fx(stage.free, tones, power);
    if (mounted) setState(() => _step = _Stage.lit);
    _down.x = _down.to = 4;
    _wide
      ..x = 1.24
      ..to = 1.22;
    _high
      ..x = .64
      ..to = .68;
    _bar.x = .9;
    wake();
    sky.ignitionFlare(here + const Offset(0, 2), r: 80, life: .2);
    // Calm has no beam to ride on: the button itself hops up and is back sooner.
    final loud = stage.strength.loud;
    final (fill, sign) = face;
    stage.later(.11, () {
      if (mounted && go == _go) {
        setState(() => _step = _Stage.gone);
        _bar.x = .84;
        wake();
      }
      Haptic.beat();
      if (!stage.still && stage.strength.loud) stage.hits.value = Hit(here - const Offset(0, 60), power);
      if (!loud) {
        sky.add(.26, (c, k, t) {
          c
            ..translate(here.dx, here.dy - 62 * out(k))
            ..scale(fall(k, .3) * (1 - .2 * k), fall(k, .3) * (1 + .5 * (1 - k)));
          if (k > .97) return;
          c.drawCircle(Offset.zero, _socket / 2 - 1, flat(fill));
          _arrow(c, sign);
        });
        sky.puff(here + const Offset(0, 10), size: 10, n: 4, v: const Offset(0, 10), life: .4);
      }
      sky.beamJet(here, height: 146, width: 34, life: .46);
      // Where there is no room over the beam the word stands beside it, and the stones on that side fly above it.
      final low = here.dy - 206 < stage.safe.top + 34;
      for (final (x, y, dir) in [low ? (-34.0, -150.0, -2.2) : (-58.0, -72.0, -2.55), (58.0, -72.0, -.59)]) {
        sky.yutaponCubes(here + Offset(x, y), n: 3, speed: 165, size: 12.5, life: .56, grav: 140, spread: 34, dir: dir, arc: 1.45, focal: 165);
      }
      sky.sfx('doon', here + const Offset(-18, -206), or: here + const Offset(-116, -96), size: 144, rot: -.05, life: .56);
    });
    stage.later(loud ? .56 : .34, () {
      if (mounted && go == _go) {
        setState(() => _step = _Stage.rest);
        _down.x = _down.to = 0;
        _wide.x = _wide.to = _high.x = _high.to = 1;
        _size.x = .46;
        wake();
        front.ticks(at, dir: -pi / 2, n: 3, r: 22, len: 9, life: .3, fan: .6);
      }
      sky.smokeRingWisp(here - const Offset(0, 12), r: 30, life: .96);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, p = colors, one = d.lines == 1, send = d.onSubmit;
    final field = TextField(
      controller: d.controller,
      focusNode: _focus,
      autofocus: d.auto,
      obscureText: d.secret,
      keyboardType: d.number ? TextInputType.number : (one ? TextInputType.text : TextInputType.multiline),
      textInputAction: one ? TextInputAction.send : TextInputAction.newline,
      minLines: 1,
      maxLines: d.lines,
      onChanged: d.onChanged,
      onEditingComplete: one && send != null ? _send : null,
      onTapOutside: (_) {},
      cursorColor: role.main(c),
      style: T.bodyL.copyWith(color: c.text),
      decoration: InputDecoration.collapsed(hintText: d.hint, hintStyle: T.bodyL.copyWith(color: c.text3)),
    );
    final bar = Container(
      constraints: const BoxConstraints(minHeight: 52),
      decoration: mangaCard(c, p, radius: 26, shadow: const Offset(4, 4.5), edge: _focus.hasFocus ? role.main(c) : null),
      padding: EdgeInsets.fromLTRB(16, 4, send == null ? 16 : 4, 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              if (d.label != null) ExcludeSemantics(child: Text(d.label!, style: T.labelM.copyWith(color: c.text2))),
              Semantics(label: d.label, child: field),
            ]),
          ),
        ),
        if (send != null) ...[const SizedBox(width: 8), _rocket(c, p)],
      ]),
    );
    return CallbackShortcuts(
      bindings: {
        if (send != null && !one) ...{
          const SingleActivator(LogicalKeyboardKey.enter, control: true): _send,
          const SingleActivator(LogicalKeyboardKey.enter, meta: true): _send,
        },
      },
      child: staged(ListenableBuilder(
        listenable: frame,
        builder: (context, child) => Transform.scale(scaleX: 1 + (1 - _bar.x) * .14, scaleY: _bar.x, transformHitTests: false, child: child),
        child: bar,
      )),
    );
  }

  Widget _rocket(A4Colors c, FxColors p) => Touch(
        label: t('motion.send'),
        radius: _socket / 2,
        ring: c.text,
        onTap: _send,
        onDown: (_) {
          _high.to = .8;
          wake();
        },
        onCancel: () {
          _high.to = 1;
          wake();
        },
        onUp: (_) {
          if (_step == _Stage.rest) _high.to = 1;
          wake();
        },
        child: SizedBox.square(
          key: _button,
          dimension: _socket + 2,
          child: CustomPaint(painter: FxPainter((canvas, size) => _paint(canvas, size, c, p), frame)),
        ),
      );

  void _paint(Canvas canvas, Size size, A4Colors c, FxColors p) {
    const r = _socket / 2 - 1;
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..drawCircle(Offset.zero, r, flat(role.box(c)));
    if (_step == _Stage.gone) return;
    final lit = _step == _Stage.lit;
    canvas
      ..translate(0, _down.x)
      ..scale(_wide.x * _size.x, _high.x * _size.x);
    if (lit) {
      // Pressed down on its spring like a piston.
      canvas
        ..drawCircle(const Offset(0, 13), r + .5, flat(p.ink))
        ..drawCircle(const Offset(0, 9), r - .5, flat(p.shade));
    }
    canvas.drawCircle(Offset.zero, r, flat(lit ? p.ink : role.main(c)));
    if (lit) canvas.drawCircle(Offset.zero, r - 1, pen(p.fill, 2));
    _arrow(canvas, lit ? p.fill : role.onMain(c));
  }

  static void _arrow(Canvas c, Color tone) => c.drawPath(
      Path()
        ..moveTo(0, 8)
        ..lineTo(0, -8)
        ..moveTo(-7, -1.4)
        ..lineTo(0, -8.4)
        ..lineTo(7, -1.4),
      pen(tone, 3.2));
}
