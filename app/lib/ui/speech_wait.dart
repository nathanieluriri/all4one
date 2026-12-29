import 'dart:async';
import 'dart:io';
import 'dart:math';

import '../audio/speech.dart';
import '../audio/voices.dart';
import '../data/fmt.dart' as f;
import '../data/lang.dart';
import '../motion/data.dart' show ProgressData, WaitData;
import '../motion/fx.dart';
import '../motion/manga/progress.dart' show StormCloud;
import '../motion/manga/reel_draw.dart';
import '../motion/stage.dart';
import '../motion/style.dart' show Motion;
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'buddies.dart';
import 'settings_screen.dart' show StorageSettings;
import 'voice_sheet.dart';
import 'widgets.dart';

/// Whether the reader made the waiting small. Every wait begins big.
final waitFolded = ValueNotifier(false);

final _bold = T.titleS.copyWith(fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()]), _soft = _bold.copyWith(fontWeight: FontWeight.w500);

/// "6:40 of 10 min ready"
String readyLine(Speech s) => t('wait.ready', {'ready': f.timer(min(s.readyMs, s.goalMs)), 'goal': _goal(s.goalMs)});
String _goal(int goal) => goal % 60000 == 0 ? t('voice.time.bare.minutes', {'n': goal ~/ 60000}) : f.timer(goal);

/// What stands before and after the time in that line. [short] leaves the last word out.
(String, String) _ofGoal(int goal, {bool short = false}) {
  final all = t(short ? 'wait.readyShort' : 'wait.ready', {'goal': _goal(goal)}).split('{ready}');
  return (all.first, all.last);
}

/// How many words there is room for beside the numbers.
enum _Room { all, brief, least }

String _left(Duration? d, [_Room room = _Room.all]) {
  if (d == null) return room == _Room.least ? '' : t('wait.warmingUp');
  if (room == _Room.all) return t('wait.left', {'time': about(d)});
  return room == _Room.least || soon(d) ? about(d, Say.short) : t('wait.left', {'time': about(d, Say.short)});
}

/// The longest forms that line can take in one wait, so that the numbers beside it never have to make room for one of them.
List<String> _lefts(_Room room) => [for (final s in const [null, 3, 50, 60, 90]) _left(s == null ? null : Duration(seconds: s), room), if (room != _Room.least) t('wait.starting')];

/// What a voice that is slower than the reading says before the wait. With [quick] also that Quick never stops.
String? slowLine(Speech s, {bool quick = false}) {
  final lasts = s.lasts(s.goalMs);
  if (lasts == null || s.allOfIt) return null;
  return t(quick ? 'wait.slowQuick' : 'wait.slow', {'voice': s.voice?.name ?? t('wait.thisVoice'), 'time': about(lasts)});
}

bool _offersQuick(Speech s) => slowLine(s) != null && s.voice?.engine != Engine.quick && !(s.rateOf(Engine.quick) != null && s.rateOf(Engine.quick)! < s.speed);

/// The same for where one line has to be enough, the one with the most words first.
List<String> slowLines(Speech s) {
  final lasts = s.lasts(s.goalMs);
  if (lasts == null || s.allOfIt || s.fitting != null) return const [];
  final of = {'voice': s.voice?.name ?? t('wait.thisVoice'), 'time': about(lasts, Say.bare)};
  return [for (final k in _offersQuick(s) ? const ['quickStops', 'quickSlow', 'quickShort', 'quickFaster'] : const ['waitsAgain', 'stopsAgain', 'stopsShort', 'slow']) t('wait.line.$k', of)];
}

double _along(BuildContext context, String text, TextStyle style, [double most = 9]) =>
    (TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: most))..layout()).width;

/// The first of [lines] that isn't cut, or the last one.
class FirstThatFits extends StatelessWidget {
  const FirstThatFits(this.lines, {super.key, required this.style});
  final List<String> lines;
  final TextStyle style;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => Text(lines.firstWhere((l) => _along(context, l, DefaultTextStyle.of(context).style.merge(style)) <= box.maxWidth, orElse: () => lines.last), maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
      );
}

