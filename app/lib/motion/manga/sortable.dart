import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart';

import '../../data/lang.dart';
import '../kit.dart';

final mangaSortable = Control(
  Style.manga,
  'sortable',
  words: ['fuwa', 'gachan'],
  skins: [Skin<SortData>(MangaSortable.new)],
  film: Film(
    _film,
    acts: [
      (.05, (f) => f.down(.09, .17)),
      for (var i = 1; i <= 24; i++) (.12 + i / 60, (f) => f.move(.09 + .1 * i / 24, .17 + .7 * _soft(i / 24))),
      (.68, (f) => f.up()),
    ],
    shots: const [0, .2, .28, .34, .42, .52, .64, .7, .74, .8, .92, 1.2],
    show: (context, toy) => MangaSortable(_film(toy, MediaQuery.textScalerOf(context).scale(50))),
    size: const Size(380, 330),
    width: 254,
  ),
);

double _soft(double t) => t * t * (3 - 2 * t);
final _orders = Expando<List<int>>();

String _name(int i) => t('motion.film.${const ['allBooks', 'comics', 'toRead'][i]}');

SortData _film(Toy toy, [double height = 50]) {
  final order = _orders[toy] ??= [0, 1, 2];
  return SortData([
    for (final i in order)
      (
        id: i,
        label: _name(i),
        child: Builder(
          builder: (context) => Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_name(i), maxLines: 1, style: T.titleS.copyWith(color: context.c.text)),
            Text(t('common.books', {'n': const [48, 12, 9][i]}), maxLines: 1, style: T.bodyS.copyWith(color: context.c.text2)),
          ]),
        ),
      ),
  ], (from, to) {
    order.insert(to, order.removeAt(from));
    toy.count++;
  }, height: max(50, height), role: toy.role);
}

class _Row {
  _Row(double at) : y = Spring(at, 420, 24);
  final Spring y;
  final x = Spring(0, 440, 22), lean = Spring(0, 360, 17), squash = Spring(1, 500, 16), lift = Spring(0, 520, 26);
  late final all = [y, x, lean, squash, lift];
}

/// Rows that are lifted by their grip, or by holding them anywhere. Brackets show where the lifted one would land, the
/// others hop out of its way, and it is slammed into its place with steam on both sides. Near the edge of a page that
/// scrolls, the page moves on.
class MangaSortable extends StatefulWidget {
  const MangaSortable(this.data, {super.key});
  final SortData data;
  @override
  State<MangaSortable> createState() => _MangaSortableState();
}

class _MangaSortableState extends State<MangaSortable> with FxControl {
  final _rows = <Object, _Row>{};
  final _slot = Spring(0, 900, 52), _aim = Spring(0, 520, 20);
  Object? _held, _front, _ring;
  bool _lifted = false;
  int? _pointer;
  int _from = 0, _over = 0;
  double _grab = 0, _speed = 0, _wind = 1;
  Offset _down = Offset.zero, _at = Offset.zero;

  SortData get d => widget.data;
  double get _h => d.height;
  @override
  FxRole get role => d.role;
  int _index(Object id) => d.rows.indexWhere((r) => r.id == id);

  @override
  void initState() {
    super.initState();
    for (final (i, r) in d.rows.indexed) {
      _rows[r.id] = _Row(i * _h);
    }
  }

