import 'dart:math';
import 'dart:ui' as ui;

import '../../buddy/buddy.dart';
import '../kit.dart';
import 'reel_acts.dart';
import 'reel_draw.dart';

/// The loader of docs/specs/3-narration.md. It isn't one of the 30.
final mangaReel = Control(
  Style.manga,
  'reel',
  words: const [...ReelStage.small, 'kira', 'hasshin'],
  skins: [Skin<ProgressData>(MangaReel.new)],
  leave: 1.55,
  film: Film(
    _toy,
    show: (_, toy) => SizedBox(height: 152, child: MangaReel(_toy(toy))),
    start: (toy) => toy.on = true,
    acts: [...run(.2, 14, 0, 1), (17, (f) => f.toy.on = false)],
    pose: (toy) => toy
      ..on = false
      ..value = .4,
    shots: const [.35, .7, 1.1, 2.4, 5.9, 9, 13.4, 14.4, 14.6, 14.75, 14.95, 15.3],
    size: const Size(390, 230),
    width: 390,
  ),
);

WaitData _toy(Toy toy) => WaitData(toy.value, ready: toy.value * 600, rate: toy.on ? 9 : 0, made: toy.value * 600 ~/ 5, coming: _alice, buddy: Species.values[toy.index % 5].name, over: toy.on && toy.value >= 1);

const _alice = [
  'There was nothing so very remarkable in that.',
  'Oh dear! Oh dear! I shall be late!',
  'The Rabbit actually took a watch out of its waistcoat-pocket.',
  'Down, down, down.',
  'Would the fall never come to an end?',
];

/// The reader's buddy runs on a big tape reel like on a log and winds up the sentences that are ready.
class MangaReel extends StatefulWidget {
  const MangaReel(this.data, {super.key});
  final ProgressData data;
  @override
  State<MangaReel> createState() => ReelStage();
}

/// Everything is measured on a stage that is 152 high, times [u].
class ReelStage extends State<MangaReel> with FxControl {
  static const small = ['pon', 'ding', 'bop', 'tweet', 'kira', 'pachin', 'fuwa'];

  late WaitData d = _full(widget.data);
  static WaitData _full(ProgressData d) => d is WaitData ? d : WaitData(d.value, ready: (d.value ?? 0) * 600, over: (d.value ?? 0) >= 1, failed: d.failed, height: d.height);

  @override
  FxRole get role => FxRole.listen;

  Species? get who => d.buddy == null ? null : speciesOf(d.buddy!);
  BuddySheet? get sheet => who == null ? null : buddyShelf.of(who!);
  bool get flies => who?.flies ?? false;

  double t = 0, u = 1, wide = 390, high = 152;
  late final tape = Tape(_sentence);
  late Stunt? act = _actOf(who);
  Stunt? _actOf(Species? s) => switch (s) { Species.silk => SilkAct(this), Species.pip => PipAct(this), Species.inko => InkoAct(this), Species.tako => TakoAct(this), Species.lumen => LumenAct(this), null => null };

  // The reel. [ran] is how far its rim went, in pixels; it is also how far the tape went.
  double ran = 0, speed = 0, _part = 0, _lap = 1, _since = 0, _went = 0, _roll = 0, _kick = 0, _flash = 0;
  final jolt = Spring(0, 420, 13), _pop = Spring(1, 300, 14);

  /// How high it hangs over the ground.
  double lift = 0;

  // The buddy. [lean] is where on the rim it stands: 0 on top, more to the right.
  double lean = 0, _leanV = 0, steps = 0, hop = 1, _hopLong = .5, _hopHigh = 20, looks = 0, puffed = 0;
  double face = -1, _turn = 1;
  final squash = Spring(0, 460, 15);
  bool aboard = false, _leaving = false;
  double _out = 0, _boarding = 1;

  // What happened already.
  late int _made = d.made, _beats = _beat;
  double _said = -9, _end = -1;
  bool _landed = false, _burst = false, _short = false;
  int _word = 0;

  double get rim => reelRim * u * (who == Species.tako ? .92 : 1);
  double get ground => high - 6 * u;
  Offset get _home => Offset(!lively ? wide / 2 : max(rim + 58 * u, min(wide * .3, 150 * u)), ground);

