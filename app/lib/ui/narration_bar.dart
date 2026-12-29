import '../data/fmt.dart' as f;
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'player_screen.dart' show SleepSheet, SpeedPill;
import 'speech_wait.dart';
import 'voice_sheet.dart';
import 'widgets.dart';

/// Voice, speed and transport for an ebook that is read out.
class NarrationBar extends StatelessWidget {
  const NarrationBar({super.key, required this.marked, required this.onMark, required this.onStop});
  final bool marked;
  final VoidCallback onMark, onStop;

  static double height(BuildContext context) => 131 + (grow(context) - 1) * 40;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([app.narrator, app.narrator.speech, waitFolded]),
        builder: (context, _) {
          final c = context.c, n = app.narrator, speech = n.speech, big = speech.waiting && !waitFolded.value && SpeechWait.fits(context);
          final state = n.problem != null
              ? 'STOPPED'
              : speech.waiting || speech.telling
                  ? big
                      ? 'GETTING READY'
                      : 'GETTING READY · ${readyLine(speech).toUpperCase()}'
                  : !n.playing
                      ? 'PAUSED'
                      : 'NARRATING · ON DEVICE';
          return Container(
            decoration: BoxDecoration(color: c.surface2, borderRadius: const BorderRadius.vertical(top: Radius.circular(20))),
            clipBehavior: Clip.antiAlias,
            padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (big)
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .86 - height(context) - MediaQuery.paddingOf(context).bottom),
                  child: const SingleChildScrollView(padding: EdgeInsets.only(top: 12), child: SpeechWait()),
                ),
              SizedBox(
              height: height(context),
              child: Column(children: [
                Bar(0, listen: speech.waiting ? speech.part : n.part.clamp(0, 1), height: big ? 0 : 3),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Column(children: [
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.only(left: 20, right: 16),
                          child: Row(children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(state, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.labelS.copyWith(color: c.listenText)),
                                const SizedBox(height: 2),
                                Text(n.problem ?? n.chapterTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.titleS.copyWith(color: c.text)),
                              ]),
                            ),
                            if (speech.waiting && !big) ...[
                              if (speech.canStartNow) A4Chip('Start now', on: true, listen: true, onTap: n.startNow),
                              if (SpeechWait.fits(context)) IconBtn(A4Icons.maximize, 'Show how far it is', () => waitFolded.value = false, size: 18, box: 40, color: c.text2),
                            ],
                            const SizedBox(width: 12),
                            Tap(
                              radius: 14,
                              label: 'Voice, ${n.voice?.name ?? ''}',
                              onTap: () => openSheet<void>(context, (_) => VoiceSheet(onStop: onStop), tall: true),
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
                            const SizedBox(width: 12),
                            SpeedPill(n.speed, () => openSheet<void>(context, (_) => const NarrationSpeed()), small: true),
                          ]),
                        ),
                        const Spacer(),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                            _Sleep(n.sleepLabel),
                            IconBtn(A4Icons.skipBack, 'Last sentence', n.back, color: c.text),
                            IconBtn(n.playing ? A4Icons.pause : A4Icons.play, n.playing ? 'Pause' : 'Read aloud', n.toggle, size: 26, box: 60, color: A4Colors.night.inverse, back: c.listen),
                            IconBtn(A4Icons.skipForward, 'Next sentence', n.forward, color: c.text),
                            IconBtn(A4Icons.bookmark, marked ? 'Take the bookmark off' : 'Bookmark this page', onMark, filled: marked, color: marked ? c.accent : c.text2),
                          ]),
                        ),
                        const SizedBox(height: 12),
                      ]),
                    ),
                  ),
                ),
              ]),
              ),
            ]),
          );
        },
      );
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

/// Shows when the page was moved away from the words being said.
class VoiceAway extends StatelessWidget {
  const VoiceAway({super.key, required this.onBack, required this.onHere});
  final VoidCallback onBack, onHere;

  @override
  Widget build(BuildContext context) => Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
        A4Button('Back to the voice', onBack, icon: A4Icons.headphones, look: Look.listen),
        A4Button('Listen from here', onHere, icon: A4Icons.play, look: Look.listenTonal),
      ]);
}

class _Sleep extends StatelessWidget {
  const _Sleep(this.label);
  final String? label;
  @override
  Widget build(BuildContext context) => IconBtn(
        A4Icons.timer,
        label == null ? 'Sleep timer' : 'Sleep timer, $label',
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
            SheetTitle('Speed', trailing: Text(f.speed(n.speed), style: T.titleL.copyWith(color: context.c.listenText))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: A4Slider(value: n.speed, min: .5, max: 2.5, steps: 40, listen: true, label: 'Speed', say: f.speed, onChanged: n.setSpeed),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Wrap(spacing: 8, children: [for (final v in const [.8, 1.0, 1.2, 1.5, 2.0]) A4Chip(f.speed(v), on: (n.speed - v).abs() < .01, listen: true, onTap: () => n.setSpeed(v))]),
            ),
          ]);
        },
      );
}
