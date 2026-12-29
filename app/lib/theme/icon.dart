import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'tokens.dart';

class IconPaths {
  const IconPaths(this.data);
  final List<String> data;

  static final _cache = <IconPaths, List<ui.Path>>{};

  List<ui.Path> get paths => _cache[this] ??= [for (final d in data) parseSvgPath(d)];
}

ui.Path parseSvgPath(String d) {
  final path = ui.Path();
  final tokens = RegExp(r'[MLHVCSQZz]|-?\d*\.?\d+(?:e-?\d+)?').allMatches(d).map((m) => m[0]!).toList();
  var i = 0;
  var cmd = '';
  double x = 0, y = 0;
  double next() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (RegExp(r'[A-Za-z]').hasMatch(tokens[i])) cmd = tokens[i++];
    switch (cmd) {
      case 'M':
        x = next();
        y = next();
        path.moveTo(x, y);
        cmd = 'L';
      case 'L':
        x = next();
        y = next();
        path.lineTo(x, y);
      case 'H':
        x = next();
        path.lineTo(x, y);
      case 'V':
        y = next();
        path.lineTo(x, y);
      case 'C':
        final a = next(), b = next(), c = next(), e = next();
        x = next();
        y = next();
        path.cubicTo(a, b, c, e, x, y);
      case 'Q':
        final a = next(), b = next();
        x = next();
        y = next();
        path.quadraticBezierTo(a, b, x, y);
      default:
        path.close();
        if (cmd != 'Z' && cmd != 'z') i++;
    }
  }
  return path;
}

/// The design file draws icons in two tones on list rows: the first two strokes
/// take the row colour and the rest keep the default icon colour.
class A4Icon extends StatelessWidget {
  const A4Icon(this.icon, {super.key, this.size = 24, this.color, this.rest, this.filled = false, this.label});
  final IconPaths icon;
  final double size;
  final Color? color;
  final Color? rest;
  final bool filled;
  final String? label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    excludeSemantics: true,
    child: CustomPaint(size: Size.square(size), painter: _IconPainter(icon, color ?? context.c.icon, rest, filled)),
  );
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.icon, this.color, this.rest, this.filled);
  final IconPaths icon;
  final Color color;
  final Color? rest;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final paths = icon.paths;
    for (var i = 0; i < paths.length; i++) {
      final paint = Paint()
        ..color = rest != null && i > 1 ? rest! : color
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (filled) canvas.drawPath(paths[i], Paint()..color = paint.color);
      canvas.drawPath(paths[i], paint);
    }
  }

  @override
  bool shouldRepaint(_IconPainter old) => old.icon != icon || old.color != color || old.rest != rest || old.filled != filled;
}
