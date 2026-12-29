import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import 'fx.dart';
import 'style.dart';

/// Draws one piece. [k] is its age as a part of its life, from 0 to 1, [t] the same in seconds. It must depend on
/// nothing else, because a frame can be painted twice or not at all.
typedef Draw = void Function(Canvas c, double k, double t);

class _Piece {
  _Piece(this.life, this.draw);
  double life;
  final Draw draw;
  double t = 0;
  bool word = false;

  /// It shrinks away in no time, to make room.
  void hurry() => life = min(life, t + .07);
}

/// Paper that pieces live on for a moment, in the coordinates of the control it belongs to.
class Sheet extends ChangeNotifier {
  Sheet({this.over = false, this.where, this.box, this.may, this.saying}) : _own = false;

  /// One that somebody else moves on with [step] and paints. The stage doesn't know it.
  Sheet.own() : over = false, where = null, box = null, may = null, saying = null, _own = true;
  final bool _own;

  /// In front of the whole app, or behind its control.
  final bool over;
  final Offset? Function()? where;
  final Size? Function()? box;
  final bool Function()? may;

  /// Who speaks here. Of all that share it one word stands at a time.
  final Said Function()? saying;
  late final Said _mine = Said();

  /// Whether a page, sheet or dialog has come to lie on what throws here. What is in the air fades then, and nothing
  /// new is thrown over it.
  bool Function()? covered;
  double _shown = 1;
  final _live = <_Piece>[];
  Offset _at = Offset.zero;
  bool get busy => _live.isNotEmpty;
  bool get open => _own || !stage.still && (may?.call() ?? !stage.quiet);

  /// Where its corner lies in the app. Stays where it was once the control is gone.
  Offset get at => _at = where?.call() ?? _at;

  void add(double life, Draw draw) => _add(life, draw);

  /// A word: the one that still stands gives way to it.
  void say(double life, Draw draw) {
    final all = saying?.call() ?? _mine;
    all._word?.hurry();
    all._word = (_add(life, draw)?..word = true) ?? all._word;
  }

  /// A blade or a burst: those of an earlier reaction give way to it, not those that were drawn with it.
  void cut(double life, Draw draw) {
    final p = _add(life, draw);
    if (p == null) return;
    (saying?.call() ?? _mine)._blades
      ..removeWhere((p) => p.t >= p.life)
      ..add(p);
  }

  _Piece? _add(double life, Draw draw) {
    final p = _Piece(life, draw);
    if (!_own) {
      if (!open || stage.pieces >= stage.most) return null;
      if (covered?.call() ?? false) {
        if (!busy) return null;
      } else {
        _shown = 1;
      }
      _at = at;
      stage.pieces++;
      stage._sheets.add(this);
      stage.wake();
    }
    _live.add(p);
    return p;
  }

  void step(double dt) {
    final before = _live.length;
    for (final p in _live) {
      p.t += dt;
    }
    _live.removeWhere((p) => p.t >= p.life);
    if (!_own) stage.pieces -= before - _live.length;
    _shown = covered?.call() ?? false ? _shown - dt / .12 : 1;
    if (_shown <= 0) clear();
    notifyListeners();
  }

  void clear() {
    if (!_own) stage.pieces -= _live.length;
    _live.clear();
  }

  void paint(Canvas c, [Size? _]) {
    for (final p in _live) {
      c.save();
      p.draw(c, p.t / p.life, p.t);
      c.restore();
    }
  }

  @override
  void dispose() {
    clear();
    stage._sheets.remove(this);
    super.dispose();
  }
}

/// What was said last and how often in a row, by a control or by several that take turns, like notes.
///
/// Only a hand that presses the same thing again repeats itself. The beats of one story, however fast they follow, are
/// parts of one reaction: they keep its size.
class Said {
  _Piece? _word;
  final _blades = <_Piece>[];
  final _beats = <String, (int quick, int press, double at)>{};
  int _rest = -1;

