import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart' show InputDecoration, TextField, TextSelectionTheme, TextSelectionThemeData;

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';

String _story() => t('motion.film.story');

/// Puts [now] into the field. With [slip] its second letter is there twice.
void _write(Finger f, Characters now, {bool slip = false}) {
  final head = '${now.take(2)}${slip ? now.skip(1).take(1) : ''}';
  f.toy.text.value = slip ? TextEditingValue(text: '$head${now.skip(2)}', selection: TextSelection.collapsed(offset: head.length)) : TextEditingValue(text: '$now', selection: TextSelection.collapsed(offset: '$now'.length));
}

final cartoonInput = Control(
  Style.cartoon,
  'input',
  skins: [Skin<FieldData>(CartoonInput.new)],
  film: Film(
    (toy) => FieldData(toy.text, hint: t('motion.film.type'), role: toy.role),
    acts: [
      ...tap(.05, x: .6, hold: .05),
      ...typing(.6, 9, _story),
      for (var i = 0; i < 3; i++) (2.6 + i * .14, (f) => _write(f, _story().characters.skipLast(1 + i))),
      (3.3, (f) => f.toy.text.selection = const TextSelection.collapsed(offset: 2)), (3.6, (f) => _write(f, _story().characters.skipLast(3), slip: true)),
    ],
    shots: const [0, .14, .2, .3, .64, .72, 1, 1.4, 1.9, 2.4, 2.64, 2.9, 3.36, 3.5, 3.66, 3.9, 5],
    size: const Size(300, 170),
    width: 250,
  ),
);

/// A fountain pen stands on the line. His nib is always at the caret: he runs there, rocking from side to side, hops
/// with every letter and flicks ink off, and leans back to rub one out. While nobody writes he leans in his own corner,
/// where there is no text.
class CartoonInput extends StatefulWidget {
  const CartoonInput(this.data, {super.key});
  final FieldData data;
  @override
  State<CartoonInput> createState() => _CartoonInputState();
}

class _CartoonInputState extends State<CartoonInput> with FxControl, Painted {
  static const _pen = 64.0, _wide = _pen * 113 / 250, _over = 40.0;

  /// The room at the right end that is his.
  static const _corner = 40.0;
  final _field = GlobalKey(), _x = Spring(-1, 420, 34), _y = Spring(0, 420, 34), _ring = Spring(0, 520, 20), _back = Spring(0, 340, 17);
  FocusNode? _own;
  bool _in = false, _asked = false, _crowd = false, _left = false;
  late String _was = d.controller.text;
  double _k = 99, _seed = 0, _walked = 0, _t = 0, _idle = 9, _burst = 0;

  FieldData get d => widget.data;
  @override
  FxRole get role => d.role;
  @override
  ArtBook get book => ArtBook.cartoon;
  @override
  List<String> get pictures => const ['pen', 'palm'];
  FocusNode get _focus => d.focus ?? (_own ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focus.addListener(_turned);
    d.controller.addListener(_changed);
    _ask();
  }

  @override
  void didUpdateWidget(CartoonInput old) {
    super.didUpdateWidget(old);
    if (old.data.controller != d.controller) {
      old.data.controller.removeListener(_changed);
      d.controller.addListener(_changed);
      _was = d.controller.text;
      _ask();
    }
    if (old.data.focus != d.focus) {
      (old.data.focus ?? _own)?.removeListener(_turned);
      _focus.addListener(_turned);
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_turned);
    d.controller.removeListener(_changed);
    _own?.dispose();
    super.dispose();
  }

  void _turned() {
    if (_in == _focus.hasFocus || !mounted) return;
    setState(() => _in = _focus.hasFocus);
    _ring.to = _in ? 1 : 0;
    _ask();
  }

  void _changed() {
    final text = d.controller.text, more = text.length - _was.length;
    if (text != _was) {
      _was = text;
      if (_in && lively) {
        _k = 0;
        _seed = rnd(1000);
        _burst = more > 3 ? 1.8 : 1;
        // He leans back to rub out.
        _back.to = more < 0 ? 1 : 0;
      }
    }
    _ask();
  }

