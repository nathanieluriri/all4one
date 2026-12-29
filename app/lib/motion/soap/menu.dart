import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import '../manga/beside.dart' show Beside;
import '../routes.dart';
import 'paint.dart';

final Control soapMenu = Control(
  Style.soap,
  'menu',
  leave: .36,
  skins: [Skin<MenuData>(SoapMenu.new)],
  film: Film(
    (_) => 0,
    acts: [...tap(.05, x: .2, y: .45, hold: .04), (.9, (f) => f.down(.6, .3)), ...tap(1.5, x: .6, y: .62, hold: .12)],
    shots: const [0, .1, .13, .16, .2, .26, .4, .85, .98, 1.4, 1.62, 1.7, 1.76, 1.9],
    size: const Size(320, 380),
    show: (context, toy) => _Page(toy.role),
  ),
);

/// Bubbles that split off where the finger is, one for each entry, and line up beside it. The one under the finger, the
/// mouse or the keyboard is larger; going on to the next, its soap flows across. The chosen one drinks the others and
/// pops. A long list, or a card, gets one large bubble.
class SoapMenu extends StatefulWidget {
  const SoapMenu(this.data, {super.key});
  final MenuData data;
  @override
  State<SoapMenu> createState() => _SoapMenuState();
}

class _SoapMenuState extends State<SoapMenu> with FxControl, Soapy {
  static const _gap = 6.0, _splits = .2, _tears = .13;
  final _card = GlobalKey();
  final _bubs = <Bub>[], _pulse = Spring(0, 130, 19), _lit = Spring(0, 260, 24);
  var _spots = <Rect>[];
  Offset _origin = Offset.zero;
  bool _one = false, _begun = false, _shut = false, _split = false;
  int _over = -1, _picked = -1;
  double _t = 0, _tear = -1;
  Offset _from = Offset.zero;
  (Size, double)? _for;

  MenuData get d => widget.data;
  @override
  FxRole get role => d.role;

  @override
  void initState() {
    super.initState();
    d.leaving.addListener(_leave);
    stir();
  }

  @override
  void dispose() {
    d.leaving.removeListener(_leave);
    super.dispose();
  }

  static TextStyle get _style => T.bodyM.copyWith(fontWeight: FontWeight.w600);

  /// Finds a place for all entries: beside the finger where there is room for them, else above or below it.
  void _plan(BuildContext context, Size size) {
    final media = MediaQuery.of(context), pad = media.padding + media.viewInsets, scale = MediaQuery.textScalerOf(context);
    final area = Rect.fromLTRB(pad.left + 10, pad.top + 10, max(pad.left + 60, size.width - pad.right - 10), max(pad.top + 60, size.height - pad.bottom - 10));
    if (_for == (size, scale.scale(100)) && _spots.length == d.items.length) return;
    _for = (size, scale.scale(100));
    _one = d.child != null || d.items.length > Foam.most;
    if (_one) return;
    final sizes = [
      for (final m in d.items)
        () {
          final p = TextPainter(textDirection: TextDirection.ltr, textScaler: scale, text: TextSpan(text: m.label, style: _style))..layout(maxWidth: min(300, area.width) - 68), s = Size(p.width.ceilToDouble() + 68, max(48, p.height + 20));
          p.dispose();
          return s;
        }(),
    ];
    final high = sizes.fold(-_gap, (h, s) => h + s.height + _gap), wide = sizes.fold(0.0, (w, s) => max(w, s.width));
    if (_one = high > area.height) return;
    final from = d.from, finger = from.isEmpty, near = finger ? 22.0 : 10.0;
    final right = area.right - from.right - near, left = from.left - near - area.left, above = from.top - near - area.top, below = area.bottom - from.bottom - near;
    // On a side they stand in a slight bow round the finger.
    final side = finger && max(right, left) >= wide ? (right >= left ? 1 : -1) : 0;
    double top;
    if (side != 0) {
      top = from.center.dy - high / 2;
    } else if (below >= high && (!finger || above < high)) {
      top = from.bottom + near;
    } else if (above >= high) {
      top = from.top - near - high;
    } else {
      top = below > above ? area.bottom - high : area.top;
    }
    top = top.clamp(area.top, max(area.top, area.bottom - high));
    final ends = side != 0 ? side < 0 : from.center.dx > size.width / 2;
    final edge = side > 0 ? from.right + near : (side < 0 ? from.left - near : (ends ? max(from.right, from.center.dx + 24) : min(from.left, from.center.dx - 24)));
    _spots = [];
    for (final s in sizes) {
      final bow = side == 0 ? 0.0 : 12 * (1 - pow(clamp01((top + s.height / 2 - from.center.dy).abs() / 150), 2)) * side, x = ends ? edge + bow - s.width : edge + bow;
      _spots.add(Offset(x.clamp(area.left, max(area.left, area.right - s.width)), top) & s);
      top += s.height + _gap;
    }
    final all = _spots.reduce((a, b) => a.expandToInclude(b)), c = from.center;
    _origin = finger ? c : Offset(c.dx.clamp(all.left + 24, max(all.left + 24, all.right - 24)), c.dy);
    if (_begun) {
      for (final (i, r) in _spots.indexed) {
        _bubs[i].put(r.center, r.size / 2);
      }
    }
  }

