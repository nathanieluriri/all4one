import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';

final soapTags = Control(
  Style.soap,
  'tags',
  skins: [Skin<TagsData>(SoapTags.new)],
  film: Film(
    (toy) => TagsData([Option(t('motion.film.toRead'), count: 12), Option(t('motion.film.crime')), Option(t('motion.film.bedtime')), Option(t('motion.film.school')), Option(t('motion.film.lagos'), count: 3)], {for (var i = 0; i < 5; i++) if (toy.count & 1 << i != 0) i}, (i) => toy.count ^= 1 << i, role: toy.role),
    start: (toy) => toy.count = 1,
    pose: (toy) => toy.count = 5,
    acts: [...tap(.05, x: .62, y: .17, hold: .1), ...tap(.9, x: .3, y: .5, hold: .1), ...tap(1.7, x: .2, y: .17, hold: .1)],
    shots: const [0, .12, .18, .24, .32, .5, .8, 1.02, 1.08, 1.3, 1.82, 1.88, 1.96, 2.5],
    size: const Size(300, 220),
    width: 260,
  ),
);

/// Names in bubbles, of which any number may be picked. A picked one fills with colour and shimmers, and two picked
/// ones side by side melt together until one of them is let go again.
class SoapTags extends StatefulWidget {
  const SoapTags(this.data, {super.key});
  final TagsData data;
  @override
  State<SoapTags> createState() => _SoapTagsState();
}

class _Tag {
  _Tag(int i, bool on) : bub = Bub(Offset.zero, Size.zero, k: 300, d: 16, nm: (i * 71 % 330) - 90.0, glow: on ? 1 : .12, fill: on ? 1 : 0), mark = Spring(on ? 1 : 0, 420, 20);
  final key = GlobalKey();
  final Bub bub;
  final Spring mark;
  bool down = false, bound = false;
}

/// The film of up to eight neighbours. Only the one that is touched is awake.
class _Group extends ChangeNotifier {
  _Group(this.flow);
  double flow, left = 0;
  void next() => notifyListeners();
}

class _SoapTagsState extends State<SoapTags> with FxControl, Soapy {
  final _tags = <_Tag>[], _groups = <_Group>[];

  TagsData get d => widget.data;
  @override
  FxRole get role => d.role;

  @override
  void initState() {
    super.initState();
    _match();
  }

  @override
  void dispose() {
    for (final g in _groups) {
      g.dispose();
    }
    super.dispose();
  }

  void _match() {
    while (_tags.length < d.options.length) {
      _tags.add(_Tag(_tags.length, d.picked.contains(_tags.length)));
    }
    _tags.length = d.options.length;
    while (_groups.length * Foam.most < _tags.length) {
      _groups.add(_Group(flow + _groups.length * 7));
    }
  }

  @override
  void didUpdateWidget(SoapTags old) {
    super.didUpdateWidget(old);
    _match();
    for (final (i, t) in _tags.indexed) {
      final on = d.picked.contains(i);
      if (on == (t.mark.to == 1)) continue;
      t.mark.to = on ? 1 : 0;
      t.bub
        ..fill.to = on ? 1 : 0
        ..glow.to = on ? 1 : .12;
      if (lively && on) t.bub.glow.v = 24;
      _wakeUp(i);
    }
  }

  void _wakeUp(int i) {
    _groups[i ~/ Foam.most].left = 2;
    stir();
  }

  Rect? _find(int i) {
    final b = _tags[i].key.currentContext?.findRenderObject(), all = mounted ? context.findRenderObject() : null;
    return b is RenderBox && b.hasSize && b.attached && all != null ? b.localToGlobal(Offset.zero, ancestor: all) & b.size : null;
  }

  /// Two picked ones side by side in one line hold together.
  bool _bond(int i) {
    if (i % Foam.most == 0 || !d.picked.contains(i) || !d.picked.contains(i - 1)) return false;
    final a = _find(i - 1), b = _find(i);
    return a != null && b != null && (a.center.dy - b.center.dy).abs() < 4;
  }

  @override
  bool move(double dt) {
    flows(dt);
    var busy = false;
    for (final (k, g) in _groups.indexed) {
      if (g.left <= 0) continue;
      g.left = lively ? max(0, g.left - dt) : 0;
      g.flow += dt * clamp01(g.left / 1.3) * 1.3;
      var moves = g.left > 0;
      for (var i = k * Foam.most; i < min(_tags.length, (k + 1) * Foam.most); i++) {
        final t = _tags[i], bond = _bond(i), to = bond ? 26.0 : 0.0;
        moves |= t.bub.step(dt);
        t.mark.step(dt);
        moves |= !t.mark.rests;
        t.bub.reach = lively ? to + (t.bub.reach - to) * exp(-dt * 13) : to;
        if ((t.bub.reach - to).abs() < .2) t.bub.reach = to;
        moves |= t.bub.reach != to;
        // The gap is six wide and the neck holds while it reaches twice as far.
        final bound = t.bub.reach > 13;
        if (t.bound != bound) {
          t.bound = bound;
          _join(i, bound);
        }
      }
      if (moves) {
        busy = true;
        g.left = max(g.left, .001);
      }
      g.next();
    }
    return busy;
  }

