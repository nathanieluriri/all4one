import 'dart:async';
import 'dart:io';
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
import 'settings_screen.dart' show StorageSettings;
import 'voice_sheet.dart';
import 'widgets.dart';

/// Whether the reader made the waiting small. Every wait begins big.
final waitFolded = ValueNotifier(false);

final _bold = T.titleS.copyWith(fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()]), _soft = _bold.copyWith(fontWeight: FontWeight.w500);

/// "6:40 of 10 min ready"
String readyLine(Speech s) => '${f.timer(min(s.readyMs, s.goalMs))}${_ofGoal(s.goalMs)}';
String _ofGoal(int goal) => ' of ${goal % 60000 == 0 ? '${goal ~/ 60000} min' : f.timer(goal)} ready';

String leftLine(Speech s) {
  if (s.fitting != null) return '';
  final l = s.left;
  return l == null ? 'Warming up' : '${about(l)} left';
}

/// Every form that line can take in one wait, so that the numbers beside it never have to make room for a longer one.
const _lefts = ['Warming up', 'a few seconds left', 'about 50 s left', 'about a minute left', 'about 1½ min left', 'Starting'];

/// What a voice that is slower than the reading says before the wait.
String? slowLine(Speech s) {
  final lasts = s.lasts(s.goalMs);
  if (lasts == null || s.toTheEnd) return null;
  return '${s.voice?.name ?? 'This voice'} gets ready slower than it reads. After this wait you can listen for ${about(lasts)}, then it has to wait again.';
}

bool _offersQuick(Speech s) => slowLine(s) != null && s.voice?.engine != Engine.quick && !(s.rateOf(Engine.quick) != null && s.rateOf(Engine.quick)! < s.speed);