/// Grows out of the narration bar while the reader waits for speech: how much there is, how long it takes, and somebody
/// at work, who wears [Place.speechWait]. On small screens it gives way until four lines of the book can be read.
class SpeechWait extends StatefulWidget {
  const SpeechWait({super.key, this.over = false, this.early = false, this.small = false, this.had, this.open, this.home, this.head = 52, this.onStop});

  /// The wait has ended and the reading runs, [early] when the reader didn't want to wait for all of it. [had] is what was
  /// ready then, and what was waited for.
  final bool over, early, small;
  final (int, int)? had;
  final Animation<double>? open;

  /// Where the small reel of the bar is, from the corner of this. [head] is how high the line above is.
  final Offset? home;
  final double head;
  final VoidCallback? onStop;

  /// The bar alone is enough for the smallest screens.
  static bool fits(BuildContext context) => MediaQuery.sizeOf(context).height >= 340;

  /// The stage is on the left and the numbers on the right.
  static bool wide(BuildContext context) => low(context) || MediaQuery.sizeOf(context).width >= 660;

  /// A phone on its side. What a slow voice means is said in the line above then.
  static bool low(BuildContext context) => MediaQuery.sizeOf(context).height < 520;

  @override
  State<SpeechWait> createState() => _SpeechWaitState();
}

