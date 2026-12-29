import 'package:flutter/services.dart';

import '../data/lang.dart';
import '../motion/stage.dart' show QuietPage;
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'widgets.dart';

class Tool {
  const Tool(this.icon, this.label, this.onTap, {this.color, this.tip});
  final IconPaths icon;

  /// A word or two under the icon, and a longer explanation if it needs one.
  final String label;
  final String? tip;
  final VoidCallback onTap;
  final Color? color;
}

/// The bars over a page: title and bookmark on top, a page slider and tools at
/// the bottom. They slide away while reading.
class ReaderChrome extends StatelessWidget {
  const ReaderChrome({
    super.key,
    required this.show,
    required this.title,
    required this.sub,
    this.marked = false,
    this.onMark,
    this.actions = const [],
    required this.tools,
    this.value = 0,
    this.count = 1,
    this.onSlide,
    this.onSlideEnd,
    this.left,
    this.right,
    this.onPrevious,
    this.onNext,
    this.rtl = false,
    this.lift = 0,
    this.bottom = true,
    this.byPage = false,
  });
  final bool show, marked, rtl, bottom;
  final String title, sub;
  final VoidCallback? onMark, onPrevious, onNext;
  final List<Widget> actions;
  final List<Tool> tools;
  final int value, count;
  final ValueChanged<int>? onSlide, onSlideEnd;
  final String? left, right;
  final double lift;

  /// Whether the arrows beside the slider go by pages, and not by chapters.
  final bool byPage;

  @override
  Widget build(BuildContext context) {
    final c = context.c, pad = MediaQuery.paddingOf(context);
    final wide = MediaQuery.sizeOf(context).width >= Gap.wide;
    final glass = c.surface2;
    final still = MediaQuery.disableAnimationsOf(context);
    Widget slide(Widget w, double dy) => IgnorePointer(
          ignoring: !show,
          child: AnimatedSlide(
            duration: Duration(milliseconds: still ? 0 : 200),
            curve: Curves.easeOutCubic,
            offset: show ? Offset.zero : Offset(0, dy),
            child: ExcludeSemantics(excluding: !show, child: ExcludeFocus(excluding: !show, child: w)),
          ),
        );
    final before = byPage ? t('reader.previousPage') : t('reader.previousChapter'), after = byPage ? t('reader.nextPage') : t('reader.nextChapter');
    final slider = Row(children: [
      _Side(rtl ? A4Icons.skipForward : A4Icons.skipBack, rtl ? after : before, rtl ? onNext : onPrevious, glass),
      const SizedBox(width: 8),
      Expanded(
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: glass, borderRadius: BorderRadius.circular(24)),
          child: Row(children: [
            Text(rtl ? right ?? '$count' : left ?? '${value + 1}', style: T.timer.copyWith(color: c.text)),
            const SizedBox(width: 2),
            Expanded(
              child: Transform.flip(
                flipX: rtl,
                child: A4Slider(
                  value: value.toDouble().clamp(0, count > 1 ? count - 1 : 1),
                  min: 0,
                  max: count > 1 ? count - 1 : 1,
                  steps: count > 1 && count < 5000 ? count - 1 : null,
                  label: t('reader.page'),
                  say: (v) => t('reader.placeOf', {'n': v.round() + 1, 'count': count}),
                  onChanged: onSlide == null ? null : (v) => onSlide!(v.round()),
                  onEnd: onSlideEnd == null ? null : (v) => onSlideEnd!(v.round()),
                ),
              ),
            ),
            const SizedBox(width: 2),
            Text(rtl ? left ?? '${value + 1}' : right ?? '$count', style: T.timer.copyWith(color: c.text2)),
          ]),
        ),
      ),
      const SizedBox(width: 8),
      _Side(rtl ? A4Icons.skipBack : A4Icons.skipForward, rtl ? before : after, rtl ? onPrevious : onNext, glass),
    ]);
    return QuietPage(hidden: !show, child: Stack(children: [
      if (bottom) Positioned(left: 0, top: 0, child: NoteLift(show ? 136 + lift : 64 + lift)),
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        child: slide(
          Container(
            color: glass,
            padding: EdgeInsets.only(top: pad.top),
            child: TopBar(title, sub: sub, actions: [
              ...actions,
              if (onMark != null) IconBtn(A4Icons.bookmark, marked ? t('reader.unmarkPage') : t('reader.markPage'), onMark, filled: marked, color: marked ? c.accent : null),
            ]),
          ),
          -1,
        ),
      ),
      if (bottom)
        Positioned(
          left: 0,
          right: 0,
          bottom: lift,
          child: slide(
            Column(mainAxisSize: MainAxisSize.min, children: [
              Center(
                child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: Padding(padding: const EdgeInsets.fromLTRB(8, 0, 8, 12), child: slider)),
              ),
              Container(
                color: glass,
                padding: EdgeInsets.only(bottom: lift > 0 ? 0 : pad.bottom),
                height: 64 + (lift > 0 ? 0 : pad.bottom),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 520 : double.infinity),
                    child: Row(children: [
                      for (final t in tools) Expanded(child: _ToolBtn(t)),
                    ]),
                  ),
                ),
              ),
            ]),
            1.4,
          ),
        ),
    ]));
  }
}

class _ToolBtn extends StatelessWidget {
  const _ToolBtn(this.t);
  final Tool t;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Tap(
      radius: 12,
      tip: t.tip ?? t.label,
      onTap: t.onTap,
      child: SizedBox(
        height: 60,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          A4Icon(t.icon, size: 22, color: t.color ?? c.icon),
          const SizedBox(height: 4),
          ExcludeSemantics(
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: FittedBox(fit: BoxFit.scaleDown, child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: Text(t.label, maxLines: 1, style: T.labelS.copyWith(color: t.color ?? c.text2, letterSpacing: 0, fontWeight: FontWeight.w500))))),
          ),
        ]),
      ),
    );
  }
}

class _Side extends StatelessWidget {
  const _Side(this.icon, this.tip, this.onTap, this.back);
  final IconPaths icon;
  final String tip;
  final VoidCallback? onTap;
  final Color back;
  @override
  Widget build(BuildContext context) => IconBtn(icon, tip, onTap, back: back, size: 22);
}

/// Hides the phone's own bars while reading.
void immerse(bool on) {
  SystemChrome.setEnabledSystemUIMode(on ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
}
