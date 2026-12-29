import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';

final cockpitChecklist = Control(
  Style.cockpit,
  'checklist',
  words: ['kachi', 'don'],
  skins: [Skin<StepsData>((d) => onlyPanel(CockpitChecklist(d)))],
  film: Film(
    (toy) => StepsData([t('motion.film.step1'), t('motion.film.step2'), t('motion.film.step3'), t('motion.film.step4')], toy.count, role: toy.role),
    acts: [for (final (i, at) in const [.1, .9, 1.7, 2.7].indexed) (at, (f) => f.toy.count = i + 1)],
    pose: (toy) => toy.count = 2,
    shots: const [0, .12, .2, .32, .6, .96, 1.2, 1.8, 2.4, 2.72, 2.81, 2.92, 3.02, 3.3, 3.8, 4.5, 5.2],
    size: const Size(484, 330),
    width: 460,
  ),
);

/// What a row looks like now.
enum _Row { waits, runs, done, failed }

/// A list of what has to be done first. One switch after the other is thrown and its row fills with light; with the last
/// one the panel is struck and somebody waves us off. The panel grows with the number of steps, their length and the
/// reader's text size, and leaves the screen out where the words need its room.
class CockpitChecklist extends StatefulWidget {
  const CockpitChecklist(this.data, {super.key});
  final StepsData data;
  @override
  State<CockpitChecklist> createState() => _CockpitChecklistState();
}

class _CockpitChecklistState extends State<CockpitChecklist> with FxControl, Painted {
  static const _finish = 1.95;

  /// How many are thrown on the picture. It runs after the real number, one at a time.
  late int _shown = _to;
  final _at = <int, double>{};
  double _t = 0, _idle = 99, _next = 0, _since = -1;
  _Plan? _plan;

  /// Smaller than planned, where there is no room for the height it needs.
  double _zoom = 1;

  StepsData get d => widget.data;
  int get _all => d.steps.length;
  int get _to => d.done.clamp(0, _all);
  @override
  FxRole get role => d.role;
  @override
  ArtBook get book => ArtBook.cockpit;
  @override
  List<String> get pictures => const ['checklist-sheet', 'crt', 'tri', 'caution', 'checklist-block', 'checklist-cutin'];

  @override
  void didUpdateWidget(CockpitChecklist old) {
    super.didUpdateWidget(old);
    if (d.done == old.data.done && d.failed == old.data.failed && _all == old.data.steps.length) return;
    _idle = 0;
    if (_to < _shown || _all != old.data.steps.length) {
      _shown = _to;
      _since = -1;
      _at.clear();
    }
    wake();
  }

  @override
  void arrived() {
    if (_to == _all) return;
    _idle = 0;
    wake();
  }

  @override
  bool move(double dt) {
    _t += dt;
    _idle += dt;
    _next -= dt;
    if (!lively) {
      _shown = _to;
      _since = -1;
      return false;
    }
    if (_shown < _to && _next <= 0) {
      _next = .13;
      _throw(_shown++);
    }
    if (_since >= 0) _since += dt;
    if (_since >= _finish) _since = -1;
    // Nobody looks at it for long: after a while the row that is under way only shines.
    return _shown < _to || _since >= 0 || (_shown < _all && !d.failed && _idle < 12) || _idle < .6;
  }

  void _throw(int i) {
    _at[i] = _t;
    final b = box, plan = _plan;
    if (b == null || plan == null || art == null) return;
    if (_shown == _all) {
      Haptic.beat();
      if (strike() == 0) return;
      _since = 0;
      shout(b.center(Offset.zero), true);
      return after(.168, () {
        if (_since >= 0) slam(front, 'don', Offset(b.width * .5, b.height * .84), or: Offset(b.width * .5, b.height * .1), size: min(200, b.width * .44));
      });
    }
    Haptic.tick();
    if (strike() == 0) return;
    // Beside the words, not on them.
    final r = plan.rows[i], key = plan.key(i), z = _zoom;
    front
      ..ticks(key.center * z, dir: pi * 1.1, n: 3, r: key.width * .72 * z, len: 10, fan: .5, life: .26)
      ..sfx('kachi', Offset(plan.block.right * z - b.width * .02, r.top * z - 4), size: min(88, b.width * .2), rot: -.12, life: .5);
  }