  double _strike(String beat) {
    if (_rest != stage.rests) _beats.clear();
    _rest = stage.rests;
    final now = stage.now, press = stage.presses;
    final (quick, last, at) = _beats[beat] ?? (0, -1, -9.0);
    final n = now < at || now - at >= .6 ? 1 : (press == last ? quick : quick + 1);
    _beats[beat] = (n, press, now);
    for (final b in _blades) {
      b.hurry();
    }
    _blades.clear();
    return switch (n) { 1 => 1, 2 => .74, 3 => .56, 4 => 1.32, _ => .5 };
  }
}

class _Later {
  _Later(this.at, this.run, this.owner);
  final double at;
  final VoidCallback run;
  final Object? owner;
}

/// Something loud that just happened, for whoever wants to look up or duck.
class Hit {
  const Hit(this.at, this.power, {this.cut = false});
  final Offset at;
  final double power;
  final bool cut;
}

/// The one clock of all effects. It stands still while nothing lives.
class FxStage {
  static const limit = 400;

  Random random = Random();
  double now = 0;
  int pieces = 0;

  /// Goes up each time the clock stops, so that a pause can be told from a quick repeat.
  int rests = 0;

  /// How often a finger went down or a key was struck.
  int presses = 0;

  /// The seconds that really went by before this frame, also where `dt` was cut short. What is held counts these: a slow
  /// device must not make anybody hold longer.
  double passed = 0;

  /// Set while pictures or tests call [advance] themselves.
  bool manual = false;

  /// Nothing is thrown and springs jump to their end: less motion was asked for, or the app has no [FxOverlay].
  bool still = true;
  Strength strength = Strength.normal;

  /// This device was too slow three times in a row and gets half the pieces.
  bool half = false;
  VoidCallback? onSlow;
  /// How many sound words stand now.
  int get words => _sheets.fold(0, (n, s) => n + s._live.where((p) => p.word).length);
  int get most => half ? limit ~/ 2 : limit;

  /// The buddy listens here.
  final hits = ValueNotifier<Hit?>(null);

  final _front = FxFrame();
  final _sheets = <Sheet>{};
  final _awake = <FxControl>{};
  final _all = <FxControl>{};
  var _later = <_Later>[];
  final _pages = <Object>{};
  bool _jump = false;
  VoidCallback? _start;
  RenderBox? _box;
  Size size = Size.zero;
  EdgeInsets safe = EdgeInsets.zero;
  double dpr = 1;
  bool running = false;

  /// Lies in front of the app without belonging to a control. Its coordinates are those of the app.
  late final Sheet free = Sheet(over: true);
  Fx fx(FxColors colors, [double scale = 1]) => Fx(free, colors, scale);

  void wake() {
    if (!manual) _start?.call();
  }

  /// Like a timer, but counted by this clock.
  void later(double seconds, VoidCallback run, [Object? owner]) {
    if (_start == null && !manual) return run();
    _later.add(_Later(now + seconds, run, owner));
    wake();
  }

  /// Everything in the air goes, and what comes next is the same each time for the same [seed].
  void reset([int? seed]) {
    now = 0;
    rests++;
    if (seed != null) random = Random(seed);
    _later = [];
    clear();
  }

  void clear() {
    for (final s in [..._sheets]) {
      s
        ..clear()
        ..notifyListeners();
    }
    _sheets.clear();
    _front.next();
  }

  /// A page of a book is open and its bars are hidden: from here on only what the reader touches may move, and it stays
  /// inside its own box. See [QuietPage].
  bool get quiet => _pages.isNotEmpty;
  void hush(Object page, bool on) {
    if (on == _pages.contains(page)) return;
    if (!on) {
      _pages.remove(page);
      return;
    }
    _pages.add(page);
    for (final c in _all) {
      c._touched = null;
    }
    clear();
  }

  static final _clock = Stopwatch()..start();
  void _touch(Offset at) {
    if (!quiet) return;
    for (final c in _all) {
      final o = c.spot, s = c.box;
      if (o != null && s != null && (o & s).inflate(8).contains(at)) c._touched = _clock.elapsed;
    }
  }