  Rect? get _rect {
    final b = _card.currentContext?.findRenderObject(), all = context.findRenderObject();
    return b is RenderBox && b.hasSize && all != null ? b.localToGlobal(Offset.zero, ancestor: all) & b.size : null;
  }

  void _begin() {
    _begun = true;
    if (_one) {
      final r = _rect!;
      _spots = [r];
      _origin = Offset(d.from.center.dx.clamp(r.left + 20, r.right - 20), d.from.center.dy.clamp(r.top + 20, r.bottom - 20));
    }
    final seed = Size.square(d.from.isEmpty ? 13 : min(22, d.from.shortestSide / 2));
    for (final (i, r) in _spots.indexed) {
      _bubs.add(Bub(_origin, seed, k: 560, d: 31, glow: .9, nm: (i * 83 % 330) - 90.0, reach: _one ? 0 : 34, calm: _one ? 1 : (d.items[i].danger ? .97 : .9), corner: _one ? 26 : 24)..to(r.center, r.size / 2));
    }
    if (strike() == 0) {
      for (final b in _bubs) {
        b.reach = 0;
      }
    } else {
      Haptic.beat();
      shout(d.from.center);
    }
  }

  @override
  bool move(double dt) {
    if (!_begun) {
      if (_one ? _rect == null : _spots.isEmpty) return true;
      _begin();
    }
    _t += dt;
    if (!_split && (_t >= _splits || !lively) && !_shut) _part();
    if (_shut) _go(dt);
    var busy = flows(dt) | !_split;
    _pulse.step(dt);
    _lit.step(dt);
    if (!_shut && !_one) _pour();
    for (final b in _bubs) {
      busy |= b.step(dt);
    }
    return busy | !_pulse.rests | !_lit.rests | (_shut && _t < .5);
  }

  /// The necks between them tear.
  void _part() {
    _split = true;
    for (final (i, b) in _bubs.indexed) {
      b
        ..reach = 0
        ..glow.to = .25;
      if (!lively) continue;
      b.hit(_one ? 5 : 2.6, i.isEven ? pi / 2 : 0);
      if (i > 0 && i.isOdd) Soap.pinch(front, ink, Offset(lerp(_spots[i].left, _spots[i].right, rnd(.2, .8)), _spots[i].top - _gap / 2), const Offset(0, 1));
    }
  }

  /// What the lit one has more than the others. On its way from one to the next both share it, joined by a neck.
  void _pour() {
    for (final (i, b) in _bubs.indexed) {
      final q = clamp01(1 - (i - _pulse.x).abs() / 1.04), w = q * q * (3 - 2 * q) * _lit.x, r = _spots[i];
      b
        ..w.to = r.width / 2 + w * 5
        ..h.to = r.height / 2 + w * 2.4
        ..glow.to = _split ? .25 + w * .75 : .9
        ..fill.to = w;
      if (_split) b.reach = 26 * (1 - clamp01((_pulse.x - i + .5).abs() / .5)) * _lit.x;
    }
  }

