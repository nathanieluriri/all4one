import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart' show MaterialLocalizations;

import '../../data/lang.dart';
import '../../ui/widgets.dart' show A4Button;
import '../kit.dart';
import 'paint.dart';

final Control soapNotifications = Control(
  Style.soap,
  'notifications',
  skins: [Skin<NotesData>(SoapNotifications.new)],
  film: Film(
    (_) => const NotesData([]),
    acts: [...drag(.7, .25, (.4, .3), (.52, .3)), (1.5, (f) => f.toy.count = 5), (2.4, (f) => f.toy.count = 7), (3.6, (f) => f.toy.count = 0)],
    start: (toy) => toy.count = 7,
    pose: (toy) => toy.count = 7,
    shots: const [.05, .15, .3, .6, .9, 1.05, 1.52, 1.58, 1.64, 1.75, 2.1, 2.46, 2.6, 3, 3.64, 3.72, 3.8, 4.1],
    size: const Size(380, 330),
    width: 300,
    show: (context, toy) => _Show(toy),
  ),
);

/// For the film and the gallery: notes that can be sent off and brought back.
class _Show extends StatelessWidget {
  const _Show(this.toy);
  final Toy toy;
  static final _here = ValueNotifier(false);
  static const _all = ['linked', 'broken', 'added'];

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, room) {
        // Each bit of the count is a note that is there.
        final most = room.maxHeight < 230 ? 5 : 7;
        return SizedBox(
          height: min(240, room.maxHeight),
          child: SingleChildScrollView(clipBehavior: Clip.none, physics: const NeverScrollableScrollPhysics(), child: Column(children: [
            SoapNotifications(NotesData([
              for (var i = 2; i >= 0; i--)
                if (toy.count & most & 1 << i != 0) NoteData(t('motion.film.${_all[i]}'), leaving: _here, close: () => toy.count &= ~(1 << i), role: toy.role),
            ], clear: t('motion.film.clearAll'), onClear: most == 5 ? null : () => toy.count = 0)),
            if (toy.count & most == 0) A4Button(t('motion.film.again'), () => toy.count = 7, look: Look.text),
          ])),
        );
      });
}

typedef _Name = (String text, String? action, int nth);

/// Notes as foam: they press on each other along shared walls. A new one sinks down on them, one that is flicked aside
/// or closed swells and tears, and the others close up.
class SoapNotifications extends StatefulWidget {
  const SoapNotifications(this.data, {super.key});
  final NotesData data;
  @override
  State<SoapNotifications> createState() => _SoapNotificationsState();
}

class _Row {
  _Row(this.note, this.bub);
  NoteData note;
  final key = GlobalKey();
  final Bub bub;
  bool placed = false;
  double coming = 0;
}

/// One that is gone and tears.
class _Torn {
  _Torn(this.bub, this.wait);
  final Bub bub;
  final double wait;
  double t = 0;
  Offset? from;
}

class _SoapNotificationsState extends State<SoapNotifications> with FxControl, Soapy {
  static const _swells = .07, _tears = .15, _corner = 24.0;
  final _rows = <_Name, _Row>{}, _torn = <_Torn>[];
  _Row? _drag;
  double _pulled = 0;
  bool _first = true;

  NotesData get d => widget.data;
  @override
  FxRole get role => d.notes.firstOrNull?.role ?? _last;
  FxRole _last = FxRole.read;

  @override
  void initState() {
    super.initState();
    _match();
    stir();
  }

  @override
  void didUpdateWidget(SoapNotifications old) {
    super.didUpdateWidget(old);
    _match();
  }

  /// Notes have no names, so they are told apart by what they say. Of two that say the same, the lower one was first.
  List<_Name> get _names {
    final seen = <(String, String?), int>{};
    return [for (final n in d.notes.reversed) (n.text, n.action, seen.update((n.text, n.action), (v) => v + 1, ifAbsent: () => 0))].reversed.toList();
  }

  void _match() {
    final names = _names, off = <_Row>[];
    var changed = false;
    for (final (i, name) in names.indexed) {
      _last = d.notes[i].role;
      _rows.putIfAbsent(name, () {
        changed = true;
        return _Row(d.notes[i], Bub(Offset.zero, Size.zero, k: 190, d: 16, nm: rnd(-90, 240), corner: _corner, glow: .7, calm: 1));
      }).note = d.notes[i];
    }
    _rows.removeWhere((name, r) {
      if (names.contains(name)) return false;
      if (r.placed) off.add(r);
      if (r == _drag) _drag = null;
      return true;
    });
    if (!changed && off.isEmpty) return;
    if (off.isNotEmpty && lively) {
      strike();
      Haptic.beat();
      for (final (i, r) in off.indexed) {
        r.bub
          ..to(r.bub.at, r.bub.half * 1.04 + const Offset(1, 3))
          ..glow.to = 1
          ..fill.to = 1;
        _torn.add(_Torn(r.bub, i * .055));
      }
      // Whoever leaned on it swings back.
      for (final r in _rows.values) {
        final near = off.any((o) => (o.bub.y.x - r.bub.y.x).abs() < o.bub.h.x + r.bub.h.x + 12);
        if (near && r.placed) r.bub.hit(2.6, pi / 2);
      }
    }
    stir();
  }

