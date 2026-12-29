import 'package:flutter/widgets.dart';

/// Fills [r] with one colour that turns into another on the way down.
void paintFall(Canvas canvas, Rect r, Color from, Color to) {
  if (r.isEmpty) return;
  // Some graphics drivers run out of digits on tall gradients and draw a hard
  // edge, so it is drawn small and stretched.
  const all = Rect.fromLTWH(0, 0, 1, 64);
  canvas
    ..save()
    ..translate(r.left, r.top)
    ..scale(r.width, r.height / 64)
    ..drawRect(all, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [from, to]).createShader(all))
    ..restore();
}

/// A page that runs from one colour to another, and glides to new ones.
class Fall extends StatelessWidget {
  const Fall(this.from, this.to, {super.key, required this.child});
  final Color from, to;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
        tween: _Two(end: (from, to)),
        duration: const Duration(milliseconds: 380),
        builder: (context, now, child) => CustomPaint(painter: _FallPainter(now.$1, now.$2), child: child),
        child: child,
      );
}

class _Two extends Tween<(Color, Color)> {
  _Two({super.end});
  @override
  (Color, Color) lerp(double t) => (Color.lerp(begin!.$1, end!.$1, t)!, Color.lerp(begin!.$2, end!.$2, t)!);
}

class _FallPainter extends CustomPainter {
  const _FallPainter(this.from, this.to);
  final Color from, to;
  @override
  void paint(Canvas canvas, Size size) => from == to ? canvas.drawRect(Offset.zero & size, Paint()..color = from) : paintFall(canvas, Offset.zero & size, from, to);
  @override
  bool shouldRepaint(_FallPainter old) => old.from != from || old.to != to;
}
