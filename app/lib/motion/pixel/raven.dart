// Ported from Pixel Worlds (raven), Copyright (c) 2026 Justin Finkelman, MIT licence.
import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';
import 'paint_b.dart';
import 'raven_sky.dart';

final pixelRaven = Control(
  Style.pixel,
  'raven',
  skins: [Skin<HoldData>(PixelRaven.new)],
  film: Film(
    // Its third letter comes back.
    (toy) => HoldData(t('motion.film.syncNow'), () => toy.count++, seconds: 0, done: t('motion.film.synced'), work: Work.values[toy.index], role: toy.role),
    acts: [...tap(.9, hold: .25), ...tap(9.2), (9.6, (f) => f.toy.index = Work.writing.index), (12.6, (f) => f.toy.index = Work.failed.index)],
    shots: const [0, 1.1, 1.3, 1.5, 1.8, 2.5, 3.2, 3.45, 3.62, 4.2, 7.3, 8, 12.4, 13.2, 14, 15],
    size: const Size(330, 130),
    most: 240,
  ),
);

/// Sends at once, on a tap. A raven takes the letter across to the lit window meanwhile. While the sending goes on he
/// waits before the tower; if it fails he brings the letter back.
class PixelRaven extends StatefulWidget {
  const PixelRaven(this.data, {super.key});
  final HoldData data;
  @override
  State<PixelRaven> createState() => _PixelRavenState();
}

class _Plan {
  _Plan(this.px, this.w, this.says, this.done, this.face, this.x0, this.x1, this.top) {
    line = (face * 1.27).round();
    h = max(40, top + max(says.length, done.length) * line + 3);
  }
  final double px, face;
  final int w, x0, x1, top;
  final List<String> says, done;
  late final int line, h;
  Size get box => Size((w + 4) * px, (h + 8) * px);
  late final sky = Sky(w, h);
  late final rows = capsuleRows(w + 4, h + 4), hole = capsuleRows(w + 4, h + 4, inset: 2);
}

class _PixelRavenState extends State<PixelRaven> with FxControl, Pixels {
  static const _flight = 2.3, _stay = 3.0;
  final _birds = <Flight>[];
  bool _down = false, _over = false, _focus = false, _sent = false, _lost = false;
  double _t = 0, _since = 0, _look = 0, _next = 3, _split = 0, _held = 0;
  _Plan? _plan;

  HoldData get d => widget.data;
  @override
  FxRole get role => d.role;
  @override
  PixelPalette get palette => ravenPalette;
  bool get _busy => !const {Work.idle, Work.done, Work.failed}.contains(d.work);

  @override
  void initState() {
    super.initState();
    _news(null);
  }

  @override
  void didUpdateWidget(PixelRaven old) {
    super.didUpdateWidget(old);
    if (d.work != old.data.work) _news(old.data.work);
  }

  void _news(Work? was) {
    if (_busy) {
      // It was begun somewhere else.
      if (_birds.every((b) => b.home)) _launch();
    } else if (d.work == Work.done) {
      if (_birds.isEmpty) _sent = true;
      _since = was == null ? 9 : 0;
    } else if (d.work == Work.failed) {
      _lost = true;
      _sent = false;
      if (was != null) Haptic.beat();
      _birds.removeWhere((b) => b.guest);
      if (!lively) _birds.clear();
      for (final b in _birds) {
        b.home = true;
      }
    } else if (!lively) {
      _birds.clear();
    }
    if (was != null) wake();
  }

  /// The first one goes from the branch, and for each more another comes flying in with a letter of his own.
  void _launch() {
    _lost = _sent = false;
    _held = 0;
    _birds.removeWhere((b) => b.home);
    if (_birds.length < 5) _birds.add(Flight(guest: _birds.isNotEmpty, low: const [0.0, 5.0, -4.0, 2.0, -6.0][_birds.length], p: lively ? 0 : .5));
  }

  void _go(Offset _) {
    Haptic.tick();
    _down = false;
    _launch();
    if (!lively && !_busy) _arrive();
    setState(() {});
    wake();
  }

  void _arrive() {
    _birds.clear();
    _since = lively ? 0 : 9;
    setState(() => _sent = true);
    if (strike() == 0) return;
    Haptic.beat();
    final p = _plan!, at = Offset((p.w - 23) * p.px, 18 * p.px);
    shout(at);
    chips(front, at, p.px, role == FxRole.read ? const [0xFFE4DBFF, 0xFFA98BFF] : (role == FxRole.danger ? const [0xFFFFD0CE, 0xFFFF7A7A] : const [0xFFFBE88A, 0xFFF89A38]), n: 16, v: const Offset(-34, -70), wide: 74, grav: 120);
  }

