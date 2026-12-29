import 'dart:math';

import '../buddy/buddy.dart';
import '../motion/data.dart';
import '../motion/haptics.dart';
import '../motion/style.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'home_buddy.dart';
import 'widgets.dart';

/// A page that can be pulled down further than its top. Let go far enough, [onPull] runs and the page waits for it.
class PullPage extends StatefulWidget {
  const PullPage({super.key, required this.onPull, this.label, required this.child});
  final Future<void> Function() onPull;

  /// What it says while it is pulled, held far enough, and busy.
  final String Function(bool far, bool busy)? label;
  final Widget child;
  @override
  State<PullPage> createState() => PullPageState();
}

class PullPageState extends State<PullPage> with SingleTickerProviderStateMixin {
  static const _room = 84.0;
  late final _pull = AnimationController.unbounded(vsync: this);
  double _far = 0;
  bool _held = false, _busy = false, _done = false;

  @override
  void dispose() {
    _pull.dispose();
    super.dispose();
  }

  bool _heard(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical || _busy) return false;
    switch (n) {
      case ScrollStartNotification(:final dragDetails) when dragDetails != null && n.metrics.extentBefore == 0:
        _held = true;
        _far = 0;
      case OverscrollNotification(:final overscroll) when _held && n.dragDetails != null:
        _set(_far - overscroll);
      case ScrollUpdateNotification(:final scrollDelta?) when _held && _far > 0:
        n.dragDetails == null ? _free() : _set(_far - scrollDelta);
      case ScrollEndNotification() when _held:
        _free();
    }
    return false;
  }

  void _set(double far) {
    final was = _pull.value;
    _far = max(0, far);
    // It gets heavier the further it comes.
    _pull.value = _far / (_room * 1.5 + _far * .35);
    if (_pull.value >= 1 && was < 1) Haptic.tick();
  }

  void _free() {
    _held = false;
    _far = 0;
    _pull.value >= 1 ? go() : _back();
  }

  TickerFuture _back() => _pull.animateTo(0, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);

  Future<void> go() async {
    setState(() => _busy = true);
    Haptic.beat();
    await _pull.animateTo(1, duration: const Duration(milliseconds: 160), curve: Curves.easeOut);
    await Future.wait([widget.onPull(), Future<void>.delayed(const Duration(milliseconds: 1100))]);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _done = true;
    });
    await Future<void>.delayed(const Duration(milliseconds: 240));
    if (!mounted) return;
    await _back();
    if (mounted) setState(() => _done = false);
  }

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollNotification>(
        onNotification: _heard,
        child: AnimatedBuilder(
          animation: _pull,
          child: ColoredBox(color: context.c.canvas, child: widget.child),
          builder: (context, page) {
            final p = _pull.value, on = p > .001 || _busy || _done, say = widget.label?.call(p >= 1, _busy || _done), d = PullData(p, busy: _busy, done: _done, label: say, room: _room);
            return ClipRect(
              child: Stack(children: [
                if (on && Motion.of(context).at(Place.pull) == null) Positioned(left: 0, right: 0, top: 0, height: max(1, p * _room), child: _Peek(say)),
                Positioned.fill(child: Transform.translate(offset: Offset(0, p * _room), child: page)),
                if (on) Positioned.fill(child: IgnorePointer(child: Placed(Place.pull, d, plain: (_, _) => const SizedBox()))),
              ]),
            );
          },
        ),
      );
}

/// The buddy looks over the edge of the page that goes down.
class _Peek extends StatelessWidget {
  const _Peek(this.label);
  final String? label;
  @override
  Widget build(BuildContext context) => ClipRect(
        child: Stack(children: [
          if (HomeBuddy.here) Positioned(left: 0, right: 0, top: 12, child: Center(child: BuddyPicture(speciesOf(app.settings.buddy), size: 76))),
          if (label != null) Positioned(left: 20, right: 20, bottom: 4, child: HomeBuddy.here ? const SizedBox() : Text(label!, textAlign: TextAlign.center, style: T.labelM.copyWith(color: context.c.text2))),
        ]),
      );
}
