import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import '../data/lang.dart';
import '../data/settings.dart';
import '../motion/data.dart';
import '../motion/fx.dart' show FxRole;
import '../motion/style.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'widgets.dart';

/// Changes the theme, and lets the new one spread over the screen from the middle of [from].
void wearTheme(BuildContext from, ThemePick pick) {
  final s = app.settings, look = Motion.read(from), box = from.findRenderObject();
  if (s.theme == pick) return;
  RenderRepaintBoundary? page;
  from.visitAncestorElements((e) {
    if (e.renderObject case final RenderRepaintBoundary b) page = b;
    return true;
  });
  final over = app.navigator.currentState?.overlay, was = page;
  if (look.on && !look.reduced && over != null && was != null && was.hasSize && box is RenderBox && box.hasSize) {
    final image = was.toImageSync(pixelRatio: MediaQuery.devicePixelRatioOf(from)), at = was.localToGlobal(Offset.zero) & was.size;
    late final OverlayEntry entry;
    entry = OverlayEntry(builder: (_) => _Spread(image, at, box.localToGlobal(box.size.center(Offset.zero)), pick == ThemePick.light ? A4Colors.day.listen : A4Colors.night.accent, () => entry.remove()));
    over.insert(entry);
  }
  s.set('theme', pick.name);
  if (pick == ThemePick.dark || pick == ThemePick.black) s.note('lastDark', pick.name);
}

/// The page as it was, with a hole in it that grows.
class _Spread extends StatefulWidget {
  const _Spread(this.image, this.at, this.from, this.rim, this.onEnd);
  final ui.Image image;
  final Rect at;
  final Offset from;
  final Color rim;
  final VoidCallback onEnd;
  @override
  State<_Spread> createState() => _SpreadState();
}

class _SpreadState extends State<_Spread> with SingleTickerProviderStateMixin {
  late final _run = AnimationController(vsync: this, duration: const Duration(milliseconds: 620))..forward().whenComplete(widget.onEnd);

  @override
  void dispose() {
    _run.dispose();
    widget.image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(child: CustomPaint(size: Size.infinite, painter: _Hole(widget, _run)));
}

class _Hole extends CustomPainter {
  _Hole(this.w, this.run) : super(repaint: run);
  final _Spread w;
  final Animation<double> run;

  @override
  void paint(Canvas c, Size size) {
    final far = [for (final p in [w.at.topLeft, w.at.topRight, w.at.bottomLeft, w.at.bottomRight]) (p - w.from).distance].reduce(max), k = Curves.easeInOutCubic.transform(run.value), r = 20 + (far + 30) * k;
    c
      ..save()
      ..clipPath(Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(w.at)
        ..addOval(Rect.fromCircle(center: w.from, radius: r)))
      ..drawImageRect(w.image, Offset.zero & Size(w.image.width.toDouble(), w.image.height.toDouble()), w.at, Paint())
      ..restore()
      ..drawPath(Path()
        ..fillType = PathFillType.evenOdd
        ..addOval(Rect.fromCircle(center: w.from, radius: r + 12 * (1 - k)))
        ..addOval(Rect.fromCircle(center: w.from, radius: r)), Paint()..color = w.rim);
  }

  @override
  bool shouldRepaint(_Hole old) => false;
}

/// The bulb over the list of themes. It wakes for the day, and night goes back to the dark theme that was worn last.
class DayNight extends StatelessWidget {
  const DayNight({super.key});

  @override
  Widget build(BuildContext context) {
    final day = !context.c.dark, last = ThemePick.values.asNameMap()[app.settings.raw('lastDark')] ?? ThemePick.dark;
    if (Motion.of(context).at(Place.dayNight) == null) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Column(children: [
        SizedBox(
          width: 230,
          child: Center(
            child: Builder(
              builder: (bulb) => Placed(Place.dayNight, ToggleData(day, label: t('settings.appearance.bulb'), role: FxRole.listen, onChanged: (v) => wearTheme(bulb, v ? ThemePick.light : last)), plain: (_, _) => const SizedBox()),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(t(day ? 'settings.appearance.bulbDay' : 'settings.appearance.bulbNight'), textAlign: TextAlign.center, style: T.bodyS.copyWith(color: context.c.text2)),
      ]),
    );
  }
}
