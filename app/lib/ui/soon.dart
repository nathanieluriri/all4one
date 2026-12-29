import 'dart:async';
import 'dart:math';

import '../motion/fx.dart' show FxRole;
import '../motion/data.dart' show ProgressData;
import '../theme/tokens.dart';
import 'widgets.dart';

/// Something small that lives while a page or a word takes longer than a moment.
class Moment extends StatefulWidget {
  const Moment(this.label, {super.key, this.size = 64, this.part, this.listen = false, this.after = const Duration(milliseconds: 300)});
  final String label;
  final double size;
  final double? part;
  final bool listen;
  final Duration after;
  @override
  State<Moment> createState() => _MomentState();
}

class _MomentState extends State<Moment> {
  late bool _on = widget.after == Duration.zero;
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    if (!_on) _wait = Timer(widget.after, () => setState(() => _on = true));
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: widget.size,
        child: !_on
            ? null
            : Center(
                child: Placed(
                  Place.shortWait,
                  ProgressData(widget.part, label: widget.label, height: widget.size, role: widget.listen ? FxRole.listen : FxRole.read),
                  plain: (context, _) => Semantics(label: widget.label, child: SizedBox.square(dimension: 28, child: CircularProgressIndicator(value: widget.part, strokeWidth: 3, color: widget.listen ? context.c.listen : context.c.accent))),
                ),
              ),
      );
}

/// Where the lines of a page will be, while it is on its way.
class LinesSoon extends StatelessWidget {
  const LinesSoon({super.key, required this.ink, required this.label, this.size = 18, this.margin = 24, this.top = 60, this.width = 720, this.spin = true});
  final Color ink;
  final String label;
  final double size, margin, top, width;
  final bool spin;

  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _Lines(ink.withValues(alpha: .09), size, margin, top, width, spin))),
        if (spin) Positioned.fill(child: Center(child: Moment(label, size: 72))),
      ]);
}

class _Lines extends CustomPainter {
  const _Lines(this.color, this.size, this.margin, this.top, this.width, this.gap);
  final Color color;
  final bool gap;
  final double size, margin, top, width;

  @override
  void paint(Canvas c, Size s) {
    final w = min(width, s.width - margin * 2), left = (s.width - w) / 2, step = size * 1.7, high = size * .62, paint = Paint()..color = color;
    if (gap) c.saveLayer(Offset.zero & s, Paint());
    var y = top;
    for (var i = 0; y + step < s.height - 50; i++) {
      // Paragraphs of five to seven lines, the last one short.
      final last = i % 13 == 6 || i % 13 == 11, first = i == 0 || i % 13 == 7 || i % 13 == 12;
      final long = last ? .42 + (i * 37 % 40) / 100 : .93 + (i * 53 % 7) / 100, from = first ? size * 1.2 : 0;
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(left + from, y, w * long - from, high), Radius.circular(high / 2)), paint);
      y += step + (last ? size * .5 : 0);
    }
    if (!gap) return;
    final room = Rect.fromCircle(center: s.center(Offset.zero), radius: 110);
    c.drawRect(room, Paint()..blendMode = BlendMode.dstOut..shader = const RadialGradient(colors: [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)], stops: [0, .4, 1]).createShader(room));
    c.restore();
  }

  @override
  bool shouldRepaint(_Lines old) => old.color != color || old.size != size;
}
