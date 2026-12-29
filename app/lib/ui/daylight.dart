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
    final r = far * 1.04 * Curves.easeInOutCubic.transform(at.value);
    c
      ..save()
      ..clipPath(Path.combine(PathOperation.difference, Path()..addRect(all), Path()..addOval(Rect.fromCircle(center: from, radius: r))))
      ..drawImageRect(before, Offset.zero & Size(before.width.toDouble(), before.height.toDouble()), all, Paint())
      ..restore();
    if (r <= 0 || at.value >= 1) return;
    // The light runs ahead as three rings, the thinnest one first.
    for (final (i, w) in const [16.0, 7.0, 3.0].indexed) {
      c.drawCircle(from, r + 4 + i * 15, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * (1 - at.value * .5)
        ..color = const Color(0xFFFFC15C).withValues(alpha: const [.85, .6, .35][i]));
    }
  }

  @override
  bool shouldRepaint(_SpreadPainter old) => old.before != before;
}