class _SpeechWaitState extends State<SpeechWait> {
  // They stay the same when the phone is turned.
  final _stage = GlobalKey(), _numbers = GlobalKey(), _tips = GlobalKey();

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([app.narrator, app.narrator.speech, app.packs, app.settings]), builder: _build);

  Widget _build(BuildContext context, Widget? _) {
    final c = context.c, n = app.narrator, s = n.speech, set = app.settings, stuck = n.problem, over = widget.over, early = over && widget.early;
    final low = SpeechWait.low(context), wide = SpeechWait.wide(context);
    final slow = over || stuck != null || s.fitting != null ? null : slowLine(s), offer = slow != null && _offersQuick(s);
    final slowText = low ? null : offer ? slowLine(s, quick: true) : slow;
    final (ready, goal) = widget.had ?? (s.readyMs, s.goalMs);

    // How much room there is, and what has to go when it is too little.
    final size = MediaQuery.sizeOf(context), pad = MediaQuery.paddingOf(context), scaler = MediaQuery.textScalerOf(context), g = grow(context);
    final all = min(720.0, size.width), font = DefaultTextStyle.of(context).style;
    final column = wide ? all * (low && (stuck != null || g > 1.2) ? .6 : .52) - 24 : all - 40;
    double lines(String text, TextStyle style, double width) => (TextPainter(text: TextSpan(text: text, style: font.merge(style)), textDirection: TextDirection.ltr, textScaler: scaler)..layout(maxWidth: width)).height;
    double along(String text, TextStyle style, [double most = 9]) => _along(context, text, font.merge(style), most);

    var first = s.fitting == null ? null : tHere('voice.fitting');
    if (first != null && along(first, _bold) * .85 > column) first = t('voice.fittingShort');
    double numbers({bool short = false}) {
      final (before, after) = _ofGoal(goal, short: short);
      return along(before, _soft) + along(f.timer(goal), _bold) + along(after, _soft);
    }

    double widest(_Room room) => (first == null ? _lefts(room) : const ['']).map((l) => along(l, T.bodyM.copyWith(fontWeight: FontWeight.w500))).reduce(max) + 14;
    final main = first == null ? numbers() : along(first, _bold);
    var oneRow = main + widest(_Room.all) <= column, bare = main > column, words = _Room.all;
    final room = size.height - pad.top - 94 - pad.bottom - widget.head - 4 * scaler.scale(set.readerSize) * max(2, set.readerLine);
    final tight = !wide && room < 250 && slow != null;
    final slowStyle = tight ? T.bodyS : T.bodyM;
    var told = stuck == null && first == null, tip = stuck == null, stage = low ? 90.0 : 152.0;
    double fixed() =>
        8 +
        (stuck != null ? lines(stuck, T.titleM, column) : 16 + 8 + 20 * g + (told && !oneRow ? 20 * g : 0)) +
        (tip ? 4 + 20 * g : 0) +
        (slowText == null ? 0 : tight ? 8 + lines(slowText, slowStyle, column) : 34 + lines(slowText, slowStyle, column - 24)) +
        12 + 44 + 12;
    // Fewer words for the numbers, if that gets them onto one line.
    void brief() {
      if (oneRow || !told) return;
      for (final (less, room) in const [(false, _Room.brief), (true, _Room.all), (true, _Room.brief), (false, _Room.least), (true, _Room.least)]) {
        if ((less ? numbers(short: true) : main) + widest(room) > column) continue;
        (oneRow, bare, words) = (true, less, room);
        return;
      }
    }

    if (wide) {
      if (low) brief();
      tip = tip && fixed() <= stage + 32;
    } else {
      if (room - fixed() < 104) tip = false;
      if (room - fixed() < 84) brief();
      stage = min(stage, room - fixed());
      if (stage < 60) stage = 0;
    }
    final left = over ? (early ? (words == _Room.least ? '' : t('wait.starting')) : t('wait.done')) : _left(s.left, words);

    final buddy = set.buddyOn && buddyOpen(set.buddy) ? set.buddy : null;
    final data = WaitData(
      s.fitting != null ? s.fitted : (ready / goal).clamp(0.0, 1.0),
      ready: ready / 1000,
      goal: goal / 1000,
      rate: s.rate,
      made: s.count,
      coming: s.coming.isEmpty && !s.toTheEnd && !n.wordless ? [for (final k in _trying) t('wait.trying.$k')] : s.coming,
      buddy: buddy,
      over: over,
      small: widget.small || early,
      failed: stuck != null,
      open: widget.open,
      home: widget.home,
      height: stage,
    );
    final show = stage == 0
        ? const SizedBox(width: double.infinity)
        : ExcludeSemantics(child: SizedBox(height: stage, child: Placed<ProgressData>(key: _stage, Place.speechWait, data, plain: (_, d) => Center(child: StillReel(d.value ?? 0, radius: d.height * .36)))));

    final parts = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (stuck != null)
        Semantics(liveRegion: true, child: Text(stuck, style: T.titleM.copyWith(color: c.text)))
      else
        _Told(ExcludeSemantics(child: _Progress(key: _numbers, part: data.value!, ready: ready, goal: goal, least: s.canStartNow ? min(ready, soonest) : 0, first: first, around: _ofGoal(goal, short: bare), left: told ? left : null, oneRow: oneRow, over: over))),
      if (tip) ...[const SizedBox(height: 4), _Tips(key: _tips, over: over, early: early, buddy: buddy, width: column)],
      if (slowText != null)
        tight
            ? Padding(padding: const EdgeInsets.only(top: 8), child: Text(slowText, style: slowStyle.copyWith(color: c.text2)))
            : Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: c.listenBox, borderRadius: BorderRadius.circular(12)),
                child: Text(slowText, style: slowStyle.copyWith(color: c.onListenBox)),
              ),
      const SizedBox(height: 12),
      // Nothing they throw may cover the numbers right above them.
      Calm(child: _buttons(context, column, along, offer: offer, stuck: stuck)),
      if (!wide) const SizedBox(height: 12),
    ]);

    final body = wide
        ? Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 12),
            child: Row(children: [
              SizedBox(width: all - column - 40, child: show),
              const SizedBox(width: 20),
              Expanded(child: parts),
              const SizedBox(width: 20),
            ]),
          )
        : Column(mainAxisSize: MainAxisSize.min, children: [
            show,
            Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 0), child: parts),
          ]);
    final most = size.height * .88 - pad.bottom - widget.head, need = wide ? max(stage, fixed() - 20) + 22 : stage + fixed();
    return need <= most ? body : ConstrainedBox(constraints: BoxConstraints(maxHeight: most), child: SingleChildScrollView(child: body));
  }

  /// What the reel gets to wind while the voice only tries itself out.
  static const _trying = ['oneTwoThree', 'hello', 'laLaLa', 'oneTwoThreeFour'];

  /// What helps when nothing more can be made, the best first.
  List<(String, VoidCallback)> _ways(BuildContext context, String stuck) {
    if (app.narrator.wordless) return [(t('narration.toBook'), widget.onStop ?? () => unawaited(app.narrator.close()))];
    final again = (t('common.tryAgain'), () => unawaited(app.narrator.play())), voice = (t('wait.chooseVoice'), () => unawaited(openSheet<void>(context, (_) => VoiceSheet(onStop: widget.onStop), tall: true)));
    if (app.narrator.speech.broken != null) return [(t('wait.getAgain'), () => unawaited(mendVoice(context))), voice];
    if (stuck == noRoom) return [(t('wait.freeSpace'), () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const StorageSettings()))), again];
    return [voice, again];
  }

  Widget _buttons(BuildContext context, double width, double Function(String, TextStyle, double) along, {required bool offer, required String? stuck}) {
    final c = context.c, n = app.narrator, s = n.speech, over = widget.over;
    double wide(String l, [double most = 1.3, FontWeight? weight]) => along(l, T.labelL.copyWith(fontWeight: weight), most) + 50;
    if (stuck != null) {
      final [(first, go), ...more] = _ways(context, stuck);
      if (more.isEmpty) return Align(alignment: Alignment.centerLeft, child: A4Button(first, go, look: Look.listen));
      final (other, go2) = more.first;
      final most = [1.3, 1.15, 1.0].where((m) => wide(first, m, FontWeight.w700) + wide(other, m) + 8 <= width).firstOrNull;
      final both = [A4Button(first, go, look: Look.listen, expand: most == null), A4Button(other, go2, look: Look.listenTonal, expand: most == null)];
      return MediaQuery.withClampedTextScaling(maxScaleFactor: most ?? 1.3, child: most == null ? Column(spacing: 8, children: both) : Row(spacing: 8, children: both));
    }
    final first = t('wait.startNow'), other = t('wait.tellMe'), quick = t('wait.useQuick');
    double needs(double most) => wide(first, most, FontWeight.w700) + (offer ? wide(quick, most) + 8 : 0) + 8;
    final both = needs(1.3) + wide(other) <= width, most = both ? 1.3 : [1.3, 1.15].firstWhere((m) => needs(m) + 44 <= width, orElse: () => 1);
    Future<void> tell() async {
      n.tellMe();
      if (app.live.canTell && !await app.live.askToTell()) {
        showNote(t('wait.notesOff'));
      } else {
        showNote(t('wait.meanwhile'));
      }
    }

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: most,
      child: Row(spacing: 8, children: [
        A4Button(first, over || !s.canStartNow ? null : n.startNow, look: Look.listen),
        if (offer) Flexible(child: A4Button(quick, () => useQuick(context), look: Look.listenTonal)),
        if (both)
          Flexible(child: A4Button(other, over ? null : tell, look: Look.listenTonal, expand: width < 420 && !offer))
        else
          IconBtn(A4Icons.bell, other, over ? null : tell, size: 20, box: 44, color: c.onListenBox, back: c.listenBox),
      ]),
    );
  }
}

