import 'dart:async';

import '../audio/speech.dart';
import '../audio/voices.dart';
import '../data/fmt.dart' as f;
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'voice_sheet.dart';
import 'widgets.dart';

/// Whether the reader made the waiting small. Every wait begins big.
final waitFolded = ValueNotifier(false);

/// "6:40 of 10 min ready"
String readyLine(Speech s) {
  final goal = s.goalMs, ready = s.readyMs > goal ? goal : s.readyMs;
  return '${f.timer(ready)} of ${goal % 60000 == 0 ? '${goal ~/ 60000} min' : f.timer(goal)} ready';
}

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

/// Shows above the narration bar how much speech is ready, while the reader waits
/// for it. [stage] is the place for something to look at.
class SpeechWait extends StatelessWidget {
  const SpeechWait({super.key, this.stage});
  final Widget? stage;

  /// Small screens keep to the bar.
  static bool fits(BuildContext context) => MediaQuery.sizeOf(context).height >= 520;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([app.narrator.speech, app.packs]),
        builder: (context, _) {
          final c = context.c, s = app.narrator.speech, slow = slowLine(s), offer = slow != null && s.voice?.engine != Engine.quick && !(s.rateOf(Engine.quick) != null && s.rateOf(Engine.quick)! < s.speed);
          return Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Row(children: [
                    Expanded(
                      child: Text(
                        s.fitting != null ? 'Fitting the voice to this $device' : 'Getting your book ready',
                        style: T.titleM.copyWith(color: c.text),
                      ),
                    ),
                    IconBtn(A4Icons.chevronDown, 'Make this small', () => waitFolded.value = true, color: c.text2),
                  ]),
                  ?stage,
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _Told(ExcludeSemantics(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Bar(0, listen: s.fitting != null ? s.fitted : s.part, height: 12),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: Wrap(alignment: WrapAlignment.spaceBetween, spacing: 12, children: [
                              Text(readyLine(s), style: T.titleS.copyWith(color: c.text)),
                              Text(leftLine(s), style: T.bodyM.copyWith(color: c.text2)),
                            ]),
                          ),
                        ]),
                      )),
                      if (slow != null) ...[
                        const SizedBox(height: 10),
                        Text(offer ? '$slow Quick never stops.' : slow, style: T.bodyM.copyWith(color: c.text2)),
                      ],
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        A4Button('Start now', s.canStartNow ? app.narrator.startNow : null, icon: A4Icons.play, look: Look.listen),
                        if (offer) A4Button('Use Quick', () => useQuick(context), look: Look.listenTonal),
                        A4Button('Tell me when it\'s ready', () async {
                          app.narrator.tellMe();
                          if (app.live.canTell && !await app.live.askToTell()) {
                            showNote('Notifications are off, so you\'ll see it here in the app');
                          } else {
                            showNote('It gets ready while you do something else');
                          }
                        }, look: Look.listenTonal),
                      ]),
                    ]),
                  ),
                ]),
              ),
            ),
          );
        },
      );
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
    return s.goalMs < 60000 ? '${s.readyMs ~/ 1000} of ${s.goalMs ~/ 1000} seconds ready' : '${s.minutes} of ${(s.goalMs / 60000).round()} minutes ready';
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
