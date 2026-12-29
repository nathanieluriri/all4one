import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'control.dart';
import 'data.dart';
import 'fx.dart';
import 'style.dart';

/// Tells a control that its route was closed. The answer of the route is there at once; only the picture stays a little.
ValueNotifier<bool> _follow(Animation<double> a, ValueNotifier<bool> leaving) {
  a.addStatusListener((s) => leaving.value = s == AnimationStatus.reverse || s == AnimationStatus.dismissed);
  return leaving;
}

Duration _leave(BuildContext context, Control skin) => Duration(milliseconds: Motion.read(context).reduced ? 0 : (skin.leave * 1000).round());

class SkinDialogRoute<V> extends DialogRoute<V> {
  SkinDialogRoute({required super.context, required this.skin, required WidgetBuilder card, double width = 340, FxRole role = FxRole.read})
      : reverseTransitionDuration = _leave(context, skin),
        super(
          barrierColor: Colors.black.withValues(alpha: .6),
          builder: (context) => _Card(skin, card, width, role),
        );
  final Control skin;
  @override
  final Duration reverseTransitionDuration;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) => child;
}

class _Card extends StatefulWidget {
  const _Card(this.skin, this.card, this.width, this.role);
  final Control skin;
  final WidgetBuilder card;
  final double width;
  final FxRole role;
  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  final _leaving = ValueNotifier(false);
  bool _on = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_on) return;
    _on = true;
    _follow(ModalRoute.of(context)!.animation!, _leaving);
  }

  @override
  Widget build(BuildContext context) => widget.skin.wear(DialogData(Builder(builder: widget.card), leaving: _leaving, width: widget.width, role: widget.role))!;
}

/// A menu, or anything small, that opens where [from] is. The skin gets the whole screen and finds its own place.
class SkinMenuRoute extends PopupRoute<MenuItem> {
  SkinMenuRoute({required BuildContext context, required this.skin, required this.from, this.items = const [], this.child, this.role = FxRole.read})
      : colors = context.c,
        barrierLabel = MaterialLocalizations.of(context).menuDismissLabel,
        reverseTransitionDuration = _leave(context, skin);
  final Control skin;
  final A4Colors colors;
  final Rect from;
  final List<MenuItem> items;
  final Widget? child;
  final FxRole role;
  final _leaving = ValueNotifier(false);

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
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    if (!_on) _follow(animation, _leaving);
    _on = true;
    return A4Theme(
      colors: colors,
      child: Material(
        type: MaterialType.transparency,
        child: DefaultTextStyle(
          style: T.bodyM.copyWith(color: colors.text),
          child: skin.wear(MenuData(items: items, child: child, from: from, leaving: _leaving, role: role, onPick: (m) => Navigator.pop(context, m), close: () => Navigator.pop(context)))!,
        ),
      ),
    );
  }

  bool _on = false;
}

/// A hint while the mouse rests on [child] or a finger holds it.
class Hint extends StatelessWidget {
  const Hint(this.text, {super.key, required this.child, this.place = Place.tip});
  final String text;
  final Widget child;
  final Place place;

  @override
  Widget build(BuildContext context) {
    final skin = Motion.of(context).at(place);
    if (skin == null) return Tooltip(message: text, waitDuration: const Duration(milliseconds: 500), excludeFromSemantics: true, child: child);
    return RawTooltip(
      semanticsTooltip: null,
      hoverDelay: const Duration(milliseconds: 500),
      animationStyle: AnimationStyle(duration: const Duration(milliseconds: 1), reverseDuration: _leave(context, skin)),
      positionDelegate: (_) => Offset.zero,
      ignorePointer: true,
      tooltipBuilder: (_, animation) => _Tip(text, skin, animation, context),
      child: child,
    );
  }
}

class _Tip extends StatefulWidget {
  const _Tip(this.text, this.skin, this.animation, this.of);
  final String text;
  final Control skin;
  final Animation<double> animation;
  final BuildContext of;
  @override
  State<_Tip> createState() => _TipState();
}

class _TipState extends State<_Tip> {
  final _leaving = ValueNotifier(false);
  late final Rect _from;

  @override
  void initState() {
    super.initState();
    _follow(widget.animation, _leaving);
    final box = widget.of.findRenderObject()! as RenderBox;
    _from = box.localToGlobal(Offset.zero, ancestor: Overlay.of(widget.of).context.findRenderObject()) & box.size;
  }

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
        size: MediaQuery.sizeOf(context),
        child: A4Theme(colors: widget.of.c, child: widget.skin.wear(TipData(widget.text, from: _from, leaving: _leaving))!),
      );
}