/// The bar with its ten marks and the smoke at its tip, and the numbers, which count up instead of jumping.
class _Progress extends StatefulWidget {
  const _Progress({super.key, required this.part, required this.ready, required this.goal, required this.least, required this.first, required this.around, required this.left, required this.oneRow, required this.over});
  final double part;

  /// It never shows less than [least], which other parts of the panel go by already.
  final int ready, goal, least;

  /// Said in place of the numbers.
  final String? first, left;
  final (String, String) around;
  final bool oneRow, over;
  @override
  State<_Progress> createState() => _ProgressState();
}

class _ProgressState extends State<_Progress> with FxControl {
  final _cloud = StormCloud(), _mark = Spring(1, 420, 13);
  late final _sec = ValueNotifier(widget.ready ~/ 1000);
  late double _p = widget.part, _ms = widget.ready.toDouble();
  late int _marks = (_p * 10 + 1e-6).floor();

  @override
  FxRole get role => FxRole.listen;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? wake() : null);
  }

  @override
  void didUpdateWidget(_Progress old) {
    super.didUpdateWidget(old);
    // Without a clock, and after a jump back, the truth is there at once.
    if (!lively || widget.ready < _ms - 30000 || (widget.goal - old.goal).abs() > old.goal * .2) {
      _p = widget.part;
      _ms = widget.ready.toDouble();
      _marks = (_p * 10 + 1e-6).floor();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _count() : null);
    wake();
  }

  void _count() => _sec.value = min(widget.goal, _ms.round()) ~/ 1000;

  @override
  void dispose() {
    _sec.dispose();
    super.dispose();
  }

  @override
  bool move(double dt) {
    if (!lively) {
      _p = widget.part;
      _ms = widget.ready.toDouble();
      _mark.x = _mark.to = 1;
      _cloud.step(0, 0, 0);
      _count();
      return false;
    }
    // A sentence comes all at once, but it is counted: never more than there is, and never a second behind.
    final was = _p, more = widget.ready - _ms;
    _ms += more.sign * min(more.abs(), max(more.abs() * (1 - exp(-dt * (widget.over ? 20 : 4))), 900 * dt));
    _ms = max(_ms, widget.least.toDouble());
    if ((widget.ready - _ms).abs() < 60) _ms = widget.ready.toDouble();
    _p = widget.first == null ? clamp01(_ms / widget.goal) : _p + (widget.part - _p) * (1 - exp(-dt * 4));
    _count();
    final now = (_p * 10 + 1e-6).floor();
    if (now > _marks && now < 10) {
      _mark.x = 1.9;
      if (box case final b?) front.sized(.8).ticks(Offset(3 + (b.width - 6) * now / 10, 0), dir: -pi / 2, r: 4, len: 7, fan: .55, life: .35);
    }
    _marks = now;
    _mark.step(dt);
    _cloud.step(dt, widget.over ? 0 : 6 + 5 * sqrt(clamp01(_p)), dt == 0 ? 0 : (_p - was) / dt * 2);
    return !widget.over || !_cloud.rests || !_mark.rests;
  }

  void _paint(Canvas c, Size size) {
    final a = context.c, p = colors, line = a.dark ? p.fill : p.ink, edge = 3 + (size.width - 6) * clamp01(_p);
    final bar = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2));
    c
      ..drawRRect(bar, flat(line))
      ..drawRRect(bar.deflate(2.4), flat(a.dark ? a.surface3 : a.surface))
      ..save()
      ..clipRRect(bar.deflate(2.4))
      ..drawRect(Rect.fromLTRB(0, 0, edge, size.height), flat(a.listen))
      ..drawRect(Rect.fromLTRB(0, 0, edge, size.height * .36), flat(p.night ? p.accent : p.shade));
    for (var m = 1; m < 10; m++) {
      final x = 3 + (size.width - 6) * m / 10, tall = (m == 5 ? 7.5 : 4.5) * (m == _marks ? _mark.x : 1);
      c.drawLine(Offset(x, size.height), Offset(x, size.height - 2.4 - tall), pen(x < edge ? p.line : a.track, 2));
    }
    c.restore();
    _cloud.paint(c, Offset(edge, size.height / 2 - 1), p);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, soft = _soft.copyWith(color: c.text2);
    final numbers = widget.first != null
        ? Text(widget.first!, maxLines: 1, style: _bold.copyWith(color: c.text))
        : ValueListenableBuilder(
            valueListenable: _sec,
            builder: (_, sec, _) => Text.rich(
              TextSpan(children: [TextSpan(text: widget.around.$1, style: soft), TextSpan(text: f.timer(sec * 1000)), TextSpan(text: widget.around.$2, style: soft)]),
              maxLines: 1,
              style: _bold.copyWith(color: c.text),
            ),
          );
    // It is never cut, whatever is said here.
    Widget whole(Widget text) => FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: text);
    final left = widget.left == null ? null : Text(widget.left!, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.bodyM.copyWith(color: c.listenText, fontWeight: FontWeight.w500));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(height: 16, width: double.infinity, child: CustomPaint(painter: FxPainter(_paint, frame))),
      const SizedBox(height: 8),
      if (widget.oneRow) Row(children: [Expanded(child: whole(numbers)), if (left != null) ...[const SizedBox(width: 12), left]]) else ...[whole(numbers), ?left],
    ]);
  }
}

