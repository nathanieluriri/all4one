import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../data/lang.dart';
import '../motion/stage.dart' show stage;

enum Species {
  silk('Silk', .97, .27),
  pip('Pip', 1.0, .23),
  inko('Inko', .8, .04),
  tako('Tako', .55, .2),
  lumen('Lumen', 0, 0);

  const Species(this.title, this.stride, this.sole);
  final String title;
  String get line => t('buddy.line.$name');

  /// How far one round of steps goes, in body lengths of the 3D model. The
  /// firefly beats its wings by the clock instead.
  final double stride;

  /// How far the feet nearest to the reader reach below the middle ones.
  final double sole;
  bool get flies => stride == 0;
}

Species speciesOf(String name) => Species.values.asNameMap()[name] ?? Species.silk;

class _Shot {
  const _Shot(this.from, this.to);

  /// The part of the sheet, and where it goes for a buddy of size 1 that
  /// stands at 0, 0.
  final Rect from, to;
}

/// All the pictures of one buddy, made from its 3D model by tool/buddies.
class BuddySheet {
  BuddySheet._(this.image, this._shots, this.unit);
  final ui.Image image;
  final Map<String, List<_Shot>> _shots;

  /// One unit of the model for a buddy of size 1.
  final double unit;

  static Future<BuddySheet> load(Species s) async {
    final j = jsonDecode(await rootBundle.loadString('assets/buddies/${s.name}.json')) as Map<String, dynamic>;
    final all = j['shots'] as Map<String, dynamic>;
    final first = ((all['idle'] as List).first as List).cast<num>();
    // Wings take up room, but they don't make a buddy big.
    final mass = sqrt(first[2] * first[3]) * (s.flies ? .78 : 1);
    final sharp = WidgetsBinding.instance.platformDispatcher.views.fold(1.0, (a, v) => max(a, v.devicePixelRatio));
    final data = await ui.ImmutableBuffer.fromAsset('assets/buddies/${s.name}.webp');
    final about = await ui.ImageDescriptor.encoded(data);
    final k = min(1.0, max(200, 92 * sharp) / mass);
    final codec = await about.instantiateCodec(targetWidth: (about.width * k).round());
    final image = (await codec.getNextFrame()).image;
    final shrink = image.width / about.width;
    codec.dispose();
    about.dispose();
    data.dispose();
    final x = j['x'] as num, y = j['y'] as num;
    return BuddySheet._(image, {
      for (final MapEntry(:key, :value) in all.entries)
        key: [
          for (final f in value as List)
            if ((f as List).cast<num>() case [final a, final b, final w, final h, final l, final t])
              _Shot(Rect.fromLTWH(a * shrink, b * shrink, w * shrink, h * shrink), Rect.fromLTWH((l - x) / mass, (t - y) / mass, w / mass, h / mass)),
        ],
    }, (j['unit'] as num) / mass);
  }

  int count(String kind) => _shots[kind]?.length ?? 0;
  Rect box(String kind) => _shots[kind]!.first.to;

  void draw(Canvas c, String kind, double phase, {double alpha = 1, bool blend = false}) => _melt(kind, phase, alpha, blend, (s, a) => c.drawImageRect(image, s.from, s.to, Paint()
    ..filterQuality = FilterQuality.medium
    ..color = Color.fromRGBO(0, 0, 0, a)));

  late final _shader = ui.ImageShader(image, TileMode.clamp, TileMode.clamp, Matrix4.identity().storage, filterQuality: FilterQuality.medium);

  /// The same on round ground of radius [r], in sizes of the buddy: its feet follow the ground and its back half as much.
  void bent(Canvas c, String kind, double phase, {required double r, double bend = 1, bool blend = false}) => _melt(kind, phase, 1, blend, (s, a) {
        const n = 12;
        final at = Float32List(n * 4 + 4), from = Float32List(n * 4 + 4), corners = Uint16List(n * 6);
        for (var i = 0; i <= n; i++) {
          final u = i / n, x = s.to.left + s.to.width * u, drop = bend * (r - sqrt(max(r * r * .1, r * r - x * x)));
          at.setAll(i * 4, [x, s.to.top + drop * .5, x, s.to.bottom + drop]);
          from.setAll(i * 4, [s.from.left + s.from.width * u, s.from.top, s.from.left + s.from.width * u, s.from.bottom]);
          if (i < n) corners.setAll(i * 6, [i * 2, i * 2 + 1, i * 2 + 2, i * 2 + 1, i * 2 + 2, i * 2 + 3]);
        }
        final mesh = ui.Vertices.raw(ui.VertexMode.triangles, at, textureCoordinates: from, indices: corners);
        c.drawVertices(mesh, BlendMode.srcOver, Paint()
          ..shader = _shader
          ..color = Color.fromRGBO(0, 0, 0, a));
        mesh.dispose();
      });

