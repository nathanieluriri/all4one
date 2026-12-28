import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

class PagerController {
  _PagerState? _s;

  /// 1 goes on, -1 goes back.
  void turn(int dir) => _s?._turn(dir);
  bool get moving => _s?._dx.value != 0;
}

/// Shows one page and lets the reader swipe to the next or the last one. The
/// pages are asked for by their distance from the current one.
class Pager extends StatefulWidget {
  const Pager({super.key, required this.page, required this.onTurn, required this.controller, this.rtl = false, this.swipe = true, this.still = false, this.onEdge});
  final Widget? Function(int distance) page;
  final ValueChanged<int> onTurn;
  final ValueChanged<int>? onEdge;
  final PagerController controller;
  final bool rtl, swipe;

  /// Jumps instead of sliding, for Reduce motion.
  final bool still;

  @override
  State<Pager> createState() => _PagerState();
}

class _PagerState extends State<Pager> with SingleTickerProviderStateMixin {
  final _dx = ValueNotifier<double>(0);
  late final _run = AnimationController(vsync: this, duration: const Duration(milliseconds: 230))..addListener(_step);
  double _from = 0, _to = 0, _w = 1;
  int _dir = 0;

  @override
  void initState() {
    super.initState();
    widget.controller._s = this;
    _run.addStatusListener((s) {
      if (s == AnimationStatus.completed) _land();
    });
  }

  @override
  void didUpdateWidget(Pager old) {
    super.didUpdateWidget(old);
    widget.controller._s = this;
  }

  @override
  void dispose() {
    if (widget.controller._s == this) widget.controller._s = null;
    _run.dispose();
    _dx.dispose();
    super.dispose();
  }

  void _step() => _dx.value = _from + (_to - _from) * Curves.easeOutCubic.transform(_run.value);

  void _land() {
    final d = _dir;
    _dir = 0;
    _dx.value = 0;
    if (d != 0) widget.onTurn(d);
  }

  void _slide(double to, int dir) {
    _from = _dx.value;
    _to = to;
    _dir = dir;
    _run.forward(from: 0);
  }

  int get _side => widget.rtl ? -1 : 1;

  void _turn(int dir) {
    if (_run.isAnimating) {
      _run.stop();
      _land();
    }
    if (widget.page(dir) == null) return widget.onEdge?.call(dir);
    if (widget.still) return widget.onTurn(dir);
    _slide(-dir * _side * _w, dir);
  }

  void _drag(DragUpdateDetails d) {
    if (_run.isAnimating) return;
    var x = _dx.value + d.delta.dx;
    final dir = x < 0 ? _side : -_side;
    if (x != 0 && widget.page(dir) == null) x = (x * .4).clamp(-40, 40);
    _dx.value = x;
  }

  void _drop(DragEndDetails d) {
    if (_run.isAnimating) return;
    final v = d.velocity.pixelsPerSecond.dx, x = _dx.value;
    if (x == 0) return;
    final dir = x < 0 ? _side : -_side;
    final far = x.abs() > _w * .3 || (v.abs() > 350 && v.sign == x.sign);
    if (far && widget.page(dir) != null) {
      _slide(x.sign * _w, dir);
    } else {
      if (far) widget.onEdge?.call(dir);
      _slide(0, 0);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        _w = box.maxWidth;
        final stack = ClipRect(
          child: ValueListenableBuilder(
            valueListenable: _dx,
            builder: (context, x, _) {
              final other = x == 0 ? 0 : (x < 0 ? _side : -_side);
              return Stack(fit: StackFit.expand, children: [
                for (final d in {0, 1, -1})
                  if (widget.page(d) case final page?)
                    Offstage(
                      offstage: d != 0 && d != other,
                      child: Transform.translate(offset: Offset(x + d * _side * _w, 0), child: RepaintBoundary(child: page)),
                    ),
              ]);
            },
          ),
        );
        if (!widget.swipe) return stack;
        return RawGestureDetector(
          gestures: {
            HorizontalDragGestureRecognizer: GestureRecognizerFactoryWithHandlers<HorizontalDragGestureRecognizer>(
              () => HorizontalDragGestureRecognizer(supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.stylus, PointerDeviceKind.trackpad}),
              (r) => r
                ..onUpdate = _drag
                ..onEnd = _drop
                ..onCancel = () {
                  if (!_run.isAnimating && _dx.value != 0) _slide(0, 0);
                },
            ),
          },
          child: stack,
        );
      });
}
