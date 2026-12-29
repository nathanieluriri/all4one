import 'dart:math';

import 'package:flutter/services.dart' show LogicalKeyboardKey, TextInputAction;
import 'package:material_ui/material_ui.dart' show InputDecoration, TextField, TextSelectionTheme, TextSelectionThemeData;

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';
import 'parts.dart';

final cockpitTabs = Control(
  Style.cockpit,
  'tabs',
  words: ['zaza', 'hakken'],
  skins: [Skin<ChoiceData>(CockpitTabs.new), Skin<FindData>(CockpitFind.new)],
  film: Film(
    (toy) => ChoiceData([Option(t('motion.film.books')), Option(t('motion.film.comics')), Option(t('motion.film.audio'))], toy.index, (i) => toy.index = i, role: toy.role),
    acts: [...tap(.05, x: .47, y: .2, hold: .07), ...tap(1.2, x: .74, y: .2, hold: .07), ...tap(5, x: .2, y: .2, hold: .07)],
    shots: const [0, .14, .22, .4, .9, 1.29, 1.5, 2.3, 2.63, 2.71, 2.9, 3.15, 3.6, 4.6, 5.14, 5.5],
    size: const Size(364, 330),
    width: 340,
  ),
);

/// Keys over a screen. The one that is chosen goes down and is lit through its paint, and the picture cuts through two
/// drawings of static. In a row there are only the keys, with a line of glass under them where the light runs.
class CockpitTabs extends StatefulWidget {
  const CockpitTabs(this.data, {super.key});
  final ChoiceData data;
  @override
  State<CockpitTabs> createState() => _CockpitTabsState();
}

class _CockpitTabsState extends State<CockpitTabs> with FxControl, Painted, Climax {
  static const _high = .69, _find = 1.3;
  final _scroll = ScrollController(), _inner = GlobalKey();
  final _slots = <int, GlobalKey>{};
  double _t = 0, _since = 9, _slide = 9;
  int? _down;
  int _from = 0;
  bool _whole = false, _found = false;