  /// Finds the pictures for [phase], one or two that melt into each other.
  void _melt(String kind, double phase, double alpha, bool blend, void Function(_Shot s, double alpha) paint) {
    final l = _shots[kind]!, at = (phase % 1) * l.length, i = at.floor() % l.length;
    void one(int i, double a) => paint(l[i], a);
    final rest = at - i;
    final (shut, share) = _blinks[kind] ?? (-9, 0.0);
    // Eyes shut in an instant: that picture is never melted into the others.
    if (blend && i == shut && rest < share) return one(i, alpha);
    if (blend && (i == shut || i == shut - 1)) {
      one(shut - 1, alpha);
      return one(shut + 1, alpha * (rest + (i == shut ? 1 : 0)) / 2);
    }
    one(i, alpha);
    if (blend && rest > .02) one((i + 1) % l.length, alpha * rest);
  }

  /// The picture with shut eyes, and for how much of its time it shows.
  static const _blinks = {'idle': (8, .42), 'listen': (4, .7)};
}

/// Holds the pictures of the buddy in use and lets go of the others.
class BuddyShelf extends ChangeNotifier {
  /// Waits for the pictures. They may be let go again a few seconds later.
  Future<BuddySheet?> need(Species s) async {
    for (var i = 0; i < 200 && of(s) == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    return _ready[s];
  }

  final _ready = <Species, BuddySheet>{};
  final _busy = <Species>{};
  final _used = <Species, DateTime>{};
  Timer? _tidy;

  BuddySheet? of(Species s) {
    _used[s] = DateTime.now();
    if (_ready[s] case final sheet?) return sheet;
    if (_busy.add(s)) {
      BuddySheet.load(s).then((sheet) {
        _ready[s] = sheet;
        notifyListeners();
        _tidy ??= Timer.periodic(const Duration(seconds: 4), (_) => _sweep());
      }).catchError((Object e) {
        debugPrint('buddy: $e');
        // Another try may work, but not at once.
        Timer(const Duration(seconds: 5), () => _busy.remove(s));
      });
    }
    return null;
  }

  void _sweep() {
    if (_ready.length > 1) {
      final keep = _ready.keys.reduce((a, b) => _used[a]!.isAfter(_used[b]!) ? a : b);
      for (final s in _ready.keys.toList()) {
        if (s == keep || DateTime.now().difference(_used[s]!).inSeconds < 4) continue;
        _ready.remove(s)!.image.dispose();
        _busy.remove(s);
      }
    }
    if (_ready.length < 2) {
      _tidy?.cancel();
      _tidy = null;
    }
  }
}

final buddyShelf = BuddyShelf();

/// The buddy is busy on the reel of the narration bar, so it can't be on the page as well.
bool buddyOnReel = false;

/// Moves a buddy after a target. It walks along a line, jumps to the next one,
/// looks around when there is nothing to do and falls asleep after a while.
class Walker extends ChangeNotifier {
  Walker(this.species, {this.listens = false});
  final Species species;

  /// Whether it puts its headphones on while standing still.
  final bool listens;

  /// Where the feet are.
  Offset at = Offset.zero;

  /// About the width and height of the body.
  double size = 48;
  bool shown = false;

  String _kind = 'idle';
  double _phase = 0, _since = 0, _clock = 0;
  double _v = 0, _still = 9, _steps = 0, _squash = 0, _lift = 0;
  double _face = 1, _turn = 1;
  Offset _from = Offset.zero, _to = Offset.zero;
  double _hop = 1, _hopLength = .4, _hopHigh = 0;
  bool _pop = false;
  double _held = 0;

  /// It lies down where it is, whatever goes on.
  bool sleepy = false;

  bool get resting => _hop >= 1 && _turn >= 1 && _squash.abs() < .01 && _still > .3;
  bool get hopping => _hop < 1;

  /// Where a jump started, where it ends and how far it got.
  double get hopFrom => _from.dy;
  double get hopTo => _to.dy;
  double get hopPart => _pop ? (_hop < _gone ? 0 : 1) : Curves.easeInOut.transform(_hop);