  void _light(int i, bool on) {
    if (_shut || on && i == _over) return;
    if (on) {
      if (_lit.x < .1) _pulse.x = i.toDouble();
      _over = i;
      _pulse.to = i.toDouble();
      _lit.to = 1;
      if (lively && i < _bubs.length) _bubs[i].hit(1.4);
    } else if (_over == i) {
      _over = -1;
      _lit.to = 0;
    }
    if (_one) setState(() {});
    stir();
  }

  void _pick(int i) {
    if (_shut) return;
    setState(() => _picked = i);
    d.onPick(d.items[i]);
  }

  void _leave() {
    if (!d.leaving.value || _shut) return;
    _shut = true;
    _t = 0;
    stir();
    if (!lively || _bubs.isEmpty) return;
    strike();
    Haptic.tick();
    final last = _picked >= 0 && !_one ? _bubs[_picked] : null, to = last?.at ?? _origin;
    for (final b in _bubs) {
      if (b == last) continue;
      b
        ..reach = _one ? 0 : 30
        ..to(to, Size.zero);
    }
    if (last == null) return;
    last
      ..fill.to = 1
      ..glow.to = 1
      ..to(last.at, last.half * 1.1 + const Offset(3, 3));
  }

  void _go(double dt) {
    if (_picked < 0 || _one || !lively) return;
    if (_t < .1) return;
    if (_tear < 0) {
      final b = _bubs[_picked];
      _tear = 0;
      _from = b.at + Offset(b.half.width * rnd(-.5, .5), -b.half.height * .2);
      strike();
      Haptic.beat();
      // The menu is taken away while they still fly.
      Soap.pop(stage.fx(colors, front.power), ink, b.rect.shift(spot ?? Offset.zero), corner: 24, from: _from + (spot ?? Offset.zero), mist: 90, beads: 11, lasts: _tears);
    }
    _tear += dt;
  }

  void _paint(Canvas c, Size size) {
    if (_bubs.isEmpty) return;
    if (_one) return Soap.paint(c, Foam(_bubs, solid: 1, grain: 70, lean: .3), ink, flow);
    final torn = _tear >= 0;
    if (!torn) return Soap.paint(c, Foam(_bubs, solid: 1, grain: 48, center: _origin), ink, flow, moving: !_split);
    if (_tear > _tears) return;
    final b = _bubs[_picked];
    Soap.paint(c, Foam([b], solid: .5, grain: 48, center: _origin, shadow: 0, tear: 2 + _tear / _tears * b.half.width * 1.9, tearAt: _from), ink, flow, moving: true);
  }

