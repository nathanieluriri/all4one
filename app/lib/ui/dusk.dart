import 'dart:math';

import '../audio/sound.dart';
import '../data/lang.dart';
import '../motion/stage.dart' show Calm;
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'widgets.dart';

/// Lies over a book that is heard. While the sleep timer runs out it gets dark slowly, with one way to stay up. When the
/// voice has stopped it stays dark, and the first touch only lights it again.
class Dusk extends StatelessWidget {
  const Dusk(this.sound, {super.key, required this.child, this.floor = 0});
  final Sound sound;
  final Widget child;

  /// What the bars at the bottom take, which must stay in reach.
  final double floor;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: sound.drowse,
        child: child,
        builder: (context, child) {
          final d = sound.drowse.depth, asleep = sound.drowse.asleep, c = A4Colors.night, low = MediaQuery.sizeOf(context).height < 500;
          return Stack(fit: StackFit.expand, children: [
            child!,
            IgnorePointer(
              ignoring: !asleep,
              child: Semantics(
                button: asleep,
                label: asleep ? t('dusk.wake') : null,
                excludeSemantics: !asleep,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: sound.drowse.wake,
                  child: AnimatedContainer(duration: Duration(milliseconds: asleep ? 900 : 260), color: Colors.black.withValues(alpha: asleep ? .86 : .62 * d * d)),
                ),
              ),
            ),
            if (asleep)
              IgnorePointer(
                child: Center(
                  child: DecoratedBox(
                    decoration: const BoxDecoration(gradient: RadialGradient(radius: .8, colors: [Color(0xF0000000), Color(0x00000000)])),
                    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 70), child: Column(mainAxisSize: MainAxisSize.min, children: [
                    A4Icon2(A4Icons.moon, c.listen.withValues(alpha: .55), size: 28),
                    const SizedBox(height: 12),
                    Text(t('dusk.sleepWell'), textAlign: TextAlign.center, style: T.titleL.copyWith(color: c.text.withValues(alpha: .7))),
                    const SizedBox(height: 4),
                    Text(t('dusk.kept'), textAlign: TextAlign.center, style: T.bodyM.copyWith(color: c.text.withValues(alpha: .5))),
                    ])),
                  ),
                ),
              ),
            Positioned(
              left: 12,
              right: 12,
              bottom: max(floor, MediaQuery.paddingOf(context).bottom) + (low ? 8 : 16),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 240),
                child: d == 0 || asleep
                    ? const SizedBox(width: double.infinity)
                    : Center(
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
                          decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(30)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            A4Icon2(A4Icons.moon, c.listenText, size: 20),
                            const SizedBox(width: 10),
                            Flexible(child: Text(t('dusk.soon'), maxLines: 2, style: T.labelL.copyWith(color: c.text), textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2))),
                            const SizedBox(width: 12),
                            A4Theme(colors: c, child: Calm(child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.2, child: A4Button(t('dusk.more', {'n': 10}), () => sound.addTime(10), look: Look.listen)))),
                          ]),
                        ),
                      ),
              ),
            ),
          ]);
        },
      );
}
