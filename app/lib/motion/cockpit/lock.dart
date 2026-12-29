import 'dart:math';

import '../kit.dart';
import 'paint.dart';

final cockpitLock = Control(
  Style.cockpit,
  'lock',
  words: ['gachan', 'kaijo'],
  skins: [Skin<UnlockData>((d) => onlyPanel(CockpitLock(d)))],
  film: Film(
    (toy) => UnlockData(open: toy.on, onOpened: () => toy.count++),
    acts: [(.1, (f) => f.toy.on = true), (2.4, (f) => f.toy.on = false)],
    shots: const [0, .13, .17, .24, .33, .41, .48, .53, .6, .72, .9, 1.1, 1.6, 2.43, 2.52, 2.7, 3.4],
    size: const Size(364, 260),
    width: 340,
  ),
);

/// The bolt of the door. The lever is thrown, four clamps let go one after the other, the panel is struck, and while the
/// band runs across the reader is already in: from the PIN to the books it takes six tenths of a second, or one touch.
class CockpitLock extends StatefulWidget {
  const CockpitLock(this.data, {super.key});
  final UnlockData data;
  @override
  State<CockpitLock> createState() => _CockpitLockState();
}

class _CockpitLockState extends State<CockpitLock> with FxControl, Painted {
  static const _aspect = 1500 / 918, _gap = .055, _hit = .3, _in = .6, _over = 1.5;
  late final _lever = Spring(_open ? 1 : 0, 1100, 34);
  double _t = 0, _since = _over;
  bool _told = false;

  bool get _open => widget.data.open;
  @override
  FxRole get role => FxRole.read;
  @override
  ArtBook get book => ArtBook.cockpit;
  @override
  List<String> get pictures => const ['lock-sheet', 'crt', 'tri', 'caution', 'lock-lock', 'lock-release', 'lock-cutin'];

  @override
  void initState() {
    super.initState();
    if (_open) _tellSoon();
  }

