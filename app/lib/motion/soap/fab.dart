import 'dart:math';

import 'package:material_ui/material_ui.dart' show MaterialLocalizations;

import '../../data/lang.dart';
import '../kit.dart';
import '../routes.dart';
import 'menu.dart';
import 'paint.dart';

final Control soapFab = Control(
  Style.soap,
  'fab',
  skins: [Skin<AddData>(SoapFab.new)],
  film: Film(
    (_) => 0,
    acts: [...tap(.05, x: .86, y: .9, hold: .06), ...tap(1.7, x: .8, y: .56, hold: .08)],
    shots: const [0, .1, .16, .2, .26, .32, .4, .5, .7, 1.5, 1.84, 1.9, 1.96, 2.04, 2.2, 3],
    size: const Size(300, 380),
    show: (context, toy) => Align(
      alignment: const Alignment(.96, .92),
      child: SoapFab(AddData(t('motion.film.add'), [
        for (final (say, icon) in const [('files', A4Icons.fileText), ('folder', A4Icons.folderPlus), ('newTab', A4Icons.libraryBig), ('alice', A4Icons.sparkles)]) MenuItem(t('motion.film.$say'), icon, () => toy.count++),
      ])),
    ),
  ),
);

/// One plump bubble. Tapped, it buds: each action stretches a neck, pinches off and unrolls its name, while the first
/// one gets smaller, because their soap was its own. The one that is picked pops, the others run back into it.
class SoapFab extends StatefulWidget {
  const SoapFab(this.data, {super.key});
  final AddData data;
  static const _size = 64.0, _large = 29.0, _small = 23.0, _bud = 25.0;
  @override
  State<SoapFab> createState() => _SoapFabState();
}

class _SoapFabState extends State<SoapFab> with FxControl, Soapy {
  final _hub = Bub(const Offset(SoapFab._size / 2, SoapFab._size / 2), const Size.square(SoapFab._large), glow: .8, fill: 1);
  bool _away = false;

  @override
  FxRole get role => FxRole.read;

  @override
  bool move(double dt) => _hub.step(dt) | flows(dt);

  void _press(bool on) {
    _hub.to(_hub.at, Size.square(on ? SoapFab._large - 3 : SoapFab._large));
    if (on) _hub.hit(2);
    stir();
  }

  Future<void> _open() async {
    final d = widget.data, box = context.findRenderObject()! as RenderBox, to = Navigator.of(context, rootNavigator: true), from = box.localToGlobal(Offset.zero, ancestor: to.overlay!.context.findRenderObject()) & box.size;
    if (d.items.length >= Foam.most) return (await to.push(SkinMenuRoute(context: context, skin: soapMenu, from: from, items: d.items)))?.onTap();
    final route = _Fan(context, d, from, flow);
    route.completed.then((_) {
      if (!mounted) return;
      flow = route.flow;
      _hub.put(_hub.at, const Size.square(SoapFab._large));
      setState(() => _away = false);
    });
    setState(() => _away = true);
    (await to.push(route))?.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.data.items.isNotEmpty;
    return Touch(
      label: widget.data.label,
      radius: 32,
      onTap: on ? _open : null,
      onDown: (_) => _press(true),
      onCancel: () => _press(false),
      onUp: (_) => _press(false),
      child: Visibility.maintain(
        visible: !_away,
        child: SizedBox.square(
          dimension: SoapFab._size,
          child: filmed((c, s) => Soap.paint(c, Foam([_hub], solid: 1, grain: 40, center: _hub.at, lean: .4), on ? ink : SoapInk.off(context.c, role), flow), child: Center(child: A4Icon(A4Icons.plus, size: 28, color: on ? role.onBox(context.c) : context.c.text3))),
        ),
      ),
    );
  }
}

