import 'dart:async';
import 'dart:math';

import '../audio/speech.dart' show Speech, Why;
import '../data/fmt.dart' as f;
import '../data/lang.dart';
import '../motion/manga/reel_draw.dart' show StillReel;
import '../motion/stage.dart' show Calm;
import '../motion/style.dart' show Motion;
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'player_screen.dart' show SleepSheet, SpeedPill;
import 'speech_wait.dart';
import 'voice_sheet.dart';
import 'widgets.dart';

/// How high the bar is now, with its panel. What floats above it goes by this.
final narrationHigh = ValueNotifier<double>(131);

/// Voice, speed and transport for an ebook that is read out. While the reader waits for speech it grows into
/// [SpeechWait], and folds again when the reading begins.
class NarrationBar extends StatefulWidget {
  const NarrationBar({super.key, required this.marked, required this.onMark, required this.onStop, this.above});

  /// Lies on top of it, also while the panel is open.
  final Widget? above;
  final bool marked;
  final VoidCallback onMark, onStop;

  /// Without the panel.
  static double height(BuildContext context) => 131 + (grow(context) - 1) * 40;

  @override
  State<NarrationBar> createState() => _NarrationBarState();
}

class _NarrationBarState extends State<NarrationBar> with SingleTickerProviderStateMixin {
  late final _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 380), reverseDuration: const Duration(milliseconds: 420))..addStatusListener(_moved);
  late final _curve = CurvedAnimation(parent: _open, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInOutCubic.flipped);
  late final _all = Listenable.merge([app.narrator, app.narrator.speech, waitFolded]);

  /// The panel is there, or on its way out. [_over]: the wait ended well and the finish plays. [_early]: before all of it
  /// was ready, because the reader wanted to begin.
  bool _shown = false, _over = false, _early = false, _small = false, _waited = false;
  (int, int) _had = (0, 1);
  Timer? _hold, _soon;

  @override
  void initState() {
    super.initState();
    _all.addListener(_look);
  }

  bool _first = true;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_first) _look();
    _first = false;
  }

  @override
  void dispose() {
    _all.removeListener(_look);
    _hold?.cancel();
    _soon?.cancel();
    _curve.dispose();
    _open.dispose();
    super.dispose();
  }

  void _moved(AnimationStatus s) {
    if (s == AnimationStatus.dismissed && _shown) setState(() => _shown = _over = false);
  }

  bool get _still {
    final m = Motion.read(context);
    return !m.on || m.reduced;
  }

  void _look() {
    final n = app.narrator, s = n.speech, stuck = n.problem != null, want = s.waiting || stuck || n.holds, began = want && !_waited;
    if (s.waiting) _had = (s.readyMs, s.goalMs);
    if (_waited && !want) {
      _waited = false;
      waitFolded.value = false;
    }
    _waited = want;
    if (want && !waitFolded.value) {
      if (_shown && !_over && _open.status != AnimationStatus.reverse) return;
      // A wait that takes no longer than this would only make the page twitch.
      final short = !stuck && (s.left ?? const Duration(minutes: 1)).inMilliseconds < 2500;
      if (!short) return _show();
      if (began) {
        _soon?.cancel();
        _soon = Timer(const Duration(milliseconds: 900), () => app.narrator.speech.waiting && !waitFolded.value ? _show() : null);
      }
      return;
    }
    _soon?.cancel();
    if (!_shown || _over && !waitFolded.value) return;
    // The reading runs, so this is only the end of the picture.
    final look = Motion.read(context), leave = _still ? 0.0 : look.at(Place.speechWait)?.leave ?? 0;
    if (!want && n.playing && s.readyMs > 0 && leave > 0) {
      _early = s.readyMs < _had.$2 - 3000 && !s.toTheEnd;
      if (!_early) _had = s.toTheEnd ? (s.readyMs, s.readyMs) : (_had.$2, _had.$2);
      setState(() => _over = true);
      _hold = Timer(Duration(milliseconds: ((_small || _early ? .7 : leave) * 1000).round()), _shut);
    } else {
      _shut();
    }
  }

  void _show() {
    _soon?.cancel();
    _hold?.cancel();
    void change() {
      _shown = true;
      _over = _early = false;
      _small = app.narrator.speech.why != Why.start;
    }

    _first ? change() : setState(change);
    _still ? _open.value = 1 : _open.forward();
  }

  void _shut() {
    _hold?.cancel();
    if (_still) {
      _open.value = 0;
      setState(() => _shown = _over = false);
    } else {
      _open.reverse();
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([_all, _curve]), builder: (context, _) => _build(context));

  /// Tells how high it came out.
  void _measure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final b = mounted ? _bar.currentContext?.findRenderObject() : null;
      if (b is RenderBox && b.hasSize) narrationHigh.value = b.size.height - MediaQuery.paddingOf(context).bottom;
    });
  }

  final _bar = GlobalKey();

  Widget _build(BuildContext context) {
    _measure();
    final c = context.c, n = app.narrator, speech = n.speech, fits = SpeechWait.fits(context), big = _shown && fits, v = big ? _curve.value : 0.0, waits = speech.waiting || speech.telling;
    final state = n.problem != null
        ? t('narration.state.stopped')
        : _over
            ? t(_early ? 'narration.state.starting' : 'narration.state.ready')
            : waits
                ? big
                    ? t(speech.why == Why.dry ? 'narration.state.catchingUp' : 'narration.state.getting')
                    : speech.waiting
                        ? _howFar(speech)
                        : t('narration.state.getting')
                : t(n.begins ? 'narration.state.getting' : n.playing ? 'narration.state.narrating' : 'narration.state.paused');
    final size = MediaQuery.sizeOf(context), g = grow(context), all = min(720.0, size.width), high = max(40.0, 36 * g);
    // On its side a phone has no room for two lines here.
    final low = SpeechWait.low(context), one = big && low && g > 1.1, line = one ? high + (max(40.0, 22 * g) - high) * v : high, head = 12 + line;
    final slow = big && low && !_over && n.problem == null && speech.waiting ? slowLines(speech) : const <String>[];
    final second = !big && n.problem != null ? n.problem! : waits && !speech.waiting && !big ? readyLine(speech) : n.chapterTitle;
    // The small reel shows how much lies ahead. It is where the big one comes from and goes to.
    final reel = all / g >= 330, slot = reel ? 38 * (1 - v) : 0.0, narrow = all / g < 380;
    // Folded, the time and the way to start come first.
    final bare = speech.waiting && !big && all / g < 480;
    final ahead = waits ? speech.part : (speech.readyMs / 600000).clamp(0.0, 1.0);
    final header = Padding(
      padding: EdgeInsets.only(left: 20, right: 16 - 8 * v),
      child: Row(children: [
        SizedBox(width: slot, height: 34, child: v == 0 && reel ? ExcludeSemantics(child: Align(alignment: Alignment.centerLeft, child: StillReel(ahead))) : null),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (!one || slow.isEmpty) Text(state, maxLines: bare ? 2 : 1, overflow: TextOverflow.ellipsis, style: T.labelS.copyWith(color: n.problem == null ? c.listenText : c.error)),
            if (!bare && !one) const SizedBox(height: 2),
            if (slow.isNotEmpty)
              FirstThatFits(slow, style: T.bodyM.copyWith(color: c.listenText, fontWeight: FontWeight.w500))
            else if (!bare && !one)
              Text(second, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.titleS.copyWith(color: c.text)),
          ]),
        ),
        if (speech.waiting && !big) ...[
          if (speech.canStartNow) Calm(child: A4Chip(t('wait.startNow'), on: true, listen: true, onTap: n.startNow)),
          if (fits) IconBtn(A4Icons.maximize, t('narration.show'), () => waitFolded.value = false, size: 18, box: 40, color: c.text2),
        ],
        if (!bare) SizedBox(width: narrow ? 8 : 12),
        if (!bare && !n.wordless) Tap(
          radius: 14,
          label: t('narration.voice', {'voice': n.voice?.name ?? ''}),
          onTap: () => openSheet<void>(context, (_) => VoiceSheet(onStop: widget.onStop), tall: true),
          child: Ink(
            height: 28,
            padding: const EdgeInsets.only(left: 10, right: 12),
            decoration: BoxDecoration(color: c.listenBox, borderRadius: BorderRadius.circular(14)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              A4Icon2(A4Icons.headphones, c.onListenBox, size: 16),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 96),
                child: Text(n.voice?.name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.labelM.copyWith(color: c.onListenBox)),
              ),
            ]),
          ),
        ),
        if (!bare && !n.wordless && (!big || all / g >= 300)) ...[SizedBox(width: narrow ? 8 : 12), SpeedPill(n.speed, () => openSheet<void>(context, (_) => const NarrationSpeed()), small: true)],
        if (big && v == 1 && !_over && !n.wordless) IconBtn(A4Icons.chevronDown, t('narration.fold'), () => waitFolded.value = true, size: 22, box: 40, color: c.text2) else SizedBox(width: 40 * v),
      ]),
    );
    final transport = SizedBox(
      height: NarrationBar.height(context) - 12 - high,
      child: n.wordless ? Center(child: A4Button(t('narration.toBook'), widget.onStop, look: Look.listen)) : Column(children: [
        const Spacer(),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            _Sleep(n.sleepLabel),
            IconBtn(A4Icons.skipBack, t('narration.back'), n.back, color: c.text),
            IconBtn(n.playing ? A4Icons.pause : A4Icons.play, t(n.playing ? 'common.pause' : 'narration.readAloud'), n.toggle, size: 26, box: 60, color: A4Colors.night.inverse, back: c.listen),
            IconBtn(A4Icons.skipForward, t('narration.next'), n.forward, color: c.text),
            IconBtn(A4Icons.bookmark, t(widget.marked ? 'common.unmarkPage' : 'common.markPage'), widget.onMark, filled: widget.marked, color: widget.marked ? c.accent : c.text2),
          ]),
        ),
        const SizedBox(height: 12),
      ]),
    );
    final bar = Container(
      key: _bar,
      decoration: BoxDecoration(color: c.surface2, borderRadius: const BorderRadius.vertical(top: Radius.circular(20))),
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      child: Stack(children: [
        if (v < 1)
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: 20,
            child: ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(20)), child: Align(alignment: Alignment.topCenter, child: Bar(0, listen: speech.waiting ? speech.part : n.part.clamp(0, 1), height: 3 * (1 - v)))),
          ),
        Center(
          heightFactor: 1,
          child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(height: head, child: Padding(padding: const EdgeInsets.only(top: 12), child: header)),
            if (big)
              _Fold(
                v,
                child: SpeechWait(
                  over: _over,
                  early: _early,
                  small: _small,
                  had: _over ? _had : null,
                  open: _curve,
                  home: reel ? Offset(20 + 15.4 - 14 * .033, -line / 2 + 1.4 - (SpeechWait.wide(context) ? 10 : 0)) : null,
                  head: head,
                  onStop: widget.onStop,
                ),
              ),
            if (v < 1) _Fold(1 - v, child: transport),
          ]),
          ),
        ),
      ]),
    );
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ValueListenableBuilder(valueListenable: narrationHigh, builder: (_, high, _) => NoteLift(high + 8)),
      ?widget.above,
      bar,
    ]);
  }
}