/// One quiet line. After half a minute it changes now and then, so that there is something to read.
class _Tips extends StatefulWidget {
  const _Tips({super.key, required this.over, required this.early, required this.buddy, required this.width});
  final bool over, early;
  final String? buddy;
  final double width;
  @override
  State<_Tips> createState() => _TipsState();
}

class _TipsState extends State<_Tips> {
  Timer? _timer;
  int _at = -1;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 30), () {
      _next();
      _timer = Timer.periodic(const Duration(seconds: 12), (_) => _next());
    });
  }

  void _next() => setState(() => _at++);

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _text(bool plays) {
    final s = app.narrator.speech, name = widget.buddy == null ? null : buddyNames[widget.buddy];
    bool fits(String l) => _along(context, l, DefaultTextStyle.of(context).style.merge(T.bodyM)) <= widget.width;
    String one(List<String> l) => l.firstWhere(fits, orElse: () => l.last);
    if (widget.over) return widget.early ? one([t('wait.restComes'), t('wait.restShort')]) : t('wait.hereWeGo');
    if (s.fitting != null) return one([t('wait.onceWhy'), t('wait.once')]);
    if (_at < 0) {
      return one(switch (s.why) {
        Why.start => [t('wait.startsItself'), t('wait.itStarts')],
        Why.jump => [t('wait.newPart'), t('wait.newPartShort'), t('wait.itStarts')],
        Why.dry => [t('wait.fellBehind'), t('wait.goesOnItself')],
      });
    }
    final tips = [
      if (s.nextChapter.isNotEmpty) t('wait.tip.next', {'chapter': s.nextChapter}),
      tHere('wait.tip.leave'),
      if (plays && name != null) t('wait.tip.hello', {'buddy': name}),
      t('wait.tip.kept'),
      if (plays) t('wait.tip.push'),
      t('wait.tip.water'),
      t('wait.tip.tapLine'),
      tHere('wait.tip.stays'),
      if (name != null) t('wait.tip.walks', {'buddy': name}),
      t('wait.tip.eyes'),
      t('wait.tip.timer'),
      t('wait.tip.whole'),
      t('wait.tip.mark'),
      t('wait.tip.ahead', {'voice': s.voice?.name ?? t('wait.theVoice')}),
      t('wait.tip.lean'),
      t('wait.tip.speed'),
      t('wait.tip.breath'),
      t('wait.tip.offline'),
      t('wait.tip.bookmark'),
      if (Platform.isAndroid) t('wait.tip.screen'),
      t('wait.tip.other'),
      t('wait.tip.free'),
    ].where(fits).toList();
    return tips.isEmpty ? t('wait.itStarts') : tips[_at % tips.length];
  }

  @override
  Widget build(BuildContext context) {
    final look = Motion.of(context), plays = look.at(Place.speechWait)?.id == 'manga.reel' && !look.reduced, text = _text(plays);
    return ClipRect(
      child: AnimatedSwitcher(
        duration: Duration(milliseconds: look.on && !look.reduced ? 380 : 0),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (now, before) => Stack(children: [...before, ?now]),
        transitionBuilder: (child, a) => SlideTransition(position: Tween(begin: Offset(0, child.key == ValueKey(text) ? 1.1 : -1.1), end: Offset.zero).animate(a), child: child),
        child: SizedBox(key: ValueKey(text), width: double.infinity, child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.bodyM.copyWith(color: context.c.text2))),
      ),
    );
  }
}

/// Tells screen readers how far it is, but not all the time.
class _Told extends StatefulWidget {
  const _Told(this.child);
  final Widget child;
  @override
  State<_Told> createState() => _ToldState();
}

class _ToldState extends State<_Told> {
  Timer? _timer;
  late var _now = _look();

  static (String, int, int) _look() {
    final s = app.narrator.speech;
    if (s.fitting != null) return ('', 0, 0);
    return s.goalMs < 60000 ? ('wait.told.seconds', min(s.readyMs, s.goalMs) ~/ 1000, s.goalMs ~/ 1000) : ('wait.told.minutes', s.minutes, (s.goalMs / 60000).round());
  }

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => setState(() => _now = _look()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(liveRegion: true, label: _now.$1.isEmpty ? tHere('voice.fitting') : t(_now.$1, {'ready': _now.$2, 'n': _now.$3}), child: widget.child);
}