  _Row _state(int i) => i < _shown ? _Row.done : (i > _shown || _shown < _to ? _Row.waits : (d.failed ? _Row.failed : _Row.runs));
  Color _color(_Row r) => switch (r) { _Row.done => FxRole.done.light, _Row.failed => FxRole.danger.light, _ => role.light };

  // ---------------------------------------------------------------- the panel

  void _paint(Canvas c, Size size, FxColors p, _Plan plan) {
    final art = this.art;
    if (art == null) return;
    final u = size.width / 970, f = twelfth(_t), live = lively && (_idle < 12 || _since >= 0), all = _shown == _all;
    final deck = Deck(c, art, 'checklist', u * 1000);
    impactFrames(c, Offset.zero & size, _since, p, () {
      _sheet(deck, size, plan);
      final low = size.height - 619 * u, tri = Rect.fromLTWH((plan.crt == null ? 90 : 565) * u, low + 455 * u, 84 * u, 84 / 224 * 171 * u), sign = Rect.fromLTWH(655 * u, low + 458 * u, 250 * u, 250 / 520 * 153 * u);
      deck
        ..mount('tri', on: tri)
        ..mount('caution', on: sign)
        ..caution(on: sign);
      if (d.failed || (live && !all && _shown == _all - 1 && f % 6 < 3)) glow(c, tri.inflate(tri.width * .3), d.failed ? FxRole.danger.light : FxRole.listen.light);
      if (all && (_since < 0 || _since >= .168 && f % 4 < 2)) glow(c, sign.inflate(6 * u), FxRole.done.light, strong: .8);
      _block(deck, plan);
      for (var i = 0; i < _all; i++) {
        _row(deck, plan, i, f, live);
      }
      if (plan.crt case final crt?) {
        deck.mount('crt', on: crt);
        _screen(deck, crt, f, live);
      }
    });
    if (_since >= 0) cutIn(c, art, 'checklist-cutin', Rect.fromLTWH(0, size.height * .3, size.width, size.width * .27), _since - .42, life: 1.4, rail: role.light);
  }

  /// The sheet with a stretch of its sides in it as often as it takes: one stripe high, so nothing breaks, and on each
  /// side from where the frame has no joint.
  static const _stripe = .0863;
  void _sheet(Deck deck, Size size, _Plan plan) {
    final high = plan.natural, w = size.width;
    if (plan.more == 0) {
      deck.mount('checklist-sheet', on: Offset.zero & Size(w, high));
    } else {
      for (final (down, paint) in [(8 * deck.u, Deck.shade), (0.0, null)]) {
        for (final (x, from) in const [(0.0, .541), (.5, .434)]) {
          final to = from + _stripe, seam = down + to * high, half = w / 2;
          void part(double y, double h, double at, double tall) => deck.slice('checklist-sheet', Rect.fromLTWH(x, y, .5, h), Rect.fromLTWH(x * w, at, half, tall), paint: paint);
          part(0, to, down, to * high);
          for (var i = 0; i < plan.more; i++) {
            part(from, _stripe, seam + i * plan.stripe, plan.stripe);
          }
          part(to, 1 - to, seam + plan.more * plan.stripe, (1 - to) * high);
        }
      }
    }
    final whole = Offset.zero & Size(w, high);
    deck
      ..write('checklist-sheet', 'checklist', Signs.of('checklist'), on: whole)
      ..write('checklist-sheet', 'number', '08', on: whole);
    final s = deck.art.slots('checklist-sheet')['stamp']!, low = size.height - high;
    bars(deck.c, Rect.fromLTWH(s.box.left * w, low + s.box.top * high, s.box.width * w, s.box.height * high), s.color ?? stencil);
  }