String _howFar(Speech s) {
  final whole = s.goalMs % 60000 == 0, ready = f.timer(min(s.readyMs, s.goalMs));
  return whole ? t('narration.state.gettingOf', {'ready': ready, 'n': s.goalMs ~/ 60000}) : t('narration.state.gettingShort', {'ready': ready, 'goal': f.timer(s.goalMs)});
}

/// Shows the upper part of [child], as much of it as [part] says. What stands out above it is not cut.
class _Fold extends StatelessWidget {
  const _Fold(this.part, {required this.child});
  final double part;
  final Widget child;
  @override
  Widget build(BuildContext context) => ClipRect(clipper: const _Below(), clipBehavior: part == 1 ? Clip.none : Clip.hardEdge, child: Align(alignment: Alignment.topCenter, heightFactor: part, child: child));
}

class _Below extends CustomClipper<Rect> {
  const _Below();
  @override
  Rect getClip(Size size) => Rect.fromLTRB(-99, -400, size.width + 99, size.height);
  @override
  bool shouldReclip(_Below old) => false;
}

/// Buttons that float above the voice's bar. With [over], the color of the page,
/// the lines behind them fade out instead of being cut through.
class FloatingBars extends StatelessWidget {
  const FloatingBars({super.key, this.over, required this.children});
  final Color? over;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Stack(children: [
        if (over case final c?)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: const [0, .35, 1], colors: [c.withValues(alpha: 0), c.withValues(alpha: .92), c])),
              ),
            ),
          ),
        Padding(padding: EdgeInsets.only(top: over == null ? 0 : 28, bottom: 12), child: Center(heightFactor: 1, child: Column(mainAxisSize: MainAxisSize.min, spacing: 8, children: children))),
      ]);
}

