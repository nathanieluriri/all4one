import 'dart:async';
import 'dart:math';

import '../audio/speech.dart';
import '../audio/voices.dart';
import '../data/fmt.dart' as f;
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
import 'voice_sheet.dart';
import 'widgets.dart';

/// Whether the reader made the waiting small. Every wait begins big.
final waitFolded = ValueNotifier(false);

/// "6:40 of 10 min ready"
String readyLine(Speech s) => _line(s.readyMs, s.goalMs);
String _line(int ready, int goal) => '${f.timer(min(ready, goal))}${_ofGoal(goal)}';
String _ofGoal(int goal) => ' of ${goal % 60000 == 0 ? '${goal ~/ 60000} min' : f.timer(goal)} ready';

String leftLine(Speech s) {
  if (s.fitting != null) return '';
  final l = s.left;
  return l == null ? 'Warming up' : '${about(l)} left';
}

/// What a voice that is slower than the reading says before the wait.
String? slowLine(Speech s) {
  final lasts = s.lasts(s.goalMs);
  if (lasts == null || s.toTheEnd) return null;
  final goal = s.goalMs < 60000 ? '${s.goalMs ~/ 1000} seconds' : f.many((s.goalMs / 60000).round(), 'minute');
  return '${s.voice?.name ?? 'This voice'} is slower than it reads here. $goal ready ${s.goalMs < 90000 ? 'plays' : 'play'} for ${about(lasts)} without a stop.';
}

/// Grows out of the narration bar while the reader waits for speech: how much there is, how long it takes, and somebody
/// at work, who wears [Place.speechWait]. On small screens it gives way until four lines of the book can be read.
class SpeechWait extends StatelessWidget {
  const SpeechWait({super.key, this.over = false, this.small = false, this.had, this.open, this.home, this.head = 52, this.onStop});

  /// The wait has ended and the reading runs. [had] is what was ready then, and what was waited for.
  final bool over, small;
  final (int, int)? had;
  final Animation<double>? open;

  /// Where the small reel of the bar is, from the corner of this. [head] is how high the line above is.
  final Offset? home;
  final double head;
  final VoidCallback? onStop;

  /// The bar alone is enough for the smallest screens.
  static bool fits(BuildContext context) => MediaQuery.sizeOf(context).height >= 340;

