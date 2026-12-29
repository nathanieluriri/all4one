import 'dart:math';

import 'package:flutter/services.dart' show LogicalKeyboardKey, TextInputAction;

import '../../data/lang.dart';
import '../../ui/widgets.dart' show InputDecoration, TextField;
import '../kit.dart';
import 'small.dart';

final mangaCommand = Control(
  Style.manga,
  'command',
  words: ['bashi', 'supa', 'don'],
  skins: [Skin<FindData>(MangaCommand.new)],
  film: Film(
    (toy) {
      const all = [Option('Alice in Wonderland', sub: 'Lewis Carroll'), Option('The Time Machine', sub: 'H. G. Wells'), Option('Treasure Island', sub: 'R. L. Stevenson')];
      final q = toy.text.text.toLowerCase(), found = [for (final o in all) if (o.label.toLowerCase().contains(q)) o];
      return FindData(FieldData(toy.text, hint: t('motion.film.search'), role: toy.role), found, toy.index, (i) => toy
        ..index = i
        ..count += 1);
    },
    acts: [
      ...tap(.05, x: .5, y: .1, hold: .05),
      (.9, (f) => f.toy.index = 1),
      ...tap(1.75, x: .4, y: .6, hold: .1),
    ],
    start: (toy) => toy.index = 0,
    shots: const [0, .14, .18, .26, .38, .94, 1, 1.1, 1.2, 1.88, 1.94, 2.05, 2.2, 2.5],
    size: const Size(360, 390),
    width: 272,
  ),
);

/// A search field with what it found, on one card. It slams onto the page when the field is entered, a blade goes round
/// the row that the arrow keys pick, and the row that is opened goes off.
class MangaCommand extends StatefulWidget {
  const MangaCommand(this.data, {super.key});
  final FindData data;
  @override
  State<MangaCommand> createState() => _MangaCommandState();
}

class _MangaCommandState extends State<MangaCommand> with FxControl {
  final _squash = Spring(1, 460, 17), _pop = Spring(1, 340, 14), _tilt = Spring(0, 280, 12), _nudge = Spring(0, 420, 14);
  late final FocusNode _own = FocusNode();
  final _keys = <int, GlobalKey>{};
  late int _at = d.index;
  int _hit = -1, _go = 0;
  bool _in = false;
  double _t = 0;