  void _join(int i, bool on) {
    final a = _tags[i - 1].bub, b = _tags[i].bub;
    if (!lively) return;
    a.hit(on ? 3 : -2.4);
    b.hit(on ? 3 : -2.4);
    if (!on) Soap.pinch(front, ink, Offset((a.rect.right + b.rect.left) / 2, a.at.dy), const Offset(1, 0));
  }

  void _press(int i, bool on) {
    _tags[i].down = on;
    if (on && lively) _tags[i].bub.hit(1.4);
    _wakeUp(i);
  }

  void _pick(int i) {
    final t = _tags[i], on = d.picked.contains(i);
    t.down = false;
    Haptic.tick();
    _wakeUp(i);
    if (strike() == 0) return;
    t.bub
      ..puff(34)
      ..hit(3.4, rnd(-.3, .3));
    // It fizzes a little, out of its upper edge.
    if (!on) return;
    final r = t.bub.rect;
    Soap.pop(front, ink, Rect.fromLTRB(r.left + r.height / 2, r.top - 1, r.right - r.height / 2, r.top + 3), corner: 1, mist: 5, beads: 4, lasts: .1, force: .5, clear: r);
  }

  void _paint(Canvas c, int k) {
    final g = _groups[k], from = k * Foam.most, bubs = <Bub>[];
    for (var i = from; i < min(_tags.length, from + Foam.most); i++) {
      final t = _tags[i], at = _find(i);
      if (at == null) continue;
      final half = Size(at.width / 2 - 1, at.height / 2 - 1), by = t.down ? 2.0 : 0.0, to = Size(half.width - by, half.height - by);
      if (t.bub.r < 1 || (t.bub.at - at.center).distance > .5 || (t.bub.w.x - half.width).abs() > 30) t.bub.put(at.center, half);
      t.bub
        ..calm = d.picked.contains(i) ? .9 : .97
        ..to(at.center, to);
      if (_bond(i) && g.left <= 0) {
        t.bub.reach = 26;
        t.bound = true;
      }
      bubs.add(t.bub);
    }
    if (bubs.isNotEmpty) Soap.paint(c, Foam(bubs, solid: .92, grain: 38, center: Offset(40.0 * k, 0), shadow: .6), ink, g.flow);
  }

  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        for (var k = 0; k * Foam.most < _tags.length; k++) Positioned.fill(child: IgnorePointer(child: filmed((c, _) => _paint(c, k), on: _groups[k]))),
        Wrap(spacing: 6, children: [for (final (i, o) in d.options.indexed) _name(context, i, o)]),
      ]);

  Widget _name(BuildContext context, int i, Option o) {
    final c = context.c, on = d.picked.contains(i), t = _tags[i], color = on ? role.onBox(c) : c.text;
    return Touch(
      label: o.count == null ? o.label : '${o.label}, ${o.count}',
      selected: on,
      radius: 22,
      onTap: () => d.onTap(i),
      onDown: (_) => _press(i, true),
      onCancel: () => _press(i, false),
      onUp: (_) => _pick(i),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Container(
          key: t.key,
          constraints: const BoxConstraints(minHeight: 40, minWidth: 56),
          padding: const EdgeInsets.fromLTRB(11, 4, 16, 4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            RepaintBoundary(child: CustomPaint(size: const Size.square(18), painter: _Mark(t.mark, _groups[i ~/ Foam.most], role.main(c), role.onMain(c), c.text3))),
            const SizedBox(width: 8),
            Flexible(child: Text(o.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.labelL.copyWith(color: color, fontWeight: FontWeight.w600))),
            if (o.count != null) ...[const SizedBox(width: 7), Text('${o.count}', style: T.labelM.copyWith(color: on ? color : c.text2))],
          ]),
        ),
      ),
    );
  }
}

/// A small empty bubble, or a full one with a tick: colour alone would not be enough.
class _Mark extends CustomPainter {
  _Mark(this.s, _Group on, this.full, this.tick, this.empty) : super(repaint: on);
  final Spring s;
  final Color full, tick, empty;

  @override
  void paint(Canvas c, Size size) {
    final mid = size.center(Offset.zero), k = max(0.0, s.x);
    c.drawCircle(mid, 5.4, pen(empty, 1.5));
    if (k < .03) return;
    c.drawCircle(mid, 8.6 * k, flat(full));
    if (k < .4) return;
    c
      ..translate(mid.dx, mid.dy)
      ..scale(k)
      ..drawPath(
          Path()
            ..moveTo(-3.7, .3)
            ..lineTo(-1.1, 2.9)
            ..lineTo(3.8, -2.6),
          pen(tick, 1.9));
  }

  @override
  bool shouldRepaint(_Mark old) => old.full != full || old.empty != empty;
}
