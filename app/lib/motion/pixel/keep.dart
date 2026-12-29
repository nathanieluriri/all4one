import 'dart:math';

import 'package:flutter/services.dart' show FilteringTextInputFormatter, TextInputType;

import '../../data/lang.dart';
import '../../ui/widgets.dart' show InputDecoration, TextField;
import '../kit.dart';
import 'keep_world.dart';
import 'paint.dart';

final pixelKeep = Control(
  Style.pixel,
  'keep',
  skins: [Skin<PinData>(PixelKeep.new)],
  film: Film(
    (toy) => PinData(toy.text.text, label: t('motion.keep.label'), state: PinState.values[toy.index], onChanged: (v) => _type(toy, v)),
    acts: [
      for (final (double at, pin) in const [(.1, '4'), (.25, '47'), (.4, '471'), (.55, '4719'), (6, '47193'), (12.4, '471936'), (19.5, '4719360'), (19.7, '47193602'), (24.6, '471936025'), (24.8, '4719360258')]) (at, (f) => _type(f.toy, pin)),
      (32.0, (f) => f.toy.index = 2),
    ],
    start: (toy) => toy
      ..text.clear()
      ..index = 0,
    pose: (toy) => toy.text.text = '47193602',
    shots: const [0, .7, 3, 4.1, 6.3, 9.6, 12.7, 15.6, 16.4, 20, 22.8, 25.6, 26.6, 28.6, 29, 29.8, 32.3],
    size: const Size(364, 330),
    width: 330,
  ),
);

void _type(Toy toy, String pin) => toy
  ..text.text = pin
  ..count += 1;

/// Whether a PIN is one that everybody tries: one digit again and again, two of them, counting, or a part repeated.
bool easyPin(String pin) {
  if (pin.length < 3) return false;
  final d = [for (final c in pin.codeUnits) c - 48], step = d[1] - d[0];
  bool counts() {
    for (var i = 1; i < d.length; i++) {
      if ((d[i] - d[i - 1] - step) % 10 != 0) return false;
    }
    return step % 10 == 0 || step % 10 == 1 || step % 10 == 9;
  }

  for (var n = 2; n * 2 <= pin.length; n++) {
    if (pin.length % n == 0 && pin == pin.substring(0, n) * (pin.length ~/ n)) return true;
  }
  return d.toSet().length < 3 && pin.length > 3 || counts();
}

/// What a PIN is worth: 0 open land, a fence from 4 digits on, wood from 5, stone from 6, a castle from 8, the dragon from
/// 10. An easy one stays one step lower.
int pinWorth(String pin) {
  final n = pin.length, worth = n < 4 ? 0 : (n >= 10 ? 5 : (n >= 8 ? 4 : (n >= 6 ? 3 : n - 3)));
  return easyPin(pin) ? max(0, worth - 1) : worth;
}

/// A new PIN is a castle: every good digit builds, and when the hand rests a raccoon tries what stands there. The digits
/// are typed into a real field under the picture.
class PixelKeep extends StatefulWidget {
  const PixelKeep(this.data, {super.key});
  final PinData data;
  @override
  State<PixelKeep> createState() => _PixelKeepState();
}

class _PixelKeepState extends State<PixelKeep> with FxControl, Pixels {
  late final _world = KeepWorld(say: _told, bump: (by) => _sink.v += by);
  late final _text = TextEditingController(text: d.value);
  final _focus = FocusNode();

  /// How far the card has sunk, in pixels of the picture, and the pop of the last digit and of the meter.
  final _sink = Spring(0, 900, 34), _pop = Spring(1, 420, 15), _swell = Spring(0, 90, 13), _shake = Spring(0, 1100, 15);
  bool _shown = false, _bad = false;
  (Tale, double)? _news;
  int _stage = 0;

  PinData get d => widget.data;
  @override
  FxRole get role => _bad ? FxRole.danger : FxRole.read;
  @override
  PixelPalette get palette => _none;
  static final _none = PixelPalette(const [0xFF000000]);

  static const _stages = ['open', 'rope', 'palisade', 'moat', 'castle', 'dragon'];

  /// Every line there is but the stories of the digits, so that the longest one finds room.
  static List<String> _lines(int least) => [
        for (final s in _stages) t('motion.keep.now.$s'),
        for (final x in Tale.values) t('motion.keep.end.${x.name}', {'seconds': '2.8'}),
        for (final s in const ['locked', 'other', 'empty', 'easy']) t('motion.keep.$s'),
        t('motion.keep.short', {'n': least}),
      ];