  ChoiceData get d => widget.data;
  @override
  FxRole get role => d.role;
  @override
  ArtBook get book => ArtBook.cockpit;
  @override
  List<String> get pictures => _whole ? const ['tabs-sheet', 'tile', 'tag', 'tri', 'tabs-monitor', 'tabs-cutin'] : const [];
  bool get _bar => d.options.any((o) => o.icon != null);
  bool get _last => d.index == d.options.length - 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _show(false) : null);
  }

  @override
  void didUpdateWidget(CockpitTabs old) {
    super.didUpdateWidget(old);
    if (d.index == old.data.index && d.options.length == old.data.options.length) return;
    _from = old.data.index;
    _since = _slide = 0;
    _found = false;
    calm();
    wake();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _show(true) : null);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Rect? _slot(int i, RenderObject? root) {
    final b = _slots[i]?.currentContext?.findRenderObject();
    return b is RenderBox && b.attached && root != null ? b.localToGlobal(Offset.zero, ancestor: root) & b.size : null;
  }

  /// Rolls a long row so that the open tab and a bit of its neighbours are seen.
  void _show(bool roll) {
    if (!_scroll.hasClients || !_scroll.position.hasContentDimensions) return;
    final r = _slot(d.index, _inner.currentContext?.findRenderObject()), p = _scroll.position;
    if (r == null) return;
    final to = (r.center.dx - p.viewportDimension / 2).clamp(p.minScrollExtent, p.maxScrollExtent);
    if ((to - p.pixels).abs() < 1) return;
    roll && lively ? _scroll.animateTo(to, duration: const Duration(milliseconds: 240), curve: Curves.easeOutCubic) : _scroll.jumpTo(to);
  }

  void _pick(int i) {
    final other = i != d.index;
    d.onPick(i);
    if (!mounted) return;
    Haptic.tick();
    _down = null;
    wake();
    final r = _slot(i, context.findRenderObject());
    if (!other || r == null || strike() == 0) return;
    shout(r.center);
    front.sfx('zaza', Offset(r.center.dx + rnd(-6, 6) + 8, r.top - 9), or: Offset(r.center.dx, r.bottom + 18), size: _bar || d.along != null ? 58 : 78, rot: -.08 + rnd(-.06, .06), life: .42);
  }

  @override
  bool move(double dt) {
    _t += dt;
    _since += dt;
    _slide += dt;
    if (!lively) _since = _slide = 9;
    final big = climb(dt), look = _whole && lively && _last && d.options.length > 1 && _since < _find + 1.7;
    if (look && !_found && _since > _find) {
      _found = true;
      final s = box!;
      climax(() => front.sfx('hakken', Offset(s.width * .5, s.height * .93), or: Offset(s.width * .5, s.height * .08), size: s.width * .46, rot: -.07 + rnd(-.03, .03), life: 1));
    }
    // The picture stands still after a while, for nothing happens in it.
    return big || look || _since < (_whole ? 3 : .4);
  }

  double _lit(int i) {
    if (i == d.index) return 1;
    final v = d.along?.value;
    return v == null ? 0 : clamp01(1 - (v - i).abs()) * .7;
  }

  void _key(Canvas c, int i, Rect r, {bool dark = false}) {
    final on = i == d.index, k = _lit(i), fresh = on && _since < .17 && lively;
    final light = k > .02 ? Color.lerp(dark ? const Color(0xFF6E6992) : cream, role.light, k)! : null;
    final face = keycap(c, r, press: _down == i ? 1 : (on ? (_since < .09 && lively ? 1 : .55) : 0), light: fresh ? Color.lerp(role.light, const Color(0xFFFFFFFF), .5) : light, seed: 1.0 + i, dark: dark);
    if (!fresh) return;
    c
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(face, const Radius.circular(4)));
    noise(c, face, steelInk.withValues(alpha: .8), twelfth(_since), u: .8);
    c.restore();
  }

  /// The line of glass under the keys: static, and then the light is under another one.
  void _line(Canvas c, Rect r, Rect from, Rect to) {
    final box = RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)), light = role.light, f = twelfth(_slide);
    c
      ..drawRRect(box.inflate(1.7), flat(const Color(0xFF55526E)))
      ..drawRRect(box.inflate(.7), flat(steelInk))
      ..drawRRect(box, flat(darkGlass))
      ..save()
      ..clipRRect(box);
    if (_slide < .25 && lively) {
      final a = Rect.lerp(from, to, const [.25, .8, 1.0][min(f, 2)])!, far = Rect.fromLTRB(min(from.left, a.left), r.top, max(from.right, a.right), r.bottom);
      if (f < 2) noise(c, far, light, f, u: .7);
      c.drawRect(Rect.fromLTRB(a.left, r.top, a.right, r.bottom), flat(Color.lerp(light, const Color(0xFFFFFFFF), .5)!));
    } else {
      c
        ..drawRect(Rect.fromLTRB(to.left - 3, r.top, to.right + 3, r.bottom), flat(light.withValues(alpha: .3)))
        ..drawRect(Rect.fromLTRB(to.left + 2, r.top, to.right - 2, r.bottom), flat(light));
    }
    c.restore();
  }

  // ------------------------------------------------------------- the keys in a row

  void _row(Canvas c, Size size, bool bar, bool long) {
    final root = long ? _inner.currentContext?.findRenderObject() : context.findRenderObject(), all = [for (var i = 0; i < d.options.length; i++) _slot(i, root)];
    if (all.any((r) => r == null)) return;
    Rect face(Rect r) => bar ? Rect.fromLTRB(r.left + 2, 9, r.right - 2, size.height - 5) : (long ? Rect.fromLTRB(r.left + 1.5, 2, r.right - 1.5, size.height - 8) : Rect.fromLTRB(r.left + 1.5, 1, r.right - 1.5, size.height - 9));
    if (bar) _dash(c, size);
    for (final (i, r) in all.indexed) {
      _key(c, i, face(r!), dark: bar || long);
    }
    if (all.isEmpty || d.index < 0 || d.index >= all.length) return;
    final to = face(all[d.index]!).deflate(5), from = face(all[_from.clamp(0, all.length - 1)]!).deflate(5);
    if (!bar) _line(c, Rect.fromLTRB(4, size.height - 5.4, size.width - 4, size.height - 1.8), from, to);
  }

  /// The board that the keys of the bar at the bottom of the app stand on. There it goes on to the edges of the screen.
  void _dash(Canvas c, Size size) {
    final o = spot, page = stage.size, docked = o != null && !page.isEmpty && o.dx < 20 && o.dy + size.height + stage.safe.bottom > page.height - 2;
    if (!docked) return plate(c, Rect.fromLTRB(0, 4, size.width, size.height), cut: 9, seed: 5);
    final top = Rect.fromLTRB(-o.dx, 4, max(size.width, page.width - o.dx), size.height + stage.safe.bottom);
    c
      ..drawRect(top, flat(steelInk))
      ..drawRect(top.translate(0, 2), flat(const Color(0xFF8273AE)))
      ..drawRect(top.translate(0, 3.4), flat(const Color(0xFF3B2C66)));
    for (var i = 0; i < 7; i++) {
      final x = top.left + hash(i * 3.7) * top.width, w = 6 + hash(i * 1.3) * 16;
      c.drawPath(poly([Offset(x, 6), Offset(x + w, 6), Offset(x + w * .7, 8), Offset(x + w * .3, 9)]), flat(const Color(0xFFD9C6B2)));
    }
  }

  Widget _press(int i, Widget child, {double radius = 7}) {
    final o = d.options[i];
    return Touch(
      key: _slots[i] ??= GlobalKey(),
      label: o.count == null ? o.label : '${o.label}, ${o.count}',
      selected: i == d.index,
      radius: radius,
      onTap: () => _pick(i),
      onDown: (_) {
        _down = i;
        wake();
      },
      onCancel: () {
        _down = null;
        wake();
      },
      child: ListenableBuilder(
        listenable: frame,
        builder: (context, child) => Transform.translate(offset: Offset(0, _down == i ? 2.6 : (i == d.index ? 1.4 : 0)), child: Visibility.maintain(visible: i != d.index || _since >= .17 || !lively, child: child!)),
        child: Struck(() => hit, frame, colors, child: child),
      ),
    );
  }

  Widget _label(int i, {required bool dark, required bool bar}) {
    final o = d.options[i], color = !dark || i == d.index ? steelInk : const Color(0xFFEFE6F7);
    final name = Text(o.label, maxLines: 1, style: (bar ? T.labelM : T.labelL).copyWith(color: color, fontWeight: FontWeight.w800, letterSpacing: .1));
    if (bar) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(9, 11, 9, 13),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (o.icon != null) A4Icon(o.icon!, size: 22, color: color),
              const SizedBox(height: 1),
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 110), child: FittedBox(fit: BoxFit.scaleDown, child: name)),
            ]),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(11, 0, 11, 13),
      child: Center(
        widthFactor: 1,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            name,
            if (o.count != null) ...[const SizedBox(width: 7), Text('${o.count}', style: T.labelM.copyWith(color: color.withValues(alpha: .85), fontWeight: FontWeight.w700))],
          ]),
        ),
      ),
    );
  }

  // ------------------------------------------------------------- the whole panel

  void _panel(Canvas c, Size size, FxColors p) {
    final art = this.art;
    if (art == null || art.names.isEmpty) return;
    final w = size.width, deck = Deck(c, art, 'tabs', w), sheet = Rect.fromLTWH(w * .015, w * .012, w * .97, w * .97 * 939 / 1500), f = twelfth(_t), mon = Rect.fromLTWH(w * .058, w * .264, w * .465, w * .465 * 577 * .87 / 565), found = _found && _last;
    impactFrames(c, (Offset.zero & size).inflate(8), hit, p, () {
      deck
        ..mount('tabs-sheet', on: sheet)
        ..signs('tabs-sheet', on: sheet, stamp: false);
      final tile = Rect.fromLTWH(w * .555, w * .315, w * .325, w * .325 * 384 / 629), tri = Rect.fromLTWH(w * .73, w * .515, w * .09, w * .09 * 171 / 224);
      deck
        ..mount('tile', on: tile)
        ..mount('tag', on: Rect.fromLTWH(w * .565, w * .52, w * .135, w * .135 * 121 / 264))
        ..write('tag', 'number', '0${d.index + 1}', on: Rect.fromLTWH(w * .565, w * .52, w * .135, w * .135 * 121 / 264));
      beacon(deck, tri, found && (!lively || _since > _find + 1.7 || f % 4 < 2) ? FxRole.listen.light : null);
      // Without the keys that are painted on it, because ours are larger.
      const from = Rect.fromLTRB(0, .13, 1, 1);
      piece(c, art, 'tabs-monitor', from, mon.translate(0, 2.6), paint: Paint()..colorFilter = const ColorFilter.mode(Color(0x8C04060E), BlendMode.srcIn));
      piece(c, art, 'tabs-monitor', from, mon);
      final g = art.drawing('tabs-monitor').spot('glass'), glass = Rect.fromLTWH(mon.left + g.left * mon.width, mon.top + (g.top - .13) / .87 * mon.height, g.width * mon.width, g.height / .87 * mon.height);
      _view(c, glass, found);
      _small(c, deck.spot('tile', 'glass', on: tile), found);
      for (var i = 0; i < d.options.length; i++) {
        _key(c, i, _cap(i, w));
      }
    });
    bandOf(c, art, 'tabs-cutin', Rect.fromLTWH(0, w * .27, w, w * .3));
  }

  Rect _cap(int i, double w) {
    final n = d.options.length, wide = w * .81 / n;
    return Rect.fromLTWH(w * .075 + i * wide + 1.5, w * .1, wide - 3, max(46, w * .145));
  }

  /// Three pictures: a ground that runs by with a target in a frame, levels, and the way behind us with what may be on it.
  void _view(Canvas c, Rect glass, bool found) {
    final f = twelfth(_t), flash = found && lively && _since < _find + 1.5 && f % 4 < 2;
    Screen.draw(c, glass, wide: 200, color: role.light, flash: flash, round: .12, t: _since < 3 && lively ? _t : null, draw: (s) {
      if (_since < .17 && lively) return s.snow(_t);
      final w = s.size.width, h = s.size.height, path = Path();
      if (f % 6 < 4) s.c.drawCircle(Offset(w - 20, 19), 5, flat(s.ink));
      s.c.drawRect(Rect.fromLTWH(12, 30, w - 24, 1.2), flat(s.soft));
      switch (d.index % 3) {
        case 0 when !found:
          const line = 82.0;
          final low = h - 14;
          path
            ..moveTo(8, line)
            ..lineTo(w - 8, line);
          for (var i = -6; i <= 6; i++) {
            path
              ..moveTo(w / 2 + i * 6, line)
              ..lineTo(w / 2 + i * 36, low);
          }
          for (var i = 0; i < 6; i++) {
            final y = line + pow((i + f % 4 / 4) / 6, 2) * (low - line);
            path
              ..moveTo(8, y)
              ..lineTo(w - 8, y);
          }
          s.c.drawPath(path, pen(s.ink.withValues(alpha: .7), 1.7));
          final at = Offset(116 + (sin(f * .3) * 7).roundToDouble(), 57), aim = Path();
          for (final (a, b) in const [(-1, -1), (1, -1), (1, 1), (-1, 1)]) {
            aim
              ..moveTo(at.dx + a * 17, at.dy + b * 10)
              ..lineTo(at.dx + a * 17, at.dy + b * 17)
              ..lineTo(at.dx + a * 10, at.dy + b * 17);
          }
          s.line(aim, w: 2.6);
          if (f % 4 < 2) s.block(Rect.fromCenter(center: at, width: 6, height: 6));
        case 1 when !found:
          for (var i = 0; i < 3; i++) {
            final v = const [.62, .48, .91][i] + (hash(f * 1.7 + i * 9) - .5) * .1, n = (v * 11).round();
            for (var j = 0; j < 11; j++) {
              s.block(Rect.fromLTWH(14 + j * 15.8, 44 + i * 36, 12, 23), on: j < n);
            }
          }
        default:
          s.c.drawLine(Offset(w / 2, 38), Offset(w / 2, h - 12), pen(s.soft, 1.6));
          for (var i = 0; i < 5; i++) {
            final y = 42.0 + (i * 22 + f * 4) % 104, wide = 12 + (y - 36) * .6;
            s.c.drawPath(
                Path()
                  ..moveTo(w / 2 - wide, y + 9)
                  ..lineTo(w / 2, y)
                  ..lineTo(w / 2 + wide, y + 9),
                pen(s.ink.withValues(alpha: clamp01(.35 + (y - 36) / 160)), 2.6));
          }
          if (found && (f.isEven || !lively || _since > _find + 1.7)) s.warn(Offset(w / 2, 84), 26, on: true);
      }
    });
  }

  /// The little screen only says which one it is.
  void _small(Canvas c, Rect glass, bool found) => Screen.draw(c, glass, wide: 103, color: role.light, round: .13, draw: (s) {
        final n = d.options.length;
        if (found) {
          s.warn(const Offset(51, 32), 19, on: true);
        } else {
          s.text('${d.index + 1}', 0, 32, size: 34, room: 103, align: TextAlign.center);
        }
        for (var i = 0; i < n; i++) {
          s.block(Rect.fromLTWH(51 - n * 7.0 + i * 14, 64, 10, 6), on: i == d.index);
        }
      });

  @override
  Widget build(BuildContext context) {
    final p = colors, n = d.options.length, scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return LayoutBuilder(builder: (context, room) {
      final bar = _bar, long = !bar && d.along != null, w = [room.maxWidth.isFinite ? room.maxWidth : 340.0, 480.0, room.maxHeight / _high].reduce(min), whole = !bar && !long && n > 1 && n <= 3 && w >= 280 && scale < 1.35 && room.maxHeight.isFinite;
      if (whole != _whole) {
        _whole = whole;
        WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? refresh() : null);
      }
      if (whole) {
        return Center(
          heightFactor: 1,
          child: CustomPaint(
            painter: FxPainter((c, s) => _panel(c, s, p), frame),
            child: SizedBox(width: w, height: w * _high, child: Stack(children: [for (var i = 0; i < n; i++) Positioned.fromRect(rect: _cap(i, w), child: _press(i, _label(i, dark: false, bar: false)))])),
          ),
        );
      }
      final moves = Listenable.merge([frame, ?d.along]);
      if (long) {
        final high = room.hasBoundedHeight && room.maxHeight < 100 ? room.maxHeight : 50 * min(1.4, max(1, scale)).toDouble();
        return SizedBox(
          height: high,
          child: SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            child: CustomPaint(
              key: _inner,
              painter: FxPainter((c, s) => _row(c, s, false, true), moves),
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: room.hasBoundedWidth ? room.maxWidth : 0),
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Row(children: [for (var i = 0; i < n; i++) ConstrainedBox(constraints: const BoxConstraints(minWidth: 52), child: _press(i, _label(i, dark: true, bar: false)))])),
              ),
            ),
          ),
        );
      }
      final high = bar ? (room.hasBoundedHeight && room.maxHeight < 100 ? room.maxHeight : 76.0) : min(50 * min(1.4, max(1, scale)).toDouble(), room.maxHeight);
      return CustomPaint(
        painter: FxPainter((c, s) => _row(c, s, bar, false), moves),
        child: SizedBox(height: high, child: Row(children: [for (var i = 0; i < n; i++) Expanded(child: _press(i, _label(i, dark: bar, bar: bar)))])),
      );
    });
  }
}

