import '../data/lang.dart';
import '../data/models.dart' show clock;
import '../theme/tokens.dart';
import 'home_buddy.dart';
import 'nook.dart';
import 'widgets.dart';

/// The nook of the logo from inside: a lamp, a chair with the buddy on it, a shelf that still has room. The lamp can be
/// switched.
class NookRoom extends StatefulWidget {
  const NookRoom({super.key, required this.width});
  final double width;
  @override
  State<NookRoom> createState() => _NookRoomState();
}

class _NookRoomState extends State<NookRoom> {
  static const _w = 360.0, _h = 226.0;
  bool _lit = true;

  @override
  Widget build(BuildContext context) {
    final c = context.c, k = widget.width / _w, hour = clock().hour;
    return SizedBox(
      width: widget.width,
      height: _h * k,
      child: Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _Room(c, _lit, hour >= 6 && hour < 19))),
        Positioned(left: 44 * k, top: 60 * k, width: 60 * k, height: 60 * k, child: Tap(circle: true, label: t('home.lamp'), selected: _lit, onTap: () => setState(() => _lit = !_lit), child: const SizedBox.expand())),
        if (HomeBuddy.here) ...[
          Positioned(left: (133 - 60 * .85) * k, top: (166 - 60 * 1.15) * k, child: HomeBuddy(60 * k, hops: 2)),
          Positioned(left: 172 * k, top: 92 * k, child: ExcludeSemantics(child: _Bubble(t('home.hello'), k))),
        ],
      ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(this.text, this.k);
  final String text;
  final double k;
  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: const _Tail(),
        child: Container(
          constraints: BoxConstraints(maxWidth: 112 * k),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(color: Mark.paper, borderRadius: BorderRadius.circular(14)),
          child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.titleS.copyWith(color: Mark.ink)),
        ),
      );
}

class _Tail extends CustomPainter {
  const _Tail();
  @override
  void paint(Canvas c, Size s) => c.drawPath(
      Path()
        ..moveTo(14, s.height - 12)
        ..lineTo(-9, s.height + 5)
        ..lineTo(30, s.height - 3)
        ..close(),
      Paint()..color = Mark.paper);
  @override
  bool shouldRepaint(_Tail old) => false;
}

class _Room extends CustomPainter {
  _Room(this.c, this.lit, this.day);
  final A4Colors c;
  final bool lit, day;

