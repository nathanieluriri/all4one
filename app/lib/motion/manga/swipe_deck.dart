import 'dart:math';

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';

import '../../data/lang.dart';
import '../../data/models.dart';
import '../../ui/covers.dart' show Cover;
import '../kit.dart';

final mangaSwipeDeck = Control(
  Style.manga,
  'swipe-deck',
  words: ['hyun'],
  skins: [Skin<DeckData>(MangaSwipeDeck.new)],
  film: Film(
    (toy) => DeckData(999, (context, i) => Cover(_books[i % _books.length], width: 128), (i, right) => toy.index = i + 1, top: toy.index, left: t('motion.film.later'), right: t('motion.film.open'), size: const Size(128, 192), role: toy.role),
    acts: [...drag(.05, .15, (.5, .4), (.95, .37)), ...drag(1.3, .4, (.5, .4), (.12, .42))],
    shots: const [0, .13, .21, .26, .3, .36, .42, .52, .75, 1.55, 1.78, 1.9],
    size: const Size(390, 400),
    width: 250,
  ),
);

final _books = [
  for (final (title, author, art) in const [
    ('Alice in Wonderland', 'Lewis Carroll', 'moon'), ('Moby-Dick', 'Herman Melville', 'waves'), ('The Time Machine', 'H. G. Wells', 'dial'), //
    ('Little Women', 'Louisa May Alcott', 'pair'), ('Heart of Darkness', 'Joseph Conrad', 'eyes'), ('The Call of the Wild', 'Jack London', 'peak'),
  ])
    Item(id: title, kind: Kind.ebook, fmt: 'epub', title: title, author: author, addedAt: DateTime(2026))..extra['art'] = art,
];

class _Thrown {
  _Thrown(this.index, this.dir, this.from, this.lean, this.power);
  final int index;
  final double dir, lean, power;
  final Offset from;
  double t = 0;
}

/// A pile of cards. The top one follows the finger and says where it would go; let go of far or fast enough, it whips
/// off with dry brush strokes behind it, and the next one jumps up.
class MangaSwipeDeck extends StatefulWidget {
  const MangaSwipeDeck(this.data, {super.key});
  final DeckData data;
  @override
  State<MangaSwipeDeck> createState() => _MangaSwipeDeckState();
}

class _MangaSwipeDeckState extends State<MangaSwipeDeck> with FxControl {
  static const _life = .3;
  final _x = Spring(0, 340, 18), _y = Spring(0, 340, 20), _size = Spring(1, 380, 15), _deal = Spring(0, 300, 19), _mark = Spring(0, 520, 17);
  final _gone = <_Thrown>[];
  late int _top = widget.data.top ?? 0;
  bool _drag = false, _sure = false, _ring = false;
  double _speed = 0, _dust = 0;
  Offset _start = Offset.zero;

  /// The size of a card here: smaller where there is less room.
  late Size _card = widget.data.size;

  DeckData get d => widget.data;
  @override
  FxRole get role => d.role;
  double get _far => min(84, _card.width * .36);
  bool get _over => _top >= d.count;

  @override
  void didUpdateWidget(MangaSwipeDeck old) {
    super.didUpdateWidget(old);
    final top = d.top;
    if (top == null || top == _top) return;
    // Taken back: the card comes in again from the side.
    if (top < _top && lively) {
      _x.x = -_card.width;
      _deal.x = -1;
      wake();
    }
    _top = top;
  }

  @override
  bool move(double dt) {
    for (final s in [_x, _y, _size, _deal, _mark]) {
      s.step(dt);
    }
    _dust += dt;
    var gone = false;
    for (final g in _gone) {
      gone |= (g.t += dt) >= _life;
    }
    if (gone) setState(() => _gone.removeWhere((g) => g.t >= _life));
    return _gone.isNotEmpty || ![_x, _y, _size, _deal, _mark].every((s) => s.rests);
  }

  void _begin(DragStartDetails e) {
    _drag = true;
    _sure = false;
    _speed = 0;
    _start = e.localPosition - Offset(_x.x, _y.x);
  }