  String get _verdict {
    if (d.state == PinState.right) return t('motion.keep.locked');
    if (_bad) return t('motion.keep.other');
    if (_news case (final tale, final seconds)?) return t('motion.keep.end.${tale.name}', {'seconds': seconds.toStringAsFixed(1)});
    if (d.value.isEmpty) return t('motion.keep.empty');
    if (d.value.length < d.length) return t('motion.keep.short', {'n': d.length});
    return t(easyPin(d.value) ? 'motion.keep.easy' : 'motion.keep.now.${_stages[_stage]}');
  }

  void _told(Tale tale, double seconds) => setState(() => _news = (tale, seconds));

  @override
  void initState() {
    super.initState();
    _focus.addListener(_look);
    _build(false);
    _world.settle();
    _stage = _world.stage;
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    _world.dispose();
    super.dispose();
  }

  void _look() {
    setState(() => _world.watched = _focus.hasFocus);
    wake();
  }

  void _build(bool tries) {
    final pin = d.value, worth = pinWorth(pin);
    // Seven digits already have the keep, but no towers yet.
    final more = worth == 3 && pin.length == 7 ? 8 : 0;
    _world.typed(pieces: keepEnds[min(worth, 4)] + more, dragon: worth == 5, tries: tries && pin.isNotEmpty);
  }

  @override
  void didUpdateWidget(PixelKeep old) {
    super.didUpdateWidget(old);
    final was = old.data.value, now = d.value, wrong = d.state == PinState.wrong;
    if (_text.text != now) _text.value = TextEditingValue(text: now, selection: TextSelection.collapsed(offset: now.length));
    if (wrong && old.data.state != PinState.wrong) {
      _bad = true;
      _shake.v = 760;
      Haptic.beat();
      if (now.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => mounted && d.state == PinState.wrong && d.value.isNotEmpty ? d.onChanged('') : null);
    } else if (_bad && !wrong && now.isNotEmpty) {
      _bad = false;
    }
    if (was != now) {
      _news = null;
      _build(d.state != PinState.right);
      _sink.x += 1;
      if (now.length > was.length) _pop.x = .2;
      Haptic.tick();
      if (now.length < was.length) _drop(was.length, now.length);
    }
    if (d.state == PinState.right && old.data.state != PinState.right) {
      Haptic.beat();
      _news = null;
      _world.sealed();
      _swell.x = 1;
      if (strike() > 0) shout(box!.center(Offset.zero));
    }
    wake();
  }

  /// The digits that were taken away fall out of the field.
  void _drop(int from, int to) {
    if (strike() == 0 || _at == null) return;
    final color = context.c.text;
    for (var i = to; i < min(from, to + 12); i++) {
      final at = _at! + Offset((i + .5) * _step, 0), v = Offset(rnd(-50, 50), -rnd(90, 160));
      front.add(.55, (c, k, t) => c.drawCircle(at + v * t + Offset(0, 620 * t * t), 4.4 * (1 - inn(k)), flat(color)));
    }
  }

  Offset? _at;
  double _step = 21;

  @override
  bool move(double dt) {
    if (!lively) {
      _world.settle();
    } else {
      _world.step(dt);
    }
    if (_stage != _world.stage) {
      if (_world.stage > _stage && lively) {
        _swell.x = 1;
        Haptic.tick();
      }
      setState(() => _stage = _world.stage);
    }
    for (final s in [_sink, _pop, _swell, _shake]) {
      s.step(dt);
    }
    return lively && (!_world.rests || !_sink.rests || !_pop.rests || !_swell.rests || !_shake.rests);
  }

  // ---------------------------------------------------------------- the picture

  void _scene(Canvas c, Size size, double px) {
    final wide = (size.width / px).ceil(), left = (keepWide - wide) ~/ 2;
    pixels(c, Offset.zero, px, wide, keepHigh, (beat(_world.t), context.c.dark, wide, _world.on, _world.stage, _world.watched, _world.rests), (g) => _world.paint(g.c, left, FxRole.read.colors(context.c), context.c.dark), crush: false);
  }

