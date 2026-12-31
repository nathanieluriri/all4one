import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart' show InputDecoration, TextField, TextSelectionTheme, TextSelectionThemeData;

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';
import 'parts.dart';

final cockpitInput = Control(
  Style.cockpit,
  'input',
  words: ['katakata', 'ryokai'],
  skins: [Skin<FieldData>(CockpitInput.new)],
  film: Film(
    (toy) => FieldData(toy.text, hint: t('motion.film.namePhone'), onSubmit: (_) => toy.count++, role: toy.role),
    acts: [...tap(.05, x: .3, hold: .05), for (final (i, l) in 'Raven-7'.split('').indexed) (.5 + i * .14, (f) => f.type(l)), (1.9, (f) => f.enter())],
    shots: const [0, .13, .2, .4, .56, .7, 1, 1.5, 1.94, 2.02, 2.2, 2.45, 2.8, 3.3, 4.4],
    size: const Size(364, 190),
    width: 340,
  ),
);

/// The words shine on dark glass. The glass comes on when it is entered, each letter comes in as a block of light and
/// makes the meter jump, and what is sent is confirmed by the whole panel. In a form it is only the glass in its frame.
class CockpitInput extends StatefulWidget {
  const CockpitInput(this.data, {super.key});
  final FieldData data;
  @override
  State<CockpitInput> createState() => _CockpitInputState();
}

class _CockpitInputState extends State<CockpitInput> with FxControl, Painted, Climax {
  static const _cut = Cut(x: (.2, .5), y: (.46, .6), sides: [(0, (.64, .72)), (.056, (.46, .6)), (.785, (.4, .455)), (.945, (.64, .72))]);
  static const _sheet = 451 / 1500, _wide = 998.0, _high = 308.0;
  final _field = GlobalKey();
  FocusNode? _own;
  bool _in = false, _whole = false, _sent = false;
  double _t = 0, _on = 9, _typed = 9, _no = 9, _ok = 9, _said = -9;
  late String _was = d.controller.text;
  Rect? _fresh;