  void _pull(DragUpdateDetails e) {
    if (!_drag) return;
    final was = _x.x, to = e.localPosition - _start, step = to.dx - was;
    _x.x = _x.to = to.dx;
    _y.x = _y.to = to.dy * .3;
    _speed = lerp(_speed, step.abs(), .4);
    final sure = to.dx.abs() > _far;
    if (sure != _sure) {
      _sure = sure;
      Haptic.tick();
      if (sure) _mark.x = 1.3;
    }
    _mark.to = sure ? 1 : (to.dx.abs() < 8 ? 0 : lerp(.5, .82, clamp01(to.dx.abs() / _far)));
    wake();
    if (_speed > 6 && _dust > .05) {
      _dust = 0;
      final dir = step.sign, mid = _mid + Offset(_x.x, _y.x);
      front.lines(mid - Offset(dir * _card.width * .45, 0), n: 2, dir: dir > 0 ? pi : 0, len: 30 + min(50, _speed * 2.4), spread: _card.height * .36, life: .2);
    }
  }

  void _drop(DragEndDetails e) {
    if (!_drag) return;
    _drag = false;
    final v = e.primaryVelocity ?? 0, back = v * _x.x < 0 && v.abs() > 300;
    if (!back && (_x.x.abs() > _far || (v.abs() > 520 && _x.x.abs() > 8))) return _throw(_x.x > 0, clamp01(v.abs() / 1800));
    _settle();
  }

  void _settle() {
    _drag = _sure = false;
    _x.to = _y.to = _mark.to = 0;
    wake();
  }

  Offset get _mid => Offset(context.size!.width / 2, _card.height / 2);

  /// [hard] is how fast it left the hand, from 0 to 1.
  void _throw(bool right, [double hard = .55]) {
    if (_over) return;
    final i = _top, dir = right ? 1.0 : -1.0, from = Offset(_x.x, _y.x), lean = _lean;
    d.onThrow(i, right);
    if (!mounted) return;
    Haptic.beat();
    final power = strike() * lerp(.72, 1.12, hard);
    setState(() {
      _top = d.top ?? i + 1;
      if (_top == i) _top = i + 1;
      _drag = _sure = false;
      _mark.x = _mark.to = 0;
      if (power > 0) _gone.add(_Thrown(i, dir, from, lean, power));
    });
    _x
      ..x = -dir * 22
      ..v = dir * 190
      ..to = 0;
    _y.x = _y.to = 0;
    _size
      ..x = .9
      ..v = 3
      ..to = 1;
    _deal
      ..x = 1
      ..to = 0;
    wake();
    if (power == 0) return;
    final w = _card.width, h = _card.height, c = _mid + from * .6, f = front.sized(power);
    shout(c, true);
    f
      ..dryBrushFangs(c - Offset(dir * w * .3, 0), h: h * .92, dir: dir, len: 150, life: .28)
      ..windRibbon(c + Offset(dir * w * .4, h * .24), len: 140, ang: right ? -.18 : pi + .18, curl: dir, thick: 11, life: .36)
      ..ticks(_mid + Offset(dir * w * .62, -h * .44), dir: right ? -.55 : -2.6, r: 6, len: 15, life: .32)
      ..ticks(_mid + Offset(dir * w * .62, h * .44), dir: right ? .55 : 2.6, n: 2, r: 6, len: 13, life: .3)
      ..sfx('hyun', _mid + Offset(dir * 20, -h / 2 - 34), or: _mid + Offset(dir * 26, -h * .3), size: 128, rot: dir * -.14, life: .5);
    rear.sized(power).windRibbon(c + Offset(-dir * w * .62, -h * .24), len: 96, ang: right ? .14 : pi - .14, curl: -dir, thick: 8.5, life: .32);
    // To the right it is opened, which deserves more than being put aside.
    if (right) {
      rear.sized(power).burst(_mid + Offset(w * .16, 0), r: h * .74, spikes: 17, life: .36);
      after(.16, () => front.kira(_mid + Offset(w * .5 + 12, -h * .4), r: 15, life: .7));
    }
    after(.095, () {
      front
        ..wob(_mid - Offset(w / 2 + 12, 0), dir: -1, r: 14, life: .35)
        ..wob(_mid + Offset(w / 2 + 12, 0), r: 14, life: .35)
        ..puff(_mid + Offset(-dir * w * .44, h * .47), size: 9, n: 4, v: Offset(-dir * 26, 6), life: .6)
        ..puff(_mid + Offset(dir * w * .4, h * .49), size: 6, n: 3, v: Offset(dir * 20, 4), life: .5);
    });
  }