  Rect? _find(GlobalKey key) {
    final b = key.currentContext?.findRenderObject(), all = mounted ? context.findRenderObject() : null;
    return b is RenderBox && b.hasSize && b.attached && all != null ? b.localToGlobal(Offset.zero, ancestor: all) & b.size : null;
  }

  /// Sends each bubble to where the page has put its note. Asked for while it is painted, so nobody is late. While one
  /// is still tearing, the others wait for its place.
  void _place() {
    final names = _names, high = _first ? 34.0 : 58.0, still = _torn.any((g) => g.t < _swells + .04);
    for (final (i, name) in names.indexed) {
      final r = _rows[name]!, at = _find(r.key);
      if (at == null) continue;
      // Not all of the same width, as in a real heap. They overlap a little and share a wall there.
      final half = Size(at.width / 2 - 3 - (i % 3 == 1 ? 0 : 3), at.height / 2 + 1), to = at.center;
      if (!r.placed) {
        r.placed = true;
        r.bub.put(!lively || i > 0 && !_first ? to : to - Offset(0, high + (_first ? i * 10 : 0)), lively ? Size(half.width * (_first ? .9 : .97), half.height * (i > 0 && !_first ? .3 : .7)) : half);
        if (lively && !_first) r.coming = .17;
      } else if (still) {
        continue;
      }
      r.bub.to(to + Offset(r == _drag ? _pulled : 0, 0), half);
    }
    if (names.isNotEmpty) _first = false;
  }

  (Offset, double) _shift(_Row r, Offset middle) {
    _place();
    return r.placed ? (r.bub.at - middle, clamp01(r.bub.h.x / max(1, r.bub.h.to))) : (Offset.zero, 1);
  }

  /// How much lower the last one still is than its place, for what stands under it.
  double get _late {
    final r = _rows[_names.lastOrNull], at = r == null ? null : _find(r.key);
    return at == null || !r!.placed ? 0 : max(0, r.bub.y.x - at.center.dy);
  }

  @override
  bool move(double dt) {
    var busy = flows(dt) | _rows.values.any((r) => !r.placed);
    for (final r in _rows.values) {
      if (r == _drag) r.bub.x.x = r.bub.x.to;
      busy |= r.bub.step(dt);
      if (r.coming > 0) {
        r.coming -= dt;
        busy = true;
        if (r.coming <= 0) _landed(r);
      }
    }
    for (final g in _torn) {
      g.t += dt;
      g.bub.step(dt);
      if (g.t >= g.wait + _swells && g.from == null) {
        final box = g.bub.rect;
        g.from = Offset(box.left + box.width * rnd(.25, .75), box.center.dy - box.height * .15);
        Soap.pop(stage.fx(colors, front.power), SoapInk(context.c, _last), box.shift(spot ?? Offset.zero), corner: _corner, from: g.from! + (spot ?? Offset.zero), mist: 80, beads: 7, lasts: _tears);
      }
    }
    if (!lively) _torn.clear();
    _torn.removeWhere((g) => g.t > g.wait + _swells + _tears);
    return busy | _torn.isNotEmpty;
  }

  /// It flattens on the others, and they all give way.
  void _landed(_Row r) {
    if (!lively) return;
    Haptic.tick();
    r.bub.hit(4);
    for (final o in _rows.values) {
      if (o != r) o.bub.hit(3 * exp(-(o.bub.y.x - r.bub.y.x).abs() / 110));
    }
  }

  void _slide(_Row r, double by) {
    _drag = r;
    _pulled += by;
    r.bub
      ..glow.to = 1
      ..hit((by.abs() * .12).clamp(0, 1));
    stir();
  }

  void _drop(_Row r, double speed) {
    if (_drag != r) return;
    final gone = _pulled.abs() > context.size!.width * .32 || speed.abs() > 700 && speed.sign == _pulled.sign;
    _drag = null;
    r.bub.glow.to = .4;
    if (gone) {
      r.note.close();
    } else {
      r.bub.hit(3);
    }
    _pulled = 0;
    stir();
  }

