import 'dart:math';

import 'package:flutter/rendering.dart';

import '../../data/lang.dart';
import '../../ui/widgets.dart' show A4Button;
import '../kit.dart';

final Control mangaNotifyStack = Control(
  Style.manga,
  'notify-stack',
  words: ['hyururu', 'shubaba', 'bon'],
  skins: [Skin<NotesData>(MangaNotifyStack.new)],
  film: Film(
    (_) => const NotesData([]),
    acts: [(1.2, (f) => f.toy.count = 3), (2.6, (f) => f.toy.count = 0)],
    start: (toy) => toy.count = 2,
    shots: const [.1, .2, .32, .42, .8, 1.32, 1.42, 1.54, 2.4, 2.7, 2.78, 2.86, 2.93, 3.02, 3.15, 3.4],
    size: const Size(420, 440),
    width: 270,
    show: (context, toy) => _Show(toy),
  ),
);

/// For the film and the gallery: notes that can be sent off and brought back.
class _Show extends StatelessWidget {
  const _Show(this.toy);
  final Toy toy;
  static final _here = ValueNotifier(false);
  static const _all = ['added', 'broken', 'linked'];

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, room) {
        // The settings give less room than the gallery.
        final most = room.maxHeight < 256 ? 1 : _all.length, n = min(most, toy.count);
        return SizedBox(
          height: min(256, room.maxHeight),
          child: Column(children: [
            MangaNotifyStack(NotesData([
              for (var i = n - 1; i >= 0; i--) NoteData(t('motion.film.${_all[i]}'), leaving: _here, close: () => toy.count = i, role: toy.role),
            ], clear: t('motion.film.clearAll'), onClear: () => toy.count = 0)),
            if (n < most) A4Button(t('motion.film.oneMore'), () => toy.count = n + 1, look: Look.text),
          ]),
        );
      });
}

typedef _Name = (String text, String? action, int nth);

/// Notes on a pile. A new one swoops in on a curl of smoke while the others make room; one that is sent off, or all of
/// them, leave as missiles and burst in the air.
class MangaNotifyStack extends StatefulWidget {
  const MangaNotifyStack(this.data, {super.key});
  final NotesData data;
  @override
  State<MangaNotifyStack> createState() => _MangaNotifyStackState();
}

class _Row {
  _Row(this.note, this.role);
  NoteData note;
  final FxRole role;
  final key = GlobalKey();

  /// Where it still is beside its place, and how flat it lands.
  final glide = Spring(0, 340, 22), flat = Spring(1, 460, 16);

  /// Seconds until it lands. It is drawn by its flight until then.
  double coming = 0;
  bool gone = false;
  Rect at = Rect.zero;
}

class _MangaNotifyStackState extends State<MangaNotifyStack> with FxControl {
  static const _flight = .46, _arrive = .62, _gap = 8.0;
  final _rows = <_Name, _Row>{};

  @override
  FxRole get role => widget.data.notes.firstOrNull?.role ?? _last;
  FxRole _last = FxRole.read;

  @override
  void initState() {
    super.initState();
    _match(true);
  }

  @override
  void didUpdateWidget(MangaNotifyStack old) {
    super.didUpdateWidget(old);
    _match(false);
  }

  /// Notes have no names, so they are told apart by what they say. Of two that say the same, the lower one was first.
  List<_Name> get _names {
    final seen = <(String, String?), int>{};
    return [for (final n in widget.data.notes.reversed) (n.text, n.action, seen.update((n.text, n.action), (v) => v + 1, ifAbsent: () => 0))].reversed.toList();
  }