  @override
  void didUpdateWidget(MangaSortable old) {
    super.didUpdateWidget(old);
    final here = {for (final r in d.rows) r.id};
    _rows.removeWhere((id, _) => !here.contains(id));
    if (_held != null && !here.contains(_held)) _forget();
    for (final (i, r) in d.rows.indexed) {
      _rows.putIfAbsent(r.id, () => _Row(i * _h)..squash.x = .5);
    }
    if (old.data.height != d.height) {
      for (final (i, r) in d.rows.indexed) {
        _rows[r.id]!.y.x = i * _h;
      }
    }
    _place();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_escape);
    super.dispose();
  }

  /// Sends every row where it belongs now.
  void _place() {
    for (final (i, r) in d.rows.indexed) {
      if (r.id == _held && _lifted) continue;
      var to = i;
      if (_lifted) {
        if (i > _from && i <= _over) to--;
        if (i < _from && i >= _over) to++;
      }
      _rows[r.id]!.y.to = to * _h;
    }
    wake();
  }

  @override
  bool move(double dt) {
    if (_lifted) _carry(dt);
    _wind += dt;
    var busy = _lifted;
    for (final e in _rows.entries) {
      for (final s in e.value.all) {
        s.step(dt);
        busy |= !s.rests;
      }
    }
    for (final s in [_slot, _aim]) {
      s.step(dt);
      busy |= !s.rests;
    }
    return busy;
  }

  // ---------------------------------------------------------------- the hand

  Offset _local(Offset global) => (context.findRenderObject()! as RenderBox).globalToLocal(global);

  void _take(Object id, Offset global) {
    if (_held != null) return;
    _held = id;
    _from = _over = _index(id);
    _down = _at = global;
    _grab = _local(global).dy - _rows[id]!.y.x;
    _rows[id]!.squash.to = .95;
    Haptic.tick();
    wake();
  }

  void _drag(Offset global) {
    if (_held == null) return;
    _speed = lerp(_speed, global.dy - _at.dy, .5);
    _at = global;
    if (!_lifted && (global - _down).distance >= 4) _lift();
    if (_lifted) wake();
  }

  void _lift() {
    HardwareKeyboard.instance.addHandler(_escape);
    final r = _rows[_held]!, s = context.size!, y = r.y.x + _h / 2;
    setState(() {
      _lifted = true;
      _front = _held;
    });
    r
      ..squash.to = 1
      ..lift.to = 1;
    _slot.x = _slot.to = _from * _h;
    _aim
      ..x = 0
      ..to = 1;
    Haptic.beat();
    if (strike() == 0) return;
    front.sfx('fuwa', Offset(s.width * .62, r.y.x - 26), or: Offset(s.width * .62, r.y.x + _h + 26), size: 84, rot: -.08, life: .42);
    front
      ..puff(Offset(s.width * .06, y - _h * .3), size: 9, n: 4, v: const Offset(-22, -14), life: .42)
      ..puff(Offset(s.width * .95, y + _h * .26), size: 8, n: 4, v: const Offset(20, -8), life: .42);
  }

  double _turn(double degrees) => degrees * min(1, 250 / max(1, box?.width ?? 250));

  /// The lifted row under the finger, also while the page below it scrolls.
  void _carry(double dt) {
    final id = _held, r = _rows[id];
    if (r == null || box == null) return;
    _scroll(dt);
    final last = d.rows.length - 1, y = (_local(_at).dy - _grab).clamp(-18.0, last * _h + 18);
    r
      ..y.x = r.y.to = y
      ..x.x = r.x.to = ((_at.dx - _down.dx) * .16).clamp(-14.0, 14.0)
      ..lean.to = _turn((-3.6 + _speed * .3).clamp(-9.5, 5.5));
    _speed *= .9;
    final over = (y / _h).round().clamp(0, last);
    if (over == _over) return;
    final dir = over > _over ? 1.0 : -1.0, passed = over - (dir > 0 ? 0 : -1);
    _over = over;
    _slot.to = over * _h;
    _place();
    Haptic.tick();
    for (final (i, q) in d.rows.indexed) {
      if (q.id == id || (_rows[q.id]!.y.to - _rows[q.id]!.y.x).abs() < _h * .4) continue;
      _rows[q.id]!.lean.x = _turn(dir * -8) * (i.isEven ? 1 : .8);
    }
    if (!lively || _wind < .05) return;
    _wind = 0;
    final w = box!.width, mid = (passed + (dir > 0 ? -.5 : .5)) * _h, big = front.sized(.62 + min(.5, _speed.abs() / 26));
    big
      ..windRibbon(Offset(w * .06, mid + 12), len: 116, ang: dir * 2.65, curl: -.7 * dir, thick: 8.5, life: .3)
      ..windRibbon(Offset(w * .92, mid - 8), len: 108, ang: dir * .45, curl: .8 * dir, thick: 8.5, life: .3);
  }

  void _scroll(double dt) {
    final view = Scrollable.maybeOf(context), port = view?.context.findRenderObject();
    if (view == null || port is! RenderBox || !port.hasSize || axisDirectionToAxis(view.axisDirection) != Axis.vertical) return;
    final top = port.localToGlobal(Offset.zero).dy, y = _at.dy - top, edge = min(72.0, port.size.height * .2), pos = view.position;
    final by = y < edge ? y - edge : (y > port.size.height - edge ? y - port.size.height + edge : 0.0);
    if (by == 0) return;
    final to = (pos.pixels + (by / edge).clamp(-1.0, 1.0) * 760 * dt).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    if (to != pos.pixels) pos.jumpTo(to);
  }

  void _drop() {
    // The last move of a quick hand may have come after the last picture.
    if (_lifted) _carry(0);
    final id = _held, from = _from, to = _over, up = _lifted, hard = _speed.abs();
    if (id == null) return;
    final r = _rows[id]!;
    _forget();
    r.squash.to = 1;
    if (!up || to == from) {
      if (up) {
        r.squash.x = .9;
        final s = context.size!;
        front.puff(Offset(s.width * .06, (to + .9) * _h), size: 6, n: 3, v: const Offset(-18, 0), life: .4);
      }
      return _place();
    }
    _put(from, to);
    if (!mounted) return;
    _slam(id, to, .78 + min(.34, (to - from).abs() * .08 + hard * .01));
  }

  /// The new order comes with the next build. If the owner wants none, all goes back then.
  void _put(int from, int to) {
    final r = _rows[d.rows[from].id]!;
    d.onMove(from, to);
    if (!mounted) return;
    r.y.to = to * _h;
    wake();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted && !_lifted ? _place() : null);
  }

  void _forget() {
    HardwareKeyboard.instance.removeHandler(_escape);
    final r = _rows[_held];
    r?.lean.to = 0;
    r?.x.to = 0;
    r?.lift.to = 0;
    _aim.to = 0;
    _held = _pointer = null;
    if (mounted) setState(() => _lifted = false);
  }

  bool _escape(KeyEvent e) {
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.escape || !_lifted) return false;
    _forget();
    _place();
    return true;
  }

  void _slam(Object id, int to, double power) {
    final r = _rows[id]!, s = context.size!, mid = Offset(s.width / 2, (to + .5) * _h);
    Haptic.beat();
    r.squash.x = .74;
    r.y.v = (r.y.to - r.y.x) * 16;
    wake();
    final hit = strike();
    if (hit == 0) return;
    for (final q in _rows.values) {
      // Its neighbours feel it.
      if (q != r && ((q.y.to / _h).round() - to).abs() == 1) q.squash.x = .93;
    }
    shout(mid);
    // On a narrow page there is no room beside the row, so the steam starts further in.
    final left = spot?.dx ?? 0, room = min(left, stage.size.width - left - s.width), f = front.sized(power);
    f
      ..mechaExhaust(mid, halfW: s.width / 2 - 2 - max(0, 62 - room), halfH: _h * .36, life: .42)
      ..yutaponCubes(Offset(mid.dx, (to == d.rows.length - 1 ? mid.dy : s.height - _h / 2) + _h * .62), n: 5, speed: 150, size: 12, life: .5, grav: 260, spread: s.width * .26, dir: 1.55, arc: 1.4, focal: 175)
      // Over the whole list, since every row of it is there to be read.
      ..sfx('gachan', Offset(s.width * .7, -40), or: Offset(s.width * .7, s.height + 40), size: 146, rot: -.07, life: .46);
    // Up only where no row has to be read.
    if (to == 0) f.yutaponCubes(mid - Offset(0, _h * .62), n: 4, speed: 165, size: 12, life: .5, grav: 240, spread: s.width * .24, dir: -1.55, arc: 1.4, focal: 175);
    after(.34, () {
      final x = min(12.0, room);
      front
        ..kira(mid + Offset(s.width / 2 + x - 2, -16), r: 17, life: .85)
        ..kira(mid + Offset(s.width / 2 + min(24.0, room), 8), r: 9.5, life: .72)
        ..kira(mid + Offset(-s.width / 2 - x + 2, 18), r: 13, life: .78);
    });
  }

  /// One place up or down, from the keyboard or a screen reader.
  void _nudge(Object id, int by) {
    final from = _index(id), to = from + by;
    if (_lifted || by == 0) return;
    final r = _rows[id]!;
    if (to < 0 || to >= d.rows.length) {
      r.squash.x = .92;
      return wake();
    }
    final other = _rows[d.rows[to].id]!;
    setState(() => _front = id);
    _put(from, to);
    if (!mounted) return;
    r
      ..lift.x = .9
      ..lean.x = _turn(-5);
    other.lean.x = _turn(by.sign * -8);
    wake();
    _show(to);
    after(.1, () => _index(id) == to ? _slam(id, to, .7) : null);
  }

  /// Moves the page until the place at [to] can be seen, as there is no finger to do it.
  void _show(int to) {
    final view = Scrollable.maybeOf(context), port = view?.context.findRenderObject();
    if (view == null || port is! RenderBox || !port.hasSize) return;
    final top = (context.findRenderObject()! as RenderBox).localToGlobal(Offset(0, to * _h), ancestor: port).dy, low = top + _h - port.size.height, pos = view.position;
    final by = top < 12 ? top - 12 : max(0.0, low + 12);
    if (by == 0) return;
    final at = (pos.pixels + by).clamp(pos.minScrollExtent, pos.maxScrollExtent);
    lively ? pos.animateTo(at, duration: const Duration(milliseconds: 160), curve: Curves.easeOut) : pos.jumpTo(at);
  }

  // ---------------------------------------------------------------- the look

  @override
  Widget build(BuildContext context) {
    final n = d.rows.length, last = _lifted ? _held : _front;
    final rows = [for (final (i, r) in d.rows.indexed) if (r.id != last) _row(context, i), if (_index(last ?? Object()) case final i when i >= 0) _row(context, i)];
    return SizedBox(
      height: n * _h,
      child: Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(child: staged(const SizedBox.expand())),
        ...rows.take(max(0, rows.length - (_lifted ? 1 : 0))),
        if (_lifted) Positioned(key: const ValueKey(#brackets), left: 0, right: 0, top: 0, height: _h, child: IgnorePointer(child: CustomPaint(painter: _Target(this, context.c.dark ? colors.accent : colors.deep)))),
        if (_lifted) rows.last,
      ]),
    );
  }

  Widget _row(BuildContext context, int i) {
    final (:id, :label, :child) = d.rows[i];
    final r = _rows[id]!, c = context.c, p = colors, say = WidgetsLocalizations.of(context), n = d.rows.length;
    final grip = Semantics(
      container: true,
      label: '$label, ${i + 1} / $n',
      customSemanticsActions: {
        if (i > 0) CustomSemanticsAction(label: say.reorderItemUp): () => _nudge(id, -1),
        if (i > 0) CustomSemanticsAction(label: say.reorderItemToStart): () => _nudge(id, -i),
        if (i < n - 1) CustomSemanticsAction(label: say.reorderItemDown): () => _nudge(id, 1),
        if (i < n - 1) CustomSemanticsAction(label: say.reorderItemToEnd): () => _nudge(id, n - 1 - i),
      },
      child: FocusableActionDetector(
        mouseCursor: _lifted ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
        onShowFocusHighlight: (v) => setState(() => _ring = v ? id : (_ring == id ? null : _ring)),
        shortcuts: const {SingleActivator(LogicalKeyboardKey.arrowUp): _Shift(-1), SingleActivator(LogicalKeyboardKey.arrowDown): _Shift(1)},
        actions: {_Shift: CallbackAction<_Shift>(onInvoke: (e) => _nudge(id, e.by))},
        // The grip is for nothing else, so it takes the finger at once and the page can't scroll away with it.
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: {EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(EagerGestureRecognizer.new, (_) {})},
          child: Listener(
            onPointerDown: (e) {
              if (_held != null || e.buttons > 1) return;
              _pointer = e.pointer;
              _take(id, e.position);
            },
            onPointerMove: (e) => e.pointer == _pointer ? _drag(e.position) : null,
            onPointerUp: (e) => e.pointer == _pointer ? _drop() : null,
            onPointerCancel: (e) {
              if (e.pointer != _pointer) return;
              _forget();
              _place();
            },
            child: SizedBox(width: 48, child: CustomPaint(painter: _Grip(c.dark ? c.text2 : p.ink), child: const SizedBox.expand())),
          ),
        ),
      ),
    );
    final card = RepaintBoundary(
      child: CustomPaint(
        painter: _Card(r, this, c.dark ? c.surface3 : c.surface, mangaInk(c, p), c.dark ? p.deep : p.shade, _ring == id ? c.accent : null),
        child: Padding(padding: const EdgeInsets.fromLTRB(6, 5, 10, 7), child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [grip, Expanded(child: child)])),
      ),
    );
    return Positioned(
      key: ValueKey(id),
      left: 0,
      right: 0,
      top: 0,
      height: _h,
      child: ListenableBuilder(
        listenable: frame,
        builder: (context, child) => Transform(
          transform: Matrix4.translationValues(r.x.x, r.y.x, 0)
            ..rotateZ(r.lean.x * pi / 180)
            ..scaleByDouble((1 + (1 - r.squash.x) * .16) * (1 + .025 * r.lift.x), r.squash.x * (1 + .025 * r.lift.x), 1, 1),
          alignment: Alignment.center,
          child: child,
        ),
        child: RawGestureDetector(
          gestures: {
            // Anywhere else a finger has to rest first, and a mouse has to pull.
            LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
              () => LongPressGestureRecognizer(duration: const Duration(milliseconds: 320), supportedDevices: {PointerDeviceKind.touch, PointerDeviceKind.stylus}),
              (g) => g
                ..onLongPressStart = ((e) {
                  _take(id, e.globalPosition);
                  _lift();
                })
                ..onLongPressMoveUpdate = ((e) => _drag(e.globalPosition))
                ..onLongPressEnd = ((_) => _drop()),
            ),
            VerticalDragGestureRecognizer: GestureRecognizerFactoryWithHandlers<VerticalDragGestureRecognizer>(
              () => VerticalDragGestureRecognizer(supportedDevices: {PointerDeviceKind.mouse}),
              (g) => g
                ..onStart = ((e) => _take(id, e.globalPosition))
                ..onUpdate = ((e) => _drag(e.globalPosition))
                ..onEnd = ((_) => _drop()),
            ),
          },
          excludeFromSemantics: true,
          child: card,
        ),
      ),
    );
  }
}