  void _card(Canvas c, Size size, double high) {
    final a = context.c, p = colors, all = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(18)), line = pen(a.dark ? p.deep : p.line, 2.5);
    c
      ..drawRRect(all.shift(const Offset(0, 5) - Offset(0, _low)), flat(a.dark ? p.line : p.line))
      ..drawRRect(all, flat(a.surface2));
    if (_focus.hasFocus || _bad) {
      final ring = RRect.fromRectAndRadius(Rect.fromLTRB(7, high + 7, size.width - 7, size.height - 7), const Radius.circular(11));
      c.drawRRect(ring, pen(role.main(a), 2.5));
    }
    c
      ..drawRect(Rect.fromLTWH(0, high - 1, size.width, 2.5), flat(line.color))
      ..drawRRect(all.deflate(1.25), line);
  }

  /// How deep the card lies now, in points and on a whole device pixel.
  double get _low => ((_sink.x * _px).clamp(-3.0, 5.0) * stage.dpr).round() / stage.dpr;
  double _px = 2;

  void _digits(Canvas c, Size size) {
    final a = context.c, pin = d.value, n = pin.length, big = MediaQuery.textScalerOf(context).scale(22);
    _step = min(big, (size.width - 8) / max(1, n + .3));
    for (var i = 0; i < n; i++) {
      final s = i == n - 1 ? _pop.x : 1.0, at = Offset((i + .5) * _step, size.height / 2 - (i == n - 1 ? 10 * (1 - min(1, s)) : 0));
      if (d.secret && !_shown) {
        c.drawCircle(at, 4.8 * min(1.5, big / 22) * s, flat(a.text));
        continue;
      }
      final t = _digit(pin[i], a.text, min(big, _step * 1.25));
      c
        ..save()
        ..translate(at.dx, at.dy)
        ..scale(s);
      t.paint(c, Offset(-t.width / 2, -t.height / 2));
      c.restore();
    }
    if (_focus.hasFocus && d.state != PinState.right) c.drawRect(Rect.fromCenter(center: Offset(n * _step + 3, size.height / 2), width: 2, height: big * 1.15), flat(role.main(a)));
  }

  static final _painted = <(String, Color, double), TextPainter>{};
  static TextPainter _digit(String s, Color color, double size) {
    if (_painted.length > 40) _painted.clear();
    return _painted[(s, color, size)] ??= TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: s, style: T.titleL.copyWith(color: color, fontSize: size, fontWeight: FontWeight.w700, height: 1)))..layout();
  }

  /// Five parts, from an open field to the dragon, in square corners.
  void _meter(Canvas c, Size size) {
    final a = context.c, u = max(1.0, (2 * stage.dpr).round() / stage.dpr), built = _world.built;
    var part = 4 + _world.dragonPart;
    for (var k = 0; k < 4; k++) {
      if (built >= keepEnds[k + 1]) continue;
      part = k + (built - keepEnds[k]) / (keepEnds[k + 1] - keepEnds[k]);
      break;
    }
    final colors = [a.error, Color.lerp(a.error, a.listen, .6)!, a.listen, Color.lerp(a.listen, a.success, .6)!, a.success], w = size.width / 5;
    for (final (k, color) in colors.indexed) {
      final s = k == _stage - 1 ? 1 + .2 * _swell.x : 1.0, box = Rect.fromLTWH(k * w, 0, w - 5, size.height), full = clamp01(part - k);
      void bar(Rect r, Color color) => c
        ..drawRect(Rect.fromLTRB(r.left + u, r.top, r.right - u, r.bottom), flat(color))
        ..drawRect(Rect.fromLTRB(r.left, r.top + u, r.right, r.bottom - u), flat(color));
      c
        ..save()
        ..translate(box.center.dx, box.center.dy)
        ..scale(s)
        ..translate(-box.center.dx, -box.center.dy);
      bar(box, a.dark ? a.lineStrong : a.surface3);
      if (full > 0) {
        c
          ..save()
          ..clipRect(Rect.fromLTRB(box.left, box.top, box.left + (box.width * full / u).round() * u, box.bottom));
        bar(box, color);
        c
          ..drawRect(Rect.fromLTRB(box.left + u, box.top + u, box.right - u, box.top + u * 2), flat(const Color(0x66FFFFFF)))
          ..restore();
      }
      c.restore();
    }
  }

  void _name(Canvas c, Size size, double k) {
    final w = word(t('motion.keep.name.${_stages[_stage]}'), size: 14, caps: true), px = max(1.0, (k * stage.dpr).round() / stage.dpr);
    w.draw(c, Offset(size.width - w.width * px, ((size.height - w.height * px) / 2 * stage.dpr).round() / stage.dpr), context.c.text, px);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, room) {
        final a = context.c, media = MediaQuery.of(context), dpr = media.devicePixelRatio, k = min<double>(1.6, media.textScaler.scale(16) / 16);
        final double wide = min(420, room.maxWidth), left = media.size.height - media.viewInsets.bottom;
        // On a small screen with its keyboard open the picture takes no more than its share.
        final px = _px = max<num>((wide * dpr / keepMost).ceil(), min((wide * dpr / keepWide).floor(), (max(150, left * .42) * dpr / keepHigh).floor())) / dpr;
        final double high = keepHigh * px, field = max(54, 40 * k + 14);
        final style = T.bodyM.copyWith(color: _bad ? a.error : a.text2);
        final card = SizedBox(
          width: wide,
          height: high + field,
          child: Stack(children: [
            Positioned.fill(
              child: ListenableBuilder(
                listenable: frame,
                builder: (context, child) => Transform.translate(offset: Offset(_shake.x * .4, _low), transformHitTests: false, child: child),
                child: CustomPaint(
                  painter: FxPainter((c, s) => _card(c, s, high), Listenable.merge([frame, _focus])),
                  foregroundPainter: FxPainter((c, s) {
                    final box = RRect.fromRectAndCorners(Rect.fromLTWH(2, 2, s.width - 4, high - 3), topLeft: const Radius.circular(16), topRight: const Radius.circular(16));
                    c
                      ..save()
                      ..clipRRect(box);
                    _scene(c, Size(s.width, high), px);
                    c
                      ..restore()
                      ..save()
                      ..translate(20, high);
                    _digits(c, Size(s.width - 20 - 58, field));
                    c.restore();
                    _at = Offset(20, high + field / 2);
                  }, frame),
                ),
              ),
            ),
            // A press on the picture goes to the field as well.
            Positioned(left: 0, right: 0, top: 0, height: high, child: GestureDetector(behavior: HitTestBehavior.opaque, excludeFromSemantics: true, onTap: _focus.requestFocus)),
            Positioned(
              left: 0,
              right: d.secret ? 54 : 0,
              top: high,
              height: field,
              child: Semantics(
                label: d.label,
                child: TextField(
                  controller: _text,
                  focusNode: _focus,
                  autofocus: d.auto,
                  obscureText: d.secret && !_shown,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: d.onChanged,
                  onEditingComplete: d.onSubmit ?? () {},
                  onTapOutside: (_) {},
                  showCursor: false,
                  enableInteractiveSelection: false,
                  style: T.titleL.copyWith(color: a.text.withValues(alpha: 0), height: field / 20 / (media.textScaler.scale(20) / 20)),
                  decoration: const InputDecoration.collapsed(hintText: null),
                ),
              ),
            ),
            if (d.secret)
              Positioned(
                right: 6,
                top: high + (field - 48) / 2,
                child: Touch(
                  label: t(_shown ? 'motion.keep.hide' : 'motion.keep.show'),
                  radius: 12,
                  onTap: () => setState(() => _shown = !_shown),
                  child: SizedBox(width: 48, height: 48, child: Center(child: A4Icon(_shown ? A4Icons.eye : A4Icons.eyeOff, size: 22, color: a.text2))),
                ),
              ),
          ]),
        );
        // In the small windows of the settings it is shown smaller.
        Widget fit(Widget child) => room.hasBoundedHeight ? FittedBox(fit: BoxFit.scaleDown, child: child) : child;
        return Center(
          heightFactor: 1,
          child: fit(SizedBox(
            width: wide,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              RepaintBoundary(child: card),
              const SizedBox(height: 14),
              ExcludeSemantics(
                child: SizedBox(
                  height: 21 * k,
                  child: Row(children: [
                    Expanded(flex: 5, child: Center(child: CustomPaint(size: const Size(double.infinity, 12), painter: FxPainter(_meter, frame)))),
                    const SizedBox(width: 10),
                    Expanded(flex: 4, child: CustomPaint(size: Size.infinite, painter: FxPainter((c, s) => _name(c, s, k), frame))),
                  ]),
                ),
              ),
              const SizedBox(height: 4),
              Semantics(
                container: true,
                liveRegion: true,
                label: '${t('motion.keep.name.${_stages[_stage]}')}. $_verdict',
                child: ExcludeSemantics(
                  child: Stack(children: [
                    // Keeps the room of the longest line, so that nothing below moves.
                    for (final l in _lines(d.length)) Visibility(visible: false, maintainSize: true, maintainAnimation: true, maintainState: true, child: Text(l, style: style)),
                    Text(_verdict, style: style),
                  ]),
                ),
              ),
            ]),
          )),
        );
      });
}