  Color _ink(A4Colors c, MenuItem m) => m.danger ? (c.dark ? FxRole.danger.colors(c).accent : FxRole.danger.colors(c).line) : c.text;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, room) {
        _plan(context, room.biggest);
        return Semantics(
          container: true,
          explicitChildNodes: true,
          child: Stack(children: [
            Positioned.fill(child: IgnorePointer(child: filmed(_paint))),
            if (_one)
              Positioned.fill(child: _whole(context))
            else
              for (final (i, m) in d.items.indexed) Positioned.fromRect(rect: _spots[i], child: _entry(context, i, m)),
          ]),
        );
      });

  Widget _heard(int i, Widget child, {double radius = 24}) => MouseRegion(
        onEnter: (_) => _light(i, true),
        onExit: (_) => _light(i, false),
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onFocusChange: (on) => on && FocusManager.instance.highlightMode != FocusHighlightMode.traditional ? null : _light(i, on),
          child: Touch(label: d.items[i].label, radius: radius, onTap: _picked >= 0 || _shut ? null : () => _pick(i), onDown: (_) => _light(i, true), onCancel: () => _light(i, false), child: child),
        ),
      );

  Widget _entry(BuildContext context, int i, MenuItem m) {
    final c = context.c, color = _ink(c, m), size = _spots[i].size;
    return _heard(
      i,
      ListenableBuilder(
        listenable: frame,
        builder: (context, child) {
          final b = i < _bubs.length ? _bubs[i] : null, by = b == null || _tear >= 0 ? 0.0 : clamp01((min(b.w.x / size.width, b.h.x / size.height) * 2 - .3) / .7), at = b == null ? Offset.zero : b.at - _spots[i].center;
          return Visibility.maintain(visible: by > .3, child: Transform(transform: Matrix4.translationValues(at.dx, at.dy, 0)..scaleByDouble(by, by, 1, 1), alignment: Alignment.center, transformHitTests: false, child: child));
        },
        child: Padding(
          padding: const EdgeInsets.only(left: 18, right: 18),
          child: Row(children: [A4Icon(m.icon, size: 20, color: m.danger ? color : c.icon), const SizedBox(width: 12), Expanded(child: Text(m.label, style: _style.copyWith(color: color)))]),
        ),
      ),
    );
  }

  /// One large bubble with everything in it.
  Widget _whole(BuildContext context) {
    final c = context.c, media = MediaQuery.of(context), child = d.child;
    return CustomSingleChildLayout(
      delegate: Beside(d.from, media.padding + media.viewInsets, gap: 12, least: child == null ? 180 : 220, most: child == null ? 300 : 340),
      child: ClipRRect(
        key: _card,
        clipper: _Grown(this),
        child: SingleChildScrollView(
          padding: child == null ? const EdgeInsets.all(8) : const EdgeInsets.all(18),
          child: child ??
              IntrinsicWidth(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (final (i, m) in d.items.indexed)
                    _heard(
                      i,
                      radius: 18,
                      Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
                        decoration: BoxDecoration(color: i == _over || i == _picked ? role.box(c) : null, borderRadius: BorderRadius.circular(18)),
                        child: Row(children: [A4Icon(m.icon, size: 20, color: m.danger ? _ink(c, m) : c.icon), const SizedBox(width: 12), Expanded(child: Text(m.label, style: _style.copyWith(color: _ink(c, m))))]),
                      ),
                    ),
                ]),
              ),
        ),
      ),
    );
  }
}

/// What is in the large bubble is seen as far as the bubble goes.
class _Grown extends CustomClipper<RRect> {
  _Grown(this.s) : super(reclip: s.frame);
  final _SoapMenuState s;
  @override
  RRect getClip(Size size) {
    if (s._bubs.isEmpty || s._spots.isEmpty) return RRect.zero;
    final b = s._bubs.first;
    return RRect.fromRectAndRadius(b.rect.shift(-s._spots.first.topLeft).deflate(1.5), Radius.circular(min(24, b.r)));
  }

  @override
  bool shouldReclip(_Grown old) => old.s != s;
}

/// A page of a book to touch, for the film and the gallery.
class _Page extends StatelessWidget {
  const _Page(this.role);
  final FxRole role;

  @override
  Widget build(BuildContext context) {
    void open(Offset at) {
      final box = context.findRenderObject()! as RenderBox, over = Navigator.of(context, rootNavigator: true).overlay!.context.findRenderObject()!;
      Navigator.of(context, rootNavigator: true).push(SkinMenuRoute(context: context, skin: soapMenu, from: box.localToGlobal(at, ancestor: over) & Size.zero, role: role, items: [
        MenuItem(t('motion.film.contents'), A4Icons.list, () {}),
        MenuItem(t('motion.film.find'), A4Icons.search, () {}),
        MenuItem(t('settings.appearance.title'), A4Icons.sun, () {}),
        MenuItem(t('narration.fromHere'), A4Icons.headphones, () {}),
        MenuItem(t('motion.film.bookmark'), A4Icons.bookmark, () {}),
      ]));
    }

    return Semantics(
      button: true,
      label: t('motion.place.readerMenu'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (e) => open(e.localPosition),
        child: ExcludeSemantics(
          child: SizedBox(
            width: 296,
            height: 300,
            child: Text(
              'Alice was beginning to get very tired of sitting by her sister on the bank, and of having nothing to do: once or twice she had peeped into the book her sister was reading, but it had no pictures or conversations in it, and what is the use of a book, thought Alice, without pictures or conversations?',
              overflow: TextOverflow.fade,
              style: T.readerBody.copyWith(color: context.c.text),
            ),
          ),
        ),
      ),
    );
  }
}