/// The same for where one line has to be enough, the longest first.
List<String> slowLines(Speech s) {
  final lasts = s.lasts(s.goalMs), name = s.voice?.name ?? 'This voice';
  if (lasts == null || s.toTheEnd || s.fitting != null) return const [];
  final long = about(lasts).replaceFirst('about ', '');
  return _offersQuick(s)
      ? ['$name is slow here and stops again after $long. Quick never stops.', '$name is slow here. Quick never stops.', 'Slow here. Quick never stops.', 'Quick is faster']
      : ['$name is slow here. After this wait it reads for $long, then waits again.', '$name is slow here and stops again after $long.', 'It stops again after $long', '$name is slow here'];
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
    final slowText = low ? null : offer ? '$slow Quick never stops.' : slow;
    final (ready, goal) = widget.had ?? (s.readyMs, s.goalMs);

    // How much room there is, and what has to go when it is too little.
    final size = MediaQuery.sizeOf(context), pad = MediaQuery.paddingOf(context), scaler = MediaQuery.textScalerOf(context), g = grow(context);
    final all = min(720.0, size.width), font = DefaultTextStyle.of(context).style;
    final column = wide ? all * (low && (stuck != null || g > 1.2) ? .6 : .52) - 24 : all - 40;
    double lines(String text, TextStyle style, double width) => (TextPainter(text: TextSpan(text: text, style: font.merge(style)), textDirection: TextDirection.ltr, textScaler: scaler)..layout(maxWidth: width)).height;
    double along(String text, TextStyle style, [double most = 9]) => _along(context, text, font.merge(style), most);

    final first = s.fitting == null ? null : 'Fitting the voice to this $device';
    final of = _ofGoal(goal), numbers = along(f.timer(goal), _bold) + along(of, _soft), shorter = along(' ready', _soft);
    final lefts = first == null ? _lefts : const [''];
    double widest(String Function(String) say) => lefts.map((l) => along(say(l), T.bodyM.copyWith(fontWeight: FontWeight.w500))).reduce(max) + 14;
    final main = first == null ? numbers : along(first, _bold);
    var oneRow = main + widest((l) => l) <= column, bare = main > column, words = _same;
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
      for (final (less, say) in [(false, _brief), (true, _same), (true, _brief), (false, _briefest), (true, _briefest)]) {
        if (main - (less ? shorter : 0) + widest(say) > column) continue;
        (oneRow, bare, words) = (true, less, say);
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
    final left = words(early ? 'Starting' : over ? 'Ready' : leftLine(s));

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
        _Told(ExcludeSemantics(child: _Progress(key: _numbers, part: data.value!, ready: ready, goal: goal, least: s.canStartNow ? min(ready, soonest) : 0, first: first, of: bare ? of.replaceFirst(' ready', '') : of, left: told ? left : null, oneRow: oneRow, over: over))),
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

  static String _same(String l) => l;
  static String _brief(String l) => l.replaceFirst('about ', '').replaceFirst('a minute', '1 min').replaceFirst('a few seconds left', 'soon');
  static String _briefest(String l) => _brief(l).replaceFirst(' left', '').replaceFirst('Warming up', '').replaceFirst('Starting', '');

  /// What the reel gets to wind while the voice only tries itself out.
  static const _trying = ['One, two, three.', 'Hello, hello!', 'La, la, la.', 'One, two, three, four.'];

  /// What helps when nothing more can be made, the best first.
  List<(String, VoidCallback)> _ways(BuildContext context, String stuck) {
    final again = ('Try again', () => unawaited(app.narrator.play())), voice = ('Choose a voice', () => unawaited(openSheet<void>(context, (_) => VoiceSheet(onStop: widget.onStop), tall: true)));
    if (app.narrator.speech.broken != null) return [('Get it again', () => unawaited(mendVoice(context))), voice];
    if (stuck == noRoom) return [('Free some space', () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const StorageSettings()))), again];
    return [voice, again];
  }

  Widget _buttons(BuildContext context, double width, double Function(String, TextStyle, double) along, {required bool offer, required String? stuck}) {
    final c = context.c, n = app.narrator, s = n.speech, over = widget.over;
    double wide(String t, [double most = 1.3, FontWeight? weight]) => along(t, T.labelL.copyWith(fontWeight: weight), most) + 50;
    if (stuck != null) {
      final [(first, go), (other, go2)] = _ways(context, stuck);
      final most = [1.3, 1.15, 1.0].where((m) => wide(first, m, FontWeight.w700) + wide(other, m) + 8 <= width).firstOrNull;
      final both = [A4Button(first, go, look: Look.listen, expand: most == null), A4Button(other, go2, look: Look.listenTonal, expand: most == null)];
      return MediaQuery.withClampedTextScaling(maxScaleFactor: most ?? 1.3, child: most == null ? Column(spacing: 8, children: both) : Row(spacing: 8, children: both));
    }
    const first = 'Start now', other = 'Tell me when it\'s ready';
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
        A4Button(first, over || !s.canStartNow ? null : n.startNow, look: Look.listen),
        if (offer) Flexible(child: A4Button('Use Quick', () => useQuick(context), look: Look.listenTonal)),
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
  const _Progress({super.key, required this.part, required this.ready, required this.goal, required this.least, required this.first, required this.of, required this.left, required this.oneRow, required this.over});
  final double part;

  /// It never shows less than [least], which other parts of the panel go by already.
  final int ready, goal, least;

  /// Said in place of the numbers.
  final String? first, left;
  final String of;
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
    final c = context.c;
    final numbers = widget.first != null
        ? Text(widget.first!, maxLines: 1, style: _bold.copyWith(color: c.text))
        : ValueListenableBuilder(
            valueListenable: _sec,
            builder: (_, sec, _) => Text.rich(
              TextSpan(text: f.timer(sec * 1000), children: [TextSpan(text: widget.of, style: _soft.copyWith(color: c.text2))]),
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
    if (widget.over) return widget.early ? one(const ['The rest gets ready while you listen', 'The rest comes meanwhile']) : 'Here we go';
    if (s.fitting != null) return one(const ['Only this once, to know how fast it is here', 'Only this once']);
    if (_at < 0) {
      return one(switch (s.why) {
        Why.start => const ['The reading starts by itself'],
        Why.jump => const ['This part is new, so it needs a moment', 'This part needs a moment'],
        Why.dry => const ['The voice fell behind. It goes on by itself', 'It goes on by itself'],
      });
    }
    final tips = [
      if (s.nextChapter.isNotEmpty) 'Up next: ${s.nextChapter}',
      Platform.isAndroid ? 'You can put the phone down. It starts by itself' : 'Do something else meanwhile. It starts by itself',
      if (plays && name != null) 'Tap $name to say hello',
      'It is kept, so next time it starts at once',
      if (plays) 'Give the reel a push',
      'A good moment for some water',
      'Tap a line of the book to begin there',
      'Your book never leaves this $device',
      if (name != null) '$name will walk along with the words',
      'Rest your eyes. The voice takes over',
      'The timer can stop it when you fall asleep',
      'Going away? Get the whole book ready first',
      'Hold a word in the book to mark it',
      '${s.voice?.name ?? 'The voice'} goes on while you listen, so it stays ahead',
      'Lean back. The words light up as you hear them',
      'You can make the voice faster or slower',
      'Take a slow breath. The story waits for you',
      'It reads without a network too',
      'The bookmark is for the lines you love',
      if (Platform.isAndroid) 'You can switch the screen off and listen',
      'Would another voice suit this book?',
      'However long you listen, it costs nothing',
    ].where(fits).toList();
    return tips.isEmpty ? 'It starts by itself' : tips[_at % tips.length];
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
