import 'dart:math';

import '../kit.dart';
import 'paint.dart';

final cockpitMode = Control(
  Style.cockpit,
  'mode',
  words: ['kachi', 'shuchu'],
  skins: [Skin<ToggleData>(CockpitMode.new)],
  film: Film(
    (toy) => ToggleData(toy.on, onChanged: (v) => toy.on = v, label: 'Incognito', role: toy.role),
    acts: [...tap(.1, x: .335, y: .67, hold: .09), ...tap(3, x: .16, y: .67, hold: .09)],
    shots: const [0, .15, .21, .3, .42, .52, .7, 1.1, 1.6, 2.1, 2.9, 3.06, 3.14, 3.3, 3.5, 4.6],
    size: const Size(364, 260),
    width: 340,
  ),
);

/// Two keys, one for off and one for on. The one that is pressed stays down. On, it is full of light and the panel gets
/// to work: brackets close round the word, bars climb, and a fist comes down across it. Off, all of it goes dark. In a
/// row only the two keys are there.
class CockpitMode extends StatefulWidget {
  const CockpitMode(this.data, {super.key});
  final ToggleData data;
  @override
  State<CockpitMode> createState() => _CockpitModeState();
}

class _CockpitModeState extends State<CockpitMode> with FxControl, Painted {
  static const _aspect = 1500 / 922, _finish = 1.85;

  /// The plate has four keys in the painting, 819 by 301. This one is its left part with two of them and its right end.
  static const _wide = 524.0, _plate = _wide / 301;
  static const _bars = [(.32, .92), (.5, .78), (.18, .64)];
  late final _keys = [Spring(_on ? 0 : 1, 800, 24), Spring(_on ? 1 : 0, 800, 24)];
  late final _go = Spring(_on ? 1 : 0, 190, 15);
  double _t = 0, _since = -1, _idle = 9;
  int _finger = -1;
  bool _small = true;
  Offset? _down;
  ValueNotifier<bool>? _row;

  ToggleData get d => widget.data;
  bool get _on => d.on;
  @override
  FxRole get role => d.role;
  @override
  ArtBook get book => ArtBook.cockpit;
  @override
  List<String> get pictures => _small ? const ['mode-keys'] : const ['mode-sheet', 'crt', 'tag', 'mode-hazard', 'mode-keys', 'mode-cutin'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final row = d.onChanged == null ? Pressed.of(context) : null;
    if (row == _row) return;
    _row?.removeListener(_pressed);
    _row = row?..addListener(_pressed);
  }

  void _pressed() => _press(_row!.value ? (_on ? 0 : 1) : -1);
  void _press(int key) {
    _finger = key;
    wake();
  }

  @override
  void didUpdateWidget(CockpitMode old) {
    super.didUpdateWidget(old);
    if (old.data.on == _on) return;
    _idle = 0;
    _since = -1;
    wake();
    if (!lively || art == null) return;
    final power = strike(), s = box;
    if (power == 0 || s == null) return;
    Haptic.beat();
    if (_small) {
      if (_on) {
        _since = 0;
        shout(s.center(Offset.zero));
      }
      front.sfx('kachi', Offset(-2, -10), or: Offset(-2, s.height + 14), size: 48, rot: -.1, life: .5);
      return;
    }
    final u = s.width / 970, key = _key(_on ? 1 : 0, _plateAt(u)).center;
    front.ticks(key, n: 4, r: 62 * u, len: 10, life: .26);
    if (!_on) return front.sfx('kachi', key + Offset(-20 * u, -120 * u), or: key + Offset(0, 130 * u), size: s.width * .24, rot: -.1, life: .5);
    _since = 0;
    shout(s.center(Offset.zero), true);
    after(.168, () => _since >= 0 ? slam(front, 'shuchu', Offset(s.width * .6, s.height * .86), or: Offset(s.width * .6, s.height * .06), size: s.width * .42) : null);
  }