  /// The stage is on the left and the numbers on the right.
  static bool wide(BuildContext context) => MediaQuery.sizeOf(context).height < 520 || MediaQuery.sizeOf(context).width >= 660;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([app.narrator, app.narrator.speech, app.packs, app.settings]), builder: _build);

  Widget _build(BuildContext context, Widget? _) {
    final c = context.c, n = app.narrator, s = n.speech, set = app.settings, stuck = n.problem;
    final slow = over || stuck != null || s.fitting != null ? null : slowLine(s);
    final offer = slow != null && s.voice?.engine != Engine.quick && !(s.rateOf(Engine.quick) != null && s.rateOf(Engine.quick)! < s.speed);
    final slowText = offer ? '$slow Quick never stops.' : slow;
    final (ready, goal) = had ?? (s.readyMs, s.goalMs);

    // How much room there is, and what has to go when it is too little.
    final size = MediaQuery.sizeOf(context), pad = MediaQuery.paddingOf(context), scaler = MediaQuery.textScalerOf(context), g = grow(context);
    final low = size.height < 520, wide = SpeechWait.wide(context), all = min(720.0, size.width);
    final column = wide ? all * .52 - 24 : all - 40;
    double lines(String text, TextStyle style, double width) => (TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, textScaler: scaler)..layout(maxWidth: width)).height;
    double along(String text, TextStyle style, [double most = 9]) => (TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, textScaler: scaler.clamp(maxScaleFactor: most))..layout()).width;

    var left = over ? 'Ready' : leftLine(s);
    final first = s.fitting != null ? 'Fitting the voice to this $device' : _line(ready, goal);
    var oneRow = along(first, T.titleS) + along(left, T.bodyM) + 14 < column;
    final room = size.height - pad.top - 94 - pad.bottom - head - 4 * scaler.scale(set.readerSize) * max(2, set.readerLine);
    final tight = !wide && room < 250 && slow != null;
    final slowStyle = tight ? T.bodyS : T.bodyM;
    var told = stuck == null && left.isNotEmpty, tip = stuck == null, stage = low ? 90.0 : 152.0;
    double fixed() =>
        8 +
        (stuck != null ? lines(stuck, T.titleM, column) : 16 + 8 + 20 * g + (told && !oneRow ? 20 * g : 0)) +
        (tip ? 4 + 20 * g : 0) +
        (slowText == null ? 0 : tight ? 8 + lines(slowText, slowStyle, column) : 34 + lines(slowText, slowStyle, column - 24)) +
        12 + 44 + 12;
    if (wide) {
      tip = tip && fixed() <= stage + 32;
    } else {
      if (room - fixed() < 104) tip = false;
      if (room - fixed() < 84 && !oneRow) {
        // Shorter words for the time, if they get it onto the line of the others.
        final words = left.replaceFirst('about ', '').replaceFirst('a minute', '1 min').replaceFirst('a few seconds left', 'soon'), brief = [words, words.replaceFirst(' left', '')];
        final fits = brief.where((b) => along(first, T.titleS) + along(b, T.bodyM) + 12 < column).firstOrNull;
        oneRow = told = fits != null;
        left = fits ?? left;
      }
      stage = min(stage, room - fixed());
      if (stage < 60) stage = 0;
    }

    final buddy = set.buddyOn && buddyOpen(set.buddy) ? set.buddy : null;
    final data = WaitData(
      s.fitting != null ? s.fitted : (ready / goal).clamp(0.0, 1.0),
      ready: ready / 1000,
      goal: goal / 1000,
      rate: s.rate,
      made: s.count,
      coming: s.coming.isEmpty && !s.toTheEnd ? _trying : s.coming,
      buddy: buddy,
      over: over,
      small: small,
      failed: stuck != null,
      open: open,
      home: home,
      height: stage,
    );
    final show = stage == 0
        ? const SizedBox(width: double.infinity)
        : ExcludeSemantics(child: SizedBox(height: stage, child: Placed<ProgressData>(Place.speechWait, data, plain: (_, d) => Center(child: StillReel(d.value ?? 0, radius: d.height * .36)))));

    final parts = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      if (stuck != null)
        Semantics(liveRegion: true, child: Text(stuck, style: T.titleM.copyWith(color: c.text)))
      else
        _Told(ExcludeSemantics(child: _Progress(part: data.value!, ready: ready, goal: goal, first: s.fitting == null ? null : first, left: told ? left : null, oneRow: oneRow, over: over, rate: s.rate ?? 1))),
      if (tip) ...[const SizedBox(height: 4), _Tips(over: over, buddy: buddy)],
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
      _buttons(context, column, along, offer: offer, stuck: stuck != null),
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
    final most = size.height * .88 - pad.bottom - head, need = wide ? max(stage, fixed() - 20) + 22 : stage + fixed();
    return need <= most ? body : ConstrainedBox(constraints: BoxConstraints(maxHeight: most), child: SingleChildScrollView(child: body));
  }

  /// What the reel gets to wind while the voice only tries itself out.
  static const _trying = ['One, two, three.', 'Hello, hello!', 'La, la, la.', 'One, two, three, four.'];

  Widget _buttons(BuildContext context, double width, double Function(String, TextStyle, double) along, {required bool offer, required bool stuck}) {
    final c = context.c, n = app.narrator, s = n.speech;
    final first = stuck ? s.broken == null ? 'Try again' : 'Get it again' : 'Start now', other = stuck ? 'Choose a voice' : 'Tell me when it\'s ready';
    double wide(String t, [double most = 1.3, FontWeight? weight]) => along(t, T.labelL.copyWith(fontWeight: weight), most) + 50;
    double needs(double most) => wide(first, most, FontWeight.w700) + (offer ? wide('Use Quick', most) + 8 : 0) + 8;
    final both = needs(1.3) + wide(other) <= width, most = both ? 1.3 : [1.3, 1.15].firstWhere((m) => needs(m) + 44 <= width, orElse: () => 1);
    Future<void> tell() async {
      n.tellMe();
      if (app.live.canTell && !await app.live.askToTell()) {
        showNote('Notifications are off, so you\'ll see it here in the app');
      } else {
        showNote('It gets ready while you do something else');
      }
    }

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: most,
      child: Row(spacing: 8, children: [
        A4Button(first, over ? null : stuck ? () => mendVoice(context) : s.canStartNow ? n.startNow : null, look: Look.listen),
        if (offer) Flexible(child: A4Button('Use Quick', () => useQuick(context), look: Look.listenTonal)),
        if (stuck)
          Flexible(child: A4Button(other, () => openSheet<void>(context, (_) => VoiceSheet(onStop: onStop), tall: true), look: Look.listenTonal))
        else if (both)
          Flexible(child: A4Button(other, over ? null : tell, look: Look.listenTonal, expand: width < 420 && !offer))
        else
          IconBtn(A4Icons.bell, other, over ? null : tell, size: 20, box: 44, color: c.onListenBox, back: c.listenBox),
      ]),
    );
  }
}