  /// The moment of a jump out of sight when it is at neither end.
  static const _gone = .40;

  /// How far its nearest feet reach below [at].
  double get sole => species.sole * (buddyShelf.of(species)?.unit ?? .4) * size;

  void place(Offset p) {
    at = p;
    _v = 0;
    _hop = 1;
    _lift = 0;
    _still = 9;
    shown = true;
    notifyListeners();
  }

  void hide() {
    if (!shown) return;
    shown = false;
    notifyListeners();
  }

  /// Comes into sight on the spot.
  void appear(Offset p) {
    place(p);
    _leap(p, .5, size * .16, pop: true);
    _hop = _gone;
  }

  /// Jumps to a place nearby.
  void leap(Offset to) => _leap(to, .46, size * .42);

  /// A jump on the spot, for when someone taps it.
  void cheer({double high = .55}) {
    if (_hop < 1) return;
    _leap(at, .55, size * high);
  }

  /// Something loud happened [away] from here: it hops and looks there, or ducks under a cut.
  void notice(Offset away, {bool cut = false}) {
    if (_hop < 1) return;
    if (!cut || species.flies) _leap(at, .34, size * .1);
    if (cut && !species.flies) _squash = 3.4;
    final way = away.dx < 0 ? -1.0 : 1.0;
    if (away.dx.abs() < size || way == _face || _turn < 1) return;
    _face = way;
    _turn = 0;
    _still = 0;
  }

  void _leap(Offset to, double length, double high, {bool pop = false}) {
    _pop = pop;
    _from = at;
    _to = to;
    _hop = 0;
    _hopLength = length;
    _hopHigh = high;
    _v = 0;
    if (!species.flies) _squash = 1;
    if (!pop && (to.dx - at.dx).abs() > size) _face = to.dx < at.dx ? -1 : 1;
  }

  /// [target] is where the feet should be. [dt] is in seconds. [awake] is false
  /// while the book is paused. With more [pull] it hurries.
  void step(double dt, Offset target, {bool awake = true, double pull = 11}) {
    if (dt <= 0) return;
    if (!shown) return place(target);
    if (sleepy) {
      awake = false;
      target = at;
    }
    _clock += dt;
    _squash *= exp(-dt / .07);
    final sheet = buddyShelf.of(species);
    if (_hop < 1) {
      _hop = min(1, _hop + dt / _hopLength);
      // It lands where it was going, and jumps again if the words moved on.
      _to = Offset(target.dx + (_to.dx - target.dx) * exp(-dt * 16), _to.dy);
      at = Offset.lerp(_from, _to, hopPart)!;
      if (_pop) {
        if (hopPart == 1) _face = 1;
        final far = _hop < _gone ? _hop / _gone : 1 - (_hop - _gone) / (1 - _gone);
        _lift = far * far * _hopHigh;
      } else {
        _lift = sin(_hop * pi) * _hopHigh;
      }
      if (_hop >= 1) {
        _lift = 0;
        _still = .1;
        _squash = species.flies ? 0 : 1;
      }
    } else {
      final far = target - at;
      if (far.dx.abs() > size * (far.dy.abs() > 3 ? 1.6 : 9)) {
        // Right across the page it would run over the words, so it hops out of
        // sight at one end and in at the other.
        _leap(target, .34, size * .3, pop: true);
      } else if (far.dy.abs() > 3) {
        _leap(target, (.26 + far.distance / 1600).clamp(.28, .42), size * (species.flies ? .08 : far.dy > 3 ? .18 : .42));
      } else {
        final w = pull;
        final d = at.dx - target.dx, k = (_v + w * d) * dt, e = exp(-w * dt);
        final x = target.dx + (d + k) * e;
        _v = (_v - w * k) * e;
        final went = x - at.dx;
        at = Offset(x, target.dy);
        if (_v.abs() > size * .10) {
          _still = 0;
          final way = _v < 0 ? -1.0 : 1.0;
          if (way != _face && _turn >= 1 && _v.abs() > size * .4) {
            _face = way;
            _turn = 0;
          }
        } else {
          _still += dt;
          // Back to facing the text once it stands.
          if (_face < 0 && _still > .35 && _turn >= 1) {
            _face = 1;
            _turn = 0;
          }
        }
        final stride = max(.3, species.stride) * (sheet?.unit ?? .4) * size;
        _steps += min(went.abs() / stride, dt * 3);
      }
    }
    _held = awake ? 0 : _held + dt;
    _turn = min(1, _turn + dt / .22);
    final (kind, phase) = _now(awake);
    if (kind != _kind) {
      // A little squash covers the change from one pose to the next.
      if (!species.flies && _squash < .35) _squash = .35;
      _kind = kind;
      _since = _clock;
    }
    _phase = kind == _kind && !const {'walk', 'air'}.contains(kind) ? _loop(kind) : phase;
    notifyListeners();
  }