  double get _lean => (_x.x * .09).clamp(-15.0, 15.0);

  /// Nobody lays cards down quite straight.
  static double _crooked(int i) => (i * 7 % 5 - 2) * .7;

  Matrix4 _pose(int i) {
    final depth = max(0.0, i - _top + _deal.x), pull = _drag ? clamp01(_x.x.abs() / 160) : 0.0;
    if (i > _top) {
      final z = max(0.0, min(2.0, depth) - pull * .8);
      return Matrix4.translationValues(0, z * _card.height * .066, 0)
        ..rotateZ(_crooked(i) * min(1, z) * pi / 180)
        ..scaleByDouble(1 - z * .05, 1 - z * .05, 1, 1);
    }
    final v = _drag ? _speed * 34 : _x.v.abs(), wide = 1 + min(.16, v * .00022), s = _size.x * (1 - max(0, _deal.x) * .05);
    return Matrix4.translationValues(_x.x, _y.x, 0)
      ..rotateZ(_lean * pi / 180)
      ..scaleByDouble(s * wide, s / sqrt(wide), 1, 1);
  }

  Matrix4 _flight(_Thrown g) {
    final k = clamp01(g.t / _life), p = out(k), s = 1 - inn(span(k, .4, 1)), way = 150 + _card.width * .5;
    return Matrix4.translationValues(g.from.dx + g.dir * p * way, g.from.dy - sin(p * pi) * 14, 0)
      ..rotateZ((lerp(g.lean, g.dir * 6, min(1, k * 4)) + g.dir * p * 9) * pi / 180)
      ..multiply(Matrix4.skewX(-g.dir * 14 * p * pi / 180))
      ..scaleByDouble((1 + .18 * min(1, k * 6) + p * .22) * s, max(.02, (1 - .08 * min(1, k * 6) - p * .3) * s), 1, 1);
  }