  /// Moves everything on and answers whether it has to be called again.
  bool advance(double dt, {double? passed}) {
    this.passed = passed ?? dt;
    now += dt;
    final due = [for (final e in _later) if (e.at <= now) e]..sort((a, b) => a.at.compareTo(b.at));
    _later = [for (final e in _later) if (e.at > now) e];
    for (final e in due) {
      e.run();
    }
    for (final c in [..._awake]) {
      _jump = !c.lively;
      if (!c._step(dt)) _awake.remove(c);
    }
    _jump = false;
    var over = false;
    for (final s in [..._sheets]) {
      s.step(dt);
      over |= s.over;
      if (!s.busy) _sheets.remove(s);
    }
    if (over) _front.next();
    return _awake.isNotEmpty || _sheets.isNotEmpty || _later.isNotEmpty;
  }

  void _paint(Canvas c, Size _) {
    for (final s in _sheets) {
      if (!s.over) continue;
      final at = s.at;
      c.save();
      if (quiet) c.clipRect((at & (s.box?.call() ?? Size.zero)).inflate(10));
      c.translate(at.dx, at.dy);
      if (s._shown < 1) c.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, max(0, s._shown)));
      s.paint(c);
      if (s._shown < 1) c.restore();
      c.restore();
    }
  }

  // A reaction is all that happens between two rests of the clock.
  final _frames = <int>[];
  int _slow = 0;

  void _timings(List<FrameTiming> list) {
    if (running || _frames.isNotEmpty) _frames.addAll([for (final f in list) (f.buildDuration + f.rasterDuration).inMicroseconds]);
    if (running || _frames.length < 6) return;
    _frames.sort();
    judge(_frames[_frames.length ~/ 2] / 1000);
    _frames.clear();
  }

  /// Hears how long the usual frame of a reaction took, in milliseconds.
  void judge(double ms) {
    _slow = ms > 12 ? _slow + 1 : 0;
    if (_slow < 3 || half) return;
    half = true;
    onSlow?.call();
  }
}

final stage = FxStage();

/// Tells painters that something moved.
class FxFrame extends ChangeNotifier {
  void next() => notifyListeners();
}

/// Goes round the whole app, in the builder of the app widget, so that effects fly over the page, sheet or dialog
/// they were thrown on.
class FxOverlay extends StatefulWidget {
  const FxOverlay({super.key, required this.child});
  final Widget child;
  @override
  State<FxOverlay> createState() => _FxOverlayState();
}

class _FxOverlayState extends State<FxOverlay> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  var _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    stage._start = () {
      if (_ticker.isActive) return;
      _last = Duration.zero;
      stage.running = true;
      _ticker.start();
    };
    GestureBinding.instance.pointerRouter.addGlobalRoute(_pointer);
    HardwareKeyboard.instance.addHandler(_key);
    SchedulerBinding.instance.addTimingsCallback(stage._timings);
  }

  void _pointer(PointerEvent e) {
    if (e is PointerDownEvent) stage.presses++;
    if (e is PointerDownEvent || e is PointerMoveEvent) stage._touch(e.position);
  }

  bool _key(KeyEvent e) {
    if (e is! KeyUpEvent) stage.presses++;
    final box = FocusManager.instance.primaryFocus?.context?.findRenderObject();
    if (e is KeyDownEvent && stage.quiet && box is RenderBox && box.hasSize) stage._touch(box.localToGlobal(box.size.center(Offset.zero)));
    return false;
  }

  void _tick(Duration now) {
    // Somebody else moves the clock now.
    if (stage.manual) {
      stage.running = false;
      return _ticker.stop();
    }
    // After a late frame the drawings go on from where they were instead of jumping ahead.
    final passed = (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (stage.advance(min(.034, passed), passed: passed)) return;
    stage
      ..running = false
      ..rests += 1;
    _ticker.stop();
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(stage._timings);
    HardwareKeyboard.instance.removeHandler(_key);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_pointer);
    _ticker.dispose();
    stage
      ..reset()
      ..still = true
      ..running = false
      .._start = null
      .._box = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = Motion.of(context), media = MediaQuery.of(context);
    stage
      ..still = !look.on || look.reduced
      ..strength = look.strength
      ..size = media.size
      ..safe = media.padding
      ..dpr = media.devicePixelRatio;
    if (stage.still) stage.clear();
    return Stack(fit: StackFit.passthrough, children: [
      widget.child,
      Positioned.fill(
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: RepaintBoundary(
              child: Builder(builder: (context) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (context.mounted) stage._box = context.findRenderObject() as RenderBox?;
                });
                return CustomPaint(painter: FxPainter(stage._paint, stage._front));
              }),
            ),
          ),
        ),
      ),
    ]);
  }
}