  double _loop(String kind) => (_clock - _since) / switch (kind) { 'listen' => 3.4, 'sleep' => 4.6, _ => 5.6 };

  (String, double) _now(bool awake) {
    if (species.flies && (_hop < 1 || _still < .3)) return ('walk', _clock * 1.6);
    if (_hop < 1) return ('air', _hop * .999);
    if (_still < .16) return ('walk', _steps);
    if (sleepy || !awake && _held > 40) return ('sleep', 0);
    return (listens && awake ? 'listen' : 'idle', 0);
  }

  /// How far it reaches to either side of its feet.
  double get half {
    final sheet = buddyShelf.of(species);
    if (sheet == null) return size * .7;
    final a = sheet.box('walk'), b = sheet.box('listen');
    return size * max(max(-a.left, a.right), max(-b.left, b.right));
  }

  /// The space it takes up on the page.
  Rect get bounds {
    final b = buddyShelf.of(species)?.box('idle') ?? const Rect.fromLTRB(-.7, -.8, .7, .1);
    return Rect.fromLTRB(at.dx + b.left * size, at.dy - _lift + b.top * size, at.dx + b.right * size, at.dy - _lift + b.bottom * size);
  }

  /// By [day], on a light page, its glow leaves the words black.
  void paint(Canvas c, {bool day = false}) {
    final sheet = shown ? buddyShelf.of(species) : null;
    if (sheet == null) return;
    var grown = 1.0;
    if (_pop && _hop < 1) grown = _hop < _gone ? 1 - Curves.easeIn.transform(_hop / _gone) : Curves.easeOutBack.transform((_hop - _gone) / (1 - _gone));
    if (grown < .05) return;
    c
      ..save()
      ..translate(at.dx, at.dy - _lift + (species.flies ? size * .15 : 0));
    if (grown != 1) {
      c
        ..translate(0, -size * .3)
        ..scale(grown)
        ..translate(0, size * .3);
    }
    if (species.flies) {
      // Its light falls on whatever is behind it.
      final at = Offset(-size * .42 * _face, -size * .34), far = size * 1.05;
      c.drawCircle(at, far, Paint()
        ..blendMode = day ? BlendMode.multiply : BlendMode.srcOver
        ..shader = ui.Gradient.radial(at, far, [Color.fromRGBO(255, 196, 92, .30 + .07 * sin(_clock * 2.2)), const Color(0x00FFC45C)]));
    }
    if (_turn < 1) {
      final n = sheet.count('turn'), i = (_turn * n * 2).floor().clamp(0, n * 2 - 1);
      final late = i >= n;
      c.scale(size * (late ? _face : -_face), size);
      sheet.draw(c, 'turn', (late ? n * 2 - 1 - i : i) / n);
      c.restore();
      return;
    }
    // A jump comes a little closer to the reader.
    final near = 1 + (_hop < 1 && !_pop && !species.flies ? sin(_hop * pi) * .09 : 0);
    c.scale(size * near * _face * (1 + _squash * .10), size * near * (1 - _squash * .15));
    // Wings beat too fast to melt one picture into the next.
    sheet.draw(c, _kind, _phase, blend: _kind != 'air' && !species.flies);
    c.restore();
  }
}

/// Calls [onTick] for every frame while something moves, and only about 30 times
/// a second while the buddy just breathes, so the screen can rest in between.
class Beat {
  Beat(TickerProvider vsync, this.onTick) {
    _ticker = vsync.createTicker((_) => _tick());
  }

  /// Gets the seconds since the last call and answers whether all is calm.
  final bool Function(double dt) onTick;
  late final Ticker _ticker;
  final _watch = Stopwatch();
  Timer? _wait;
  bool _on = false;

  void start() {
    if (_on) return;
    _on = true;
    _watch
      ..reset()
      ..start();
    _ticker.start();
  }

  void stop() {
    _on = false;
    _wait?.cancel();
    _watch.stop();
    if (_ticker.isActive) _ticker.stop();
  }

  /// For when something starts to move by itself.
  void wake() {
    if (!_on || _ticker.isActive) return;
    _wait?.cancel();
    _ticker.start();
  }