  @override
  bool move(double dt) {
    _t += dt;
    if (!lively) {
      _look = _over || _focus ? 9 : 0;
      return false;
    }
    if ((_next -= dt) < 0) _next = rnd(2.4, 4.6);
    _held += dt;
    for (final b in [..._birds]) {
      if (b.home) {
        b.p -= dt / 1.7;
        if (b.p > 0) continue;
        _birds.remove(b);
        if (_lost) Haptic.tick();
        _look = _lost ? .01 : 0;
      } else {
        b.p = _busy ? (b.p < ravenWaits ? min(ravenWaits, b.p + dt / _flight) : max(ravenWaits, b.p - dt)) : b.p + dt / _flight;
        if (b.p < 1) continue;
        if (_birds.any((o) => o != b && !o.home)) {
          _birds.remove(b);
        } else {
          _arrive();
        }
      }
    }
    if (_sent) {
      _since += dt;
      // The next letter is there. He flies home for it.
      if (d.work == Work.idle && _since > _stay) {
        setState(() => _sent = false);
        _birds.add(Flight(p: .86, home: true, letter: false));
      }
    }
    final sees = _over || _focus || _down || _lost && _look > 0 && _look < 1.4;
    _look = sees && _birds.isEmpty && !_sent ? _look + dt : 0;
    return _birds.isNotEmpty && (!_busy || _held < 40) || _sent && (d.work == Work.idle || _since < 1.2) || _look > 0 && _look < (_lost ? 1.5 : 1.2) || _next < .14;
  }

  _Plan _lay(BuildContext context, double width) {
    final wide = min(width, 340.0), px = artSize(wide, least: 152), w = (wide / px).floor() - 4, face = letters(context, 15, px), done = d.done ?? d.label;
    bool fits(String s) => wordWidth(s, face) <= w - 37 - 6 - 56;
    // A short word stands on the hill beside the branch, a longer one below it.
    if (fits(d.label) && fits(done)) return _Plan(px, w, [d.label], [done], face, 54, w - 41, 25);
    final room = (w - 37 - 16).toDouble();
    return _Plan(px, w, wrapped(d.label, face, room, most: 4), wrapped(done, face, room, most: 4), face, 11, w - 41, 32);
  }

  void _paint(Canvas c, _Plan p, A4Colors a) {
    final px = p.px, w = p.w, h = p.h, settled = _sent && _since > .3, down = _down || settled, sky = p.sky;
    snap(c, p.box);
    c.scale(px);
    capsule(c, p.rows, settled ? const Color(0xFF665A86) : const Color(0xFF26221C), shade: a.dark ? const Color(0xFF3A2D52) : const Color(0xFF14100E), down: down);
    c.translate(0, down ? 4 : 0);
    final rests = _birds.isEmpty && (!_sent || _since >= 1), time = rests ? 0.0 : beat(_t), blink = _next < .13 && !rests;
    final lead = _birds.where((b) => !b.home).fold(0.0, (m, b) => max(m, b.p));
    final image = small(w, h, (rests, time, _sent, settled, _down, _lost, _look == 0, _look > .06 && _look < .24 || _look > .44 && _look < .62, _birds.length, blink), (s) {
      s.c.clipPath(rowsPath(p.hole, const Offset(-2, -2)), doAntiAlias: false);
      _split = sky.scene(s, Evening(time: time, flights: _birds, sent: _sent, since: _since, look: _look, ready: _down, blink: blink, lost: _lost, lit: _sent ? 1 : lead),
          back: small(w, h, 'back', sky.back, as: 'back', crush: false), tower: small(w, h, 'tower', sky.tower, as: 'tower', crush: false));
    }, as: 'scene');
    c.drawImage(image, const Offset(2, 2), nearest);
    final lines = _sent ? p.done : p.says, gold = switch (role) { FxRole.read => 0xFFC9B5FF, FxRole.danger => 0xFFFFB0AE, _ => 0xFFFBE88A }, pale = d.onDone == null ? 0xFFA09CB4 : (_lost ? 0xFFFFB0AE : 0xFFF2F1F6);
    for (final (i, l) in lines.indexed) {
      final t = word(l, size: p.face), at = Offset((p.x0 + (p.x1 - p.x0 - t.width) / 2 + 2).roundToDouble(), p.top + 2.0 + i * p.line - (p.face * .12).roundToDouble());
      t
        ..draw(c, at + const Offset(1, 1), const Color(0xFF101322))
        ..draw(c, at, Color(pale));
      if (_split <= at.dx) continue;
      c
        ..save()
        ..clipRect(Rect.fromLTRB(0, 0, _split + 2, h + 8), doAntiAlias: false);
      t.draw(c, at, Color(gold));
      c.restore();
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, room) {
        final p = _plan = _lay(context, room.maxWidth.isFinite ? room.maxWidth : 330), a = context.c;
        return Center(
          widthFactor: 1,
          heightFactor: 1,
          child: MergeSemantics(
            child: Semantics(
              liveRegion: _sent,
              child: MouseRegion(
                onEnter: (_) => _see(over: true),
                onExit: (_) => _see(over: false),
                child: Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  onFocusChange: (v) => _see(focus: v && FocusManager.instance.highlightMode == FocusHighlightMode.traditional),
                  child: Touch(
                    label: _sent ? d.done ?? d.label : d.label,
                    radius: 22 * p.px,
                    onTap: d.onDone,
                    onDown: (_) => _press(true),
                    onCancel: () => _press(false),
                    onUp: _go,
                    child: staged(CustomPaint(size: p.box, painter: FxPainter((c, _) => _paint(c, p, a), frame))),
                  ),
                ),
              ),
            ),
          ),
        );
      });

  void _press(bool on) {
    _down = on;
    wake();
  }

  void _see({bool? over, bool? focus}) {
    if (d.onDone == null) return;
    _over = over ?? _over;
    _focus = focus ?? _focus;
    wake();
  }
}