  FieldData get d => widget.data;
  @override
  FxRole get role => d.role;
  @override
  ArtBook get book => ArtBook.cockpit;
  @override
  List<String> get pictures => _whole ? const ['input-sheet', 'tile', 'input-field', 'input-cutin'] : const [];
  FocusNode get _focus => d.focus ?? (_own ??= FocusNode());
  Color get _light => _sent ? FxRole.done.light : role.light;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_turned);
    d.controller.addListener(_change);
  }

  @override
  void didUpdateWidget(CockpitInput old) {
    super.didUpdateWidget(old);
    if (old.data.controller != d.controller) {
      old.data.controller.removeListener(_change);
      d.controller.addListener(_change);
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
    d.controller.removeListener(_change);
    _own?.dispose();
    super.dispose();
  }

  @override
  bool move(double dt) {
    _t += dt;
    _on += dt;
    _typed += dt;
    _no += dt;
    _ok += dt;
    if (!lively) _on = _typed = _no = _ok = 9;
    final big = climb(dt);
    return big || _on < .3 || _typed < .7 || _no < .5 || _ok < 1.4;
  }

  void _turned() {
    if (_in == _focus.hasFocus || !mounted) return;
    setState(() => _in = _focus.hasFocus);
    if (_in) {
      _on = 0;
      Haptic.tick();
      final s = box;
      if (s != null && strike() > 0) front.ticks(Offset(s.width - 2, 2), dir: -.8 + rnd(-.1, .1), r: 5, len: 10, n: 3, fan: .5, life: .3);
    }
    wake();
  }

  /// Where the caret stands, in our own box.
  Rect? get _caret {
    RenderEditable? text;
    void look(Element e) => e.renderObject is RenderEditable ? text = e.renderObject! as RenderEditable : (text == null ? e.visitChildren(look) : null);
    _field.currentContext?.visitChildElements(look);
    final t = text, at = d.controller.selection.extentOffset, me = context.findRenderObject();
    if (t == null || !t.attached || !t.hasSize || me is! RenderBox) return null;
    return MatrixUtils.transformRect(t.getTransformTo(me), t.getLocalRectForCaret(TextPosition(offset: at.clamp(0, t.plainText.length))));
  }

  void _change() {
    final now = d.controller.text, more = now.length - _was.length;
    if (now == _was) return;
    _was = now;
    calm();
    if (_sent) setState(() => _sent = false);
    _typed = 0;
    _fresh = null;
    wake();
    if (!_in || !lively) return;
    // After the frame that lays the letter out.
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _clatter(more) : null);
  }

  void _clatter(int more) {
    final r = _caret, s = box;
    if (r == null || s == null || !lively) return;
    if (more > 0) _fresh = Rect.fromLTRB(max(r.left - r.height * .5 * min(more, 4), 0), r.top + r.height * .1, r.left - 1, r.bottom - r.height * .1);
    if (more <= 0 || stage.now - _said < .5 || strike() == 0) return;
    _said = stage.now;
    front.sfx('katakata', Offset(r.left.clamp(44, max(44, s.width - 50)) + rnd(-4, 4), -4), or: Offset(r.left, s.height + 14), size: min(76, s.width * .24), rot: -.09 + rnd(-.05, .05), life: .42);
  }

  void _send(String text) {
    d.onSubmit?.call(text);
    if (!mounted) return;
    if (text.trim().isEmpty) {
      _no = 0;
      Haptic.beat();
      return wake();
    }
    // What it was may have been wrong, like a PIN, so the word is for names only.
    final name = !d.secret && !d.number && d.onSubmit != null;
    if (!name || d.controller.text != text) return;
    setState(() => _sent = true);
    _ok = 0;
    wake();
    final s = box;
    if (s == null) return;
    void say() => front.sfx('ryokai', Offset(s.width * .27, s.height * .1), or: Offset(s.width * .27, s.height * .95), size: min(150, s.width * .36), rot: -.09 + rnd(-.03, .03), life: .95);
    if (_whole) {
      climax(say);
    } else if (strike() > 0) {
      Haptic.beat();
      say();
    }
  }

  // ------------------------------------------------------------- painting

  bool get _flash => lively && _sent && _ok < 1.3 && twelfth(_ok) % 4 < 2;

  void _paint(Canvas c, Size size, FxColors p, _Place at) {
    c.save();
    if (_no < .4 && lively) c.translate((twelfth(_t).isEven ? 1 : -1) * 4 * (1 - _no / .4), 0);
    if (at.sheet == null) {
      _strip(c, size, at);
      _shineIn(c, at);
    } else if (art case final art? when _whole && art.names.isNotEmpty) {
      final deck = Deck(c, art, 'input', size.width);
      impactFrames(c, (Offset.zero & size).inflate(8), hit, p, () {
        deck
          ..mount('input-sheet', on: at.sheet)
          ..signs('input-sheet', on: at.sheet, stamp: false);
        _tile(c, deck, at.tile!);
        stretch(c, art, 'input-field', at.block, at.block.width / _wide, _cut, shadow: 2.5);
        final count = grown(art, 'input-field', art.drawing('input-field').spot('count'), at.block, at.block.width / _wide, _cut);
        _count(c, count);
        _shineIn(c, at);
      });
    }
    c.restore();
  }

  void _strip(Canvas c, Size size, _Place at) {
    c.drawRRect(RRect.fromRectAndRadius(at.block.translate(0, 2.5), const Radius.circular(9)), flat(const Color(0x8C04060E)));
    window(c, at.block, frame: _Place.frame, round: 9, gleam: false, at: at.glass);
    for (final (i, o) in [at.block.topLeft + const Offset(7, 7), at.block.bottomLeft + const Offset(7, -7), at.block.topRight + const Offset(-7, 7), at.block.bottomRight + const Offset(-7, -7)].indexed) {
      screw(c, o, 2.6, .5 + i * .8);
    }
    if (at.count case final r?) _count(c, window(c, r, frame: 2.5, round: 4, gleam: false));
  }

  void _count(Canvas c, Rect r) => Screen.draw(c, r, wide: 44, color: _light, flash: lively && _typed < .085, round: .14, draw: (s) => s.text('${d.controller.text.characters.length}'.padLeft(2, '0'), 3, s.size.height * .52, size: min(15, s.size.height * .72), room: 38, align: TextAlign.center));

  void _tile(Canvas c, Deck deck, Rect to) {
    deck.mount('tile', on: to);
    final f = twelfth(_t), busy = lively && _typed < .5, no = _no < .5, light = no ? FxRole.listen.light : _light;
    if (_in || _sent) lamp(c, deck.art.drawing('tile').point('lamp').scale(to.width, to.height) + to.topLeft, to.width * .036, light);
    Screen.draw(c, deck.spot('tile', 'glass', on: to), wide: 103, color: light, flash: _flash, round: .13, draw: (s) {
      if (no) return s.warn(Offset(51, s.size.height * .52), 24, on: true);
      if (_sent) {
        s.line(
            Path()
              ..moveTo(36, 28)
              ..lineTo(47, 40)
              ..lineTo(69, 14),
            w: 7);
      }
      // The meter jumps with every letter.
      final low = _sent ? 72.0 : 68.0, most = _sent ? 14.0 : 44.0, k = busy ? 1 - _typed / .5 : 0.0;
      for (var i = 0; i < 9; i++) {
        final h = 4 + (busy ? hash(i * 3.1 + f * 1.9) * most * (.35 + .65 * k) : (_in && !_sent ? 2.0 : 0.0));
        s.block(Rect.fromLTWH(11 + i * 9.4, low - h, 6.4, h), on: _in || _sent);
      }
    });
  }

  /// Light in the glass, under the words.
  void _shineIn(Canvas c, _Place at) {
    final glass = at.glass, r = RRect.fromRectAndRadius(glass, Radius.circular(min(6, glass.height * .2))), light = _light;
    if (!_in && !_sent && _on > .3) return c.drawRRect(r, flat(light.withValues(alpha: .07)));
    if (_in && _on < .17 && lively) {
      // The tube comes on: a dot, a line, light.
      final q = twelfth(_on) == 0, wide = glass.width * (q ? .3 : .94), bar = Rect.fromCenter(center: glass.center, width: wide, height: q ? 3 : 5);
      glow(c, Rect.fromCenter(center: glass.center, width: wide, height: glass.height * .9), light);
      return c.drawRRect(RRect.fromRectAndRadius(bar, const Radius.circular(3)), flat(Color.lerp(light, const Color(0xFFFFFFFF), .6)!));
    }
    c.drawRRect(r, flat(_sent ? light : light.withValues(alpha: _in ? .15 : .07)));
    if (_in) c.drawRRect(r.inflate(1), pen(light, 2));
  }

  void _over(Canvas c, Size size, _Place at) {
    if (_fresh case final r? when _typed < .085 && lively && !_sent) c.drawRect(r.intersect(at.glass), flat(role.light));
    final step = max(3.0, 3 / stage.dpr), lines = Path();
    for (var y = at.glass.top + 1; y < at.glass.bottom; y += step) {
      lines.addRect(Rect.fromLTWH(at.glass.left, y, at.glass.width, step / 3));
    }
    c.drawPath(lines, flat(const Color(0x38000000)));
    if (at.lines == 1 && (_whole || d.label == null)) shine(c, at.glass);
    if (art case final art? when _whole && art.names.isNotEmpty) bandOf(c, art, 'input-cutin', Rect.fromLTWH(0, size.height * .1, size.width, size.height * .8));
  }

  // ------------------------------------------------------------- the field

  @override
  Widget build(BuildContext context) {
    final p = colors, scale = MediaQuery.textScalerOf(context), style = T.bodyL.copyWith(color: _sent ? steelInk : role.light, fontWeight: FontWeight.w700, letterSpacing: .5, height: 1.25);
    final line = scale.scale(style.fontSize!) * 1.25, small = scale.scale(T.labelM.fontSize!) * 1.3, label = d.label != null;
    final field = TextSelectionTheme(
      data: TextSelectionThemeData(selectionColor: (_sent ? steelInk : role.light).withValues(alpha: .34), selectionHandleColor: role.light, cursorColor: role.light),
      child: TextField(
        key: _field,
        controller: d.controller,
        focusNode: _focus,
        // The whole panel stays in sight over the keyboard, not only the line.
        scrollPadding: const EdgeInsets.fromLTRB(20, 56, 20, 56),
        autofocus: d.auto,
        // In a question the finger on a button must not send the keyboard away first.
        onTapOutside: d.auto ? (_) {} : null,
        obscureText: d.secret,
        keyboardType: d.number ? TextInputType.number : (d.lines > 1 ? TextInputType.multiline : TextInputType.text),
        maxLines: d.lines,
        minLines: 1,
        onSubmitted: _send,
        onChanged: d.onChanged,
        cursorColor: _sent ? steelInk : role.light,
        cursorWidth: 3,
        style: style,
        decoration: InputDecoration.collapsed(hintText: d.hint, hintStyle: style.copyWith(color: role.light.withValues(alpha: .78), fontWeight: FontWeight.w500, letterSpacing: .2)),
      ),
    );
    return LayoutBuilder(builder: (context, room) {
      final w = min(room.maxWidth.isFinite ? room.maxWidth : 340.0, 520.0), whole = d.lines == 1 && !label && w >= 280 && line < 27 && room.maxHeight.isFinite && room.maxHeight >= w * _sheet + 8;
      if (whole != _whole) {
        _whole = whole;
        WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? refresh() : null);
      }
      final inner = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (label) Text(d.label!, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.labelM.copyWith(color: (_sent ? steelInk : role.light).withValues(alpha: _in ? 1 : .8), height: 1.3)),
        field,
      ]);
      final frameTop = whole ? 0.0 : _Place.frame, place = whole ? _Place.whole(w, line) : null;
      Widget glassy(Widget child) => CustomPaint(
            painter: FxPainter((c, s) => _paint(c, s, p, place ?? _Place.strip(s, d.lines)), frame),
            foregroundPainter: FxPainter((c, s) => _over(c, s, place ?? _Place.strip(s, d.lines)), frame),
            child: child,
          );
      if (place != null) {
        return Center(
          heightFactor: 1,
          child: glassy(SizedBox(
            width: w,
            height: place.all.height,
            child: Stack(children: [Positioned.fromRect(rect: place.glass, child: _anywhere(Padding(padding: EdgeInsets.fromLTRB(line * .75, 0, 6, 0), child: Center(child: Struck(() => hit, frame, p, child: inner)))))]),
          )),
        );
      }
      final count = _Place.counts(w, d.lines), high = frameTop * 2 + 14.5 + (label ? small : 2.5) + line, less = label && room.maxHeight.isFinite ? (high - room.maxHeight).clamp(0.0, 11.0) : 0.0;
      return glassy(_anywhere(Padding(
        padding: EdgeInsets.fromLTRB(frameTop + (d.lines == 1 ? 16 : 10), frameTop + (label ? 5 - less * 5 / 11 : 8), count ? 62 : frameTop + 10, frameTop + 2.5 + (label ? 6 - less * 6 / 11 : 8)),
        child: ConstrainedBox(constraints: BoxConstraints(minHeight: max(30, (label ? small : 0) + line)), child: Align(alignment: Alignment.centerLeft, heightFactor: 1, child: inner)),
      )));
    });
  }

  /// The whole glass takes the finger, not only its letters.
  Widget _anywhere(Widget child) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: () {
          if (_focus.hasFocus) return;
          _focus.requestFocus();
          d.controller.selection = TextSelection.collapsed(offset: d.controller.text.length);
        },
        child: MouseRegion(cursor: SystemMouseCursors.text, child: child),
      );
}