  /// Where the reel touches the ground.
  Offset get nip => _home - Offset((1 - _roll) * (_home.dx + rim * 1.4), 0);
  Offset get axle => nip - Offset(0, rim + lift);
  double get length => max(0, wide - nip.dx - (_book ? 40 * u : 0));

  /// Where the end of the tape isn't the edge of the screen it comes out of a book.
  bool get _book => wide < stage.size.width - 40;
  double get size => u * switch (who) { Species.pip => 41, Species.tako => 43, Species.lumen => 42, _ => 46 };

  /// How far one round of steps goes.
  double get stride => max(.3, who?.stride ?? 1) * (sheet?.unit ?? .5) * size;

  int get _beat => d.goal < 120 ? 0 : d.ready ~/ 60;
  bool get _rests => d.rate == 0 || d.failed;
  bool get over => _end >= 0;

  /// It stands where it belongs and isn't on its way in any more.
  bool get arrived => _boarding == 1;
  double get _open => d.open?.value ?? 1;

  @override
  void initState() {
    super.initState();
    buddyShelf.addListener(_drawn);
    _part = d.value ?? 0;
    if (_rests) _settle();
    _ride(who != null && !d.over);
    d.open?.addListener(_folding);
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? wake() : null);
  }

  /// The stage whose buddy is on the reel. A new one may come before the old one has gone.
  static ReelStage? _rider;
  void _ride(bool on) {
    if (!on && _rider != this) return;
    _rider = on ? this : null;
    buddyOnReel = on;
  }

  void _drawn() => WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  void _folding() => wake();

  /// Stands there at once, without coming in first.
  void _settle() {
    _roll = _boarding = 1;
    _landed = aboard = true;
    if (face == 1 && !flies) face = -1;
    tape.from = 0;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _dress();
  }

  void _dress() {
    final p = colors, by = min(1.2, MediaQuery.textScalerOf(context).scale(16) / 16) * max(.8, u);
    final lit = p.night ? p.fill : p.ink;
    tape.wear(T.titleM.copyWith(height: 1.1, fontSize: 16 * by, color: flies ? (p.night ? p.deep : p.line.withValues(alpha: .72)) : lit), lit);
  }

  @override
  void didUpdateWidget(MangaReel old) {
    super.didUpdateWidget(old);
    final was = d;
    d = _full(widget.data);
    if (was.open != d.open) {
      was.open?.removeListener(_folding);
      d.open?.addListener(_folding);
    }
    if (was.buddy != d.buddy) {
      act = _actOf(who);
      _dress();
    }
    if (d.ready < was.ready - 60) {
      _beats = _beat;
      if (!d.over) _end = -1;
    }
    if (d.rate == 0) _made = d.made;
    if (d.failed != was.failed) d.failed ? _snap() : tape.from = 0;
    if (was.over && !d.over) _again();
    _ride(!_leaving && (who != null && !d.over && aboard || _rider == this));
    wake();
  }

  /// The voice broke down, and so did the tape.
  void _snap() {
    if (!_landed) _settle();
    tape.from = 58 * u;
    if (!lively) return;
    jolt.v = 5;
    final at = nip + Offset(40 * u, -10 * u);
    front
      ..puff(at, size: 8 * u, n: 4, v: const Offset(10, -26), life: .6)
      ..ticks(at, dir: -pi / 2, r: 10 * u, len: 11 * u, fan: .6);
    looks = 0;
    jump(10, .36);
  }

  /// A new wait begins on the same stage.
  void _again() {
    _end = -1;
    _burst = _leaving = _short = false;
    _out = 0;
    hop = 1;
    tape.to = double.infinity;
    lean = _leanV = 0;
    looks = 0;
    _pop.to = 1;
  }

  @override
  void dispose() {
    _ride(false);
    buddyShelf.removeListener(_drawn);
    d.open?.removeListener(_folding);
    tape.dispose();
    act?.dispose();
    super.dispose();
  }

  final _shown = <String>[];

  /// The next sentence that wasn't on the tape yet. A fast voice makes many while one rides in.
  List<String> _sentence() {
    if (d.coming.isEmpty) return const [];
    final s = d.coming.firstWhere((s) => !_shown.contains(s), orElse: () => d.coming.firstWhere((s) => s != _shown.lastOrNull, orElse: () => d.coming.first));
    _shown
      ..remove(s)
      ..add(s);
    if (_shown.length > 8) _shown.removeAt(0);
    return [for (final w in s.replaceAll(RegExp(r'[_*]+'), '').split(RegExp(r'\s+'))) if (w.isNotEmpty) w];
  }

  // ---------------------------------------------------------------- moving

  @override
  bool move(double dt) {
    final s = box;
    if (s == null) return false;
    wide = s.width;
    high = s.height;
    if (u != (u = (high / 152).clamp(.4, 1.15))) _dress();
    if (!lively) {
      _part = d.value ?? 0;
      _ride(who != null && !d.over);
      _settle();
      tape.from = tape.to = double.infinity;
      jolt.x = jolt.to = 0;
      return false;
    }
    t += dt;
    for (final s in [jolt, _pop, squash]) {
      s.step(dt);
    }
    _flash = max(0, _flash - dt);
    _part += ((d.value ?? 0) - _part) * (1 - exp(-dt * (d.over ? 14 : 5)));
    if (((d.value ?? 0) - _part).abs() < .0005) _part = d.value ?? 0;
    _lap = min(1, _lap + dt / .45);
    if (!_landed) _comeIn(dt);
    if (d.over && !over) {
      // There was no time to come in, so it only says goodbye.
      if (!_landed) _short = true;
      if (!_landed) _settle();
      _end = 0;
    }
    if (over) _finish(dt);
    _turnReel(dt);
    if (_landed && (!d.failed || flies)) act?.step(dt);
    if (_landed && !d.failed) _whims(dt);
    _runOn(dt);
    _hear(dt);
    final folding = _open < 1 && _open > 0;
    if (over) return _end < 2.6 || folding;
    return !_rests || speed > .5 || hop < 1 || looks > 0 || _lap < 1 || !jolt.rests || !squash.rests || !_pop.rests || d.failed && flies && !act!.rests || folding;
  }

  double _coming = 0;

  /// The reel rolls in, the buddy hops on, and the tape shoots over.
  void _comeIn(double dt) {
    final was = nip.dx;
    _coming += dt * (d.small ? 1.5 : 1);
    _roll = Curves.easeOutCubic.transform(clamp01(_coming / .6));
    ran += nip.dx - was;
    if (_boarding == 1 && !aboard && _coming > (d.small ? 0 : .32)) {
      _boarding = 0;
      face = 1;
    }
    if (_boarding < 1) {
      _boarding = min(1, _boarding + dt / .42);
      if (_boarding == 1) _board();
    }
    if (_coming < .78 || !aboard) return;
    tape.pull(dt * 1100 * u, length, u);
    if (tape.from > 0) return;
    _landed = true;
    speed = 40 * u;
    jolt.v = 3;
    front
      ..puff(nip + Offset(26 * u, -5 * u), size: 5 * u, n: 3, v: const Offset(20, -20), life: .5)
      ..ticks(nip + Offset(34 * u, -12 * u), dir: -.8, r: 6, len: 10);
  }

  void _board() {
    aboard = true;
    if (who == null) return;
    squash.v = 9;
    jolt.v = flies ? 0 : 5;
    turnTo(-1);
    if (flies) return;
    for (final d in const [-1.0, 1.0]) {
      front.puff(nip + Offset(d * 34 * u, -4), size: 8 * u, n: 4, v: Offset(d * 40, -10), life: .6);
    }
  }

  void turnTo(double to) {
    if (face == to || _turn < 1) return;
    face = to;
    _turn = 0;
  }

  /// Rounds of steps in a second: a stroll for a slow voice, a sprint for a fast one.
  double get _pace {
    if (_rests || !_landed || over || looks > 0) return 0;
    final r = d.rate;
    // Nothing came for a long time, so nothing turns.
    if (_since > max(4, 14 / max(.05, r ?? 1))) return 0;
    return r == null ? .8 : lerp(.75, 4.6, sqrt(clamp01(log(1 + r) / log(13))) * clamp01(.35 + log(1 + r) / log(13)));
  }

  bool get sprints => speed / stride > 2.9;

  void _turnReel(double dt) {
    final want = _pace * (flies ? 24 * u : stride);
    speed += (want - speed) * (1 - exp(-dt * (over ? 9 : looks > 0 ? 7 : 3)));
    if (want == 0 && speed < .5) speed = 0;
    _kick *= exp(-dt * 1.7);
    if (_kick < 2) _kick = 0;
    final by = (speed + (over ? 0 : _kick)) * dt;
    ran += by;
    _went = by;
    if (_landed && !over) tape.pull(by, length, u);
  }

  /// How fast the rim goes now.
  double get rimSpeed => speed + (over ? 0 : _kick);

  /// Moves the buddy. Its feet go exactly as far as the rim under them.
  void _runOn(double dt) {
    _turn = min(1, _turn + dt / .2);
    looks = max(0, looks - dt);
    puffed *= exp(-dt * 9);
    if (looks == 0 && aboard && face == 1 && !over && !flies) turnTo(-1);
    if (_leaving) {
      _out += dt;
      if (_out > .5) _ride(false);
      return;
    }
    if (hop < 1) {
      hop = min(1, hop + dt / _hopLong);
      if (hop == 1) _touchDown();
    }
    if (!aboard || flies) return;
    final before = lean, lap = act?.around ?? 0;
    final want = over ? -.1 : -.04 + sin(t * .8) * .05 - clamp01(speed / (120 * u)) * .06 + (_kick / (170 * u)) * .55;
    _leanV += (-34 * (_free - want) - 8.5 * _leanV) * dt;
    _free += _leanV * dt;
    lean = _free - lap;
    if (hop >= 1) steps += (_went - (lean - before) * rim) / stride;
    if (hop < 1 || rimSpeed < 20 || who == null) return;
    for (_torn += dt * rimSpeed / (sprints ? 22 : 40) / u; _torn > 1; _torn--) {
      if (lap != 0 && lap < tau) continue;
      final heel = on(Offset(rnd(.35, .6), rnd(-.5, .02)));
      if (sprints && rnd(1) < .6) {
        front.lines(heel + Offset(6 * u, 0), n: 2, dir: 0, len: 40 * u, spread: 9 * u);
      } else {
        front.puff(on(const Offset(.42, 0)), size: rnd(2.4, 4.2) * u, n: 2, v: Offset(rnd(24, 46), rnd(-14, -2)), life: rnd(.35, .6));
      }
    }
  }

  double _free = 0, _torn = 0, _whim = 8;
  bool _glances = false;

  /// So that a long wait never looks the same: now and then it peeps at the reader in a jump, or trips and catches up.
  void _whims(double dt) {
    _whim -= dt;
    if (_whim > 0 || over || looks > 0 || hop < 1 || speed < 10 * u) return;
    _whim = rnd(7, 12);
    if (flies) {
      act?.minute();
    } else if (rnd(1) < .55) {
      jump(15, .56);
      _glances = hop < 1;
    } else {
      _kick = 105 * u;
      front
        ..ticks(on(const Offset(-.2, -1)), dir: -pi / 2, r: 4 * u, len: 8 * u, fan: .5)
        ..puff(on(const Offset(-.4, 0)), size: 5 * u, n: 3, v: const Offset(-20, -10), life: .4);
    }
  }

  void _touchDown() {
    _glances = false;
    squash.v = 7;
    jolt.v = 4;
    front
      ..puff(on(const Offset(-.4, 0)), size: 5 * u, n: 3, v: const Offset(-26, -8), life: .45)
      ..puff(on(const Offset(.4, 0)), size: 5 * u, n: 3, v: const Offset(26, -8), life: .45);
  }

  void jump(double high, [double long = .5]) {
    if (hop < 1 || !aboard || act != null && act!.around > 0) return;
    squash.v = 6;
    hop = 0;
    _hopLong = long;
    _hopHigh = high * u;
  }

  double get air => hop < 1 ? sin(hop * pi) * _hopHigh : 0;

  /// A place on the buddy, in sizes of it from between its feet, on the stage.
  Offset on(Offset p) {
    if (act?.at case final at?) return at + p * size;
    final a = lean - pi / 2, out = Offset.fromDirection(a, rim + air), q = p * size;
    return axle + out + _deep + Offset(q.dx * cos(lean) - q.dy * sin(lean), q.dx * sin(lean) + q.dy * cos(lean));
  }

  /// It stands between the two discs, but in front of them when it gets below.
  Offset get _deep => reelDepth * (u * .5 * (1 + cos(lean)) / 2);

  /// Every sentence and every minute that got ready.
  void _hear(double dt) {
    _since += dt;
    if (!_landed || over) return;
    if (!_warm && _part > .8 && !d.small && stage.strength.loud) {
      _warm = true;
      _shoutGo(soon: true);
    }
    if (d.made > _made) {
      _made = d.made;
      _since = 0;
      if (t - _puffed > .3) {
        _puffed = t;
        _lap = 0;
        // The words go in on the right, and what is left of them comes out on the left.
        final at = nip + Offset(-34 * u, -7 * u);
        front
          ..puff(at, size: rnd(5.5, 7.5) * u, n: 4, v: Offset(rnd(-34, -20), rnd(-30, -16)), life: rnd(.6, .8))
          ..ticks(at + Offset(-4 * u, -6 * u), n: 1, dir: pi + .7, r: 11 * u, len: 11 * u, life: .45);
        act?.sentence();
      }
    }
    if (_beat > _beats && d.ready < d.goal) {
      final half = _beat * 60 == (d.goal / 2).round();
      _beats = _beat;
      _pop.x = 1.12;
      jump(18);
      act?.minute();
      // A very fast voice would shout all the time.
      if (t - _said < 2.6 || (d.value ?? 0) > .97) return;
      _said = t;
      final word = half ? 'kira' : small[_word++ % small.length];
      final by = axle.dx + rim;
      say(word, flies ? Rect.fromLTRB(12, 0, by + 24 * u, ground - rim * 2 - 12 * u) : Rect.fromLTRB(by + 26 * u, 2 * u, min(wide - 12, by + 158 * u), ground - 40 * u), rot: rnd(-.12, .1), life: 1.05, look: WordLook.hollow);
      front.ticks(axle + Offset(rim * .8, -rim * .95), dir: -.7, r: 5 * u, len: 12 * u);
      if (half) front.kira(axle + Offset(rim + 150 * u, -rim * .9), r: 12 * u, life: .8);
    }
  }

  double _puffed = -9;
  bool _warm = false;

  /// Shouts [name] as big as it gets inside [place]. With [soon] it is only drawn ahead of the frame that needs it.
  void say(String name, Rect place, {double rot = 0, double life = 1, WordLook look = WordLook.solid, bool soon = false}) {
    final word = Words.of(name);
    if (word == null || place.width < 20 || place.height < 16) return;
    final lean = rot.abs() + .035, tall = word.size.height / word.size.width;
    // With its edge and the moment when it is larger than it stays.
    final w = min(place.width / (cos(lean) + tall * sin(lean)), place.height / (tall * cos(lean) + sin(lean))) / 1.2;
    if (soon) {
      word.warm(w, colors, look);
      return;
    }
    front.sfx(name, place.center, size: w * 100 / word.fit(100, stage.size.center(Offset.zero), 0).$1 / front.scale, rot: rot, life: life, look: look, shake: .8 * u);
  }

  void _shoutGo({bool soon = false}) => say('hasshin', Rect.fromLTRB(min(axle.dx - 6 * u, wide * .26), 0, wide - 10, ground + 2), rot: -.07, soon: soon);

  // ---------------------------------------------------------------- the end

  /// It brakes, crouches, leaps, and everything bursts.
  void _finish(double dt) {
    final was = _end;
    _end += dt;
    bool at(double s) => was < s && _end >= s || was == 0 && s == 0 && dt > 0;
    final hurry = _short || d.small || (d.value ?? 1) < 1, leap = hurry ? .24 : .44;
    if (at(0)) {
      act?.end();
      looks = 0;
      front.lines(nip + Offset(-26 * u, -3 * u), n: 5, dir: pi, len: 40 * u, spread: 4, life: .45);
      for (var i = 0; i < (hurry ? 2 : 4); i++) {
        after(i * .07, () => front.puff(nip + Offset(-(26 + i * 11) * u, -5 * u), size: (11 - i * 1.7) * u, v: const Offset(-38, -16), life: .7));
      }
    }
    tape.to = max(0, min(tape.to, length) - (_end > .1 ? dt * 1500 * u : 0));
    if (tape.to < 60 * u && !_burst) lift = 0;
    if (at(leap - .13)) squash.v = 14;
    if (at(leap)) {
      _leaving = true;
      squash
        ..x = -.5
        ..v = 0;
      if (who == null) _ride(false);
      front.puff(axle - Offset(0, rim), size: 9 * u, n: 5, v: const Offset(0, 24), life: .5);
    }
    if (at(leap + .06)) _blast(hurry);
  }

  void _blast(bool hurry) {
    _burst = true;
    Haptic.beat();
    final mid = axle;
    jolt.v = hurry ? 5 : 9;
    if (hurry) {
      rear.burst(mid, r: 74 * u, spikes: 13, life: .4);
      front.kira(mid + Offset(rim, -rim), r: 13 * u, life: .6);
      return;
    }
    _flash = .07;
    rear
      ..burst(mid, r: 112 * u, spikes: 19, life: .7)
      ..burst(mid, r: 74 * u, life: .4);
    for (final (n, dir) in const [(4, -pi + .3), (5, -.3)]) {
      front.yutaponCubes(mid - Offset(0, rim * .3), n: n, size: 11 * u, speed: 190 * u, dir: dir, arc: 1, grav: 210, life: .8);
    }
    for (var i = 0; i < 8; i++) {
      final a = pi + i / 7 * pi + rnd(-.15, .15);
      front.puff(mid + Offset(cos(a) * 70, sin(a) * 50 + 24) * u, size: rnd(8, 13) * u, v: Offset(cos(a) * 54, sin(a) * 34), life: rnd(.6, .95));
    }
    _shoutGo();
    front
      ..kira(Offset(wide - 26 * u, 20 * u), r: 14 * u, life: .9)
      ..kira(axle + Offset(-rim * .9, -rim * .8), r: 10 * u, life: .7);
    shout(mid);
  }

  // ---------------------------------------------------------------- touching

  void _tap(TapUpDetails x) {
    if (over || !_landed || !lively) return;
    final at = x.localPosition, body = Rect.fromCenter(center: on(const Offset(0, -.4)), width: max(48, size * 1.3), height: max(48, size));
    if (who != null && body.contains(at)) return greet();
    if ((at - axle).distance < rim + 14) spin();
  }

  /// It turns to the reader and says hello.
  void greet() {
    if (looks > 0 || act != null && act!.around > 0) return;
    Haptic.tick();
    looks = 1.7;
    jump(16, .42);
    front
      ..ticks(on(const Offset(0, -1.05)), dir: -pi / 2, r: 4, len: 10 * u, fan: .5)
      ..kira(on(const Offset(.7, -1.1)), r: 8 * u);
    wake();
  }

  /// A push that the buddy has to keep up with.
  void spin() {
    Haptic.tick();
    _kick = min(230 * u, _kick + 170 * u);
    _pop.x = 1.05;
    front
      ..wob(axle + Offset(rim + 8 * u, 0), r: 12 * u, life: .4)
      ..wob(axle - Offset(rim + 8 * u, 0), dir: -1, r: 12 * u, life: .4)
      ..ticks(axle, dir: 2.5, r: rim + 4 * u, len: 11 * u);
    wake();
  }

  // ---------------------------------------------------------------- painting

  static FxColors _negative(FxColors p) => FxColors(p.ink, p.line, p.shade, p.fill, p.line, p.fill, p.ink, p.fill, night: p.night);

  void _paint(Canvas c, Size s) {
    if (u == 0 || s.isEmpty) return;
    final p = _flash > 0 ? _negative(colors) : colors, m = 1 - _open, live = lively;
    if (m < 1) {
      c.drawLine(Offset(14 * (1 - m), ground + 2.4), Offset(wide - 14 * (1 - m), ground + 2.4), pen(context.c.lineStrong, 2));
      // Nothing bursts below the ground, where the numbers are.
      c
        ..save()
        ..clipRect(Rect.fromLTRB(-200, 0, wide + 200, ground + 1.4))
        // Wide and flat, so that its spikes stay below the title.
        ..translate(axle.dx, axle.dy)
        ..scale(1.2, .5)
        ..translate(-axle.dx, -axle.dy);
      behind(c);
      c
        ..restore()
        ..save();
      if (_book) c.clipRect(Rect.fromLTRB(-9, -80, wide - 34 * u, high + 9));
      tape.paint(c, nip, length, p, t, u, lift: lift, beam: act?.beam);
      c.restore();
      if (_book && live) _paintBook(c, p);
      if (!d.failed) act?.under(c, p);
    }
    // Folding, it flies to its small place in the bar.
    final to = d.home ?? Offset(30, -24), at = Offset.lerp(axle, to, m)!, k = lerp(1, d.home == null ? 0 : 14 / rim, m) * lerp(1, _pop.x, 1 - m), give = jolt.x * .5;
    c
      ..save()
      ..translate(at.dx, at.dy + rim * k)
      ..scale((1 + give) * k, (1 - give) * k)
      ..translate(0, -rim);
    // Below the top it runs behind the front disc.
    final under = lean < -.8 && lean > -tau + 1 && live && !flies;
    if (under) _paintBuddy(c);
    paintReel(c, p, radius: rim, turn: ran / rim + m * 5, part: _part, fresh: _lap);
    if (!under && (!flies || !live)) _paintBuddy(c);
    c.restore();
    if (m < 1 && (!d.failed || flies)) act?.over(c, p);
    if (m < 1 && d.failed && who != null && live && hop == 1) _paintWorry(c, p);
  }

  void _paintBuddy(Canvas c) {
    final sheet = this.sheet;
    if (sheet == null) return;
    if (!lively) {
      if (d.over) return;
      c.save();
      final foot = reelDepth * (u / 2) - Offset(0, rim);
      c
        ..translate(foot.dx, foot.dy + (flies ? size * .15 : 0))
        ..scale(-size, size);
      sheet.bent(c, 'listen', 0, r: rim / size, bend: flies ? 0 : 1);
      c.restore();
      return;
    }
    var up = air, grown = 1.0;
    c.save();
    if (_boarding < 1) {
      // From the left edge in one arc.
      final e = _boarding;
      c.translate((1 - e) * -(axle.dx + 40 * u), (1 - e) * 50 * u - sin(e * pi) * 36 * u);
    } else if (!aboard) {
      return c.restore();
    }
    if (_leaving) {
      if (_out > .55) return c.restore();
      final e = _out / .55;
      up = out(e) * 92 * u;
      grown = e < .62 ? 1 + sin(e / .62 * pi) * .25 : 1 - inn((e - .62) / .38);
    }
    final a = _leaving ? lean * (1 - _out) : lean;
    c
      ..translate(_deep.dx, _deep.dy)
      ..rotate(a)
      ..translate(0, -rim - up)
      ..rotate(over && !_leaving ? min(.24, speed / (90 * u) * .3) : -clamp01(speed / (130 * u)) * .07);
    if (grown != 1) {
      c
        ..translate(0, -size * .4)
        ..scale(max(.01, grown))
        ..translate(0, size * .4);
    }
    paintPose(c, sheet, r: rim / size, bend: clamp01(1 - up / (9 * u)));
    c.restore();
  }

  /// The buddy with its feet at the origin, in the pose of this moment.
  void paintPose(Canvas c, BuddySheet sheet, {double r = 9, double bend = 0}) {
    final sq = squash.x, fat = 1 + puffed;
    var (kind, phase, blend) = ('listen', t / 3.4, true);
    var way = face;
    if (_leaving) {
      (kind, phase, blend) = _out < .12 ? ('air', .1, false) : ('turn', .8, false);
    } else if (looks > 0) {
      // Round to the reader, and back again at the end.
      final k = min((1.7 - looks) / .16, looks / .16);
      (kind, phase, blend) = ('turn', min(3, (k * 4).floor()) / 4 + .01, false);
    } else if (_glances) {
      final k = min(hop / .22, (1 - hop) / .22);
      (kind, phase, blend) = ('turn', min(3, (k * 4).floor()) / 4 + .01, false);
    } else if (_turn < 1) {
      final n = sheet.count('turn'), i = (_turn * n * 2).floor().clamp(0, n * 2 - 1), late = i >= n;
      way = late ? face : -face;
      (kind, phase, blend) = ('turn', (late ? n * 2 - 1 - i : i) / n, false);
    } else if (_boarding < 1 || hop < 1) {
      (kind, phase, blend) = ('air', min(.99, hop < 1 ? hop : _boarding), false);
    } else if (d.failed) {
      (kind, phase, blend) = ('turn', .8, false);
    } else if (rimSpeed > 6 || !aboard) {
      (kind, phase) = ('walk', steps);
    }
    c
      ..save()
      ..scale(size * way * fat * (1 + sq * .32), size * fat * (1 - sq * .4));
    sheet.bent(c, kind, phase, r: r, bend: bend, blend: blend);
    c.restore();
  }

  /// Where its light hangs.
  Offset get lamp {
    final x = -size * .42 * face, y = size * .06, a = act!.tilt;
    return act!.at! + Offset(x * cos(a) - y * sin(a), x * sin(a) + y * cos(a) - size * .4);
  }

  /// The one that flies, with its light round it.
  void paintFlier(Canvas c, Offset at) {
    final sheet = this.sheet;
    if (sheet == null || !aboard && _boarding == 1) return;
    var grown = 1.0;
    if (_boarding < 1) at += Offset((1 - _boarding) * -(axle.dx + 60 * u), sin(_boarding * pi) * 40 * u);
    if (_leaving) {
      if (_out > .55) return;
      at -= Offset(0, out(_out / .55) * 92 * u);
      grown = _out < .34 ? 1 + sin(_out / .34 * pi) * .25 : 1 - inn((_out - .34) / .21);
    }
    final mid = Offset(0, -size * .4), glow = lamp + at - act!.at!, far = size * 1.05;
    c
      ..drawCircle(glow, far, Paint()
        ..blendMode = colors.night ? BlendMode.srcOver : BlendMode.multiply
        ..shader = ui.Gradient.radial(glow, far, [Color.fromRGBO(255, 196, 92, .3 + .07 * sin(t * 2.2)), const Color(0x00FFC45C)]))
      ..save()
      ..translate(at.dx + mid.dx, at.dy + mid.dy)
      ..rotate(act!.tilt)
      ..scale(max(.01, grown))
      ..translate(-mid.dx, -mid.dy);
    final (kind, phase) = looks > 0
        ? ('turn', min(3, (min((1.7 - looks) / .16, looks / .16) * 4).floor()) / 4 + .01)
        : _leaving
            ? ('turn', .8)
            : ('walk', t * 1.6);
    var way = face;
    if (_turn < 1 && kind == 'walk') {
      final n = sheet.count('turn'), i = (_turn * n * 2).floor().clamp(0, n * 2 - 1), late = i >= n;
      way = late ? face : -face;
      c.scale(size * way, size);
      sheet.draw(c, 'turn', (late ? n * 2 - 1 - i : i) / n);
    } else {
      c.scale(size * way * (1 + squash.x * .2), size * (1 - squash.x * .3));
      sheet.draw(c, kind, phase);
    }
    c.restore();
  }

  /// It looks at the reader and doesn't know what to do.
  void _paintWorry(Canvas c, FxColors p) {
    final at = on(flies ? const Offset(.3, -1.25) : const Offset(.5, -.95));
    drop(c, at, -pi / 2, 4.2 * u, p, lw: 1.2, tail: 2.2);
    drop(c, at + Offset(11 * u, 9 * u), -pi / 2 + .5, 3 * u, p, lw: 1.2, tail: 2.2);
  }

  /// A book at the right end, with a slot that the tape comes out of.
  void _paintBook(Canvas c, FxColors p) {
    final at = Offset(wide - 20 * u, ground), h = 62 * u, w = 34 * u, r = Radius.circular(3 * u);
    final cover = Path()..addRRect(RRect.fromLTRBR(at.dx - w / 2, at.dy - h, at.dx + w / 2, at.dy + u, r));
    final pages = Path()..addRect(Rect.fromLTRB(at.dx - w / 2 - 5 * u, at.dy - h + 5 * u, at.dx - w / 2 + 6 * u, at.dy - 3 * u));
    cel(c, pages, p, lw: 1.4 * u, light: Offset(-3 * u, 0));
    cel(c, cover, p, lw: 1.8 * u, light: Offset(-4 * u, -3 * u), fill: p.shade, shade: p.deep);
    c
      ..drawLine(Offset(at.dx + w * .28, at.dy - h + 3 * u), Offset(at.dx + w * .28, at.dy - 2 * u), pen(p.line, 1.6 * u))
      ..drawRect(Rect.fromLTRB(at.dx - w / 2 - 6 * u, at.dy - 13 * u, at.dx - w / 2 + 3 * u, at.dy + u), flat(p.line))
      ..drawPath(star(6 * u, n: 4, inner: .4).shift(Offset(at.dx - 2 * u, at.dy - h * .6)), flat(p.fill));
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: _tap,
        excludeFromSemantics: true,
        child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: FxPainter(_paint, frame))),
      );
}
