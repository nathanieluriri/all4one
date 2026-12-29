import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import '../routes.dart';
import 'beside.dart';
import 'dialog.dart' show slabs;

final Control mangaPopover = Control(
  Style.manga,
  'popover',
  words: ['pon', 'shururu', 'shu'],
  leave: .42,
  skins: [Skin<MenuData>(MangaPopover.new)],
  film: Film(
    (_) => 0,
    acts: [...tap(.05, y: .28, hold: .05), ...tap(1.6, y: .58, hold: .05)],
    shots: const [0, .14, .18, .24, .32, .42, .55, 1.4, 1.7, 1.78, 1.86, 1.94, 2.06],
    size: const Size(320, 380),
    most: 100,
    show: (context, toy) => Align(
      alignment: const Alignment(0, -.5),
      child: Opener(t('motion.film.actions'), (context, from) => Navigator.of(context, rootNavigator: true).push(SkinMenuRoute(context: context, skin: mangaPopover, from: from, role: toy.role, items: [MenuItem(t('motion.film.bookmark'), A4Icons.bookmark, () {}), MenuItem(t('motion.film.share'), A4Icons.share, () {}), MenuItem(t('narration.sleep.title'), A4Icons.moon, () {})]))),
    ),
  ),
);

/// Paper that rolls out from under what was pressed, right behind its roller, with wind on both sides. Shut, it rolls
/// up and pops into a ring of smoke. It holds a menu or any card.
class MangaPopover extends StatefulWidget {
  const MangaPopover(this.data, {super.key});
  final MenuData data;
  @override
  State<MangaPopover> createState() => _MangaPopoverState();
}

class _MangaPopoverState extends State<MangaPopover> with FxControl {
  static const _in = .34, _out = .4;
  final _card = GlobalKey();
  MenuItem? _picked;
  bool _begun = false, _shut = false;
  double _open = 0, _t = 0, _from = 0;

  MenuData get d => widget.data;
  @override
  FxRole get role => d.role;

  @override
  void initState() {
    super.initState();
    d.leaving.addListener(_leave);
    if (!lively) _open = 1;
    wake();
  }

  @override
  void dispose() {
    d.leaving.removeListener(_leave);
    super.dispose();
  }

  /// Where the paper lies, once it was laid out.
  Rect? get _rect {
    final b = _card.currentContext?.findRenderObject(), all = context.findRenderObject();
    return b is RenderBox && b.hasSize && all != null ? b.localToGlobal(Offset.zero, ancestor: all) & b.size : null;
  }

  bool _above(Rect r) => r.bottom <= d.from.top + 1;

  @override
  bool move(double dt) {
    if (!lively) {
      _open = _shut ? 0 : 1;
      return false;
    }
    _t += dt;
    if (!_begun) {
      final r = _rect;
      if (r == null) return true;
      _begun = true;
      _t = dt;
      _enter(r);
    }
    _open = _shut ? rolledShut(_t / _out, _from) : unfurled(_t / _in);
    return _t < (_shut ? _out : _in);
  }

  void _enter(Rect r) {
    if (strike('open') == 0) return;
    Haptic.beat();
    final up = _above(r), side = up ? -1.0 : 1.0, near = up ? r.bottom : r.top, far = up ? r.top : r.bottom, at = d.from.center, half = d.from.width / 2;
    final f = up ? Mirrored(front, r.bottom) : front, p = colors, tilt = [for (var i = 0; i < 4; i++) rnd(-.12, .12)];
    f.scrollUnfurl(Offset(r.center.dx, near), w: r.width, h: r.height, life: _in);
    front
      ..puff(Offset(r.left - 3, near - 2 * side), size: 13, n: 4, v: Offset(-62, 8 * side), life: .34)
      ..puff(Offset(r.right + 3, near - 2 * side), size: 13, n: 4, v: Offset(62, 8 * side), life: .34)
      ..add(.24, (c, k, t) {
        final s = back(clamp01(t / .04)) * fall(k, .48);
        if (s < .08) return;
        for (final (i, (x, y, a, long, w)) in [(-half - 6, -14 * side, -2.35, 28.0, 9.5), (half + 2, -16 * side, -1.05, 30.0, 9.0), (half + 12, 12 * side, .18, 26.0, 8.5), (-half - 10, 10 * side, 2.75, 24.0, 7.5)].indexed) {
          final from = at + Offset(x, y), way = polar((a + tilt[i]) * (y < 0 == a < 0 || i == 2 ? 1 : -1), 1), to = from + way * (long * s), across = Offset(-way.dy, way.dx) * (w * .5 * s);
          c.drawPath(poly([from, to + across, to - across]), flat(p.accent));
        }
      })
      ..sfx('pon', at + Offset(half + 48, -18 * side), or: at + Offset(-half - 48, -18 * side), size: 74, rot: -.1, life: .3);
    shout(at);
    after(.13, () => _shut ? null : front.sfx('shururu', Offset(r.center.dx, far + 34 * side), or: Offset(r.center.dx, near - (d.from.height + 48) * side), size: 100, rot: -.06, life: .6));
    after(.3, () {
      if (_shut) return;
      Haptic.tick();
      front
        ..kira(d.from.topRight + const Offset(8, -8), r: 14, life: .4)
        ..kira(Offset(r.left - 6, far + 6 * side), r: 11, life: .36);
    });
  }

