import 'dart:async';
import 'dart:math';

import '../buddy/buddy.dart';
import '../motion/stage.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'widgets.dart';

/// The reader's buddy on something that isn't a page of a book: it stands on the lower edge of its box. It looks around
/// for a while and then holds still, so that nothing runs, until it is touched or something loud happens nearby.
class HomeBuddy extends StatefulWidget {
  const HomeBuddy(this.size, {super.key, this.hops = 0, this.listens = false});

  /// About how large the body is.
  final double size;

  /// How often it jumps for joy once it is seen.
  final int hops;
  final bool listens;

  static bool get here => app.settings.buddyOn;
  @override
  State<HomeBuddy> createState() => _HomeBuddyState();
}

class _HomeBuddyState extends State<HomeBuddy> with SingleTickerProviderStateMixin {
  late Species _who = speciesOf(app.settings.buddy);
  late Walker _walker = Walker(_who, listens: widget.listens)..shown = true;
  late final _beat = Beat(this, _tick);
  late int _hops = widget.hops;
  double _t = 0, _next = .5;
  bool _still = false;

  @override
  void initState() {
    super.initState();
    buddyShelf
      ..addListener(_ready)
      ..of(_who);
    stage.hits.addListener(_hear);
    app.settings.addListener(_dress);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = app.settings.buddyReduceMotion && MediaQuery.disableAnimationsOf(context), first = _t == 0;
    if (still != _still || first) (_still = still) ? _beat.stop() : _wake();
  }

  @override
  void didUpdateWidget(HomeBuddy old) {
    super.didUpdateWidget(old);
    if (widget.hops > old.hops) {
      _hops = widget.hops;
      _wake();
    }
  }

  @override
  void dispose() {
    app.settings.removeListener(_dress);
    stage.hits.removeListener(_hear);
    buddyShelf.removeListener(_ready);
    _beat.dispose();
    super.dispose();
  }

  void _dress() {
    final who = speciesOf(app.settings.buddy);
    if (who == _who) return;
    setState(() {
      _who = who;
      _walker = Walker(who, listens: widget.listens)..shown = true;
    });
    buddyShelf.of(who);
  }

  void _ready() => mounted ? setState(() {}) : null;

  void _wake() {
    if (_still) return;
    _t = .001;
    _next = .5;
    _beat
      ..start()
      ..wake();
  }

  void _hear() {
    final hit = stage.hits.value, box = context.findRenderObject();
    if (hit == null || _still || box is! RenderBox || !box.hasSize || !TickerMode.valuesOf(context).enabled) return;
    final away = hit.at - box.localToGlobal(box.size.center(Offset.zero));
    if (away.distance > 420) return;
    _walker.notice(away, cut: hit.cut);
    _wake();
  }

  bool _tick(double dt) {
    _t += dt;
    if (_hops > 0 && _t > _next && !_walker.hopping) {
      _hops--;
      _next = _t + .62;
      _walker.cheer(high: _hops.isEven ? .34 : .5);
    }
    _walker.step(dt, Offset.zero);
    if (_t > 24 && _walker.resting) scheduleMicrotask(_beat.stop);
    return _walker.resting;
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        excludeFromSemantics: true,
        onTap: () {
          _walker.cheer(high: .3);
          _wake();
        },
        child: CustomPaint(size: Size(widget.size * 1.7, widget.size * 1.15), painter: buddyShelf.of(_who) == null ? null : _Drawn(_walker, widget.size, !context.c.dark)),
      );
}

class _Drawn extends CustomPainter {
  _Drawn(this.walker, this.size, this.day) : super(repaint: walker);
  final Walker walker;
  final double size;
  final bool day;

  @override
  void paint(Canvas c, Size box) {
    walker.size = size * (walker.species == Species.pip ? 1.06 : 1);
    c.translate(box.width / 2, box.height - min(walker.sole, size * .12) - (walker.species.flies ? size * .3 : 0));
    walker.paint(c, day: day);
  }

  @override
  bool shouldRepaint(_Drawn old) => old.walker != walker || old.size != size || old.day != day;
}
