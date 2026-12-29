import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';

import '../data/models.dart';
import '../motion/style.dart';
import '../theme/tokens.dart';
import 'covers.dart';
import 'widgets.dart';

/// A cover on a shelf or a page. A book that is opened grows out of it, and goes back to it when it is closed.
class Standing extends StatefulWidget {
  const Standing(this.id, {super.key, required this.child});
  final String id;
  final Widget child;

  static final _all = <_StandingState>[];

  /// The book that is in the air, so that it isn't on the shelf or on the page of its route as well.
  static final _away = ValueNotifier<_Flying<Object?>?>(null);

  /// Where the last finger came down: of two covers of one book, the one it meant sets off.
  static Offset? _finger;
  static bool _hears = false;

  /// The cover of this book that can be seen now, on the page of [route] if that is given. [under] something that lies
  /// over all pages, their tickers are off.
  static _StandingState? _find(String id, {ModalRoute<Object?>? route, bool under = false}) {
    _StandingState? best;
    double far(_StandingState s) => _finger == null ? 0 : (s.spot!.center - _finger!).distance;
    for (final s in _all.reversed) {
      if (s.widget.id != id || !s.mounted) continue;
      final page = ModalRoute.of(s.context);
      if (route == null ? !(page?.isCurrent ?? true) : page != route) continue;
      if (!under && !TickerMode.valuesOf(s.context).enabled || s.spot == null) continue;
      if (best == null || far(s) < far(best)) best = s;
    }
    return best;
  }

  @override
  State<Standing> createState() => _StandingState();
}

class _StandingState extends State<Standing> {
  /// Where it is, if enough of it is on the screen.
  Rect? get spot {
    final box = mounted ? context.findRenderObject() : null;
    if (box is! RenderBox || !box.hasSize || !box.attached) return null;
    final r = box.localToGlobal(Offset.zero) & box.size, seen = r.intersect(Offset.zero & MediaQuery.sizeOf(context));
    return seen.width > r.width * .5 && seen.height > r.height * .4 ? r : null;
  }

  @override
  void initState() {
    super.initState();
    Standing._all.add(this);
    if (Standing._hears) return;
    Standing._hears = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute((e) => e is PointerDownEvent ? Standing._finger = e.position : null);
  }

  @override
  void dispose() {
    Standing._all.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    TickerMode.valuesOf(context);
    return ValueListenableBuilder(valueListenable: Standing._away, builder: (context, away, child) => Visibility.maintain(visible: away == null || away.item.id != widget.id || away._shelf != this && ModalRoute.of(context) != away, child: child!), child: widget.child);
  }
}

bool _moves(BuildContext context) => switch (Motion.read(context)) { final l => l.on && !l.reduced };

/// Opens a page of a book: its cover grows and swings open, and closes over the page on the way back. Without motion,
/// or where the cover can't be seen, it comes like any other page.
Route<V> bookRoute<V>(BuildContext context, Item item, WidgetBuilder page) {
  final from = _moves(context) ? Standing._find(item.id) : null;
  return from == null ? MaterialPageRoute<V>(builder: page) : _BookRoute<V>(item, from, page);
}

abstract class _Flying<V> extends PageRoute<V> {
  _Flying(this.item, _StandingState shelf, this.page, {super.settings}) : _shelf = shelf, from = shelf.spot;
  final Item item;
  final WidgetBuilder page;
  _StandingState? _shelf;
  Rect? from;

  /// The shelf may have been put in another order meanwhile.
  void _look() {
    if (_shelf?.spot == null || _shelf?.widget.id != item.id) _shelf = Standing._find(item.id, under: true);
    from = _shelf?.spot ?? (_shelf == null ? null : from);
  }

  @override
  Simulation? createSimulation({required bool forward}) => _Steady(animation!.value, forward ? 1 : 0, (forward ? transitionDuration : reverseTransitionDuration).inMilliseconds / 1000);

  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;
  @override
  bool get maintainState => true;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) => page(context);

  @override
  void install() {
    super.install();
    animation!.addStatusListener((s) {
      if (s == AnimationStatus.reverse) _look();
      Standing._away.value = s.isAnimating ? this : null;
    });
  }

  @override
  void dispose() {
    if (Standing._away.value == this) Standing._away.value = null;
    super.dispose();
  }
}

/// Goes on where it was after a late frame, so that opening a large book doesn't swallow the flight.
class _Steady extends Simulation {
  _Steady(this.from, this.to, this.length);
  final double from, to, length;
  double _last = 0, _gone = 0;