/// Goes round a page of a book. While [hidden] says that its bars are away, and no sheet or dialog lies on it, nothing
/// plays that the reader didn't touch, and nothing is drawn over the text.
class QuietPage extends StatefulWidget {
  const QuietPage({super.key, required this.hidden, required this.child});
  final bool hidden;
  final Widget child;
  @override
  State<QuietPage> createState() => _QuietPageState();
}

class _QuietPageState extends State<QuietPage> {
  @override
  Widget build(BuildContext context) {
    stage.hush(this, widget.hidden && (ModalRoute.isCurrentOf(context) ?? true));
    return widget.child;
  }

  @override
  void dispose() {
    stage.hush(this, false);
    super.dispose();
  }
}

/// Paints with a function, again whenever [moves] says so. No widget is built for a frame.
class FxPainter extends CustomPainter {
  FxPainter(this.draw, Listenable moves) : super(repaint: moves);
  final void Function(Canvas c, Size size) draw;

  /// The time spent in all paint calls.
  static final cost = Stopwatch();

  @override
  void paint(Canvas canvas, Size size) {
    cost.start();
    draw(canvas, size);
    cost.stop();
  }

  @override
  bool shouldRepaint(FxPainter old) => old.draw != draw;
}

/// Chases [to], which may change at any time.
class Spring {
  Spring(this.x, this.k, this.d) : to = x;
  double x, to, v = 0;
  final double k, d;

  double step(double dt) {
    if (stage._jump) {
      v = 0;
      return x = to;
    }
    final n = (dt / .008).ceil(), h = dt / max(1, n);
    for (var i = 0; i < n; i++) {
      v += (k * (to - x) - d * v) * h;
      x += v * h;
    }
    if ((x - to).abs() < .001 && v.abs() < .01) {
      x = to;
      v = 0;
    }
    return x;
  }

  bool get rests => x == to && v == 0;
}

/// Goes round buttons beside something that has to stay readable: they still give way and leave some dust, but no word,
/// burst or stone flies over it.
class Calm extends InheritedWidget {
  const Calm({super.key, required super.child});
  @override
  bool updateShouldNotify(Calm old) => false;
}

