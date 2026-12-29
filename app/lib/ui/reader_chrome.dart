import 'package:flutter/services.dart';

import '../data/lang.dart';
import '../motion/data.dart' show AmountData;
import '../motion/fx.dart' show FxRole;
import '../motion/haptics.dart';
import '../motion/stage.dart' show Calm, QuietPage;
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
    this.before,
    this.after,
    this.place,
    this.say,
    this.onAsk,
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

  /// Where the arrows beside the slider lead, when it isn't a chapter.
  final String? before, after;

  /// What the slider is about and where it stands, when it doesn't count pages.
  final String? place;
  final String Function(int)? say;

  /// The number of the page was tapped, to go to another one.
  final VoidCallback? onAsk;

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
    final before = this.before ?? t('reader.previousChapter'), after = this.after ?? t('reader.nextChapter');
    Widget number(String s, {required bool now}) {
      final w = Text(s, style: T.timer.copyWith(color: now ? c.text : c.text2));
      return now && onAsk != null ? Tap(radius: 14, label: t('reader.goToPage'), onTap: onAsk, child: Container(constraints: const BoxConstraints(minWidth: 44, minHeight: 48), alignment: Alignment.center, child: Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4), decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(10)), child: w))) : w;
    }
    final slider = Row(children: [
      _Side(rtl ? A4Icons.skipForward : A4Icons.skipBack, rtl ? after : before, rtl ? onNext : onPrevious, glass),
      const SizedBox(width: 8),
      Expanded(
        child: Container(
          height: 48,
          padding: EdgeInsets.only(left: onAsk != null && !rtl ? 8 : 16, right: onAsk != null && rtl ? 8 : 16),
          decoration: BoxDecoration(color: glass, borderRadius: BorderRadius.circular(24)),
          child: Row(children: [
            number(rtl ? right ?? '$count' : left ?? '${value + 1}', now: !rtl),
            const SizedBox(width: 2),
            Expanded(
              child: Transform.flip(
                flipX: rtl,
                child: A4Slider(
                  value: value.toDouble().clamp(0, count > 1 ? count - 1 : 1),
                  min: 0,
                  max: count > 1 ? count - 1 : 1,
                  steps: count > 1 && count < 5000 ? count - 1 : null,
                  label: place ?? t('reader.page'),
                  say: (v) => say?.call(v.round()) ?? t('reader.placeOf', {'n': v.round() + 1, 'count': count}),
                  onChanged: onSlide == null ? null : (v) => onSlide!(v.round()),
                  onEnd: onSlideEnd == null ? null : (v) => onSlideEnd!(v.round()),
                ),
              ),
            ),
            const SizedBox(width: 2),
            number(rtl ? left ?? '${value + 1}' : right ?? '$count', now: rtl),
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
              if (onMark != null) IconBtn(A4Icons.bookmark, marked ? t('reader.unmarkPage') : t('reader.markPage'), () {
                Haptic.beat();
                onMark!();
              }, filled: marked, color: marked ? c.accent : null),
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

/// Asks for a page, counted from 1.
Future<int?> askPage(BuildContext context, {required int now, required int count}) => askNumber(context, title: t('reader.goToPage'), label: t('reader.pageOf', {'count': count}), yes: t('reader.go'), now: now, max: count);

/// Asks for a whole number: step by step, or typed after a tap on it.
Future<int?> askNumber(BuildContext context, {required String title, required String label, required String yes, required int now, int min = 1, required int max, bool listen = false}) =>
    openCard<int>(context, (_) => _Number(title, label, yes, now.clamp(min, max), min, max, listen));

class _Number extends StatefulWidget {
  const _Number(this.title, this.label, this.yes, this.now, this.min, this.max, this.listen);
  final String title, label, yes;
  final int now, min, max;
  final bool listen;
  @override
  State<_Number> createState() => _NumberState();
}

class _NumberState extends State<_Number> {
  late int _n = widget.now;
  late final _field = TextEditingController(text: '$_n');
  bool _types = false;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _go() => Navigator.pop(context, (_field.text == '$_n' ? _n : int.tryParse(_field.text.trim()) ?? _n).clamp(widget.min, widget.max));
  void _set(int n) => setState(() => _field.text = '${_n = n}');
  Widget _type() => Field(controller: _field, label: widget.label, auto: true, number: true, onSubmit: (_) => _go());

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.title, style: T.titleL.copyWith(color: context.c.text)),
        const SizedBox(height: 16),
        if (_types)
          _type()
        else
          Center(
            child: Placed(
              Place.step,
              AmountData(
                _n.toDouble(),
                min: widget.min.toDouble(),
                max: widget.max.toDouble(),
                steps: widget.max - widget.min,
                label: widget.label,
                say: (v) => '${v.round()}',
                onChanged: (v) => _set(v.round()),
                onAsk: () {
                  _field.selection = TextSelection(baseOffset: 0, extentOffset: _field.text.length);
                  setState(() => _types = true);
                },
                role: widget.listen ? FxRole.listen : FxRole.read,
              ),
              plain: (context, _) => _type(),
            ),
          ),
        const SizedBox(height: 12),
        Wrap(alignment: WrapAlignment.end, children: [A4Button(t('common.cancel'), () => Navigator.pop(context), look: Look.text), A4Button(widget.yes, _go, look: Look.text)]),
      ]);
}

/// Asked once when a book was left for some days: one tap goes back a page, to get into it again.
class WhereWereWe extends StatefulWidget {
  const WhereWereWe({super.key, required this.onBack, required this.onDone});
  final VoidCallback onBack, onDone;

  /// Whether [last], when somebody read here, is long enough ago.
  static bool after(DateTime? last, DateTime now) => last != null && now.difference(last).inHours >= 72;

  @override
  State<WhereWereWe> createState() => _WhereWereWeState();
}

class _WhereWereWeState extends State<WhereWereWe> {
  bool _in = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() => _in = true) : null);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return AnimatedSlide(
      offset: _in ? Offset.zero : const Offset(0, 1.6),
      duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 320),
      curve: Curves.easeOutBack,
      child: Semantics(
        container: true,
        liveRegion: true,
        child: Container(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width - 24),
          decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(26), border: Border.all(color: c.lineStrong.withValues(alpha: .6))),
          padding: const EdgeInsets.only(left: 18, right: 2, top: 2, bottom: 2),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: Text(t('reader.whereWereWe'), maxLines: 2, style: T.labelL.copyWith(color: c.text))),
            const SizedBox(width: 12),
            Calm(child: A4Button(t('reader.backAPage'), widget.onBack, look: Look.tonal)),
            IconBtn(A4Icons.x, t('reader.stayHere'), widget.onDone, size: 18, box: 44, color: c.text2),
          ]),
        ),
      ),
    );
  }
}
