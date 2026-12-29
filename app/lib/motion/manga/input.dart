import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart' show InputDecoration, TextField;

import '../kit.dart';

final mangaInput = Control(
  Style.manga,
  'input',
  skins: [Skin<FieldData>(MangaInput.new)],
  film: Film(
    (toy) => FieldData(toy.text, hint: 'Type something', role: toy.role),
    acts: [...tap(.05, x: .6, hold: .05), for (final (i, l) in 'reading'.split('').indexed) (.55 + i * .13, (f) => f.type(l))],
    shots: const [0, .12, .16, .22, .3, .45, .58, .7, .9, 1.1, 1.4, 1.9],
    size: const Size(290, 150),
    width: 240,
  ),
);

/// A second outline slams round the field when it is entered, and wedges fly off the corner it hit. While you type every
/// key kicks up some dust under the caret, never over the words.
class MangaInput extends StatefulWidget {
  const MangaInput(this.data, {super.key});
  final FieldData data;
  @override
  State<MangaInput> createState() => _MangaInputState();
}

class _MangaInputState extends State<MangaInput> with FxControl {
  static const _far = 26.0;
  final _squash = Spring(1, 700, 16), _ring = Spring(0, 620, 24);
  final _field = GlobalKey();
  FocusNode? _own;
  bool _in = false, _slam = false;
  late String _was = d.controller.text;
  double _keyed = -9;
  int _fast = 0;

  FieldData get d => widget.data;
  @override
  FxRole get role => d.role;
  FocusNode get _focus => d.focus ?? (_own ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focus.addListener(_turned);
    d.controller.addListener(_typed);
  }

  @override
  void didUpdateWidget(MangaInput old) {
    super.didUpdateWidget(old);
    if (old.data.controller != d.controller) {
      old.data.controller.removeListener(_typed);
      d.controller.addListener(_typed);
      _was = d.controller.text;
    }
    if (old.data.focus != d.focus) {
      (old.data.focus ?? _own)?.removeListener(_turned);
      _focus.addListener(_turned);
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_turned);
    d.controller.removeListener(_typed);
    _own?.dispose();
    super.dispose();
  }

  void _turned() {
    if (_in == _focus.hasFocus || !mounted) return;
    setState(() => _in = _focus.hasFocus);
    if (_in) {
      // It comes from far outside and is stopped by the box.
      _ring.x = 0;
      _slam = lively;
    }
    _ring.to = _in ? 1 : 0;
    wake();
  }

  void _hit() {
    Haptic.tick();
    _squash.x = 1.035;
    if (strike() == 0) return;
    final s = box!;
    front
      ..ticks(Offset(s.width - 3, -1), dir: -.95 + rnd(-.08, .08), r: 7, len: 17, fan: .36, life: .5)
      ..ticks(Offset(2, s.height + 2), dir: 2.4, n: 2, r: 7, len: 10, fan: .4, life: .4)
      ..puff(Offset(-3, s.height - 3), size: 6, n: 3, v: const Offset(-26, -6), life: .5)
      ..puff(Offset(s.width + 4, s.height - 2), size: 5, n: 3, v: const Offset(24, -4), life: .45);
  }

  /// Where the caret stands, in our own box.
  Rect? get _caret {
    RenderEditable? text;
    void look(Element e) => e.renderObject is RenderEditable ? text = e.renderObject! as RenderEditable : (text == null ? e.visitChildren(look) : null);
    _field.currentContext?.visitChildElements(look);
    final t = text, at = d.controller.selection.extentOffset, me = context.findRenderObject();
    if (t == null || !t.attached || !t.hasSize || me is! RenderBox) return null;
    final r = t.getLocalRectForCaret(TextPosition(offset: at.clamp(0, t.plainText.length)));
    return MatrixUtils.transformRect(t.getTransformTo(me), r);
  }

  void _typed() {
    final text = d.controller.text, was = _was;
    if (text == was) return;
    _was = text;
    if (!_in || !lively) return;
    final more = text.length - was.length;
    _squash.x = more < 0 ? 1.012 : .985;
    wake();
    _fast = stage.now - _keyed < .16 ? min(6, _fast + 1) : 0;
    _keyed = stage.now;
    // After the frame that lays the letter out.
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _dust(more) : null);
  }

  void _dust(int more) {
    final r = _caret, s = box;
    if (r == null || s == null || !lively) return;
    final at = Offset(r.left.clamp(8, s.width - 8), min(r.bottom + 3, s.height - 1)), calm = 1 - _fast * .06, f = front.sized(calm);
    if (more > 3 || more < -3) {
      // A whole piece came or went at once.
      for (var i = 0; i < 4; i++) {
        f.puff(at - Offset(i * 15.0, 0), size: rnd(4.5, 6.5), n: 3, v: Offset(rnd(-14, 14), rnd(4, 12)), life: rnd(.35, .5));
      }
      return front.ticks(at + const Offset(4, -14), dir: -.4, r: 6, len: 9, life: .3);
    }
    if (more < 0) return f.puff(at + const Offset(3, -1), size: rnd(3.4, 4.6), n: 2, v: Offset(rnd(16, 26), 4), life: .32);
    f.puff(at, size: rnd(4.4, 6), n: 2, v: Offset(rnd(-16, 4), rnd(4, 10)), life: .4);
    if (rnd(1) < .3 - _fast * .03) f.shards(at, n: 2, speed: 105, size: 3.2, life: .5);
  }

  @override
  bool move(double dt) {
    _squash.step(dt);
    _ring.step(dt);
    if (_slam && _ring.x >= 1) {
      _slam = false;
      if (_in) _hit();
    }
    return !_squash.rests || !_ring.rests;
  }

  void _paint(Canvas c, Size size) {
    final a = context.c, k = _ring.x;
    if (k <= .02) return;
    // Entering, it falls in from outside; leaving, it slips under the box.
    final gap = _in ? lerp(_far, 4.5, k) : lerp(-2, 4.5, k), w = _in ? lerp(1, 2.4, k) : 2.4 * min(1.0, k * 1.6);
    c.drawRRect(RRect.fromRectAndRadius((Offset.zero & size).inflate(gap), Radius.circular(12 + max(0, gap))), pen(role.main(a), w));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final field = TextField(
      key: _field,
      controller: d.controller,
      focusNode: _focus,
      autofocus: d.auto,
      // In a question the finger on a button must not send the keyboard away first.
      onTapOutside: d.auto ? (_) {} : null,
      obscureText: d.secret,
      keyboardType: d.number ? TextInputType.number : (d.lines > 1 ? TextInputType.multiline : TextInputType.text),
      maxLines: d.lines,
      minLines: 1,
      onSubmitted: d.onSubmit,
      onChanged: d.onChanged,
      cursorColor: role.main(c),
      cursorWidth: 2,
      cursorRadius: const Radius.circular(2),
      style: T.bodyL.copyWith(color: c.text, fontWeight: FontWeight.w500),
      decoration: InputDecoration.collapsed(hintText: d.hint, hintStyle: T.bodyL.copyWith(color: c.text3)),
    );
    return CustomPaint(
      painter: FxPainter((c, size) => _paint(c, size), frame),
      child: ListenableBuilder(
        listenable: frame,
        builder: (context, child) => Transform.scale(scale: _squash.x, child: child),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: mangaCard(c, colors, radius: 12),
          child: d.label == null
              ? Center(heightFactor: 1, child: field)
              : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(d.label!, style: T.labelM.copyWith(color: _in ? (role == FxRole.listen ? c.listenText : role.main(c)) : c.text3)),
                  const SizedBox(height: 4),
                  field,
                ]),
        ),
      ),
    );
  }
}