class _Fan extends PopupRoute<MenuItem> {
  _Fan(BuildContext context, this.data, this.from, this.flow)
      : colors = context.c,
        barrierLabel = MaterialLocalizations.of(context).menuDismissLabel,
        reverseTransitionDuration = Duration(milliseconds: Motion.read(context).reduced ? 0 : 520);
  final A4Colors colors;
  final AddData data;
  final Rect from;
  double flow;

  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  final String barrierLabel;
  @override
  Duration get transitionDuration => const Duration(milliseconds: 1);
  @override
  final Duration reverseTransitionDuration;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) =>
      A4Theme(colors: colors, child: DefaultTextStyle(style: T.bodyM.copyWith(color: colors.text), child: _Buds(this, animation)));
}

class _Buds extends StatefulWidget {
  const _Buds(this.route, this.animation);
  final _Fan route;
  final Animation<double> animation;
  @override
  State<_Buds> createState() => _BudsState();
}

class _BudsState extends State<_Buds> with FxControl, Soapy {
  static const _gap = 7.0, _tears = .13;
  late final _hub = Bub(from.center, const Size.square(SoapFab._large - 3), k: 240, d: 15, glow: 1, fill: 1);
  late final _buds = [for (var i = 0; i < items.length; i++) Bub(from.center, const Size.square(12), k: 400, d: 27, glow: .6, nm: (i * 97 % 340) - 60.0, reach: 44)];
  final _turn = Spring(0, 260, 17), _veil = Spring(0, 130, 23);
  late final _free = List.filled(items.length, false);
  var _spots = <Rect>[];
  Size? _room;
  bool _shut = false, _fused = false, _ends = false;
  int _picked = -1, _over = -1;
  double _t = 0, _tear = -1;
  Offset _from = Offset.zero;

  Rect get from => widget.route.from;
  List<MenuItem> get items => widget.route.data.items;
  int get n => items.length;
  @override
  FxRole get role => FxRole.read;

  @override
  void initState() {
    super.initState();
    flow = widget.route.flow;
    widget.animation.addStatusListener(_status);
    stir();
  }

  @override
  void dispose() {
    widget.animation.removeStatusListener(_status);
    super.dispose();
  }

  void _status(AnimationStatus s) {
    if (s == AnimationStatus.reverse || s == AnimationStatus.dismissed) _leave();
  }

  static TextStyle get _style => T.titleM;