  void _tellSoon() => WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _tell() : null);
  void _tell() {
    if (_told || !_open) return;
    _told = true;
    widget.data.onOpened();
  }

  @override
  void didUpdateWidget(CockpitLock old) {
    super.didUpdateWidget(old);
    if (_open == old.data.open) return;
    _told = false;
    _lever.to = _open ? 1 : 0;
    _since = lively ? 0 : _over;
    wake();
    if (!lively || art == null) return _open ? _tellSoon() : null;
    Haptic.beat();
    strike();
    final s = box!, all = _whole(s);
    front.sfx('gachan', Offset(s.width * (all ? .38 : .5), all ? s.height * .06 : 0), or: Offset(s.width * .4, s.height * .9), size: s.width * (all ? .27 : .5), rot: -.1, life: .42);
    if (!_open) return;
    after(_hit, () => _open && _since < _over ? _strike(s, all) : null);
    after(_in, _tell);
  }

  void _strike(Size s, bool all) {
    Haptic.beat();
    shout(s.center(Offset.zero), true);
    // These two outlive the control, so they hold on to their picture by themselves.
    final keep = book.hold(const ['lock-cutin'], role), w = max(s.width, 260.0), band = Rect.fromCenter(center: s.center(Offset(0, -s.height * .06)), width: w, height: w * .27), rail = role.light;
    after(.09, () => front.add(.72, loud: true, (c, k, t) => cutIn(c, keep, 'lock-cutin', band, t, life: .72, rail: rail)));
    stage.later(1, keep.leave);
    after(.12, () => slam(front, 'kaijo', Offset(s.width * .52, s.height * .76), or: Offset(s.width * .52, s.height * .1), size: s.width * .5, life: .82, big: 1.9));
  }

  @override
  bool move(double dt) {
    _t += dt;
    _lever.step(dt);
    if (!lively) {
      _since = _over;
      return false;
    }
    _since += dt;
    return _since < _over || !_lever.rests;
  }

  /// How many clamps have let go.
  int get _free => _open ? (_since >= _over ? 4 : ((_since - .04) / _gap).floor().clamp(0, 4)) : 0;

  /// Whether there is room for the panel, or only for the lever.
  static bool _whole(Size s) => s.width >= 220;

  // ---------------------------------------------------------------- the panel

  void _paint(Canvas c, Size size, FxColors p) {
    final art = this.art;
    if (art == null) return;
    final live = lively && _since < _over, f = twelfth(_t), hit = _open && live && _since >= _hit ? _since - _hit : -1.0, n = _free;
    c.save();
    if (live && _since < _hit) {
      final off = shake(_t, size.width * .008);
      c.translate(off.dx, off.dy);
    }
    impactFrames(c, (Offset.zero & size).inflate(8), hit, p, () {
      if (!_whole(size)) return _thrown(Deck(c, art, 'lock', size.width), Offset.zero & size);
      onPanel(c, art, 'lock', size, (deck) {
        deck
          ..mount('lock-sheet')
          ..signs('lock-sheet')
          ..mount('crt')
          ..mount('tri')
          ..mount('caution')
          ..caution();
        final u = deck.u;
        if (_open && n < 4 && f.isEven) glow(c, deck.at('tri').inflate(18 * u), FxRole.listen.light);
        if (_open && n == 4 && (!live || (hit >= .168 && f % 4 < 2))) glow(c, deck.at('caution').inflate(7 * u), FxRole.done.light, strong: .8);
        _thrown(deck, deck.at('lock-lock'));
        _screen(deck, n, f, live, hit);
      });
    });
    c.restore();
  }

  /// The plate with its lever somewhere between the two ends. Each picture shows one half without it.
  void _thrown(Deck deck, Rect at) {
    final x = _lever.x, on = x > .5, now = on ? 'lock-release' : 'lock-lock', other = on ? 'lock-lock' : 'lock-release';
    if (_lever.rests) {
      deck.mount('lock-lock', as: now, on: at);
    } else {
      final arm = on ? const Rect.fromLTWH(.52, .37, .3, .26) : const Rect.fromLTWH(.18, .37, .3, .26), long = clamp01((x - .5).abs() * 2) + max(0, (x - 1) * 2), mid = at.left + at.width * .5;
      final near = arm.width * at.width * long;
      deck
        ..mount('lock-lock', as: now, on: at)
        ..slice(other, on ? const Rect.fromLTWH(.52, .37, .3, .26) : const Rect.fromLTWH(.18, .37, .3, .26), Rect.fromLTWH(at.left + arm.left * at.width, at.top + arm.top * at.height, arm.width * at.width, arm.height * at.height))
        ..slice(now, arm, Rect.fromLTWH(on ? mid + at.width * .02 : mid - at.width * .02 - near, at.top + arm.top * at.height, max(1, near), arm.height * at.height));
    }
    // Two words of very different length still look like a pair.
    final most = [for (final slot in const ['left', 'right']) deck.tall(now, slot, Signs.of(slot), on: at)].reduce(min) * 1.12;
    for (final slot in const ['left', 'right']) {
      deck.write(now, slot, Signs.of(slot), on: at, most: most);
    }
  }

  void _screen(Deck deck, int n, int f, bool live, double hit) {
    final all = n == 4, flash = live && hit >= .168 && hit < 1 && f % 4 < 2;
    Screen.draw(deck.c, deck.spot('crt', 'glass'), wide: 220, color: all ? FxRole.done.light : role.light, flash: flash, t: live ? _t : null, draw: (s) {
      if (all && (!live || hit > .5)) {
        s
          ..text(Signs.of('right').toUpperCase(), 14, 78, size: 44, room: 192, align: TextAlign.center)
          ..line(
              Path()
                ..moveTo(92, 134)
                ..lineTo(106, 148)
                ..lineTo(132, 118),
              w: 9);
        return;
      }
      // Four pairs of jaws, shut on a bar or pulled apart.
      for (var i = 0; i < 4; i++) {
        final y = 28.0 + i * 36, free = i < n, age = _since - .04 - (i + 1) * _gap, jit = free && live && age < .2 ? (hash(f + i * 3.0) - .5) * 7 : 0.0, d = free ? 34.0 : 0.0;
        for (final side in const [-1.0, 1.0]) {
          double x(double v) => 110 + jit + side * (v + d);
          final jaw = poly([Offset(x(14), y), Offset(x(62), y), Offset(x(62), y + 26), Offset(x(14), y + 26), Offset(x(14), y + 18), Offset(x(48), y + 18), Offset(x(48), y + 8), Offset(x(14), y + 8)]);
          if (!s.flash && !free) s.c.drawPath(jaw, pen(s.color.withValues(alpha: .22), 3));
          s.c.drawPath(jaw, flat(free ? s.soft : s.ink));
        }
        if (!free) s.block(Rect.fromLTWH(72, y + 11, 76, 4));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = colors;
    return LayoutBuilder(builder: (context, room) {
      var size = panelBox(_aspect, room);
      if (!_whole(size)) {
        final w = min(min(room.maxWidth, room.maxHeight * 760 / 750), 200.0);
        size = Size(w, w / 760 * 750);
      }
      return Semantics(
        container: true,
        liveRegion: true,
        label: Signs.of(_open ? 'right' : 'lock'),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          // Who does not want to watch is in at once.
          onTapDown: _open ? (_) => _tell() : null,
          child: CustomPaint(size: size, painter: FxPainter((c, s) => _paint(c, s, p), frame)),
        ),
      );
    });
  }
}