/// Gives a control the clock and two sheets, one in front of the app and one behind its child. Everything is thrown in
/// the control's own coordinates: 0, 0 is its top left corner, also while its list scrolls.
mixin FxControl<W extends StatefulWidget> on State<W> {
  late final Sheet _over = Sheet(over: true, where: () => spot, box: () => box, may: () => lively && seen, saying: () => said);
  late final Sheet _behind = Sheet(may: () => lively && seen, saying: () => said);
  final _frame = FxFrame();

  /// Says that [move] ran, for painters and builders that show something it changed.
  Listenable get frame => _frame;
  Duration? _touched;
  double _power = 1;

  /// Shared by controls that follow each other, so that together they are as quiet as one.
  late final Said said = Said();

  FxRole get role;
  FxColors get colors => role.colors(context.c);

  /// Moves the control on and answers whether it needs another frame.
  bool move(double dt) => false;

  /// Call it whenever [move] has something to do again.
  void wake() {
    if (!mounted) return;
    if (stage._start == null && !stage.manual) {
      stage._jump = true;
      move(0);
      stage._jump = false;
      if (WidgetsBinding.instance.schedulerPhase != SchedulerPhase.persistentCallbacks) _frame.next();
      return;
    }
    stage._awake.add(this);
    stage.wake();
  }

  /// False when it has to go straight to its end and throw nothing.
  bool get lively => !stage.still && (!stage.quiet || (_touched != null && (FxStage._clock.elapsed - _touched!).inSeconds < 3));

  bool _step(double dt) {
    if (!mounted) return false;
    final busy = move(dt);
    _frame.next();
    return busy;
  }

  // Between leaving the tree and being disposed it is still mounted, but has no place any more.
  bool _out = false;
  @override
  void deactivate() {
    _out = true;
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _out = false;
  }

  Size? get box {
    final b = mounted && !_out ? context.findRenderObject() : null;
    return b is RenderBox && b.hasSize ? b.size : null;
  }

  /// Its corner in the app.
  Offset? get spot {
    final b = mounted && !_out ? context.findRenderObject() : null;
    if (b is! RenderBox || !b.attached || !b.hasSize) return null;
    final to = stage._box;
    return b.localToGlobal(Offset.zero, ancestor: to != null && to.attached ? to : null);
  }

  /// False while it is scrolled out of its list, cut off or put away: then nothing is thrown or shouted by it.
  bool get seen {
    final b = mounted && !_out ? context.findRenderObject() : null;
    // One that is gone may still say goodbye.
    if (b is! RenderBox || !b.attached || !b.hasSize || b.size.isEmpty) return true;
    RenderObject from = b;
    var left = Offset.zero & b.size;
    final wide = min(left.width / 2, 20), high = min(left.height / 2, 20);
    bool cut(Rect by) => (left = left.intersect(by)).width < wide || left.height < high;
    for (var p = b.parent; p != null && p is! RenderView; p = p.parent) {
      if (!p.paintsChild(from)) return false;
      final clip = p.describeApproximatePaintClip(from), way = Matrix4.identity();
      p.applyPaintTransform(from, way);
      left = MatrixUtils.transformRect(way, left);
      if (clip != null && cut(clip)) return false;
      from = p;
    }
    final screen = stage._box;
    return screen == null || !screen.attached || !screen.hasSize || !cut(screen.localToGlobal(Offset.zero) & screen.size);
  }

  /// Runs it on the beat, unless the control is gone by then.
  void after(double seconds, VoidCallback run) => stage.later(seconds, () => mounted ? run() : null, this);

  /// Begins a reaction. When the hand quickly does the same again it gets smaller, and the fourth quick one is a big one.
  /// All that is thrown until the next call has this size. 0 when nothing will be seen. A control that answers different
  /// things differently, like opening and picking, gives each its own [beat].
  double strike([String beat = '']) {
    if (!lively || !seen) return 0;
    return _power = said._strike(beat);
  }

  Fx get front {
    _over.covered ??= _under();
    return Fx(_over, colors, _power, _calm);
  }

  Fx get rear => Fx(_behind, colors, _power, _calm);
  bool get _calm => mounted && !_out && context.getInheritedWidgetOfExactType<Calm>() != null;

  /// Whether a route lies on the one this is on. One that was closed isn't covered: its last button may still burst.
  bool Function()? _under() {
    if (!mounted || _out) return null;
    final on = <ModalRoute<Object?>>[];
    for (var r = ModalRoute.of(context); r != null; r = r.navigator == null ? null : ModalRoute.of(r.navigator!.context)) {
      on.add(r);
    }
    return () => on.any((r) => r.isActive && !r.isCurrent);
  }

  /// Tells the buddy.
  void shout([Offset at = Offset.zero, bool cut = false]) {
    final o = spot;
    if (o != null && lively && seen && stage.strength.loud) stage.hits.value = Hit(o + at, _power, cut: cut);
  }

  @override
  void initState() {
    super.initState();
    stage._all.add(this);
    _behind.addListener(_stirred);
  }

  @override
  void dispose() {
    stage
      .._all.remove(this)
      .._awake.remove(this)
      .._later.removeWhere((e) => identical(e.owner, this));
    // What is in the air stays there and ends by itself.
    _over._at = _over._at;
    _behind.dispose();
    _frame.dispose();
    super.dispose();
  }

  // Whoever paints the sheet behind itself only looks at [frame], and its springs may be at rest long before the last
  // cloud is gone.
  void _stirred() {
    if (WidgetsBinding.instance.schedulerPhase != SchedulerPhase.persistentCallbacks) return _frame.next();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _frame.next() : null);
  }

  /// Paints what was thrown behind the control, for one that paints itself with [frame].
  void behind(Canvas c, [Size? _]) {
    c.save();
    if (stage.quiet) c.clipRect((Offset.zero & (box ?? Size.zero)).inflate(10));
    _behind.paint(c);
    c.restore();
  }

  /// [child] with the sheet behind it.
  Widget staged(Widget child) => CustomPaint(painter: FxPainter(behind, _behind), child: child);
}