  @override
  bool move(double dt) {
    _t += dt;
    _idle += dt;
    for (final (i, k) in _keys.indexed) {
      k
        ..to = _finger == i ? 1.5 : (_on == (i == 1) ? 1 : 0)
        ..step(dt);
    }
    _go
      ..to = _on ? 1 : 0
      ..step(dt);
    if (!lively) {
      _since = -1;
      return false;
    }
    if (_since >= 0) _since += dt;
    if (_since >= _finish) _since = -1;
    return _since >= 0 || _idle < (_small ? .3 : 1.6) || !_go.rests || _keys.any((k) => !k.rests);
  }

  @override
  void dispose() {
    _row?.removeListener(_pressed);
    super.dispose();
  }

  // ---------------------------------------------------------------- the panel

  /// Where the plate with the keys lies in the panel, whose sheet begins at 0.
  static Rect _plateAt(double u) => Rect.fromLTWH(50 * u, 236 * u, 450 * u, 450 * u / _plate);
  static Rect _key(int i, Rect on) => Rect.fromLTWH(on.left + (i == 0 ? 132 : 283) / _wide * on.width, on.top + 103 / 301 * on.height, 131 / _wide * on.width, 144 / 301 * on.height);

  void _paint(Canvas c, Size size, FxColors p) {
    final art = this.art;
    if (art == null || art.names.length != pictures.length) return;
    final live = lively && _idle < 9, f = twelfth(_t);
    if (_small) {
      final deck = Deck(c, art, 'mode', 1000 * size.width / 450), at = Offset.zero & size;
      impactFrames(c, at.inflate(6), _since, p, () => _plateWith(deck, at, f, live));
      return;
    }
    c.save();
    if (_on && _since >= 0 && _since < 1.5) {
      final off = shake(_t, size.width * .007);
      c.translate(off.dx, off.dy);
    }
    impactFrames(c, (Offset.zero & size).inflate(8), _since, p, () => onPanel(c, art, 'mode', size, (deck) {
          final u = deck.u, sheet = deck.at('mode-sheet').topLeft;
          deck
            ..mount('mode-sheet')
            ..signs('mode-sheet')
            ..mount('crt')
            ..mount('tag')
            ..write('tag', 'number', '07')
            ..mount('mode-hazard');
          if (_on && _since < 0 || _since >= .168 && f % 4 < 2) glow(c, deck.at('mode-hazard').inflate(12 * u), role.light);
          _plateWith(deck, _plateAt(u).shift(sheet), f, live);
          _screen(deck, f, live);
        }));
    c.restore();
    if (_since >= 0 && stage.strength.loud) cutIn(c, art, 'mode-cutin', Rect.fromLTWH(0, size.height * .1, size.width, size.width * .28), _since - .42, life: 1.4, rail: role.light);
  }

  void _plateWith(Deck deck, Rect at, int f, bool live) {
    final c = deck.c, k = at.width / _wide;
    for (final (down, paint) in [(max(1.0, 9 * k), Deck.shade), (0.0, null)]) {
      // Above, the cut runs between the lamp and the screw, below between a key and the screw.
      for (final (top, high, cut) in const [(0.0, 100.0, 410.0), (100.0, 201.0, 430.0)]) {
        final from = 819 - _wide + cut;
        deck
          ..slice('mode-keys', Rect.fromLTWH(0, top / 301, cut / 819, high / 301), Rect.fromLTWH(at.left, at.top + down + top * k, cut * k, high * k), paint: paint)
          ..slice('mode-keys', Rect.fromLTWH(from / 819, top / 301, 1 - from / 819, high / 301), Rect.fromLTWH(at.left + cut * k, at.top + down + top * k, (_wide - cut) * k, high * k), paint: paint);
      }
    }
    for (var i = 0; i < 2; i++) {
      final own = _key(i, at), deep = _keys[i].x, own1 = i == 1 && _on, round = Radius.circular(own.width * .13);
      if (deep.abs() > .01) {
        // It sits lower in its hole.
        final cap = Rect.fromCenter(center: own.center + Offset(0, own.height * .035 * deep), width: own.width * (1 - .085 * deep), height: own.height * (1 - .085 * deep));
        c
          ..drawRRect(RRect.fromRectAndRadius(own, round), flat(steelInk))
          ..save()
          ..clipRRect(RRect.fromRectAndRadius(cap, round));
        deck.slice('mode-keys', Rect.fromLTWH((i == 0 ? 132 : 283) / 819, 103 / 301, 131 / 819, 144 / 301), cap);
        c
          ..restore()
          ..drawRRect(RRect.fromRectAndRadius(cap, round), flat(steelInk.withValues(alpha: own1 ? 0 : clamp01(.16 * deep))));
        if (own1) lit(c, cap.deflate(cap.width * .035), role.dye);
        _word(c, cap, i, own1);
      } else {
        _word(c, own, i, false);
      }
      if (own1 && !(live && _since >= 0 && f.isEven)) lamp(c, Offset(own.center.dx, at.top + 63 * k), 24 * k, role.light);
    }
  }