/// Shows when the page was moved away from the words being said. During a wait there is only the way back.
class VoiceAway extends StatelessWidget {
  const VoiceAway({super.key, required this.onBack, required this.onHere});
  final VoidCallback onBack, onHere;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.narrator,
        builder: (context, _) => Calm(
          child: Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
            A4Button(t('narration.backToVoice'), onBack, icon: A4Icons.headphones, look: Look.listen),
            if (!app.narrator.holds) A4Button(t('narration.fromHere'), onHere, icon: A4Icons.play, look: Look.listenTonal),
          ]),
        ),
      );
}

class _Sleep extends StatelessWidget {
  const _Sleep(this.label);
  final String? label;
  @override
  Widget build(BuildContext context) => IconBtn(
        A4Icons.timer,
        label == null ? t('narration.sleep.title') : t('narration.sleep.now', {'left': label!}),
        () => openSheet<void>(context, (_) => SleepSheet(value: app.narrator.sleep, onPick: app.narrator.setSleep)),
        color: label == null ? context.c.text2 : context.c.listenText,
      );
}

class NarrationSpeed extends StatelessWidget {
  const NarrationSpeed({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.narrator,
        builder: (context, _) {
          final n = app.narrator;
          return ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
            SheetTitle(t('narration.speed'), trailing: Text(f.speed(n.speed), style: T.titleL.copyWith(color: context.c.listenText))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: A4Slider(value: n.speed, min: .5, max: 2.5, steps: 40, listen: true, label: t('narration.speed'), say: f.speed, onChanged: n.setSpeed),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Wrap(spacing: 8, children: [for (final v in const [.8, 1.0, 1.2, 1.5, 2.0]) A4Chip(f.speed(v), on: (n.speed - v).abs() < .01, listen: true, onTap: () => n.setSpeed(v))]),
            ),
          ]);
        },
      );
}