  static Paint _f(int color) => Paint()..color = Color(color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 360);
    // The roof is the slant of the 4.
    final room = Path()
      ..moveTo(26, 216)
      ..quadraticBezierTo(10, 216, 10, 200)
      ..lineTo(10, 134)
      ..quadraticBezierTo(10, 122, 18, 113)
      ..lineTo(100, 20)
      ..quadraticBezierTo(109, 10, 122, 10)
      ..lineTo(334, 10)
      ..quadraticBezierTo(350, 10, 350, 26)
      ..lineTo(350, 200)
      ..quadraticBezierTo(350, 216, 334, 216)
      ..close();
    final wall = lit ? 0xFF35246E : 0xFF231850, floor = lit ? 0xFF2A1C5A : 0xFF1C1342;
    canvas
      ..save()
      ..clipPath(room)
      ..drawRect(const Rect.fromLTWH(0, 0, 360, 226), _f(wall));
    // Boards of the wall.
    for (var x = 40.0; x < 360; x += 40) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 1.6, 182), _f(lit ? 0xFF2D1E60 : 0xFF1E1546));
    }
    if (lit) {
      canvas
        ..drawPath(Path()..addPolygon(const [Offset(56, 104), Offset(92, 104), Offset(176, 226), Offset(-28, 226)], true), _f(0xFF5B3F86))
        ..drawPath(Path()..addPolygon(const [Offset(62, 78), Offset(86, 78), Offset(134, 0), Offset(14, 0)], true), _f(0xFF45307A));
    }
    canvas
      ..drawRect(const Rect.fromLTWH(0, 182, 360, 44), _f(floor))
      ..drawRect(const Rect.fromLTWH(0, 180, 360, 3), _f(0xFF1E1640));
    if (lit) canvas.drawOval(const Rect.fromLTWH(-6, 184, 210, 30), _f(0xFF573C7C));
    canvas.drawOval(const Rect.fromLTWH(70, 188, 176, 24), _f(0xFF6B2D5C));
    canvas.drawOval(const Rect.fromLTWH(80, 191, 156, 17), _f(0xFF83406F));

    _window(canvas);
    _shelf(canvas);
    _chair(canvas);
    _lamp(canvas);
    _plant(canvas);
    canvas.restore();

    // The bookmark hangs in like a curtain, and the edge of the opening is the 4 itself.
    canvas
      ..drawPath(
          Path()
            ..moveTo(300, 4)
            ..lineTo(332, 4)
            ..lineTo(332, 92)
            ..lineTo(316, 79)
            ..lineTo(300, 92)
            ..close(),
          Paint()..color = Mark.amber)
      ..drawPath(Path()..addPolygon(const [Offset(300, 4), Offset(332, 4), Offset(332, 13), Offset(300, 20)], true), Paint()..color = Mark.gold)
      ..drawPath(
          room,
          Paint()
            ..color = c.dark ? Mark.paper : const Color(0xFF6E48DB)
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = 9);
    canvas.drawPath(Path()..addPolygon(const [Offset(300, 4), Offset(332, 4), Offset(332, 24), Offset(300, 24)], true), Paint()..color = Mark.amber);
    canvas.restore();
  }

  void _window(Canvas c) {
    const at = Offset(190, 50);
    c
      ..drawCircle(at, 25, _f(0xFFD9CCFF))
      ..drawCircle(at, 20.5, _f(day ? 0xFF8FB8F0 : 0xFF14103A));
    if (day) {
      c
        ..drawCircle(at + const Offset(6, -5), 7, _f(0xFFFFD58A))
        ..drawOval(Rect.fromCenter(center: at + const Offset(-6, 8), width: 20, height: 8), _f(0xFFF2F1F6));
    } else {
      c
        ..drawCircle(at + const Offset(4, -3), 9, _f(0xFFFFE6B8))
        ..drawCircle(at + const Offset(8.5, -6), 8, _f(0xFF14103A));
      for (final (x, y) in const [(-10.0, -8.0), (-6.0, 7.0), (9.0, 10.0)]) {
        c.drawCircle(at + Offset(x, y), 1.2, _f(0xFFF2F1F6));
      }
    }
    c
      ..drawRect(Rect.fromCenter(center: at, width: 2.6, height: 42), _f(0xFFD9CCFF))
      ..drawRect(Rect.fromCenter(center: at, width: 42, height: 2.6), _f(0xFFD9CCFF));
  }

  void _shelf(Canvas c) {
    void book(double x, double w, double h, int color, [double lean = 0]) {
      c
        ..save()
        ..translate(x, 156)
        ..rotate(lean)
        ..drawRRect(RRect.fromLTRBR(0, -h, w, 0, const Radius.circular(1.6)), _f(color))
        ..drawRect(Rect.fromLTWH(0, -h + 5, w, 2), Paint()..color = const Color(0x55FFFFFF))
        ..restore();
    }

    c
      ..drawRRect(RRect.fromLTRBR(248, 156, 340, 161, const Radius.circular(2)), _f(0xFFB98A5A))
      ..drawRect(const Rect.fromLTWH(256, 161, 4, 7), _f(0xFF8F6640))
      ..drawRect(const Rect.fromLTWH(328, 161, 4, 7), _f(0xFF8F6640));
    book(254, 10, 32, 0xFFD9482B);
    book(265, 8, 27, 0xFFF2E6D0);
    book(274, 11, 35, 0xFF0F6E78);
    book(292, 9, 30, 0xFFE8C547, -.2);
  }

  void _chair(Canvas c) {
    const body = 0xFFD9482B, shade = 0xFFB23820, light = 0xFFEB6A4F;
    RRect r(double l, double t, double w, double h, double q) => RRect.fromRectAndRadius(Rect.fromLTWH(l, t, w, h), Radius.circular(q));
    c
      ..drawRRect(r(98, 188, 7, 14, 2), _f(0xFF6A4326))
      ..drawRRect(r(162, 188, 7, 14, 2), _f(0xFF6A4326))
      ..drawRRect(r(96, 96, 74, 84, 22), _f(body))
      ..drawRRect(r(104, 104, 58, 66, 16), _f(light))
      ..drawRRect(r(94, 162, 78, 30, 9), _f(shade))
      ..drawRRect(r(98, 158, 70, 20, 9), _f(body))
      ..drawRRect(r(84, 142, 20, 50, 10), _f(body))
      ..drawRRect(r(162, 142, 20, 50, 10), _f(body))
      ..drawRRect(r(84, 184, 98, 9, 4), _f(shade));
  }

  void _lamp(Canvas c) {
    c
      ..drawRect(const Rect.fromLTWH(72, 100, 4, 96), _f(0xFF14103A))
      ..drawRRect(RRect.fromLTRBR(58, 194, 90, 200, const Radius.circular(3)), _f(0xFF14103A))
      ..drawPath(Path()..addPolygon(const [Offset(62, 76), Offset(86, 76), Offset(98, 106), Offset(50, 106)], true), _f(lit ? 0xFFFFC15C : 0xFF8A6A3A))
      ..drawPath(Path()..addPolygon(const [Offset(62, 76), Offset(70, 76), Offset(64, 106), Offset(50, 106)], true), _f(lit ? 0xFFFFE0A6 : 0xFF9C7A48));
  }

  void _plant(Canvas c) {
    for (final (a, l) in const [(-.9, 24.0), (-.35, 32.0), (.15, 34.0), (.7, 26.0)]) {
      c
        ..save()
        ..translate(226, 182)
        ..rotate(a)
        ..drawOval(Rect.fromLTWH(-5, -l, 10, l), _f(a > 0 ? 0xFF3C9A70 : 0xFF2E7D5B))
        ..restore();
    }
    c.drawPath(Path()..addPolygon(const [Offset(213, 178), Offset(239, 178), Offset(235, 199), Offset(217, 199)], true), _f(0xFFE9E0FF));
  }

  @override
  bool shouldRepaint(_Room old) => old.c != c || old.lit != lit || old.day != day;
}