  void _tick() {
    final dt = min(.05, _watch.elapsedMicroseconds / 1e6);
    _watch.reset();
    var calm = false;
    try {
      calm = dt > 0 && onTick(dt);
    } on Object catch (e, s) {
      // One bad frame must not stop the ones after it.
      debugPrint('beat: $e\n$s');
    }
    if (!calm || !_on) return;
    _ticker.stop();
    _wait = Timer(const Duration(milliseconds: 26), wake);
  }

  void dispose() {
    stop();
    _ticker.dispose();
  }
}

/// A buddy standing by itself. It is a still picture unless [live].
class BuddyPicture extends StatelessWidget {
  const BuddyPicture(this.species, {super.key, this.size = 68, this.live = false, this.listens = false, this.even = false});
  final Species species;
  final double size;
  final bool live, listens;

  /// Makes long, flat buddies look as big as the others beside them.
  final bool even;

  @override
  Widget build(BuildContext context) {
    final still = Image.asset('assets/buddies/${species.name}_big.webp',
        width: size, height: size, fit: BoxFit.contain, filterQuality: FilterQuality.medium, cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).ceil().clamp(1, 900), excludeFromSemantics: true, gaplessPlayback: true);
    if (!live) return Transform.scale(scale: even && species == Species.pip ? 1.06 : 1, child: Padding(padding: EdgeInsets.all(size * .06), child: still));
    return SizedBox.square(dimension: size, child: LiveBuddy(species, listens: listens, still: Padding(padding: EdgeInsets.all(size * .06), child: still)));
  }
}

class LiveBuddy extends StatefulWidget {
  const LiveBuddy(this.species, {super.key, this.listens = false, this.still, this.fill = .62, this.day = false});
  final Species species;
  final bool listens;
  final Widget? still;

  /// How much of the box the body takes.
  final double fill;

  /// Whether it stands on a light page.
  final bool day;
  @override
  State<LiveBuddy> createState() => _LiveBuddyState();
}

class _LiveBuddyState extends State<LiveBuddy> with SingleTickerProviderStateMixin {
  late final _beat = Beat(this, _tick);
  late Walker _walker = _new();

  Walker _new() => Walker(widget.species, listens: widget.listens)..shown = true;

  @override
  void initState() {
    super.initState();
    buddyShelf
      ..addListener(_ready)
      ..of(widget.species);
    _beat.start();
    stage.hits.addListener(_hear);
  }

  void _hear() {
    final hit = stage.hits.value, box = context.findRenderObject();
    if (hit == null || box is! RenderBox || !box.hasSize) return;
    final away = hit.at - box.localToGlobal(box.size.center(Offset.zero));
    if (away.distance > 420) return;
    _walker.notice(away, cut: hit.cut);
    _beat.wake();
  }

  void _ready() => setState(() {});

  @override
  void didUpdateWidget(LiveBuddy old) {
    super.didUpdateWidget(old);
    if (old.species != widget.species || old.listens != widget.listens) _walker = _new()..appear(Offset.zero);
  }

  @override
  void dispose() {
    stage.hits.removeListener(_hear);
    buddyShelf.removeListener(_ready);
    _beat.dispose();
    super.dispose();
  }

  bool _tick(double dt) {
    _walker.step(dt, Offset.zero);
    return _walker.resting;
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () {
          _walker.cheer(high: .22);
          _beat.wake();
        },
        excludeFromSemantics: true,
        child: buddyShelf.of(widget.species) == null
            ? widget.still ?? const SizedBox.expand()
            : RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _LivePainter(_walker, widget.fill, widget.day))),
      );
}

class _LivePainter extends CustomPainter {
  _LivePainter(this.walker, this.fill, this.day) : super(repaint: walker);
  final Walker walker;
  final double fill;
  final bool day;

  @override
  void paint(Canvas canvas, Size size) {
    final b = buddyShelf.of(walker.species)?.box('idle');
    if (b == null) return;
    final tall = max(b.height, buddyShelf.of(walker.species)!.box('listen').height);
    walker.size = min(size.width * fill * 1.42 / b.width, size.height * fill * 1.36 / tall);
    canvas.translate(size.width / 2 - b.center.dx * walker.size, size.height * .55 - b.center.dy * walker.size);
    walker.paint(canvas, day: day);
  }

  @override
  bool shouldRepaint(_LivePainter old) => old.walker != walker || old.fill != fill || old.day != day;
}