  /// The plate under the rows: its corners and bolts as they were painted, the plain metal between them as long as needed.
  void _block(Deck deck, _Plan plan) {
    final b = plan.block, k = plan.k;
    deck.c.drawRect(Rect.fromLTRB(b.left + 50 * k, b.top + 60 * k, b.right - 70 * k, b.bottom - 50 * k).shift(Offset(6 * deck.u, 10 * deck.u)), flat(const Color(0x8C04060E)));
    List<(double, double, double, double)> lay(List<(double, bool)> parts, double from, double to, double whole) {
      final list = <(double, double, double, double)>[];
      var firm = 0.0, soft = 0.0, last = 0.0;
      for (final (end, fixed) in parts) {
        fixed ? firm += end - last : soft += end - last;
        last = end;
      }
      final give = (to - from - firm * k) / soft;
      var x = from;
      last = 0;
      for (final (end, fixed) in parts) {
        final by = (end - last) * (fixed ? k : give);
        list.add((last / whole, (end - last) / whole, x, by));
        x += by;
        last = end;
      }
      return list;
    }

    final columns = lay(const [(88, true), (238, false), (352, true), (482, false), (600, true)], b.left, b.right, 600);
    final middle = lay(const [(80, true), (542, false), (622, true)], b.top, b.bottom, 622);
    final left = lay(const [(168, true), (262, false), (388, true), (470, false), (622, true)], b.top, b.bottom, 622), right = lay(const [(165, true), (212, false), (422, true), (470, false), (622, true)], b.top, b.bottom, 622);
    for (final (i, (sx, sw, x, w)) in columns.indexed) {
      for (final (j, (sy, sh, y, h)) in (i == 0 ? left : (i == 4 ? right : middle)).indexed) {
        // Behind the rows there is only metal, taken from beside them.
        final from = i > 0 && i < 4 && j == 1 ? const Rect.fromLTWH(505 / 600, 200 / 622, 18 / 600, 12 / 622) : Rect.fromLTWH(sx, sy, sw, sh);
        deck.slice('checklist-block', from, Rect.fromLTWH(x, y, w, h));
      }
    }
  }

  void _row(Deck deck, _Plan plan, int i, int f, bool live) {
    final c = deck.c, u = deck.u, r = plan.rows[i], key = plan.key(i), pane = plan.pane(i), state = _state(i), light = _color(state), age = _t - (_at[i] ?? -9);
    final fresh = live && age < .17, push = live ? clamp01(1 - age / .22) : 0.0, on = state == _Row.done || state == _Row.failed || (state == _Row.runs && (!live || f % 12 < 7));
    // The key goes in when it is thrown.
    final cap = Rect.fromCenter(center: key.center + Offset(0, 5 * u * push), width: key.width * (1 - .08 * push), height: key.height * (1 - .08 * push)), round = Radius.circular(cap.width * .16);
    c
      ..drawRRect(RRect.fromRectAndRadius(key.translate(4 * u, 7 * u * (1 - push)), round), flat(const Color(0x8C04060E)))
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(cap, round));
    const face = Rect.fromLTWH(90 / 600, 84 / 622, 91 / 600, 100 / 622);
    deck.slice('checklist-block', face, cap);
    c.restore();
    if (on) lit(c, cap.deflate(cap.width * .04), fresh ? const Color(0xFFFFFFFF) : (state == _Row.done ? FxRole.done : (state == _Row.failed ? FxRole.danger : role)).dye);

