import 'dart:math';

import 'package:flutter/rendering.dart';

import '../kit.dart';

/// Puts a menu under what opened it, on the side where there is more room, or above it. It never leaves the screen, and
/// covers its button only when it fits nowhere else.
class Beside extends SingleChildLayoutDelegate {
  Beside(this.from, this.safe, {this.gap = 8, this.least = 180, this.most = 300});
  final Rect from;
  final EdgeInsets safe;
  final double gap, least, most;
  static const _edge = 10.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final wide = constraints.maxWidth - _edge * 2 - safe.horizontal;
    return BoxConstraints(minWidth: min(least, wide), maxWidth: min(most, wide), maxHeight: max(80, constraints.maxHeight - safe.vertical - _edge * 2));
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final child = childSize;
    final low = size.height - safe.bottom - _edge, high = safe.top + _edge;
    final x = from.width > child.width * .7 ? from.center.dx - child.width / 2 : (from.center.dx > size.width / 2 ? from.right - child.width : from.left);
    var y = from.bottom + gap;
    if (y + child.height > low) y = from.top - gap - child.height >= high ? from.top - gap - child.height : max(high, low - child.height);
    return Offset(x.clamp(safe.left + _edge, max(safe.left + _edge, size.width - safe.right - _edge - child.width)), y);
  }

  @override
  bool shouldRelayout(Beside old) => old.from != from || old.safe != safe || old.gap != gap;
}

/// Draws everything upside down round the line [y], for what opens upwards.
class Mirrored extends Fx {
  Mirrored(Fx fx, this.y) : super(fx.layer, fx.p, fx.power);
  final double y;
  Draw _turned(Draw draw) => (c, k, t) {
        c
          ..translate(0, y * 2)
          ..scale(1, -1);
        draw(c, k, t);
      };
  @override
  void add(double life, Draw draw, {bool loud = false}) => super.add(life, _turned(draw), loud: loud);
  @override
  void cut(double life, Draw draw) => super.cut(life, _turned(draw));
}

/// Shows only a part of [child] while it opens and shuts. The part that can't be seen yet already hears taps.
class Reveal extends SingleChildRenderObjectWidget {
  const Reveal(this.part, this.moves, {super.key, super.child});
  final Rect? Function(Size size) part;
  final Listenable moves;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderReveal(part, moves);
  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderReveal).part = part;
}

class _RenderReveal extends RenderProxyBox {
  _RenderReveal(this.part, this.moves);
  Rect? Function(Size size) part;
  final Listenable moves;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    moves.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    moves.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final r = part(size);
    if (r == null) {
      layer = null;
      return super.paint(context, offset);
    }
    if (r.isEmpty) return;
    layer = context.pushClipRect(needsCompositing, offset, r, super.paint, oldLayer: layer as ClipRectLayer?);
  }
}

/// One line of a menu. It lights up under the mouse, a finger and the keyboard, and all at once when it is picked.
class MenuLine extends StatefulWidget {
  const MenuLine(this.item, {super.key, required this.onTap, this.role = FxRole.read, this.picked = false, this.rule = false});
  final MenuItem item;
  final VoidCallback? onTap;
  final FxRole role;

  /// [rule]: a line of ink above it.
  final bool picked, rule;
  @override
  State<MenuLine> createState() => _MenuLineState();
}

class _MenuLineState extends State<MenuLine> {
  bool _over = false, _down = false;

  @override
  Widget build(BuildContext context) {
    final m = widget.item, role = m.danger ? FxRole.danger : widget.role;
    return MouseRegion(
      onEnter: (_) => setState(() => _over = true),
      onExit: (_) => setState(() => _over = false),
      child: Touch(
        label: m.label, ring: const Color(0x00000000), onTap: widget.onTap,
        onDown: (_) => setState(() => _down = true), onCancel: () => setState(() => _down = false), onUp: (_) => setState(() => _down = false),
        child: Builder(builder: (context) {
          final c = context.c, keys = Focus.of(context).hasPrimaryFocus && FocusManager.instance.highlightMode == FocusHighlightMode.traditional, lit = _over || _down || keys;
          final fill = widget.picked ? role.main(c) : (lit ? role.box(c) : null);
          final ink = widget.picked ? role.onMain(c) : (lit ? role.onBox(c) : (m.danger ? c.error : c.text));
          return Container(
            constraints: const BoxConstraints(minHeight: 48),
            decoration: BoxDecoration(color: fill, border: widget.rule ? Border(top: BorderSide(color: mangaInk(c, widget.role.colors(c)), width: 1.6)) : null),
            foregroundDecoration: lit && !widget.picked ? BoxDecoration(border: Border(left: BorderSide(color: role.main(c), width: 5))) : null,
            padding: const EdgeInsets.fromLTRB(16, 10, 18, 10),
            child: Row(children: [
              A4Icon(m.icon, size: 20, color: widget.picked || lit ? ink : (m.danger ? c.error : c.icon)),
              const SizedBox(width: 14),
              Expanded(child: Text(m.label, style: T.bodyM.copyWith(color: ink, fontWeight: FontWeight.w600))),
            ]),
          );
        }),
      ),
    );
  }
}

/// Something to open a menu or a card in a film and in the gallery.
class Opener extends StatelessWidget {
  const Opener(this.label, this.open, {super.key});
  final String label;
  final void Function(BuildContext context, Rect from) open;

  @override
  Widget build(BuildContext context) => Builder(builder: (context) {
        final c = context.c;
        return Touch(
          radius: 22, label: label,
          onTap: () {
            final box = context.findRenderObject()! as RenderBox, over = Navigator.of(context, rootNavigator: true).overlay!.context.findRenderObject()!;
            open(context, box.localToGlobal(Offset.zero, ancestor: over) & box.size);
          },
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: mangaCard(c, FxRole.read.colors(c), radius: 22),
            child: Row(mainAxisSize: MainAxisSize.min, children: [Text(label, style: T.labelL.copyWith(color: c.text, fontWeight: FontWeight.w700)), const SizedBox(width: 8), A4Icon(A4Icons.chevronDown, size: 16, color: c.text)]),
          ),
        );
      });
}