  void _plan(BuildContext context, Size size) {
    if (_room == size) return;
    if (_room != null) {
      // The button is elsewhere now.
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted && !_shut ? Navigator.pop(context) : null);
      return;
    }
    _room = size;
    final media = MediaQuery.of(context), pad = media.padding, scale = MediaQuery.textScalerOf(context), hub = from.center, left = pad.left + 10, right = size.width - pad.right - 10;
    _ends = hub.dx > size.width / 2;
    final wide = _ends ? min(right, hub.dx + SoapFab._bud) - left : right - max(left, hub.dx - SoapFab._bud);
    final sizes = [
      for (final m in items)
        () {
          final p = TextPainter(textDirection: TextDirection.ltr, textScaler: scale, text: TextSpan(text: m.label, style: _style))..layout(maxWidth: max(60, wide - 78 - 14)), s = Size(p.width.ceilToDouble() + 78, max(SoapFab._bud * 2, p.height + 16));
          p.dispose();
          return s;
        }(),
    ];
    final high = sizes.fold(0.0, (h, s) => h + s.height + _gap) + SoapFab._small + 6, up = hub.dy - pad.top - 10, low = size.height - pad.bottom - 10 - hub.dy, rise = up >= high || up >= low;
    // The first one is the nearest to the thumb. Where all of them don't fit, they begin further off.
    var y = hub.dy + (rise ? max(-(SoapFab._small + 6 + _gap), high - up - SoapFab._small - 6) : min(SoapFab._small + 6 + _gap, low - high + SoapFab._small + 6)) * 1.0;
    _spots = [
      for (final (i, s) in sizes.indexed)
        () {
          final bow = n < 2 ? 0.0 : 14 * sin(pi * i / (n - 1)), top = rise ? y - s.height : y, x = _ends ? min(right, hub.dx + SoapFab._bud) - bow - s.width : max(left, hub.dx - SoapFab._bud) + bow;
          y += (s.height + _gap) * (rise ? -1 : 1);
          return Offset(x, top) & s;
        }(),
    ];
  }

  /// The round end of a bud, where its picture is.
  Offset _end(int i) => _ends ? Offset(_spots[i].right - SoapFab._bud, _spots[i].center.dy) : Offset(_spots[i].left + SoapFab._bud, _spots[i].center.dy);

  void _light(int i, bool on) {
    if (_shut || on == (_over == i)) return;
    if (!on && _over != i) return;
    _over = on ? i : -1;
    if (lively && on && i < n) _buds[i].hit(1.6);
    stir();
  }

  @override
  bool move(double dt) {
    if (_spots.isEmpty) return true;
    if (_t == 0 && !_shut) {
      strike();
      Haptic.beat();
      _turn.to = 1;
      _veil.to = 1;
      _hub
        ..to(from.center, const Size.square(SoapFab._small))
        ..puff(90)
        ..hit(2.6);
      shout(from.center);
    }
    _t += dt;
    var busy = flows(dt);
    for (final (i, b) in _buds.indexed) {
      if (!_shut) _grow(i, b);
      if (_tear < 0 || i != _picked) busy |= b.step(dt);
    }
    if (_shut) _close(dt);
    for (final s in [_turn, _veil]) {
      s.step(dt);
      busy |= !s.rests;
    }
    widget.route.flow = flow;
    return busy | _hub.step(dt) | (lively && _t < (_shut ? .6 : .4));
  }

  /// They come out as one stalk, the far ones first, and it falls apart from its tip.
  void _grow(int i, Bub b) {
    final last = n - 1 - i, spot = _spots[i], parts = i == 0 ? .19 : .15 + .028 * last;
    if (lively && _t < .012 * last) return;
    if (lively && _t < parts + .05) {
      b
        ..reach = (i == 0 ? 66 : 44) * (_t < parts ? 1 : 1 - (_t - parts) / .05)
        ..to(_end(i), const Size.square(SoapFab._bud));
      return;
    }
    if (!_free[i]) {
      _free[i] = true;
      b.reach = 0;
      if (lively) {
        b.hit(4, pi / 2);
        Haptic.tick();
        if (i == 0) _hub.hit(3, pi / 2);
        Soap.pinch(front, ink, Offset.lerp(b.at, i == 0 ? _hub.at : _buds[i - 1].at, .5)!, b.at - _hub.at);
      }
    }
    final on = _over == i;
    b
      ..to(spot.center, Size(spot.width / 2 + (on ? 3 : 0), spot.height / 2 + (on ? 2 : 0)))
      ..glow.to = on ? 1 : .35
      ..fill.to = on ? 1 : 0;
  }

  void _leave() {
    if (_shut) return;
    _shut = true;
    _t = 0;
    _turn.to = 0;
    _veil.to = 0;
    Haptic.tick();
    stir();
    if (_picked < 0) return _back();
    _buds[_picked]
      ..to(_buds[_picked].at, _buds[_picked].half * 1.08 + const Offset(3, 3))
      ..glow.to = 1
      ..fill.to = 1
      ..hit(3);
  }

  void _back() {
    for (final (i, b) in _buds.indexed) {
      if (i == _picked) continue;
      b
        ..reach = 40
        ..to(from.center, const Size.square(6));
    }
  }

  void _close(double dt) {
    if (_picked >= 0 && lively) {
      final b = _buds[_picked];
      if (_t >= .07 && _tear < 0) {
        _tear = 0;
        strike();
        Haptic.beat();
        _from = b.at + Offset(b.half.width * rnd(-.5, .5), -b.half.height * .2);
        Soap.pop(stage.fx(colors, front.power), ink, b.rect, from: _from, mist: 90, beads: 12, lasts: _tears);
      }
      if (_tear >= 0) _tear += dt;
    }
    if (_t > .1 && _picked >= 0) _back();
    // They are drunk by the first one, which swells.
    var out = 0;
    for (final (i, b) in _buds.indexed) {
      if (i == _picked) continue;
      if ((b.at - from.center).distance > 22) {
        out++;
      } else if (b.w.to > 0) {
        b.to(from.center, Size.zero);
      }
    }
    if (out > 0 || _fused) return;
    _fused = true;
    _hub
      ..to(from.center, const Size.square(SoapFab._large))
      ..puff(80)
      ..hit(3);
    if (lively) Haptic.tick();
  }

  void _paint(Canvas c, Size size) {
    if (_veil.x > .01) c.drawRect(Offset.zero & size, flat(context.c.canvas.withValues(alpha: .66 * clamp01(_veil.x))));
    final torn = _tear >= 0;
    Soap.paint(c, Foam([_hub, for (final (i, b) in _buds.indexed) if (!torn || i != _picked) b], solid: 1, grain: 40, center: _hub.at, lean: .4), ink, flow, moving: _t < .5);
    if (!torn || _tear > _tears) return;
    final b = _buds[_picked];
    Soap.paint(c, Foam([b], solid: .6, grain: 40, center: _hub.at, shadow: 0, tear: 2 + _tear / _tears * b.half.width * 1.9, tearAt: _from), ink, flow, moving: true);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, room) {
        _plan(context, room.biggest);
        final c = context.c;
        return Semantics(
          container: true,
          explicitChildNodes: true,
          child: Stack(children: [
            Positioned.fill(child: IgnorePointer(child: filmed(_paint))),
            for (final (i, m) in items.indexed) Positioned.fromRect(rect: _spots[i], child: _entry(context, i, m)),
            Positioned.fromRect(
              rect: from,
              child: Touch(
                label: MaterialLocalizations.of(context).closeButtonTooltip,
                radius: 32,
                onTap: _shut ? null : () => Navigator.pop(context),
                child: ListenableBuilder(
                  listenable: frame,
                  builder: (context, child) => Transform.rotate(angle: _turn.x * pi * .75, child: Transform.scale(scale: lerp(1, .84, clamp01(_turn.x)), child: child)),
                  child: Center(child: A4Icon(A4Icons.plus, size: 28, color: role.onBox(c))),
                ),
              ),
            ),
          ]),
        );
      });

  Widget _entry(BuildContext context, int i, MenuItem m) {
    final c = context.c, color = m.danger ? (c.dark ? FxRole.danger.colors(c).accent : FxRole.danger.colors(c).line) : c.text, spot = _spots[i];
    final icon = SizedBox.square(dimension: SoapFab._bud * 2, child: Center(child: A4Icon(m.icon, size: 22, color: color)));
    final say = Expanded(child: Text(m.label, textAlign: _ends ? TextAlign.end : TextAlign.start, style: _style.copyWith(color: color)));
    // Its picture rides on the bud, its name unrolls with it.
    Widget ride(Widget child, {required bool name}) => ListenableBuilder(
          listenable: frame,
          builder: (context, child) {
            final b = _buds[i], open = clamp01((b.w.x - SoapFab._bud) / max(1, spot.width / 2 - SoapFab._bud)), by = _picked == i && _tear >= 0 || _shut && (b.at - from.center).distance < 34 ? 0.0 : clamp01(b.h.x / SoapFab._bud) * (name ? open : 1);
            final end = b.at + Offset((_ends ? 1 : -1) * max(0, b.w.x - SoapFab._bud), 0);
            return Visibility.maintain(visible: by > .3, child: Transform(transform: Matrix4.translationValues(end.dx - _end(i).dx, end.dy - _end(i).dy, 0)..scaleByDouble(by, by, 1, 1), alignment: name ? (_ends ? Alignment.centerRight : Alignment.centerLeft) : Alignment.center, transformHitTests: false, child: child));
          },
          child: child,
        );
    final row = [ride(icon, name: false), Expanded(child: ride(Row(children: [say]), name: true)), const SizedBox(width: 22)];
    return MouseRegion(
      onEnter: (_) => _light(i, true),
      onExit: (_) => _light(i, false),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (on) => _light(i, on),
        child: Touch(
          label: m.label,
          radius: 26,
          onTap: _picked >= 0 || _shut
              ? null
              : () {
                  setState(() => _picked = i);
                  Navigator.pop(context, m);
                },
          onDown: (_) => _light(i, true),
          onCancel: () => _light(i, false),
          child: Row(children: _ends ? row.reversed.toList() : row),
        ),
      ),
    );
  }
}