  Widget _lay(BuildContext context, int i, Matrix4 Function() pose, {bool top = false, bool shadow = true}) {
    final c = context.c, p = colors, r = BorderRadius.circular(14);
    return Positioned.fill(
      key: ValueKey(i),
      child: IgnorePointer(
        ignoring: !top,
        child: ExcludeSemantics(
          excluding: !top,
          child: ListenableBuilder(
            listenable: frame,
            builder: (context, child) => Transform(transform: pose(), alignment: Alignment.center, child: child),
            child: RepaintBoundary(
              child: Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
                DecoratedBox(
                  decoration: BoxDecoration(color: c.surface3, borderRadius: r, boxShadow: shadow ? [BoxShadow(color: c.dark ? p.deep : p.shade, offset: const Offset(4.5, 5.5))] : null),
                  position: DecorationPosition.background,
                  child: ClipRRect(borderRadius: r, child: FittedBox(fit: BoxFit.cover, child: SizedBox.fromSize(size: d.size, child: d.card(context, i)))),
                ),
                IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(borderRadius: r, border: Border.all(color: mangaInk(c, p), width: 2.4)))),
                if (top) ...[_stamp(context, false), _stamp(context, true)],
              ]),
            ),
          ),
        ),
      ),
    );
  }

  /// What would happen, stamped on the card while it is pulled.
  Widget _stamp(BuildContext context, bool right) {
    final say = right ? d.right : d.left, c = context.c, p = colors;
    if (say == null) return const SizedBox();
    return Positioned(
      top: 12,
      left: right ? -8 : null,
      right: right ? null : -8,
      child: ExcludeSemantics(
        child: ListenableBuilder(
          listenable: frame,
          builder: (context, child) {
            final s = (_x.x > 0) == right ? _mark.x : 0.0;
            return Transform(transform: Matrix4.rotationZ(right ? -.13 : .13)..scaleByDouble(max(.001, s), max(.001, s), 1, 1), alignment: Alignment.center, child: Visibility(visible: s > .05, maintainState: true, maintainAnimation: true, maintainSize: true, child: child!));
          },
          child: Container(
            constraints: BoxConstraints(maxWidth: _card.width),
            padding: const EdgeInsets.fromLTRB(12, 5, 12, 6),
            decoration: BoxDecoration(color: right ? role.main(c) : c.surface, borderRadius: BorderRadius.circular(9), border: Border.all(color: p.night && right ? p.ink : mangaInk(c, p), width: 2.4), boxShadow: [BoxShadow(color: p.night ? p.deep : p.ink, offset: const Offset(2.5, 3))]),
            child: Text(say, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.titleM.copyWith(color: right ? role.onMain(c) : c.text, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
    );
  }

  Widget _button(BuildContext context, bool right) {
    final say = right ? d.right! : d.left!, c = context.c, p = colors, on = !_over, ink = on ? (right ? role.onMain(c) : c.text) : c.text3;
    return Flexible(
      child: Semantics(
        button: true,
        enabled: on,
        child: LiveTap(
          radius: 14,
          role: role,
          onTap: on ? () => _throw(right) : null,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 64),
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
            decoration: mangaCard(c, p, radius: 14, shadow: const Offset(2.5, 3), fill: on ? (right ? role.main(c) : null) : c.surface2, edge: on ? null : c.line, flat: !on),
            child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              if (!right) ...[A4Icon(A4Icons.arrowLeft, size: 18, color: ink), const SizedBox(width: 6)],
              Flexible(child: Text(say, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: T.labelL.copyWith(color: ink, fontWeight: FontWeight.w700))),
              if (right) ...[const SizedBox(width: 6), RotatedBox(quarterTurns: 2, child: A4Icon(A4Icons.arrowLeft, size: 18, color: ink))],
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, room) {
        final low = d.left == null && d.right == null ? 0 : 26 + 40 * max(1, MediaQuery.textScalerOf(context).scale(14) / 14); // two lines of words
        _card = d.size * min(1, max(40, room.maxHeight - low) / (d.size.height * 1.1)).clamp(0, max(.1, room.maxWidth / d.size.width)).toDouble();
        return _whole(context);
      });

  Widget _whole(BuildContext context) {
    final c = context.c, r = BorderRadius.circular(14);
    final pile = SizedBox(
      width: _card.width,
      height: _card.height * 1.1,
      child: Align(
        alignment: Alignment.topCenter,
        child: SizedBox.fromSize(
          size: _card,
          child: Stack(clipBehavior: Clip.none, children: [
            if (_top + 1 >= d.count) Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(borderRadius: r, border: Border.all(color: c.line, width: 2)), child: Center(child: d.end ?? A4Icon(A4Icons.check, size: 40, color: c.text3)))),
            for (var i = min(_top + 3, d.count - 1); i >= _top; i--) _lay(context, i, () => _pose(i), top: i == _top, shadow: i == _top || i == min(_top + 2, d.count - 1)),
            for (final g in _gone) _lay(context, g.index, () => _flight(g), shadow: false),
          ]),
        ),
      ),
    );
    final deck = Semantics(
      container: true,
      value: _over ? null : '${_top + 1} / ${d.count}',
      customSemanticsActions: _over ? null : {if (d.left != null) CustomSemanticsAction(label: d.left!): () => _throw(false), if (d.right != null) CustomSemanticsAction(label: d.right!): () => _throw(true)},
      child: FocusableActionDetector(
        enabled: !_over,
        mouseCursor: _over ? MouseCursor.defer : SystemMouseCursors.grab,
        onShowFocusHighlight: (v) => setState(() => _ring = v),
        shortcuts: const {SingleActivator(LogicalKeyboardKey.arrowLeft): _Go(false), SingleActivator(LogicalKeyboardKey.arrowRight): _Go(true)},
        actions: {
          _Go: CallbackAction<_Go>(onInvoke: (i) => _throw(i.right)),
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _throw(true)),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _over ? null : () => _throw(true),
          onHorizontalDragStart: _over ? null : _begin,
          onHorizontalDragUpdate: _over ? null : _pull,
          onHorizontalDragEnd: _over ? null : _drop,
          onHorizontalDragCancel: _over ? null : () => _drag ? _settle() : null,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: _ring ? c.accent : const Color(0x00000000), width: 3, strokeAlign: 3)),
            child: pile,
          ),
        ),
      ),
    );
    return staged(Column(mainAxisSize: MainAxisSize.min, children: [
      deck,
      if (d.left != null || d.right != null) ...[
        const SizedBox(height: 10),
        Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
          if (d.left != null) _button(context, false),
          if (d.left != null && d.right != null) const SizedBox(width: 12),
          if (d.right != null) _button(context, true),
        ]),
      ],
    ]));
  }
}

class _Go extends Intent {
  const _Go(this.right);
  final bool right;
}
