import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';

final cockpitLoading = Control(
  Style.cockpit,
  'loading',
  words: ['don'],
  leave: 2.1,
  skins: [Skin<ProgressData>(CockpitLoading.new)],
  film: Film(
    (toy) => ProgressData(toy.value, label: t('motion.film.gettingVoice'), done: t('motion.film.ready'), role: toy.role),
    acts: run(0, 4, 0, 1),
    pose: (toy) => toy.value = .62,
    shots: const [.5, 1.6, 2.9, 3.7, 4.02, 4.12, 4.3, 4.55, 5, 5.7, 6.6],
    size: const Size(364, 170),
    width: 340,
  ),
);

/// A panel with a gauge. Segments of light climb while the lamp and the plate warn, at the top the whole panel is struck,
/// and the visor of the machine lights up in a band across it.
class CockpitLoading extends StatefulWidget {
  const CockpitLoading(this.data, {super.key});
  final ProgressData data;
  @override
  State<CockpitLoading> createState() => _CockpitLoadingState();
}

class _CockpitLoadingState extends State<CockpitLoading> with FxControl, Painted {
  static const _segments = 24, _finish = 2.05;
  late double _p = _to;
  late double _since = _full ? _finish : -1;
  double _t = 0, _idle = 9;
  bool _said = false;

  ProgressData get d => widget.data;
  double get _to => d.value ?? 0;
  bool get _full => _to >= 1 || (d is WaitData && (d as WaitData).over);
  bool get _short => d is WaitData && (d as WaitData).small;
  @override
  FxRole get role => d.role;
  @override
  ArtBook get book => ArtBook.cockpit;
  @override
  List<String> get pictures => const ['loading-sheet', 'loading-gauge', 'tri', 'caution', 'loading-cutin'];

  @override
  void didUpdateWidget(CockpitLoading old) {
    super.didUpdateWidget(old);
    if (_to < _p - .02 && !_full) {
      _p = _to;
      _since = -1;
    }
    if (d.value != old.data.value || d.failed != old.data.failed || _full != (_since >= 0)) {
      _idle = 0;
      wake();
    }
  }

  @override
  void arrived() => d.value == null ? wake() : null;

  @override
  bool move(double dt) {
    if (!lively) {
      _p = _full ? 1 : _to;
      _since = _full ? _finish : -1;
      return false;
    }
    _t += dt;
    _idle += dt;
    final want = _full ? 1.0 : _to;
    _p = (want - _p).abs() < .003 ? want : _p + (want - _p) * (1 - exp(-dt * 11));
    if (_since < 0 && _full && _p >= 1) {
      _since = 0;
      _said = false;
      if (strike() > 0) {
        Haptic.beat();
        shout(box!.center(Offset.zero), true);
      }
    } else if (_since >= 0) {
      _since += dt;
    }
    if (_since >= .168 && !_said) {
      _said = true;
      final b = box!;
      if (!_short) slam(front, 'don', Offset(b.width * .5, b.height * .2), or: Offset(b.width * .5, b.height * .9), size: min(150, b.width * .4));
    }
    // A bar that stands still is not busy: its lights stop blinking after a while.
    return _since >= 0 ? _since < _finish : (d.value == null || _p != want || _idle < 2.4) && !d.failed;
  }

  bool get _busy => lively && _since < 0 && !d.failed && (d.value == null || _idle < 2.4);

  void _paint(Canvas c, Size size, FxColors p) {
    final art = this.art;
    if (art == null) return;
    final page = art.book.page('loading')!, sheet = page.parts['loading-sheet']!, whole = size.height >= 64 && size.aspectRatio < 5;
    final deck = Deck(c, art, 'loading', whole ? size.width / sheet.width * page.size.width : size.width), hot = _p > .8 && _since < 0 && _busy, all = Offset.zero & size;
    c.save();
    if (hot) {
      final off = shake(_t, 1.6);
      c.translate(off.dx, off.dy);
    }
    impactFrames(c, all.inflate(8), _since, p, () {
      final on = Offset(-sheet.left * deck.u, -sheet.top * deck.u);
      if (whole) {
        c.translate(on.dx, on.dy);
        deck
          ..mount('loading-sheet')
          ..signs('loading-sheet', stamp: false)
          ..mount('tri')
          ..mount('caution')
          ..caution();
        _warn(c, deck, hot);
        _gauge(c, deck, deck.at('loading-gauge'));
        c.translate(-on.dx, -on.dy);
      } else {
        final high = size.height, wide = min(size.width, high * art.drawing('loading-gauge').aspect);
        _gauge(c, deck, Rect.fromCenter(center: all.center, width: wide, height: wide / art.drawing('loading-gauge').aspect));
      }
    });
    c.restore();
    if (_since >= 0 && !_short) cutIn(c, art, 'loading-cutin', Rect.fromLTWH(0, size.height * .1, size.width, size.height * .74), _since - .42, rail: role.light);
  }