  void _leave() {
    if (!d.leaving.value || _shut) return;
    _shut = true;
    _from = _open;
    _t = 0;
    wake();
    final r = _rect;
    if (r == null || strike('close') == 0) return;
    Haptic.tick();
    final up = _above(r), near = up ? r.bottom : r.top;
    (up ? Mirrored(front, r.bottom) : front).scrollRollShut(Offset(r.center.dx, near), w: r.width, h: r.height, life: _out, from: _from);
    // The smoke outlives the paper, so its word is thrown now and not when nobody is left to throw it.
    final word = front, to = Offset(r.center.dx, near + (up ? -96 : 96));
    stage.later(.15, () => slabs > 0 ? null : word.sfx('shu', to, size: 96, rot: -.07, life: .42), this);
  }

  void _pick(MenuItem m) {
    setState(() => _picked = m);
    d.onPick(m);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, p = colors, media = MediaQuery.of(context);
    return Stack(children: [
      Positioned.fill(child: IgnorePointer(child: staged(const SizedBox.expand()))),
      Positioned.fill(
        child: CustomSingleChildLayout(
          delegate: Beside(d.from, media.padding + media.viewInsets, gap: 12, least: d.child == null ? 180 : 220, most: d.child == null ? 300 : 340),
          child: Reveal(
            (size) {
              if (_open >= .996) return null;
              if (_open < .01) return Rect.zero;
              final r = _rect, up = r != null && _above(r), h = size.height * _open + (_open > .84 ? (_open - .84) / .16 * 12 : 0), tip = 14 * clamp01(_open / .14);
              return up ? Rect.fromLTRB(-16, size.height - h, size.width + 16, size.height + tip) : Rect.fromLTRB(-16, -tip, size.width + 16, h);
            },
            frame,
            child: CustomPaint(
              key: _card,
              painter: _Paper(c, p, () => _notch),
              child: Padding(
                padding: const EdgeInsets.all(2.4),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SingleChildScrollView(
                    padding: d.child == null ? const EdgeInsets.symmetric(vertical: 6) : const EdgeInsets.all(16),
                    child: d.child ??
                        IntrinsicWidth(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final m in d.items) MenuLine(m, role: d.role, picked: identical(m, _picked), onTap: _picked != null || _shut ? null : () => _pick(m))]),
                        ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ]);
  }

  /// Where the paper points at its button, along its edge, and whether that is the lower one. Null when it covers it.
  (double, bool)? get _notch {
    final r = _rect;
    if (r == null || (!_above(r) && r.top < d.from.bottom - 1)) return null;
    return ((d.from.center.dx - r.left).clamp(24.0, max(24.0, r.width - 24)), _above(r));
  }
}

class _Paper extends CustomPainter {
  _Paper(this.c, this.p, this.notch);
  final A4Colors c;
  final FxColors p;
  final (double, bool)? Function() notch;

  @override
  bool hitTest(Offset position) => true;

  @override
  void paint(Canvas canvas, Size size) {
    var path = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(1.2), const Radius.circular(14)));
    if (notch() case (final x, final low)?) {
      final y = low ? size.height - 1.2 : 1.2, tip = low ? 9.0 : -9.0;
      path = Path.combine(PathOperation.union, path, poly([Offset(x - 9, y - tip * .1), Offset(x, y + tip), Offset(x + 9, y - tip * .1)]));
    }
    canvas
      ..drawPath(path.shift(const Offset(4, 5)), flat(c.dark ? p.deep : p.shade))
      ..drawPath(path, flat(c.dark ? c.surface3 : c.surface))
      ..drawPath(path, pen(mangaInk(c, p), 2.4));
  }

  @override
  bool shouldRepaint(_Paper old) => old.c != c || old.p != p;
}