/// The bar with its ten marks and the smoke at its tip, and the numbers, which count up instead of jumping.
class _Progress extends StatefulWidget {
  const _Progress({required this.part, required this.ready, required this.goal, required this.first, required this.left, required this.oneRow, required this.over, required this.rate});
  final double part, rate;
  final int ready, goal;

  /// Said in place of the numbers.
  final String? first, left;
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
    if (!lively || widget.ready < _ms - 30000 || widget.goal != old.goal) {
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
    // A sentence comes all at once, but it is counted at the speed at which it was made: never more than there is.
    final was = _p, more = widget.ready - _ms;
    _ms += widget.over ? more * (1 - exp(-dt * 20)) : more.sign * min(more.abs(), max(widget.rate * 1050, (more.abs() - 25000) * 3) * dt);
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
    final c = context.c;
    final numbers = widget.first != null
        ? Text(widget.first!, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.titleS.copyWith(color: c.text))
        : ValueListenableBuilder(
            valueListenable: _sec,
            builder: (_, sec, _) => Text.rich(
              TextSpan(text: f.timer(sec * 1000), children: [TextSpan(text: _ofGoal(widget.goal), style: TextStyle(color: c.text2, fontWeight: FontWeight.w500))]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: T.titleS.copyWith(color: c.text, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
          );
    final left = widget.left == null ? null : Text(widget.left!, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.bodyM.copyWith(color: c.listenText, fontWeight: FontWeight.w500));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(height: 16, width: double.infinity, child: CustomPaint(painter: FxPainter(_paint, frame))),
      const SizedBox(height: 8),
      if (widget.oneRow) Row(children: [Expanded(child: numbers), if (left != null) ...[const SizedBox(width: 12), left]]) else ...[numbers, ?left],
    ]);
  }
}

/// One quiet line. After half a minute it changes now and then, so that there is something to read.
class _Tips extends StatefulWidget {
  const _Tips({required this.over, required this.buddy});
  final bool over;
  final String? buddy;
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
    final s = app.narrator.speech;
    if (widget.over) return 'Here we go';
    if (s.fitting != null) return 'Only this once, to know how fast it is here';
    if (_at < 0) {
      return switch (s.why) {
        Why.start => 'The reading starts by itself',
        Why.jump => 'This part is new, so it needs a moment',
        Why.dry => 'The voice fell behind. It goes on by itself',
      };
    }
    final next = s.nextChapter, tips = [
      if (next.isNotEmpty) 'Up next: $next',
      'You can put the $device down. It starts by itself',
      if (plays && widget.buddy != null) 'Tap ${buddyNames[widget.buddy]} to say hello',
      '${s.voice?.name ?? 'The voice'} goes on while you listen, so it stays ahead',
      if (plays) 'Give the reel a push',
      'It is kept, so next time it starts at once',
      'Your book never leaves this $device',
    ];
    return tips[_at % tips.length];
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
  late String _text = _line();

  static String _line() {
    final s = app.narrator.speech;
    if (s.fitting != null) return 'Fitting the voice to this $device';
    return s.goalMs < 60000 ? '${min(s.readyMs, s.goalMs) ~/ 1000} of ${s.goalMs ~/ 1000} seconds ready' : '${s.minutes} of ${(s.goalMs / 60000).round()} minutes ready';
  }

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => setState(() => _text = _line()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(liveRegion: true, label: _text, child: widget.child);
}
