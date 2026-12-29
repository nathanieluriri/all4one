import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import '../motion/style.dart' show Motion;
import 'widgets.dart';

/// Changes day into night, or back, and lets the new light spread over the whole screen from [from], which is a place in
/// the window. Without animations it is there at once.
void spreadLight(BuildContext context, Offset from, VoidCallback change) {
  final look = Motion.read(context), over = Navigator.of(context, rootNavigator: true).overlay, media = MediaQuery.of(context);
  if (!look.on || look.reduced || over == null) return change();
  try {
    // ignore: invalid_use_of_protected_member
    final before = (RendererBinding.instance.renderViews.first.layer! as OffsetLayer).toImageSync(Offset.zero & (media.size * media.devicePixelRatio));
    late final OverlayEntry entry;
    entry = OverlayEntry(builder: (_) => _Spread(before, from, () => entry.remove()));
    over.insert(entry);
  } on Object catch (e) {
    debugPrint('light: $e');
  }
  change();
}

class _Spread extends StatefulWidget {
  const _Spread(this.before, this.from, this.onEnd);
  final ui.Image before;
  final Offset from;
  final VoidCallback onEnd;
  @override
  State<_Spread> createState() => _SpreadState();
}

class _SpreadState extends State<_Spread> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 760));

  @override
  void initState() {
    super.initState();
    // The first frame brings the new colours, under the old picture.
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _c.forward().whenComplete(widget.onEnd) : null);
  }

  @override
  void dispose() {
    _c.dispose();
    widget.before.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _SpreadPainter(widget.before, widget.from, _c))));
}

class _SpreadPainter extends CustomPainter {
  _SpreadPainter(this.before, this.from, this.at) : super(repaint: at);
  final ui.Image before;
  final Offset from;
  final Animation<double> at;

  @override
  void paint(Canvas c, Size s) {
    final all = Offset.zero & s, far = [s.topLeft(Offset.zero), s.topRight(Offset.zero), s.bottomLeft(Offset.zero), s.bottomRight(Offset.zero)].map((p) => (p - from).distance).reduce(max);
    final r = far * 1.04 * Curves.easeInOutCubic.transform(at.value), out = far * 1.04 + 60, room = Rect.fromCircle(center: from, radius: out);
    // Gradients, because a stroked circle wider than the window fills it on some graphics drivers.
    Shader rings(List<(double, Color)> stops) => RadialGradient(colors: [for (final (_, k) in stops) k], stops: [for (final (d, _) in stops) (d / out).clamp(0.0, 1.0)]).createShader(room);
    const none = Color(0x00FFC15C), full = Color(0xFF000000);
    c
      ..saveLayer(all, Paint())
      ..drawImageRect(before, Offset.zero & Size(before.width.toDouble(), before.height.toDouble()), all, Paint());
    if (r > 0) c.drawRect(all, Paint()..blendMode = BlendMode.dstOut..shader = rings([(0, full), (r, full), (r + 1.5, const Color(0x00000000))]));
    c.restore();
    if (r <= 0 || at.value >= 1) return;
    // The light runs ahead as three rings, the thinnest one last.
    final stops = <(double, Color)>[(0, none)];
    for (final (i, w) in const [16.0, 7.0, 3.0].indexed) {
      final mid = r + 4 + i * 15, half = w * (1 - at.value * .5) / 2, k = none.withValues(alpha: const [.85, .6, .35][i]);
      stops.addAll([(max(0, mid - half - 1), none), (max(0, mid - half), k), (mid + half, k), (mid + half + 1, none)]);
    }
    c.drawRect(all, Paint()..shader = rings(stops));
  }

  @override
  bool shouldRepaint(_SpreadPainter old) => old.before != before;
}
