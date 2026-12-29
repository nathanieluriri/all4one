import 'dart:math';

import '../data/fmt.dart' show percent;
import '../data/importer.dart' show ImportState;
import '../data/lang.dart';
import '../motion/kit.dart';
import 'app.dart';

/// A book that just came in drops onto the shelf and bounces, once.
class Landing extends StatefulWidget {
  const Landing(this.id, {super.key, required this.child});
  final String id;
  final Widget child;
  @override
  State<Landing> createState() => _LandingState();
}

class _LandingState extends State<Landing> {
  // Tiles that were there already cost nothing.
  late final bool _new = switch (app.lib.fresh.remove(widget.id)) { final w? => w.elapsed < const Duration(seconds: 6), _ => false };
  @override
  Widget build(BuildContext context) => _new ? _Drop(child: widget.child) : widget.child;
}

class _Drop extends StatefulWidget {
  const _Drop({required this.child});
  final Widget child;
  @override
  State<_Drop> createState() => _DropState();
}

class _DropState extends State<_Drop> with FxControl {
  final _y = Spring(0, 340, 20), _flat = Spring(1, 460, 13);
  bool _fell = false;

  @override
  FxRole get role => FxRole.read;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !lively) return;
      _y.x = -110;
      _fell = true;
      wake();
    });
  }

  @override
  bool move(double dt) {
    _y.step(dt);
    if (_fell && _y.x > -6) {
      _fell = false;
      _flat.x = .86;
      Haptic.beat();
      final s = box;
      if (s != null && strike() > 0) {
        final floor = s.width * 1.5;
        rear
          ..puff(Offset(4, floor), n: 3, size: 8, v: const Offset(-26, -10), life: .5)
          ..puff(Offset(s.width - 4, floor), n: 3, size: 8, v: const Offset(26, -10), life: .5);
      }
    }
    _flat.step(dt);
    return !(_y.rests && _flat.rests);
  }

  @override
  Widget build(BuildContext context) => staged(ListenableBuilder(
        listenable: frame,
        builder: (context, child) => Transform(
          transform: Matrix4.translationValues(0, _y.x, 0)..scaleByDouble(1 + (1 - _flat.x) * .3, _flat.x, 1, 1),
          alignment: const Alignment(0, .5),
          transformHitTests: false,
          child: child,
        ),
        child: widget.child,
      ));
}

/// The shape of the book that is on its way in, with its name.
class Coming extends StatefulWidget {
  const Coming(this.now, {super.key, required this.width});
  final ImportState now;
  final double width;
  @override
  State<Coming> createState() => _ComingState();
}

class _ComingState extends State<Coming> with FxControl {
  double _t = 0;
  @override
  FxRole get role => FxRole.read;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? wake() : null);
  }

  @override
  bool move(double dt) {
    _t += dt;
    return lively;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, n = widget.now, w = widget.width;
    return SizedBox(
      width: w,
      child: Semantics(
        label: t('library.work.adding', {'file': n.name}),
        excludeSemantics: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ListenableBuilder(
            listenable: frame,
            builder: (context, child) => Transform.translate(offset: Offset(0, lively ? -3 * sin(_t * 3.4).abs() : 0), child: child),
            child: Container(
              width: w,
              height: w * 1.5,
              padding: EdgeInsets.all(w * .1),
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(8), border: Border.all(color: c.lineStrong, width: 1.5)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final part in const [.9, .6]) Container(width: w * .8 * part, height: 8, margin: const EdgeInsets.only(bottom: 6), decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(4))),
                const Spacer(),
                if (n.total > 1) Text(percent(n.done / n.total), style: T.labelM.copyWith(color: c.text2)),
              ]),
            ),
          ),
          const SizedBox(height: 6),
          Text(n.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.titleS.copyWith(color: c.text2)),
        ]),
      ),
    );
  }
}