  void _word(Canvas c, Rect cap, int i, bool on) {
    if (_small) return;
    letter(c, Signs.of(i == 0 ? 'off' : 'on').toUpperCase(), cap.center & Size.zero, size: cap.height * .17, room: Size(cap.width * .78, cap.height * .4), color: steelInk.withValues(alpha: on || i == 0 && !_on ? 1 : .72), style: Deck.sign, least: 6);
  }

  void _screen(Deck deck, int f, bool live) {
    final go = _go.x, flash = _since >= .168 && _since < 1.5 && f % 4 < 2;
    Screen.draw(deck.c, deck.spot('crt', 'glass'), wide: 220, color: _on ? role.light : role.light.withValues(alpha: .62), flash: flash, t: live && _idle < 1.6 ? _t : null, draw: (s) {
      if (_since >= 0) s.c.translate(((hash(f * 1.3) - .5) * 3).roundToDouble(), 0);
      s.text(Signs.of(_on ? 'on' : 'off').toUpperCase(), 34, 62, size: 38, room: 152, align: TextAlign.center, faint: !_on);
      // Brackets that close round it.
      final out = 16 * (1 - go), box = const Rect.fromLTRB(26, 28, 194, 96).inflate(-6 + out);
      for (final (x, y, dx, dy) in [(box.left, box.top, 1.0, 1.0), (box.right, box.top, -1.0, 1.0), (box.left, box.bottom, 1.0, -1.0), (box.right, box.bottom, -1.0, -1.0)]) {
        s.line(
            Path()
              ..moveTo(x + dx * 18, y)
              ..lineTo(x, y)
              ..lineTo(x, y + dy * 14),
            w: 4,
            on: _on);
      }
      for (final (i, (from, to)) in _bars.indexed) {
        final n = (lerp(from, to, clamp01(go)) * 16).round();
        for (var j = 0; j < 16; j++) {
          s.block(Rect.fromLTWH(16 + j * 11.9, 114 + i * 19, 8.6, 13), on: j < n && (_on || j < n));
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final change = d.onChanged, p = colors;
    return LayoutBuilder(builder: (context, room) {
      final small = !(room.maxWidth.isFinite && room.maxWidth >= 240 && change != null);
      final size = small ? Size(min(room.maxWidth, 75), min(room.maxWidth, 75) / _plate) : panelBox(_aspect, room);
      if (small != _small) {
        _small = small;
        refresh();
      }
      final drawn = CustomPaint(size: size, painter: FxPainter((c, s) => _paint(c, s, p), frame));
      if (change == null) return drawn;
      int? under() {
        final at = _down;
        if (small || at == null) return null;
        final i = [for (var i = 0; i < 2; i++) _key(i, _plateAt(size.width / 970))].indexWhere((r) => r.inflate(8).contains(at));
        return i < 0 ? null : i;
      }

      return Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Touch(
          label: d.label,
          toggled: _on,
          button: false,
          radius: small ? 10 : 20,
          onDown: (at) {
            _down = at;
            _press(under() ?? (_on ? 0 : 1));
          },
          onTap: () {
            final want = switch (under()) { final i? => i == 1, _ => !_on };
            _down = null;
            if (want != _on) return change(want);
            // That key is down already: it only gives way.
            Haptic.tick();
            _keys[want ? 1 : 0].x = 1.6;
          },
          onUp: (_) => _press(-1),
          onCancel: () {
            _down = null;
            _press(-1);
          },
          child: SizedBox(height: max(size.height, 44), width: size.width, child: Center(child: drawn)),
        ),
      );
    });
  }
}