    final edge = RRect.fromRectAndRadius(pane, Radius.circular(9 * u + 2)), glass = edge.deflate(6 * u);
    c
      ..drawRRect(edge.inflate(3 * u), flat(steelInk))
      ..drawRRect(edge, flat(const Color(0xFFD9CDBD)))
      ..drawRRect(edge.deflate(1.4 * u), pen(const Color(0xFFFBF0E2), 2 * u))
      ..drawRRect(edge.deflate(4 * u), flat(steelInk));
    final full = state == _Row.done;
    c
      ..drawRRect(glass, flat(const Color(0xFF120A2E)))
      ..drawRRect(glass, flat(full ? (fresh ? const Color(0xFFFFFFFF) : light) : light.withValues(alpha: state == _Row.waits ? .05 : .16)));
    c
      ..save()
      ..clipRRect(glass);
    if (state == _Row.runs && live) {
      // Something is going on in this one.
      final x = pane.left + f * 14 * u * 1.6 % (pane.width + 120 * u) - 60 * u;
      c.drawPath(poly([Offset(x + 20 * u, r.top), Offset(x + 66 * u, r.top), Offset(x + 46 * u, r.bottom), Offset(x, r.bottom)]), flat(light.withValues(alpha: .2)));
    }
    final step = max(3.0, 3 / stage.dpr), lines = Path();
    for (var y = glass.top; y < glass.bottom; y += step) {
      lines.addRect(Rect.fromLTWH(glass.left, y, glass.width, step / 3));
    }
    c
      ..drawPath(lines, flat(Color.fromRGBO(0, 0, 0, full ? .1 : .26)))
      ..restore();
    if (state == _Row.runs || state == _Row.failed) c.drawRRect(glass.deflate(1), pen(light, 1.6));
    final words = plan.words(i, full ? steelInk : (state == _Row.waits ? Color.lerp(light, const Color(0xFF120A2E), .22)! : Color.lerp(light, const Color(0xFFFFFFFF), .25)!));
    words.paint(c, Offset(pane.left + plan.inset, pane.center.dy - words.height / 2));
  }

  void _screen(Deck deck, Rect crt, int f, bool live) {
    final all = _shown == _all, color = d.failed ? FxRole.danger.light : (all ? FxRole.done.light : role.light), flash = _since >= .168 && _since < 1.5 && f % 4 < 2;
    Screen.draw(deck.c, deck.spot('crt', 'glass', on: crt), wide: 220, color: color, flash: flash, t: live ? _t : null, draw: (s) {
      s
        ..text('$_shown', 14, 74, size: 56, room: 62)
        ..text('/$_all', _shown > 9 ? 80 : 62, 86, size: 28, room: 50);
      final w = min(26.0, 100 / _all);
      for (var i = 0; i < _all; i++) {
        final x = 112 + i * w;
        s.block(Rect.fromLTRB(x, 46, x + w * .68, 100), on: i < _shown, lean: w * .24);
      }
      s.c.drawPath(Path()..addPath(Path()..addRect(const Rect.fromLTWH(12, 118, 196, 1.6)), Offset.zero), flat(s.soft));
      if (d.failed) return s.warn(const Offset(110, 148), 17, on: true);
      if (all) return s.text(Signs.of('ready').toUpperCase(), 14, 146, size: 24, room: 192);
      for (var i = 0; i < 12; i++) {
        s.block(Rect.fromLTWH(14 + i * 16, 138, 9, 16), on: live && (i - f) % 12 < 4);
      }
    });
  }

  // ---------------------------------------------------------------- the page

  @override
  void dispose() {
    _plan?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = colors, scale = MediaQuery.textScalerOf(context);
    return LayoutBuilder(builder: (context, room) {
      final w = min(room.maxWidth.isFinite ? room.maxWidth : 340.0, 460.0), old = _plan, plan = old != null && old.same(w, scale, d.steps) ? old : _Plan(w, scale, d.steps);
      if (plan != old) old?.dispose();
      _plan = plan;
      final z = _zoom = min(1.0, room.maxHeight / plan.height);
      return CustomPaint(
        painter: FxPainter((c, s) => _paint(c..scale(z), Size(w, plan.height), p, plan), frame),
        child: SizedBox(
          width: w * z,
          height: plan.height * z,
          child: Stack(children: [
            for (var i = 0; i < _all; i++)
              Positioned.fromRect(
                rect: plan.rows[i].topLeft * z & plan.rows[i].size * z,
                child: Semantics(container: true, label: d.steps[i], checked: i < _to, liveRegion: i == min(_to, _all - 1), value: i == _to ? (d.failed ? Signs.of('caution') : '${_to + 1}/$_all') : null, child: const SizedBox.expand()),
              ),
          ]),
        ),
      );
    });
  }
}