  void _match(bool first) {
    final names = _names, fresh = <_Row>[], off = <_Row>[];
    for (final (i, name) in names.indexed) {
      final n = widget.data.notes[i], r = _rows.putIfAbsent(name, () {
        final r = _Row(n, n.role);
        fresh.add(r);
        return r;
      });
      r.note = n;
      _last = n.role;
      if (n.leaving.value && !r.gone) {
        r.gone = true;
        off.add(r);
      }
    }
    _rows.removeWhere((name, r) {
      if (names.contains(name)) return false;
      if (!r.gone) off.add(r);
      return true;
    });
    if (!lively) return;
    if (!first && off.isNotEmpty && off.first.at != Rect.zero) {
      strike();
      off.length == 1 && names.isNotEmpty ? _shoot(off.first) : _launch(off);
    }
    if (fresh.isEmpty) return;
    for (final (i, r) in fresh.reversed.indexed) {
      r.coming = double.infinity;
      // They come one by one, the lowest first, but never so slowly that one has to wait for its words.
      final wait = min(.07, .2 / fresh.length) * i;
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _swoop(r, wait, loud: i == 0) : null);
    }
  }

  Fx _of(_Row r) => Fx(front.layer, r.role.colors(context.c), front.power);
  Fx _under(_Row r) => Fx(rear.layer, r.role.colors(context.c), rear.power);

  /// What leaves is no longer ours.
  Fx _free(_Row r) => stage.fx(r.role.colors(context.c), front.power);

  Rect? _find(_Row r) {
    final b = r.key.currentContext?.findRenderObject(), all = mounted ? context.findRenderObject() : null;
    return b is RenderBox && b.hasSize && b.attached && all != null ? b.localToGlobal(Offset.zero, ancestor: all) & Size(b.size.width, b.size.height - _gap) : null;
  }

  @override
  bool move(double dt) {
    var busy = false;
    for (final r in _rows.values) {
      if (!lively) r.coming = 0;
      if (r.coming > 0) {
        r.coming -= dt;
        if (r.coming <= 0) _landed(r);
      }
      r.glide.step(dt);
      r.flat.step(dt);
      busy |= r.coming > 0 && r.coming.isFinite || !r.glide.rests || !r.flat.rests;
    }
    return busy;
  }

  void _swoop(_Row r, double wait, {required bool loud}) {
    final to = _find(r);
    if (to == null || !lively || r.gone) {
      r.coming = 0;
      return wake();
    }
    r.at = to;
    if (loud) strike();
    r.coming = wait + _flight * _arrive;
    wake();
    final end = to.center, side = rnd(-14, 14);
    after(wait, () {
      Offset way(double u) {
        final m = 1 - u, s = sin(u * pi), rip = 10 * sin(u * pi * 3) * s;
        final p = (end + Offset(-168, 70 + side)) * (m * m * m) + (end + Offset(-204, -44 + side)) * (3 * m * m * u) + (end + const Offset(-118, -14)) * (3 * m * u * u) + end * (u * u * u);
        return p + Offset(rip * .4, rip);
      }

      _under(r).itanoContrail(way, width: 18, life: _flight, arrive: _arrive);
      _fly(_of(r), r, way, to.size, from: .78, end: to.size, bank: .42, land: true);
      // Over the pile, or not at all: on it are words to read.
      if (loud && (spot?.dy ?? 0) - stage.safe.top > 64) _of(r).sfx('hyururu', const Offset(54, -38), size: 100, rot: -.14, life: .55);
    });
  }

  void _landed(_Row r) {
    r.coming = 0;
    r.flat.x = .8;
    if (!lively) return;
    Haptic.tick();
    final at = r.at;
    _of(r)
      ..puff(at.centerLeft + const Offset(-10, 6), size: 9, n: 4, v: const Offset(-34, 4), life: .5)
      ..ticks(at.topRight, dir: -.7, n: 3, r: 5, len: 13, life: .36);
  }

  /// One that is sent off: a short hop to the side, and it is a puff of smoke.
  void _shoot(_Row r) {
    final f = _free(r), from = r.at.center + (spot ?? Offset.zero), end = from + Offset(rnd(104, 136), -rnd(80, 100));
    Offset way(double u) {
      final s = sin(u * pi);
      return Offset.lerp(from, end, u)! + Offset(sin(u * tau) * 24 * s, -sin(u * pi * 1.5) * 18 * s);
    }

    f.itanoContrail(way, width: 15, life: .46, arrive: .6, flames: true, body: 130);
    _fly(f, r, way, r.at.size, end: const Size(132, 32), life: .46, arrive: .6);
    stage.later(.46 * .6, () {
      Haptic.tick();
      if (!stage.strength.loud) f.puff(end, size: 14, n: 5, v: const Offset(4, -22), life: .5);
      f
        ..smokePlume(end, ang: -.78 + rnd(-.3, .3), startR: 4, len: 58, headR: 24, life: .48)
        ..sfx('bon', end + const Offset(0, -46), or: end + const Offset(0, 46), size: 88, rot: -.08, life: .55);
    });
  }

  /// All of them at once, crossing each other, and one big bang where they meet the sky.
  void _launch(List<_Row> all) {
    // The list is empty now and may be taken away, so all this hangs in the app's own air.
    final o = spot ?? Offset.zero;
    var area = all.first.at.shift(o);
    for (final r in all) {
      area = area.expandToInclude(r.at.shift(o));
    }
    // On a narrow phone the outer ones would burst off the screen.
    final c = area.center, room = min(122.0, min(c.dx, stage.size.width - c.dx) - 34), high = stage.safe.top + 60;
    Offset spotOf(int i) => switch (i % 3) { 0 => Offset(c.dx - room, max(high, c.dy - 90)), 1 => Offset(c.dx + 8, max(high - 20, c.dy - 124)), _ => Offset(c.dx + room, max(high + 6, c.dy - 78)) } + Offset(0, i ~/ 3 * 22.0);
    const loops = [(-62.0, -1, 38.0), (18.0, 1, 32.0), (68.0, 1, 40.0)];
    for (final (i, r) in all.take(9).indexed) {
      final (kick, turn, rad) = loops[i % 3];
      final from = r.at.center + o, end = spotOf(i), f = _free(r);
      Offset way(double u) {
        final s = sin(u * pi), a = turn * u * pi * 1.9;
        return Offset.lerp(from, end, u)! + Offset(kick * s * (1 - u * .4) + sin(a) * rad * s, (1 - cos(a)) * rad * .36 * s);
      }

      f.itanoContrail(way, width: 17, life: _flight, arrive: .6, flames: true, body: 126);
      _fly(f, r, way, r.at.size, end: const Size(128, 32), arrive: .6, bank: .54);
    }
    Haptic.beat();
    final f = _free(all.first), n = min(3, all.length);
    f.sfx('shubaba', Offset(c.dx, area.bottom + 14), size: 108, rot: -.07, life: .34);
    stage.hits.value = Hit(c, f.power);
    stage.later(.3, () {
      Haptic.beat();
      final sky = Offset(c.dx + 4, max(high, c.dy - 76));
      f
        ..inkBurst(sky, r: 88, spikes: 11, life: .42, twice: true)
        ..yutaponCubes(sky, n: 7, speed: 200, size: 12, life: .55, grav: 190, spread: 50, focal: 175)
        ..sfx('bon', sky + const Offset(0, 112), size: 136, rot: -.06, life: .62);
      for (var i = 0; i < n; i++) {
        final at = spotOf(i);
        if (!stage.strength.loud) f.puff(at, size: 14, n: 5, v: (at - c) * .2, life: .55);
        f.smokePlume(at, ang: (at - c).direction, startR: 4, len: 58, headR: 30, life: .56);
      }
    });
    stage.later(.62, () {
      f
        ..smokeRingWisp(Offset(c.dx, c.dy + 10), life: .9)
        ..kira(Offset(c.dx + 52, c.dy - 44), r: 15, life: .8)
        ..kira(Offset(c.dx - 30, c.dy - 18), r: 9.5, life: .7);
    });
  }

  /// The card of [r] on its way, drawn as it looks on the pile, growing smaller towards [end].
  void _fly(Fx f, _Row r, Offset Function(double u) way, Size size, {required Size end, double from = 1, double life = _flight, double arrive = _arrive, double bank = .56, bool land = false}) {
    final c = context.c, p = r.role.colors(c), scale = MediaQuery.textScalerOf(context), fill = c.dark ? c.surface3 : c.surface, ink = mangaInk(c, p);
    final text = TextPainter(textDirection: TextDirection.ltr, textScaler: scale, maxLines: 3, ellipsis: '…', text: TextSpan(text: r.note.text, style: T.bodyM.copyWith(color: c.text, fontWeight: FontWeight.w600)))..layout(maxWidth: max(20, size.width - 60));
    // Nothing blows it up when it is calm, so it gets smaller until it is gone.
    final whole = land || stage.strength.loud;
    f.add(life * arrive, (canvas, k, t) {
      final (:at, :lean) = flight(way, k, bank: bank, levelStart: !land, levelEnd: land);
      final s = lerp(from, 1, out(clamp01(k / .42))) * (whole ? 1 : fall(k, .5)), w = lerp(size.width, end.width, out(k)) * s, h = lerp(size.height, end.height, out(k)) * s;
      if (s < .05) return;
      final box = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: w, height: h), Radius.circular(12 * s));
      canvas
        ..translate(at.dx, at.dy)
        ..rotate(lean)
        ..drawRRect(box.shift(const Offset(4, 5)), flat(c.dark ? p.deep : p.shade))
        ..drawRRect(box, flat(fill))
        ..drawRRect(box, pen(ink, 2.4))
        ..clipRRect(box);
      final fit = min(1.0, h / size.height);
      canvas
        ..translate(-w / 2 + 14 * s, 0)
        ..scale(s * lerp(1, fit, .5));
      text.paint(canvas, Offset(0, -text.height / 2));
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data, names = _names;
    return Semantics(
      container: true, explicitChildNodes: true,
      child: staged(ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final name in names) _card(context, _rows[name]!),
          if (d.onClear != null && d.notes.isNotEmpty) Center(child: A4Button(d.clear ?? t('common.clear'), d.onClear, look: Look.outline)),
        ]),
      )),
    );
  }

  Widget _card(BuildContext context, _Row r) {
    final c = context.c, n = r.note, p = r.role.colors(c);
    return Padding(
      key: r.key,
      padding: const EdgeInsets.only(bottom: _gap),
      child: _Glide(
        (dy) {
          r.at = _find(r) ?? r.at;
          if (dy == 0 || !lively) return;
          r.glide.x -= dy;
          wake();
        },
        child: ListenableBuilder(
          listenable: frame,
          builder: (context, child) => Visibility.maintain(
            visible: r.coming <= 0 && !r.gone,
            child: Transform(
              transform: Matrix4.translationValues(0, r.glide.x, 0)..scaleByDouble(1 + (1 - r.flat.x) * .16, r.flat.x, 1, 1),
              alignment: Alignment.center,
              transformHitTests: false,
              child: child,
            ),
          ),
          child: Semantics(
            liveRegion: true, container: true,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              decoration: mangaCard(c, p, radius: 12, line: 2.4, shadow: const Offset(4, 5)),
              padding: const EdgeInsets.only(left: 14, right: 2),
              child: Row(children: [
                Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(n.text, style: T.bodyM.copyWith(color: c.text, fontWeight: FontWeight.w600)))),
                if (n.action != null) A4Button(n.action!, n.onAction, look: Look.text),
                Touch(
                  label: t('common.close'), radius: 22, onTap: n.close,
                  child: SizedBox.square(dimension: 44, child: Center(child: A4Icon(A4Icons.x, size: 18, color: c.text2))),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Says how far its row was moved by the last layout, before that is painted, so that it can glide there.
class _Glide extends SingleChildRenderObjectWidget {
  const _Glide(this.moved, {super.child});
  final ValueChanged<double> moved;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderGlide(moved);
  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderGlide).moved = moved;
}

class _RenderGlide extends RenderProxyBox {
  _RenderGlide(this.moved);
  ValueChanged<double> moved;
  double? _was;

  @override
  void paint(PaintingContext context, Offset offset) {
    final row = parent, y = row is RenderBox && row.parentData is BoxParentData ? (row.parentData! as BoxParentData).offset.dy : 0.0;
    moved(_was == null ? 0 : y - _was!);
    _was = y;
    super.paint(context, offset);
  }
}