class _Shift extends Intent {
  const _Shift(this.by);
  final int by;
}

class _Grip extends CustomPainter {
  _Grip(this.color);
  final Color color;
  @override
  void paint(Canvas c, Size size) {
    for (final x in const [-3.6, 3.6]) {
      for (final y in const [-7.2, 0.0, 7.2]) {
        c.drawCircle(size.center(Offset(x, y)), 2.1, flat(color));
      }
    }
  }

  @override
  bool shouldRepaint(_Grip old) => old.color != color;
}

/// The card of a row. Lifted, its shadow falls further away.
class _Card extends CustomPainter {
  _Card(this.r, _MangaSortableState s, this.fill, this.ink, this.under, this.ring) : super(repaint: s.frame);
  final _Row r;
  final Color fill, ink, under;
  final Color? ring;

  @override
  void paint(Canvas c, Size size) {
    final box = RRect.fromLTRBR(5, 4, size.width - 8, size.height - 6, const Radius.circular(13)), up = max(0.0, r.lift.x);
    c
      ..drawRRect(box.shift(Offset(3 + 4 * up, 3.5 + 8 * up)), flat(under))
      ..drawRRect(box, flat(fill))
      ..drawRRect(box, pen(ink, 2 + .6 * up));
    if (ring != null) c.drawRRect(box.inflate(3), pen(ring!, 2.5));
  }

  @override
  bool shouldRepaint(_Card old) => old.fill != fill || old.ink != ink || old.under != under || old.ring != ring || old.r != r;
}

/// The brackets round the place where it would land.
class _Target extends CustomPainter {
  _Target(this.s, this.color) : super(repaint: s.frame);
  final _MangaSortableState s;
  final Color color;

  @override
  void paint(Canvas c, Size size) {
    final k = s._aim.x, open = (1 - k) * 14, l = -1.0 - open, r = size.width - 2 + open, t = s._slot.x - open, b = s._slot.x + size.height - 2 + open, w = 3.8 * clamp01(k);
    if (w < .3) return;
    final path = Path();
    for (final (x, y, dx, dy) in [(l, t, 1.0, 1.0), (r, t, -1.0, 1.0), (l, b, 1.0, -1.0), (r, b, -1.0, -1.0)]) {
      path
        ..moveTo(x + dx * 14, y)
        ..lineTo(x, y)
        ..lineTo(x, y + dy * 14);
    }
    c.drawPath(path, pen(color, w, round: false));
  }

  @override
  bool shouldRepaint(_Target old) => old.color != color;
}