  @override
  double x(double time) {
    _gone += (time - _last).clamp(0, .034);
    _last = time;
    return from + (to - from) * min(1, _gone / length);
  }

  @override
  double dx(double time) => 0;
  @override
  bool isDone(double time) => _gone >= length;
}

class _BookRoute<V> extends _Flying<V> {
  _BookRoute(super.item, super.from, super.page);

  @override
  Duration get transitionDuration => const Duration(milliseconds: 420);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 360);

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) => AnimatedBuilder(
        animation: animation,
        builder: (context, child) {
          if (animation.isCompleted) return child!;
          if (animation.status == AnimationStatus.reverse) _look();
          final t = animation.value, home = from;
          if (home == null) return Opacity(opacity: t, child: Transform.scale(scale: .94 + .06 * t, child: child));
          final full = Offset.zero & MediaQuery.sizeOf(context);
          final rect = Rect.lerp(home, full, Curves.easeInOutCubic.transform(t))!;
          final open = Curves.easeInOutSine.transform(((t - .12) / .8).clamp(0, 1));
          final k = max(rect.width / full.width, rect.height / full.height), radius = 8.0 * (1 - t);
          return Stack(children: [
            Positioned.fill(child: IgnorePointer(child: ColoredBox(color: Color.fromRGBO(0, 0, 0, .5 * min(1, t * 2))))),
            Positioned.fill(
              child: ClipRRect(
                clipper: _Window(rect, radius),
                child: Transform(transform: Matrix4.translationValues(rect.left, rect.top, 0)..scaleByDouble(k, k, 1, 1), child: RepaintBoundary(child: child)),
              ),
            ),
            Positioned.fromRect(rect: rect, child: IgnorePointer(child: _Lid(item, home.width, open, radius))),
          ]);
        },
        child: child,
      );
}

class _Window extends CustomClipper<RRect> {
  _Window(this.rect, this.radius);
  final Rect rect;
  final double radius;
  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(rect, Radius.circular(radius));
  @override
  bool shouldReclip(_Window old) => old.rect != rect || old.radius != radius;
}

/// The cover, turning on its spine. Past the middle its inside is seen.
class _Lid extends StatelessWidget {
  const _Lid(this.item, this.width, this.open, this.radius);
  final Item item;
  final double width, open, radius;

  @override
  Widget build(BuildContext context) {
    final turn = open * pi * .92, back = turn > pi / 2, light = cos(turn).abs();
    if (open >= 1) return const SizedBox();
    return Transform(
      alignment: Alignment.centerLeft,
      transform: Matrix4.identity()
        ..setEntry(3, 2, .0009)
        ..rotateY(turn),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(fit: StackFit.expand, children: [
          if (back) const ColoredBox(color: Dye.paper) else FittedBox(fit: BoxFit.fill, child: Cover(item, width: width, radius: 0)),
          ColoredBox(color: Color.fromRGBO(0, 0, 0, (1 - light) * (back ? .4 : .55))),
        ]),
      ),
    );
  }
}

/// The page about a book: its cover flies from the shelf to its place there, and back.
Route<void> shelfRoute(BuildContext context, Item item, Widget page) {
  final settings = RouteSettings(arguments: page.runtimeType), from = _moves(context) ? Standing._find(item.id) : null;
  return from == null ? MaterialPageRoute<void>(settings: settings, builder: (_) => page) : _ShelfRoute(item, from, (_) => page, settings: settings);
}

class _ShelfRoute extends _Flying<void> {
  _ShelfRoute(super.item, super.from, super.page, {super.settings});

  @override
  Duration get transitionDuration => const Duration(milliseconds: 300);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 240);

  Rect? _to;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) => AnimatedBuilder(
        animation: animation,
        builder: (context, child) {
          if (animation.isCompleted) return child!;
          final t = animation.value, home = from, box = context.findRenderObject(), base = box is RenderBox && box.hasSize ? box.localToGlobal(Offset.zero) : Offset.zero;
          final to = Standing._find(item.id, route: this)?.spot ?? _to;
          _to = to;
          final rect = home == null || to == null ? home : Rect.lerp(home, to, Curves.easeInOutCubic.transform(t));
          return Stack(children: [
            Positioned.fill(child: Opacity(opacity: Curves.easeOut.transform(t), child: child)),
            if (rect != null) Positioned.fromRect(rect: rect.shift(-base), child: IgnorePointer(child: FittedBox(fit: BoxFit.fill, child: Cover(item, width: home!.width)))),
          ]);
        },
        child: child,
      );
}