  void _warn(Canvas c, Deck deck, bool hot) {
    final blink = twelfth(_t) % 4 < 2, tri = deck.at('tri'), plate = deck.at('caution');
    if (d.failed) glow(c, tri.inflate(tri.width * .3), FxRole.danger.light);
    if (hot && blink) glow(c, tri.inflate(tri.width * .3), FxRole.listen.light);
    if (hot && !blink) glow(c, plate.inflate(6), role.light, strong: .8);
    if (_since >= 0 && (blink || _since >= _finish)) glow(c, plate.inflate(6), FxRole.done.light, strong: .8);
  }

  void _gauge(Canvas c, Deck deck, Rect at) {
    deck.mount('loading-gauge', on: at);
    final done = _since >= 0, f = twelfth(_t), light = d.failed ? FxRole.danger.light : (done ? FxRole.done.light : role.light), flash = done && _since < 1.4 && lively && f % 4 < 2, hot = _p >= .8 && !done;
    Screen.draw(c, deck.spot('loading-gauge', 'bar', on: at), wide: 214, color: light, flash: flash, round: .26, draw: (s) {
      final w = (s.size.width - 22) / _segments, n = done ? _segments : (_p * _segments).floor(), jit = hot && _busy ? (hash(f * 1.3) - .5) * 2 : 0.0, tall = s.size.height;
      for (var i = 0; i < _segments; i++) {
        final next = i == n && !done && _busy && f.isEven;
        final on = d.value == null ? _busy && (i - f) % 8 < 3 : i < n || next;
        s.block(Rect.fromLTRB(9 + i * w + jit, tall * .23, 9 + i * w + w - 2.5 + jit, tall * .77), on: on, lean: 5);
      }
      // A bright bar runs along what is there.
      final sweep = f * 13 % (s.size.width + 60) - 30;
      if (_busy && d.value != null && sweep < 9 + n * w) s.c.drawRect(Rect.fromLTWH(sweep.toDouble(), tall * .23, 9, tall * .54), flat(const Color(0x66FFFFFF)));
    });
    Screen.draw(c, deck.spot('loading-gauge', 'number', on: at), wide: 55, color: light, flash: flash, round: .17, draw: (s) {
      final h = s.size.height;
      if (d.failed) return s.warn(Offset(27.5, h * .53), 14);
      if (done) {
        return s.line(
            Path()
              ..moveTo(14, h * .52)
              ..lineTo(24, h * .72)
              ..lineTo(42, h * .3),
            w: 5);
      }
      if (d.value == null) return s.text('···', 4, h / 2, size: 14, room: 47, align: TextAlign.center);
      s
        ..text('${(_p * 100).floor()}'.padLeft(2, '0'), 4, h * .41, size: 17, room: 47, align: TextAlign.center)
        ..text('%', 4, h * .8, size: 8, room: 47, align: TextAlign.center);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = colors;
    return LayoutBuilder(builder: (context, room) {
      final shape = book.page('loading')?.parts['loading-sheet'], aspect = shape == null ? 1600 / 467 : shape.width / shape.height;
      var w = min(room.maxWidth.isFinite ? room.maxWidth : 340.0, 460.0), h = w / aspect;
      if (room.maxHeight < h) {
        h = room.maxHeight;
        if (h >= 64) w = h * aspect;
      }
      final picture = CustomPaint(size: Size(w, h), painter: FxPainter((c, s) => _paint(c, s, p), frame));
      // The reel's panel says its own numbers.
      return Center(heightFactor: 1, child: d is WaitData ? picture : Semantics(container: true, label: _full && d.done != null ? d.done : d.label, value: d.value == null || _full ? null : '${(d.value! * 100).floor()}%', child: picture));
    });
  }
}