  void _paint(Canvas c, Size size) {
    _place();
    final look = SoapInk(context.c, _last), rows = [for (final n in _names) _rows[n]!], all = [for (final r in rows) if (r.coming <= 0) r.bub];
    // One that squeezes in between others comes out from behind them.
    for (final r in rows) {
      if (r.coming > 0) Soap.paint(c, Foam([r.bub], solid: 1, grain: 56, center: size.center(Offset.zero), shadow: 0), look, flow);
    }
    for (final r in rows) {
      if (_drag != r) r.bub.glow.to = .4;
    }
    for (var i = 0; i < all.length; i += Foam.most) {
      Soap.paint(c, Foam(all.sublist(i, min(all.length, i + Foam.most)), solid: 1, grain: 56, walls: true, center: size.center(Offset.zero)), look, flow);
    }
    for (final g in _torn) {
      final t = g.t - g.wait - _swells;
      Soap.paint(c, Foam([g.bub], solid: t > 0 ? .5 : .95, grain: 56, center: size.center(Offset.zero), shadow: t > 0 ? 0 : 1, tear: t <= 0 ? 0 : 2 + t / _tears * g.bub.half.width * 1.9, tearAt: g.from ?? Offset.zero), look, flow, moving: true);
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
        container: true,
        explicitChildNodes: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(child: IgnorePointer(child: filmed(_paint))),
            Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SizedBox(height: 2),
              for (final name in _names) _card(context, _rows[name]!),
              if (d.onClear != null && d.notes.isNotEmpty) _Ride((_) => (Offset(0, _late), 1), () => context.mounted ? this.context.findRenderObject() : null, frame, child: Center(child: Padding(padding: const EdgeInsets.only(top: 14), child: A4Button(d.clear ?? t('common.clear'), d.onClear, look: Look.text)))),
            ]),
          ]),
        ),
      );

  Widget _card(BuildContext context, _Row r) {
    final c = context.c, n = r.note;
    return KeyedSubtree(
      key: r.key,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => _pulled = 0,
        onHorizontalDragUpdate: (e) => _slide(r, e.delta.dx),
        onHorizontalDragEnd: (e) => _drop(r, e.velocity.pixelsPerSecond.dx),
        onHorizontalDragCancel: () => _drop(r, 0),
        child: _Ride(
          (middle) => _shift(r, middle),
          () => context.mounted ? this.context.findRenderObject() : null,
          frame,
          child: Semantics(
            liveRegion: true,
            container: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 54),
              child: Padding(
                padding: const EdgeInsets.only(left: 18, right: 6),
                child: Row(children: [
                  CustomPaint(size: const Size.square(18), painter: _Dot(SoapInk(c, n.role), n.role.main(c))),
                  const SizedBox(width: 12),
                  Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(n.text, style: T.bodyM.copyWith(color: c.text, fontWeight: FontWeight.w600)))),
                  if (n.action != null) A4Button(n.action!, n.onAction, look: Look.text),
                  Touch(
                    label: MaterialLocalizations.of(context).closeButtonTooltip,
                    radius: 22,
                    onTap: n.close,
                    child: SizedBox.square(dimension: 44, child: Center(child: A4Icon(A4Icons.x, size: 18, color: c.text2))),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small bubble in the colour of what the note is about.
class _Dot extends CustomPainter {
  _Dot(this.ink, this.color);
  final SoapInk ink;
  final Color color;
  @override
  void paint(Canvas c, Size size) {
    final mid = size.center(Offset.zero);
    c
      ..drawCircle(mid, 7, flat(color))
      ..drawCircle(mid, 7, pen(ink.dark ? ink.tint : ink.line, 1.2))
      ..drawArc(Rect.fromCircle(center: mid, radius: 4.4), -2.8, 1.1, false, pen(const Color(0xFFFFFFFF), 1.7));
  }

  @override
  bool shouldRepaint(_Dot old) => old.color != color;
}

/// Paints its child where its bubble is. That is asked for after the layout, so a note never jumps when others go.
class _Ride extends SingleChildRenderObjectWidget {
  const _Ride(this.shift, this.root, this.moves, {super.child});
  final (Offset, double) Function(Offset middle) shift;
  final RenderObject? Function() root;
  final Listenable moves;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderRide(shift, root, moves);
  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderRide)
    ..shift = shift
    ..root = root;
}

class _RenderRide extends RenderProxyBox {
  _RenderRide(this.shift, this.root, this.moves);
  (Offset, double) Function(Offset middle) shift;
  RenderObject? Function() root;
  final Listenable moves;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    moves.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    moves.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final (by, scale) = shift(localToGlobal(size.center(Offset.zero), ancestor: root()));
    if (scale > .985) return super.paint(context, offset + by);
    if (scale < .5) return;
    final mid = size.center(Offset.zero);
    context.pushTransform(needsCompositing, offset + by, Matrix4.translationValues(mid.dx, mid.dy, 0)..scaleByDouble(scale, scale, 1, 1)..translateByDouble(-mid.dx, -mid.dy, 0, 1), super.paint);
  }
}