/// A search on the same screens: the words on the glass, how many were found in the little window, and what was found on
/// the monitor below. It opens through a flicker of static.
class CockpitFind extends StatefulWidget {
  const CockpitFind(this.data, {super.key});
  final FindData data;
  @override
  State<CockpitFind> createState() => _CockpitFindState();
}

class _CockpitFindState extends State<CockpitFind> with FxControl {
  late final FocusNode _own = FocusNode();
  final _keys = <int, GlobalKey>{};
  late int _at = d.index;
  double _t = 0, _new = 9, _hit = 9, _on = 9;
  int _open = -1;
  bool _in = false;

  FindData get d => widget.data;
  FocusNode get _focus => d.field.focus ?? _own;
  @override
  FxRole get role => d.field.role;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_entered);
    if (d.busy) WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  @override
  void didUpdateWidget(CockpitFind old) {
    super.didUpdateWidget(old);
    if (old.data.field.focus != d.field.focus) {
      (old.data.field.focus ?? _own).removeListener(_entered);
      _focus.addListener(_entered);
    }
    final was = old.data.options.length, now = d.options.length;
    if (d.index != old.data.index || now != was) _at = d.index;
    if (_at >= now) _at = now - 1;
    if (now != was) _hit = 0;
    if (was == 0 && now > 0) {
      _new = 0;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final s = mounted ? box : null;
        if (s == null || d.field.controller.text.isEmpty || strike() == 0) return;
        front.sfx('hakken', Offset(s.width - 64, 0), or: Offset(s.width - 70, 66), size: 104, rot: -.08 + rnd(-.04, .04), life: .7);
      });
    }
    if (now != was || d.busy) wake();
  }

  @override
  void dispose() {
    _focus.removeListener(_entered);
    _own.dispose();
    super.dispose();
  }

  @override
  bool move(double dt) {
    _t += dt;
    _new += dt;
    _hit += dt;
    _on += dt;
    if (!lively) _new = _hit = _on = 9;
    return (d.busy && lively) || _new < .3 || _hit < .3 || _on < .3;
  }

  void _entered() {
    if (_in == _focus.hasFocus || !mounted) return;
    setState(() => _in = _focus.hasFocus);
    if (_in) _on = 0;
    wake();
  }

  void _step(int by) {
    if (d.options.isEmpty) return;
    setState(() => _at = _at < 0 ? (by > 0 ? 0 : d.options.length - 1) : (_at + by) % d.options.length);
    Haptic.tick();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _keys[_at]?.currentContext;
      if (row != null && row.mounted) Scrollable.ensureVisible(row, alignment: .5, duration: Duration(milliseconds: lively ? 120 : 0));
    });
  }

  void _go(int i) {
    if (i < 0 || i >= d.options.length) return;
    d.onPick(i);
    if (!mounted) return;
    Haptic.beat();
    setState(() {
      _at = i;
      _open = i;
    });
    after(lively ? .34 : 0, () => mounted ? setState(() => _open = -1) : null);
    final b = _keys[i]?.currentContext?.findRenderObject(), me = context.findRenderObject();
    if (b is! RenderBox || !b.attached || strike() == 0) return;
    final row = b.localToGlobal(Offset.zero, ancestor: me) & b.size;
    shout(row.center);
    front
      ..ticks(Offset(row.left - 2, row.center.dy), dir: pi, n: 3, r: 5, len: 12, fan: .6, life: .32)
      ..ticks(Offset(row.right + 2, row.center.dy), dir: 0, n: 3, r: 5, len: 12, fan: .6, life: .32)
      ..sfx('zaza', Offset(row.right - 60, row.top - 6), or: Offset(row.right - 60, row.bottom + 14), size: 84, rot: -.08, life: .5);
  }

  void _enter() {
    if (d.busy || d.options.isEmpty || _at < 0) return d.field.onSubmit?.call(d.field.controller.text);
    _go(_at);
  }

  void _clear() {
    d.field.controller.clear();
    d.field.onChanged?.call('');
    _focus.requestFocus();
  }

  static const _side = 58.0, _frame = 8.0;

  void _bar(Canvas c, Size size) {
    final block = Rect.fromLTWH(0, 0, size.width, size.height - 2.5), glass = Rect.fromLTRB(_frame, _frame, block.right - _side, block.bottom - _frame), light = role.light, r = RRect.fromRectAndRadius(glass, const Radius.circular(6)), f = twelfth(_t);
    c.drawRRect(RRect.fromRectAndRadius(block.translate(0, 2.5), const Radius.circular(9)), flat(const Color(0x8C04060E)));
    window(c, block, round: 9, gleam: false, at: glass);
    for (final (i, o) in [block.topRight + const Offset(-7, 7), block.bottomRight + const Offset(-7, -7), block.topRight + const Offset(7 - _side, 7) + const Offset(3, 0)].indexed) {
      if (i < 2) screw(c, o, 2.6, .5 + i);
    }
    c.drawRRect(r, flat(light.withValues(alpha: _in ? .15 : .07)));
    if (_in && _on < .17 && lively) {
      c.drawRect(Rect.fromCenter(center: glass.center, width: glass.width * (twelfth(_on) == 0 ? .3 : .96), height: 4), flat(Color.lerp(light, const Color(0xFFFFFFFF), .6)!));
    }
    // While it looks, a bar of light goes over the glass.
    if (d.busy && lively) {
      final x = glass.left + f * 21 % (glass.width + 60) - 30;
      c
        ..save()
        ..clipRRect(r)
        ..drawRect(Rect.fromLTWH(x, glass.top, 26, glass.height), flat(light.withValues(alpha: .22)))
        ..drawRect(Rect.fromLTWH(x + 26, glass.top, 3, glass.height), flat(light.withValues(alpha: .7)))
        ..restore();
    }
    if (_in) c.drawRRect(r.inflate(1), pen(light, 2));
    final little = window(c, Rect.fromCenter(center: Offset(block.right - _side / 2 - .5, block.center.dy), width: 40, height: 26), frame: 2.5, round: 4, gleam: false);
    Screen.draw(c, little, wide: 48, color: light, flash: _hit < .17 && lively && twelfth(_hit) == 0, round: .14, draw: (s) {
      final mid = s.size.height / 2;
      if (d.busy && d.options.isEmpty) {
        for (var i = 0; i < 5; i++) {
          final h = lively ? 4 + hash(i * 3.1 + f * 1.9) * 16 : 8.0;
          s.block(Rect.fromLTWH(7 + i * 7.2, mid + 9 - h, 5, h));
        }
      } else if (d.child != null) {
        s.line(
            Path()
              ..addOval(Rect.fromCircle(center: Offset(22, mid - 2), radius: 7))
              ..moveTo(27, mid + 3)
              ..lineTo(33, mid + 9),
            w: 3);
      } else {
        s.text(d.options.length > 999 ? '999' : '${d.options.length}'.padLeft(2, '0'), 3, mid, size: 15, room: 42, align: TextAlign.center);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, style = T.bodyL.copyWith(color: role.light, fontWeight: FontWeight.w700, letterSpacing: .3), n = d.options.length;
    final bar = ListenableBuilder(
      listenable: d.field.controller,
      builder: (context, _) => CustomPaint(
        painter: FxPainter(_bar, frame),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(_frame + 12, _frame - 2, _side, _frame + .5),
            child: Row(children: [
              A4Icon(A4Icons.search, size: 19, color: role.light),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  label: d.field.label,
                  child: TextSelectionTheme(
                    data: TextSelectionThemeData(selectionColor: role.light.withValues(alpha: .34), selectionHandleColor: role.light, cursorColor: role.light),
                    child: TextField(
                      controller: d.field.controller,
                      focusNode: _focus,
                      autofocus: d.field.auto,
                      cursorColor: role.light,
                      cursorWidth: 3,
                      style: style,
                      textInputAction: TextInputAction.search,
                      onChanged: d.field.onChanged,
                      onEditingComplete: _enter,
                      decoration: InputDecoration.collapsed(hintText: d.field.hint, hintStyle: style.copyWith(color: role.light.withValues(alpha: .78), fontWeight: FontWeight.w500)),
                    ),
                  ),
                ),
              ),
              if (d.field.controller.text.isEmpty) const SizedBox(width: 8) else Touch(label: t('common.clear'), radius: 8, ring: role.light, onTap: _clear, child: SizedBox(width: 44, height: 44, child: Center(child: A4Icon(A4Icons.x, size: 18, color: role.light)))),
            ]),
          ),
        ),
      ),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => _step(1),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => _step(-1),
      },
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        bar,
        if (d.note != null)
          Semantics(
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 2),
              child: Row(children: [
                CustomPaint(size: const Size(23, 12), painter: FxPainter((c, s) => _signal(c, s), frame)),
                const SizedBox(width: 8),
                Expanded(child: Text(d.note!, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.labelM.copyWith(color: c.text2))),
              ]),
            ),
          ),
        if (d.child != null)
          Flexible(child: d.child!)
        else if (n > 0)
          Flexible(
            child: Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 3),
              child: CustomPaint(
                painter: FxPainter((c, s) => _monitor(c, s), frame),
                foregroundPainter: FxPainter((c, s) => _static(c, s), frame),
                child: Padding(
                  padding: const EdgeInsets.all(_frame),
                  child: ClipRRect(borderRadius: BorderRadius.circular(6), child: ListView.builder(shrinkWrap: true, padding: EdgeInsets.zero, itemCount: n, itemBuilder: (context, i) => _tile(i))),
                ),
              ),
            ),
          ),
      ]),
    );
  }

  /// Five cells that dance while it looks.
  void _signal(Canvas c, Size s) {
    final a = context.c, tone = role == FxRole.listen ? a.listenText : role.main(a), f = twelfth(_t);
    for (var i = 0; i < 4; i++) {
      final h = d.busy && lively ? 3 + hash(i * 3.1 + f * 1.9) * (s.height - 3) : 3.0 + i * (s.height - 3) / 3;
      c.drawRect(Rect.fromLTWH(i * 6, s.height - h, 4, h), flat(tone));
    }
  }

  void _monitor(Canvas c, Size size) {
    final r = Offset.zero & size;
    c.drawRRect(RRect.fromRectAndRadius(r.translate(0, 2.5), const Radius.circular(10)), flat(const Color(0x8C04060E)));
    final glass = window(c, r, frame: _frame, round: 10, gleam: false);
    c.drawRRect(RRect.fromRectAndRadius(glass, const Radius.circular(6)), flat(role.light.withValues(alpha: .06)));
  }

  void _static(Canvas c, Size size) {
    if (_new >= .17 || !lively) return;
    final glass = (Offset.zero & size).deflate(_frame);
    c
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(glass, const Radius.circular(6)))
      ..drawRect(glass, flat(darkGlass));
    noise(c, glass, role.light, twelfth(_new), u: 1.3);
    c.restore();
  }

  Widget _tile(int i) {
    final o = d.options[i], hit = i == _open, on = i == _at, light = role.light, text = hit ? steelInk : const Color(0xFFF2EEF9), soft = hit ? steelInk : const Color(0xFFBDB4D2);
    return Touch(
      key: _keys[i] ??= GlobalKey(),
      label: [o.label, ?o.sub, if (o.count != null) '${o.count}'].join(', '),
      selected: on,
      ring: light,
      onTap: () => _go(i),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        color: hit ? light : (on ? light.withValues(alpha: .2) : null),
        child: IntrinsicHeight(
          child: Row(children: [
            Container(width: 5, margin: const EdgeInsets.only(right: 11), color: on ? light : light.withValues(alpha: .16)),
            if (o.icon != null) ...[A4Icon(o.icon!, size: 20, color: on ? light : soft), const SizedBox(width: 12)],
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.rich(TextSpan(children: _marked(o, hit ? steelInk : light)), maxLines: 3, overflow: TextOverflow.ellipsis, style: T.labelL.copyWith(color: text, fontWeight: o.mark == null ? FontWeight.w600 : FontWeight.w400)),
                  if (o.sub != null) Text(o.sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.bodyS.copyWith(color: soft)),
                ]),
              ),
            ),
            Padding(padding: const EdgeInsets.only(left: 10, right: 12), child: o.count == null ? null : Text('${o.count}', style: T.labelM.copyWith(color: soft))),
          ]),
        ),
      ),
    );
  }

  /// What was looked for shines in what was found.
  static List<TextSpan> _marked(Option o, Color tone) {
    final s = o.label;
    if (o.mark case (final a, final b)) {
      final from = a.clamp(0, s.length), to = b.clamp(from, s.length);
      return [TextSpan(text: s.substring(0, from)), TextSpan(text: s.substring(from, to), style: TextStyle(color: tone, fontWeight: FontWeight.w800)), TextSpan(text: s.substring(to))];
    }
    return [TextSpan(text: s)];
  }
}