  FindData get d => widget.data;
  FocusNode get _focus => d.field.focus ?? _own;
  @override
  FxRole get role => d.field.role;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_entered);
  }

  @override
  void didUpdateWidget(MangaCommand old) {
    super.didUpdateWidget(old);
    if (old.data.field.focus != d.field.focus) {
      (old.data.field.focus ?? _own).removeListener(_entered);
      _focus.addListener(_entered);
    }
    if (d.index != old.data.index && d.index != _at) {
      _at = d.index;
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _cut() : null);
    } else if (d.options.length != old.data.options.length) {
      _at = d.index;
      _hit = -1;
      _nudge.x = 3;
    }
    if (_at >= d.options.length) _at = d.options.length - 1;
    if (d.busy || d.options.length != old.data.options.length) wake();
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
    var rests = true;
    for (final s in [_squash, _pop, _tilt, _nudge]) {
      s.step(dt);
      rests &= s.rests;
    }
    return !rests || (d.busy && lively);
  }

  /// A wide card must not swing as far as a small one.
  double get _calm => min(1.0, 300 / max(1, max(box?.width ?? 300, box?.height ?? 300)));

  void _entered() {
    final now = _focus.hasFocus;
    setState(() {});
    if (now == _in) return;
    _in = now;
    if (!now) return;
    final power = strike('open'), s = box, u = _calm;
    if (power == 0 || s == null) return;
    Haptic.beat();
    _squash.x = 1 - .28 * u;
    _pop.x = 1 + .18 * u;
    _tilt.x = -3.2 * u * u * (rnd(1) < .5 ? 1 : -1);
    wake();
    // A card as large as the page is full of text. The lines stay behind it then and point at the field.
    final small = s.height < 300 && s.width < stage.size.width * .86, at = small ? s.center(Offset.zero) : Offset(s.width / 2, 24);
    (small ? front : rear).focusLines(at, rx: small ? s.width * .56 : min(s.width * .54, stage.size.width * .44), ry: small ? s.height * .6 : 70, outer: max(max(s.width, 270) * 1.48, stage.size.longestSide * 1.1), n: 56, life: .38);
    shout(at);
    for (final side in const [-1.0, 1.0]) {
      final low = small ? s.height * .86 : 48.0;
      front
        ..smokePlume(Offset(at.dx + side * s.width * .42, low), ang: side < 0 ? 2.52 : .62, startR: 8, len: 92, headR: 26, life: .44)
        ..puff(Offset(at.dx + side * s.width * .54, small ? s.height * .58 : 20), size: 9, n: 3, v: Offset(side * 26, -12), life: .42);
    }
    front.sfx('bashi', Offset(s.width / 2, -50), or: Offset(s.width / 2, small ? s.height + 44 : -50), size: small ? 152 : 118, rot: -.07, life: .42);
  }

  Rect? _row(int i) {
    final b = _keys[i]?.currentContext?.findRenderObject(), me = context.findRenderObject();
    return b is RenderBox && b.attached ? b.localToGlobal(Offset.zero, ancestor: me) & b.size : null;
  }

  void _step(int by) {
    if (d.options.isEmpty) return;
    setState(() => _at = _at < 0 ? (by > 0 ? 0 : d.options.length - 1) : (_at + by) % d.options.length);
    _cut();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Only the list of the card moves, never the page that the card stands on.
      final row = _keys[_at]?.currentContext;
      if (row != null && row.mounted) Scrollable.of(row).position.ensureVisible(row.findRenderObject()!, alignment: .5, duration: Duration(milliseconds: lively ? 120 : 0));
    });
  }

  /// A blade goes round the row that is picked now.
  void _cut() {
    Haptic.tick();
    final power = strike('step'), s = box, row = _row(_at), u = _calm;
    if (power == 0 || s == null || row == null) return;
    _tilt.x = 2.6 * u * u;
    _squash.x = 1 - .1 * u;
    wake();
    shout(row.center, true);
    front.slashWrap(row.center, Size(s.width, max(row.height * 2.3, 96)), life: .38, behind: rear, clear: Offset.zero & s);
    if (power >= 1 && freshWord()) front.sfx('supa', Offset(s.width * .74, -40), or: Offset(s.width * .74, s.height + 44), size: 132, rot: -.14, life: .42);
  }

  void _open(int i) {
    final row = _row(i);
    if (i < 0 || i >= d.options.length) return;
    d.onPick(i);
    if (!mounted) return;
    Haptic.beat();
    setState(() {
      _at = i;
      _hit = i;
    });
    final go = ++_go, power = strike('go'), s = box, u = _calm;
    after(lively ? .5 : 0, () => go == _go ? setState(() => _hit = -1) : null);
    if (power == 0 || s == null || row == null) return;
    _squash.x = 1 - .22 * u;
    _pop.x = 1 + .16 * u;
    _tilt.x = -3.8 * u * u;
    wake();
    final small = s.height < 300, mid = small ? s.center(Offset.zero) : row.center;
    shout(mid);
    rear.inkBurst(mid, r: min(s.width * .78, 240), spikes: 14, life: .46);
    front
      ..ticks(Offset(-2, row.center.dy), dir: pi, n: 3, r: 8, len: 17, fan: .5, life: .36)
      ..ticks(Offset(s.width + 2, row.center.dy), dir: 0, n: 3, r: 8, len: 17, fan: .5, life: .36)
      ..shards(Offset(s.width * .5, row.bottom), n: 5, speed: 150, size: 6.5, dir: pi / 2, arc: 2.4, grav: 380, life: .55)
      ..sfx('don', Offset(s.width * .84, row.bottom + 34), or: Offset(s.width * .84, row.top - 40), size: 140, rot: -.09, life: .62);
    after(.09, () {
      front.donut(Offset(s.width * .9, -26), r: 24, v: const Offset(18, -26), life: .85, tilt: .16);
      after(.06, () => front.donut(Offset(s.width * .7, -8), r: 14, v: const Offset(12, -18), life: .75, tilt: .12));
    });
  }

  void _enter() {
    if (d.busy || d.options.isEmpty || _at < 0) return d.field.onSubmit?.call(d.field.controller.text);
    _open(_at);
  }

  void _clear() {
    d.field.controller.clear();
    d.field.onChanged?.call('');
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, p = colors, ink = mangaInk(c, p), n = d.options.length;
    final below = d.child == null ? (n == 0 ? null : _list(c, p)) : Flexible(child: d.child!);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => _step(1),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => _step(-1),
      },
      child: staged(ListenableBuilder(
        listenable: frame,
        builder: (context, child) => Transform(
          transform: Matrix4.rotationZ(_tilt.x * pi / 180)..scaleByDouble((1 + (1 - _squash.x) * .2) * _pop.x, _squash.x * _pop.x, 1, 1),
          alignment: Alignment.center,
          transformHitTests: false,
          child: child,
        ),
        child: Container(
          decoration: mangaCard(c, p, radius: 16, shadow: const Offset(4, 5)),
          foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: ink, width: 2)),
          padding: const EdgeInsets.all(2),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _bar(c, p),
              if (below != null || d.note != null) Container(height: 2, color: ink),
              if (d.note != null)
                Semantics(
                  liveRegion: true,
                  child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 4), child: Text(d.note!, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.labelM.copyWith(color: c.text2))),
                ),
              ?below,
            ]),
          ),
        ),
      )),
    );
  }

  Widget _bar(A4Colors c, FxColors p) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(children: [
          const SizedBox(width: 14),
          ListenableBuilder(
            listenable: frame,
            builder: (context, child) => Transform.translate(
              offset: d.busy && lively ? Offset(cos(_t * 8) * 2.6, sin(_t * 8) * 2.2) : Offset(0, _nudge.x),
              child: child,
            ),
            child: A4Icon(A4Icons.search, size: 20, color: _in ? role.main(c) : c.text2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              label: d.field.label,
              child: TextField(
                controller: d.field.controller,
                focusNode: _focus,
                autofocus: d.field.auto,
                cursorColor: role.main(c),
                style: T.bodyL.copyWith(color: c.text),
                textInputAction: TextInputAction.search,
                onChanged: d.field.onChanged,
                onEditingComplete: _enter,
                decoration: InputDecoration.collapsed(hintText: d.field.hint, hintStyle: T.bodyL.copyWith(color: c.text3)),
              ),
            ),
          ),
          ListenableBuilder(
            listenable: d.field.controller,
            builder: (context, _) => d.field.controller.text.isEmpty
                ? const SizedBox(width: 14)
                : Touch(label: t('common.clear'), radius: 12, onTap: _clear, child: SizedBox.square(dimension: 46, child: Center(child: A4Icon(A4Icons.x, size: 18, color: c.text2)))),
          ),
        ]),
      );

  Widget _list(A4Colors c, FxColors p) => Flexible(
        child: ListView.builder(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          itemCount: d.options.length,
          itemBuilder: (context, i) => _tile(c, p, i),
        ),
      );

  Widget _tile(A4Colors c, FxColors p, int i) {
    final o = d.options[i], hit = i == _hit, on = i == _at;
    final fill = hit ? mangaInk(c, p) : (on ? role.main(c) : null), text = hit ? (c.dark ? c.inverse : p.fill) : (on ? role.onMain(c) : c.text), soft = hit || on ? text : c.text2;
    return Touch(
      key: _keys[i] ??= GlobalKey(),
      label: [o.label, ?o.sub, if (o.count != null) '${o.count}'].join(', '),
      selected: on,
      radius: 8,
      onTap: () => _open(i),
      child: Container(
        constraints: const BoxConstraints(minHeight: 46),
        decoration: BoxDecoration(color: fill, border: i == 0 || on || i - 1 == _at ? null : Border(top: BorderSide(color: c.lineStrong, width: 1.4))),
        padding: const EdgeInsets.fromLTRB(14, 7, 12, 7),
        child: Row(children: [
          if (o.icon != null) ...[A4Icon(o.icon!, size: 20, color: soft), const SizedBox(width: 12)],
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(
                TextSpan(children: _marked(o, text, on || hit ? text : role.main(c))),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: T.labelL.copyWith(color: text, fontWeight: o.mark == null ? FontWeight.w600 : FontWeight.w400),
              ),
              if (o.sub != null) Text(o.sub!, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.bodyS.copyWith(color: soft)),
            ]),
          ),
          if (o.count != null) Padding(padding: const EdgeInsets.only(left: 10), child: Text('${o.count}', style: T.labelM.copyWith(color: soft))),
          if (on) Padding(padding: const EdgeInsets.only(left: 10), child: CustomPaint(size: const Size(27, 23), painter: _Return(text, hit ? role.main(c) : (c.dark ? c.surface3 : c.surface), hit ? role.onMain(c) : c.text))),
        ]),
      ),
    );
  }

  /// What was looked for stands out in what was found.
  static List<TextSpan> _marked(Option o, Color plain, Color tone) {
    final s = o.label;
    if (o.mark case (final a, final b)) {
      final from = a.clamp(0, s.length), to = b.clamp(from, s.length);
      return [TextSpan(text: s.substring(0, from)), TextSpan(text: s.substring(from, to), style: TextStyle(color: tone, fontWeight: FontWeight.w800)), TextSpan(text: s.substring(to))];
    }
    return [TextSpan(text: s)];
  }
}

/// The key that opens the row.
class _Return extends CustomPainter {
  _Return(this.edge, this.face, this.ink);
  final Color edge, face, ink;
  @override
  void paint(Canvas c, Size s) {
    final key = RRect.fromRectAndRadius((Offset.zero & s).deflate(1), const Radius.circular(6));
    c
      ..drawRRect(key, flat(face))
      ..drawRRect(key, pen(edge, 2))
      ..drawPath(
          Path()
            ..moveTo(18, 7)
            ..lineTo(18, 13)
            ..lineTo(9, 13)
            ..moveTo(12, 9.6)
            ..lineTo(8.6, 13)
            ..lineTo(12, 16.4),
          pen(ink, 2));
  }

  @override
  bool shouldRepaint(_Return old) => old.edge != edge || old.face != face || old.ink != ink;
}