/// Where everything stands for these words, this width and this text size, in points.
class _Plan {
  _Plan(this.w, this.scale, this.steps) {
    final u = w / 970;
    k = u * .66;
    natural = 619 * u;
    stripe = _CockpitChecklistState._stripe * natural;
    side = 30.0 * clamp01(w / 330);
    // The words need room for about eight letters of theirs, and for the longest one of them.
    final type = scale.scale(14);
    double paneFor(double wide) => wide - (50 + 72) * k - side - 7;
    var wide = 560 * u;
    bool fits(double wide) {
      final text = paneFor(wide) - inset * 2;
      if (text < type * 7.4) return false;
      for (var i = 0; i < steps.length; i++) {
        if (_set(i, const Color(0xFFFFFFFF), double.infinity).minIntrinsicWidth > text) return false;
      }
      return true;
    }

    final crowded = !fits(wide);
    for (final p in _words.values) {
      p.dispose();
    }
    _words.clear();
    if (crowded) wide = 858 * u;
    _room = paneFor(wide) - inset * 2;
    final heights = [for (var i = 0; i < steps.length; i++) max(side + 6, words(i, const Color(0xFFFFFFFF)).height + 14)], sum = heights.fold(0.0, (a, b) => a + b), gaps = 7.0 * steps.length;
    final top = 76 * u, below = (crowded ? 182 : 82) * u, frame = (80 + 92) * k, need = top + frame + sum + gaps + below;
    more = max(0, ((need - natural) / stripe).ceil());
    height = natural + more * stripe;
    block = Rect.fromLTWH(48 * u, top, wide, height - top - below);
    final give = (block.height - frame) / (sum + gaps);
    var y = block.top + 80 * k;
    for (final h in heights) {
      final all = (h + 7) * give, own = min(h * 1.5, all - 7);
      rows.add(Rect.fromLTWH(block.left + 50 * k, y + (all - own) / 2, block.width - 122 * k, own));
      y += all;
    }
    if (crowded) return;
    final cw = 325 * u, ch = cw / 756 * 662;
    crt = Rect.fromLTWH(622 * u, top + (height - 182 * u - top - ch) / 2, cw, ch);
  }

  final double w;
  final TextScaler scale;
  final List<String> steps;
  late final double k, natural, stripe, height, side;
  late final int more;
  late final Rect block;
  double _room = 0;
  final double inset = 9;
  Rect? crt;
  final rows = <Rect>[];
  final _words = <(int, Color), TextPainter>{};

  bool same(double w, TextScaler scale, List<String> steps) => w == this.w && scale == this.scale && steps.length == this.steps.length && steps.indexed.every((e) => e.$2 == this.steps[e.$1]);

  Rect key(int i) => Rect.fromLTWH(rows[i].left, rows[i].center.dy - side / 2, side, side);
  Rect pane(int i) => Rect.fromLTRB(rows[i].left + side + 7, rows[i].top, rows[i].right, rows[i].bottom);

  TextPainter _set(int i, Color color, double room) => _words[(i, color)] ??= TextPainter(text: TextSpan(text: steps[i], style: T.titleM.copyWith(fontSize: 14, height: 1.18, letterSpacing: 0, fontWeight: FontWeight.w700, color: color)), textDirection: TextDirection.ltr, textScaler: scale)..layout(maxWidth: room);
  TextPainter words(int i, Color color) => _set(i, color, _room);

  void dispose() {
    for (final p in _words.values) {
      p.dispose();
    }
  }
}