  /// After the frame that lays the letters out he learns where to go.
  void _ask([bool leave = false]) {
    _idle = 0;
    _left = leave;
    if (_asked) return;
    _asked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _asked = false;
      if (!mounted) return;
      final to = _goal;
      if (to == null) return;
      if (_x.x < 0 || !lively) {
        _x.x = to.dx;
        _y.x = to.dy;
      }
      _x.to = to.dx;
      _y.to = to.dy;
      wake();
    });
  }

  /// Where the label ends.
  double get _named {
    if (d.label == null) return 0;
    final p = TextPainter(textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context), maxLines: 1, text: TextSpan(text: d.label, style: T.labelM))..layout();
    final end = 17 + p.width + 7;
    p.dispose();
    return end;
  }

  Offset? get _goal {
    final s = box;
    if (s == null) return null;
    final all = d.controller.text, caret = d.controller.selection.extentOffset;
    _crowd = _in && (all.isEmpty ? d.hint != null : caret >= 0 && caret < all.length);
    if (!_in || _left) return Offset(s.width - _corner + 2, s.height - 11);
    RenderEditable? text;
    void look(Element e) => e.renderObject is RenderEditable ? text = e.renderObject! as RenderEditable : (text == null ? e.visitChildren(look) : null);
    _field.currentContext?.visitChildElements(look);
    final t = text, at = d.controller.selection.extentOffset, me = context.findRenderObject();
    if (t == null || !t.attached || !t.hasSize || me is! RenderBox) return null;
    final r = MatrixUtils.transformRect(t.getTransformTo(me), t.getLocalRectForCaret(TextPosition(offset: at.clamp(0, t.plainText.length))));
    // From the second line on there are words over it, so he keeps to the margin and only goes down with the lines.
    if (d.lines > 1 && r.top > 24 + (d.label == null ? 0 : 24)) return Offset(s.width - _corner + 2, min(r.bottom, s.height - 9));
    // At the end of the line he stands beside the last letter. Where there are words under him he keeps to the edge above
    // them. He goes back to his corner when nothing more is written.
    // The label over the line has to be read too, so he waits beside it until the text has come that far.
    return Offset(max(r.left + 2, _named).clamp(10, s.width - _corner + 6), _crowd ? r.top + 2 : min(r.bottom + 2, s.height - 7));
  }

  @override
  bool move(double dt) {
    final was = _x.x;
    _t += dt;
    for (final s in [_x, _y, _ring, _back]) {
      s.step(dt);
    }
    if (was >= 0) _walked += (_x.x - was).abs();
    _k = lively ? min(99, _k + dt * fps) : 99;
    if (_k > 7) _back.to = 0;
    _idle = _x.rests && _k > 9 ? _idle + dt : 0;
    if (!lively) _idle = 9;
    if (_in && !_left && lively && _idle > (_crowd ? .6 : 1.3)) _ask(true);
    return !_x.rests || !_y.rests || !_ring.rests || !_back.rests || _k < _over || _idle < 1.4 || (_in && !_left && lively);
  }

  void _draw(Toon t) {
    // The original's pen is 98 high; its numbers are kept.
    const u = _pen / 98;
    final k = _k, still = _idle >= 1.4, calm = still ? 0.0 : 1 - span(_idle, .7, 1.4), bob = beat(_t, .6) * calm, hop = max(0.0, ringing(k, 9, 1.1, 2.6)), run = clamp01(_x.v.abs() / 160), step = sin(_walked * .42);
    final nx = _x.x, ny = _y.x - hop * 6 - (_in ? 0 : bob * 1.2) - run * step.abs() * 3.5, lean = ringing(k, 10, 1.4, 3) * .16 + run * step * .12 + (_x.v / 2600).clamp(-.3, .3) - _back.x * .3 + (_in ? 0 : -.06);
    t.c
      ..save()
      ..translate(nx, ny)
      ..rotate(lean);
    t
      ..arm('palm', 15 * u, -48 * u, 50 * u + _back.x * 4, (-74 - bob * 5 - hop * 6) * u, sag: 8 * u, w: 17, turn: .3 + bob * .25, lw: 4.2)
      ..place('pen', 0, 0, _wide)
      ..c.restore();
    // Ink off the nib when a letter lands; crumbs the other way when one is rubbed out.
    if (k < 8) {
      t.over(() {
        final q = k / 8, away = _back.to > 0 || _back.x > .2;
        for (var i = 0; i < (5 * _burst).round(); i++) {
          final a = away ? pi * (.02 + hash(i * 3.1 + _seed) * .3) - .5 : -pi * (.15 + hash(i * 3.1 + _seed) * .7), r = (5 + q * (10 + hash(i * 5.7 + _seed) * 15)) * _burst;
          t.c.drawCircle(Offset(nx + cos(a) * r, ny + sin(a) * r + q * q * 9), (1.2 + hash(i * 2.3) * 1.5) * (1 - q), flat(t.mark));
        }
      });
    }
  }

  /// The painted frame round it: a band between two lines of ink. In use the band is full of colour.
  void _frame(Canvas c, Size size, A4Colors a) {
    final on = clamp01(_ring.x), give = max(0.0, _ring.x - 1) * 5, r = RRect.fromRectAndRadius((Offset.zero & size).deflate(1.2).inflate(give), const Radius.circular(14)), inner = r.deflate(5.4);
    if (a.dark) c.drawRRect(r, pen(Art.cream, 5.6));
    c
      ..drawRRect(r, flat(Color.lerp(const Color(0xFFF7D9A0), role.main(a), on)!))
      ..drawRRect(inner, flat(a.dark ? a.surface2 : a.surface))
      ..drawRRect(inner, pen(toonInk, 1.6))
      ..drawRRect(r, pen(toonInk, 2.4));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final field = TextSelectionTheme(
      data: TextSelectionThemeData(selectionColor: role.main(c).withValues(alpha: .34), selectionHandleColor: role.main(c), cursorColor: role.main(c)),
      child: TextField(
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
    ));
    return NotificationListener<ScrollNotification>(
      onNotification: (_) {
        _ask();
        return false;
      },
      child: CustomPaint(
        painter: FxPainter((canvas, size) => _frame(canvas, size, c), frame),
        foregroundPainter: FxPainter((canvas, size) {
          final art = this.art;
          if (art == null || _x.x < 0) return;
          Toon.draw(canvas, art, dark: c.dark, edge: 1.6, draw: _draw);
        }, frame),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(17, 13, _corner + 7, 14),
            child: d.label == null
                ? Center(heightFactor: 1, child: field)
                : Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Text(d.label!, style: T.labelM.copyWith(color: _in ? (role == FxRole.listen ? c.listenText : role.main(c)) : c.text3)),
                    const SizedBox(height: 4),
                    field,
                  ]),
          ),
        ),
      ),
    );
  }
}