/// Where everything lies: the block with the glass, and the sheet with the little screen, if there is one.
class _Place {
  const _Place(this.all, this.block, this.glass, {this.sheet, this.tile, this.count, this.lines = 1});
  static const frame = 8.0;
  final Size all;
  final Rect block, glass;
  final Rect? sheet, tile, count;
  final int lines;

  static bool counts(double w, int lines) => lines == 1 && w >= 200;

  factory _Place.strip(Size size, int lines) {
    final block = Rect.fromLTWH(0, 0, size.width, size.height - 2.5), count = counts(size.width, lines);
    return _Place(size, block, Rect.fromLTRB(block.left + frame, block.top + frame, block.right - (count ? 54 : frame), block.bottom - frame), count: count ? Rect.fromCenter(center: Offset(block.right - 30, block.center.dy), width: 36, height: 23) : null, lines: lines);
  }

  factory _Place.whole(double w, double line) {
    final sheet = Rect.fromLTWH(0, 0, w, w * _CockpitInputState._sheet), wide = w * .665, unit = wide / _CockpitInputState._wide, glass = max(line + 9, 87 * unit), high = (_CockpitInputState._high - 87) * unit + glass;
    final block = Rect.fromLTWH(w * .04, sheet.height * .555 - high / 2, wide, high), t = w * .215, all = Size(w, max(sheet.height, block.bottom) + 3);
    return _Place(all, block, Rect.fromLTRB(block.left + .0962 * wide, block.top + .36 * 308 * unit, block.left + .7756 * wide, block.top + .36 * 308 * unit + glass), sheet: sheet, tile: Rect.fromLTWH(w * .715, sheet.height * .53 - t * 384 / 629 * .46, t, t * 384 / 629));
  }
}
