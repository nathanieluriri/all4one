import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/fmt.dart' show percent;
import '../data/lang.dart';
import '../motion/control.dart';
import '../motion/data.dart';
import '../motion/fx.dart' show FxRole;
import '../motion/routes.dart';
import '../motion/style.dart';
import '../motion/touch.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';

export 'package:material_ui/material_ui.dart' hide IconButton, Badge, Switch, Slider;
export '../motion/data.dart' show CheckData, ChoiceData, Look, MenuItem, Option;
export '../motion/style.dart' show Place, Placed;

/// Press, hover and keyboard focus for anything that can be pressed. With animations on it gives way and throws a few
/// ticks, without them it is a ripple.
class Tap extends StatelessWidget {
  const Tap({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.onSecondary,
    this.radius = 0,
    this.label,
    this.tip,
    this.selected,
    this.circle = false,
    this.listen = false,
  });
  final Widget child;
  final VoidCallback? onTap, onLongPress, onSecondary;
  final double radius;
  final String? label, tip;
  final bool? selected;
  final bool circle, listen;

  @override
  Widget build(BuildContext context) {
    // With a label of its own, the words in it would be read a second time.
    final c = context.c, inside = ExcludeSemantics(excluding: label != null, child: child);
    Widget w = Motion.of(context).taps ? LiveTap(onTap: onTap, onLongPress: onLongPress, onSecondary: onSecondary, radius: radius, circle: circle, role: listen ? FxRole.listen : FxRole.read, child: inside) : Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        onSecondaryTap: onSecondary,
        customBorder: circle ? const CircleBorder() : RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
        focusColor: c.accent.withValues(alpha: .22),
        hoverColor: c.text.withValues(alpha: .05),
        highlightColor: c.text.withValues(alpha: .06),
        splashColor: c.text.withValues(alpha: .08),
        child: inside,
      ),
    );
    if (tip != null) w = Hint(tip!, child: w);
    return Semantics(button: onTap != null, label: label ?? tip, selected: selected, enabled: onTap != null || onLongPress != null, container: true, child: w);
  }
}

class IconBtn extends StatelessWidget {
  const IconBtn(this.icon, this.tip, this.onTap, {super.key, this.size = 24, this.box = 48, this.color, this.filled = false, this.back});
  final IconPaths icon;
  final String tip;
  final VoidCallback? onTap;
  final double size, box;
  final Color? color, back;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? context.c.icon;
    return Tap(
      circle: true,
      tip: tip,
      onTap: onTap,
      child: Container(
        width: box,
        height: box,
        alignment: Alignment.center,
        decoration: back == null ? null : BoxDecoration(color: back, shape: BoxShape.circle),
        child: A4Icon(icon, size: size, filled: filled, color: onTap == null ? color.withValues(alpha: .35) : color),
      ),
    );
  }
}

class A4Button extends StatelessWidget {
  const A4Button(this.label, this.onTap, {super.key, this.icon, this.look = Look.filled, this.expand = false, this.place = Place.button, this.say});
  final String label;

  /// For screen readers, where [label] alone doesn't say what it is about.
  final String? say;
  final VoidCallback? onTap;
  final IconPaths? icon;
  final Look look;
  final bool expand;
  final Place place;

  @override
  Widget build(BuildContext context) {
    final w = Placed(place, ButtonData(label, onTap, icon: icon, look: look, expand: expand), plain: _plain);
    return say == null ? w : Semantics(button: true, container: true, enabled: onTap != null, label: say, onTap: onTap, excludeSemantics: true, child: w);
  }

  static Widget _plain(BuildContext context, ButtonData d) {
    final c = context.c;
    final (back, ink) = d.paint(c);
    return Tap(
      radius: 22,
      onTap: d.onTap,
      child: Ink(
        height: 44,
        padding: EdgeInsets.only(left: d.left, right: d.right),
        decoration: BoxDecoration(
          color: back,
          borderRadius: BorderRadius.circular(22),
          border: d.look == Look.outline ? Border.all(color: c.lineStrong) : null,
        ),
        child: Row(
          mainAxisSize: d.expand ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (d.icon != null) ...[A4Icon(d.icon!, size: 18, color: ink), const SizedBox(width: 8)],
            Flexible(
              child: Text(
                d.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: T.labelL.copyWith(color: ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows whether something is on. In a row that is tapped as a whole it only follows; with [onChanged] it is pressed itself.
class A4Switch extends StatelessWidget {
  const A4Switch(this.on, {super.key, this.place = Place.toggle, this.onChanged, this.label, this.listen = false});
  final bool on, listen;
  final Place place;
  final ValueChanged<bool>? onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) => Placed(
    place,
    ToggleData(on, onChanged: onChanged, label: label, role: listen ? FxRole.listen : FxRole.read),
    plain: (context, d) => onChanged == null ? _plain(context) : Semantics(toggled: on, child: Tap(radius: 16, label: label, onTap: () => onChanged!(!on), child: _plain(context))),
  );

  Widget _plain(BuildContext context) {
    final c = context.c;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      width: 52,
      height: 32,
      padding: EdgeInsets.all(on ? 4 : 6),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: on ? (listen ? c.listen : c.accent) : c.surface3,
        borderRadius: BorderRadius.circular(16),
        border: on ? null : Border.all(color: c.track, width: 2),
      ),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        width: on ? 24 : 16,
        height: on ? 24 : 16,
        decoration: BoxDecoration(color: on ? c.onAccent : c.text2, shape: BoxShape.circle),
      ),
    );
  }
}

class A4Chip extends StatelessWidget {
  const A4Chip(this.label, {super.key, this.onTap, this.onRemove, this.on = false, this.color, this.listen = false, this.roomy = false});
  final String label;
  final VoidCallback? onTap, onRemove;

  /// With [roomy] a finger may miss it by 8.
  final bool on, listen, roomy;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final ink = on ? (listen ? c.onListenBox : c.onAccentBox) : (color ?? c.text);
    return Tap(
      radius: 8,
      onTap: onTap,
      selected: onTap == null ? null : on,
      child: Padding(padding: EdgeInsets.symmetric(vertical: roomy ? 8 : 0), child: Ink(
        height: 32,
        padding: EdgeInsets.only(left: 14, right: onRemove == null ? 14 : 4),
        decoration: BoxDecoration(color: on ? (listen ? c.listenBox : c.accentBox) : c.surface2, borderRadius: BorderRadius.circular(8)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: T.labelL.copyWith(color: ink),
              ),
            ),
            if (onRemove != null) IconBtn(A4Icons.x, t('library.removeOne', {'name': label}), onRemove, size: 14, box: 28, color: ink),
          ],
        ),
      )),
    );
  }
}

class A4Row extends StatelessWidget {
  const A4Row(
    this.title, {
    super.key,
    this.icon,
    this.sub,
    this.value,
    this.onTap,
    this.on,
    this.chevron = false,
    this.trailing,
    this.plain = false,
    this.listen = false,
    this.dim = false,
    this.place = Place.toggle,
  });
  final String title;

  /// What its switch wears.
  final Place place;
  final String? sub, value;
  final IconPaths? icon;
  final VoidCallback? onTap;

  /// When set, the row is a switch.
  final bool? on;
  final bool chevron, plain, listen, dim;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      toggled: on,
      child: Tap(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: sub == null ? 48 : 70),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(
              children: [
                if (icon != null) ...[
                  A4Icon(icon!, color: dim ? c.text3 : (listen ? c.listenText : (plain ? c.icon : c.accent)), rest: listen || plain || dim ? null : c.icon),
                  const SizedBox(width: 20),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title, style: T.bodyL.copyWith(color: dim ? c.text3 : c.text)),
                      if (sub != null) ...[const SizedBox(height: 2), Text(sub!, style: T.bodyM.copyWith(color: c.text2))],
                    ],
                  ),
                ),
                if (value != null) ...[
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 170),
                    child: Text(
                      value!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.bodyM.copyWith(color: c.text2),
                    ),
                  ),
                ],
                if (on != null) ...[const SizedBox(width: 12), A4Switch(on!, place: place, listen: listen)],
                if (trailing != null) ...[const SizedBox(width: 12), trailing!],
                if (chevron) ...[const SizedBox(width: 8), A4Icon(A4Icons.chevronRight, color: c.text3)],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
      child: Text(text.toUpperCase(), semanticsLabel: text, style: T.labelS.copyWith(color: context.c.accent)),
    ),
  );
}

class Rule extends StatelessWidget {
  const Rule({super.key});
  @override
  Widget build(BuildContext context) => Container(height: 1, color: context.c.line);
}

class SectionRule extends StatelessWidget {
  const SectionRule(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Row(
      children: [
        const Expanded(child: Rule()),
        Container(
          constraints: BoxConstraints(maxWidth: min(560, MediaQuery.sizeOf(context).width) - 80),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(text, textAlign: TextAlign.center, style: T.titleS.copyWith(color: context.c.text2)),
        ),
        const Expanded(child: Rule()),
      ],
    ),
  );
}

/// One line. In large letters it gives back what it needs to be read whole, but never less than its usual size.
class _Title extends StatelessWidget {
  const _Title(this.text, this.style);
  final String text;
  final TextStyle style;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, room) {
        var scale = MediaQuery.textScalerOf(context);
        final large = scale.scale(style.fontSize!) / style.fontSize!;
        if (large > 1) {
          final p = TextPainter(textDirection: TextDirection.ltr, textScaler: scale, maxLines: 1, text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)))..layout();
          if (p.width > room.maxWidth) scale = TextScaler.linear(max(1, large * room.maxWidth / p.width * .99));
          p.dispose();
        }
        return Text(text, maxLines: 1, textScaler: scale, overflow: TextOverflow.ellipsis, style: style);
      });
}

class TopBar extends StatelessWidget {
  const TopBar(this.title, {super.key, this.root = false, this.sub, this.actions = const [], this.onBack, this.close = false, this.bar, this.logo, this.lead});
  final String title;

  /// Shown in place of the title, which is still read out.
  final Widget? logo;
  final String? sub;

  /// In front of the title of a page that has nowhere to go back to.
  final Widget? lead;
  final bool root, close;
  final List<Widget> actions;
  final VoidCallback? onBack;
  final Widget? bar;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return SizedBox(
      // Two lines of large text need more.
      height: max(64, sub == null ? 0 : (T.titleL.fontSize! * 1.3 + 16) * grow(context) + 2),
      child: Row(
        children: [
          SizedBox(width: root && lead == null ? 20 : 4),
          ?lead,
          if (lead != null) const SizedBox(width: 4),
          if (!root) IconBtn(close ? A4Icons.x : A4Icons.arrowLeft, t(close ? 'common.close' : 'common.back'), onBack ?? () => Navigator.maybePop(context)),
          if (!root) const SizedBox(width: 4),
          Expanded(
            child:
                bar ??
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      label: logo == null ? null : title,
                      child: logo ?? _Title(title, (root ? T.headline : T.titleL).copyWith(color: c.text)),
                    ),
                    if (sub != null)
                      Text(
                        sub!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.bodyS.copyWith(color: c.text2),
                      ),
                  ],
                ),
          ),
          ...actions,
          const SizedBox(width: 4),
        ],
      ),
    );
  }
}

/// A page with a fixed top bar and a scrolling body, kept to a comfortable
/// width on big windows.
class A4Page extends StatelessWidget {
  const A4Page({super.key, required this.bar, required this.children, this.width = 720, this.padding = const EdgeInsets.only(bottom: 100), this.controller});
  final Widget bar;
  final List<Widget> children;
  final double width;
  final EdgeInsets padding;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.c.canvas,
    child: SafeArea(
      bottom: false,
      child: OverKeyboard(child: Column(
        children: [
          bar,
          Expanded(
            child: ListView(
              controller: controller,
              padding: padding + EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
              children: [
                for (final w in children)
                  Center(
                    heightFactor: 1,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: width, minWidth: min(width, MediaQuery.sizeOf(context).width)),
                      child: w,
                    ),
                  ),
              ],
            ),
          ),
        ],
      )),
    ),
  );
}

/// Ends where the keyboard begins, so that a field scrolls clear of it.
class OverKeyboard extends StatelessWidget {
  const OverKeyboard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: MediaQuery.removeViewInsets(context: context, removeBottom: true, child: child),
  );
}

class Seg<V> extends StatelessWidget {
  const Seg(this.options, this.value, this.onPick, {super.key, this.listen = false, this.place = Place.segments});
  final Map<V, String> options;
  final V value;
  final ValueChanged<V> onPick;
  final bool listen;
  final Place place;

  @override
  Widget build(BuildContext context) => Placed(
    place,
    ChoiceData([for (final l in options.values) Option(l)], options.keys.toList().indexOf(value), (i) => onPick(options.keys.elementAt(i)), role: listen ? FxRole.listen : FxRole.read),
    plain: (context, _) => _plain(context),
  );

  Widget _plain(BuildContext context) {
    final c = context.c;
    return Container(
      height: 40,
      decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(20)),
      child: Row(
        children: [
          for (final e in options.entries)
            Expanded(
              child: Tap(
                radius: 20,
                onTap: () => onPick(e.key),
                selected: e.key == value,
                child: Ink(
                  height: 40,
                  decoration: BoxDecoration(color: e.key == value ? (listen ? c.listenBox : c.accentBox) : null, borderRadius: BorderRadius.circular(20)),
                  child: Center(
                    child: Text(
                      e.value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: T.labelL.copyWith(color: e.key == value ? (listen ? c.onListenBox : c.onAccentBox) : c.text2),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class A4Slider extends StatelessWidget {
  const A4Slider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.onEnd,
    this.steps,
    this.listen = false,
    this.label,
    this.say,
    this.place = Place.slide,
  });
  final Place place;
  final double value, min, max;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onEnd;
  final int? steps;
  final bool listen;
  final String? label;
  final String Function(double)? say;

  @override
  Widget build(BuildContext context) => Placed(
    place,
    AmountData(value, min: min, max: max, onChanged: onChanged, onEnd: onEnd, steps: steps, label: label, say: say, role: listen ? FxRole.listen : FxRole.read),
    plain: (context, _) => _plain(context),
  );

  Widget _plain(BuildContext context) {
    final c = context.c;
    double at(double dx, double w) {
      var t = ((dx - 10) / (w - 20)).clamp(0.0, 1.0);
      if (steps != null) t = (t * steps!).round() / steps!;
      return min + t * (max - min);
    }

    final step = (max - min) / (steps ?? 20);
    void nudge(int by) {
      final v = (value + by * step).clamp(min, max);
      onChanged?.call(v);
      onEnd?.call(v);
    }

    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final part = max == min ? 0.0 : ((value - min) / (max - min)).clamp(0.0, 1.0);
        final color = listen ? c.listen : c.accent;
        String tell(double v) => say?.call(v) ?? t('fmt.percent', {'n': max == min ? 0 : ((v - min) / (max - min) * 100).round()});
        return Semantics(
          slider: true,
          label: label,
          value: tell(value),
          increasedValue: tell((value + step).clamp(min, max)),
          decreasedValue: tell((value - step).clamp(min, max)),
          onIncrease: () => nudge(1),
          onDecrease: () => nudge(-1),
          child: FocusableActionDetector(
            shortcuts: const {SingleActivator(LogicalKeyboardKey.arrowRight): _Nudge(1), SingleActivator(LogicalKeyboardKey.arrowLeft): _Nudge(-1)},
            actions: {_Nudge: CallbackAction<_Nudge>(onInvoke: (i) => nudge(i.by))},
            mouseCursor: SystemMouseCursors.click,
            child: Builder(
              builder: (context) {
                final focused = Focus.of(context).hasPrimaryFocus;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: onChanged == null
                      ? null
                      : (d) {
                          final v = at(d.localPosition.dx, w);
                          onChanged!(v);
                          onEnd?.call(v);
                        },
                  onHorizontalDragUpdate: onChanged == null ? null : (d) => onChanged!(at(d.localPosition.dx, w)),
                  onHorizontalDragEnd: onChanged == null ? null : (d) => onEnd?.call(at(d.localPosition.dx, w)),
                  child: SizedBox(
                    height: 48,
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        Positioned(
                          left: 10,
                          right: 10,
                          child: Container(
                            height: 4,
                            decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(2)),
                          ),
                        ),
                        Positioned(
                          left: 10,
                          width: (w - 20) * part,
                          child: Container(
                            height: 4,
                            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
                          ),
                        ),
                        Positioned(
                          left: (w - 20) * part,
                          child: Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                              boxShadow: focused ? [BoxShadow(color: color.withValues(alpha: .35), spreadRadius: 6)] : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _Nudge extends Intent {
  const _Nudge(this.by);
  final int by;
}

class Field extends StatelessWidget {
  const Field({
    super.key,
    required this.controller,
    this.label,
    this.hint,
    this.lines = 1,
    this.onSubmit,
    this.auto = false,
    this.secret = false,
    this.number = false,
    this.onChanged,
    this.place = Place.field,
  });
  final Place place;
  final TextEditingController controller;
  final String? label, hint;
  final int lines;
  final ValueChanged<String>? onSubmit, onChanged;
  final bool auto, secret, number;

  @override
  Widget build(BuildContext context) => Placed(
    place,
    FieldData(controller, label: label, hint: hint, lines: lines, onSubmit: onSubmit, onChanged: onChanged, auto: auto, secret: secret, number: number),
    plain: (context, _) => _plain(context),
  );

  Widget _plain(BuildContext context) {
    final c = context.c;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (label != null) ...[Text(label!, style: T.labelM.copyWith(color: c.text3)), const SizedBox(height: 4)],
          TextField(
            controller: controller,
            autofocus: auto,
            obscureText: secret,
            keyboardType: number ? TextInputType.number : (lines > 1 ? TextInputType.multiline : TextInputType.text),
            maxLines: lines,
            minLines: 1,
            onSubmitted: onSubmit,
            onChanged: onChanged,
            cursorColor: c.accent,
            style: T.bodyL.copyWith(color: c.text),
            decoration: InputDecoration.collapsed(
              hintText: hint,
              hintStyle: T.bodyL.copyWith(color: c.text3),
            ),
          ),
        ],
      ),
    );
  }
}

/// How much larger than usual the reader has set text, from 1.
double grow(BuildContext context) => max(1, MediaQuery.textScalerOf(context).scale(14) / 14);

/// A sheet on phones and a dialog on wide windows.
/// How many sheets are open. Short notes go to the top then, off their buttons.
final _sheets = ValueNotifier<int>(0);

Future<V?> openSheet<V>(BuildContext context, WidgetBuilder builder, {double width = 480, bool center = false, bool tall = false, double? share}) {
  _sheets.value++;
  return _openSheet<V>(context, builder, width, center, tall, share).whenComplete(() => _sheets.value--);
}

Future<V?> _openSheet<V>(BuildContext context, WidgetBuilder builder, double width, bool center, bool tall, double? share) {
  final c = context.c;
  Widget themed(BuildContext context, Widget child) => A4Theme(
    colors: c,
    child: Material(
      type: MaterialType.transparency,
      child: DefaultTextStyle(
        style: T.bodyM.copyWith(color: c.text),
        child: child,
      ),
    ),
  );
  if (MediaQuery.sizeOf(context).width >= Gap.wide) {
    return showDialog<V>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: .6),
      builder: (context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            constraints: BoxConstraints(maxWidth: width, maxHeight: MediaQuery.sizeOf(context).height * .88),
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(28)),
            clipBehavior: Clip.antiAlias,
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: themed(context, Builder(builder: builder)),
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<V>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: c.surface,
    barrierColor: Colors.black.withValues(alpha: .6),
    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * (tall ? .92 : .82)),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    clipBehavior: Clip.antiAlias,
    builder: (context) => themed(
      context,
      Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Container(
          // Never null: without its box the sheet would start anew when the keyboard comes, and lose what was written.
          constraints: share == null || MediaQuery.viewInsetsOf(context).bottom > 0 ? const BoxConstraints() : BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * share),
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                child: Align(
                  alignment: center ? Alignment.center : Alignment.centerLeft,
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(color: c.lineStrong, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
              ),
              Flexible(child: Builder(builder: builder)),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    ),
  );
}

/// An icon in one plain colour.
class A4Icon2 extends StatelessWidget {
  const A4Icon2(this.icon, this.color, {super.key, this.size = 24});
  final IconPaths icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => A4Icon(icon, color: color, size: size);
}

class SheetTitle extends StatelessWidget {
  const SheetTitle(this.title, {super.key, this.sub, this.trailing});
  final String title;
  final String? sub;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: T.titleL.copyWith(color: context.c.text)),
              ),
              if (sub != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(sub!, style: T.bodyS.copyWith(color: context.c.text2)),
                ),
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String yes,
  String? no,
  bool danger = false,
}) async =>
    await openDialog<bool>(context, title, (context) => Text(body, style: T.bodyM.copyWith(color: context.c.text2)), [
      (no ?? t('common.cancel'), false),
      (yes, true),
    ], danger: danger) ??
    false;

/// Lays a card over the page, with nothing in it but [body] and its padding.
Future<V?> _overlay<V>(BuildContext context, EdgeInsets padding, WidgetBuilder body, FxRole role, [double width = 340]) {
  final c = context.c, skin = Motion.read(context).at(Place.dialog);
  Widget inside(BuildContext context) => Padding(padding: padding, child: Material(type: MaterialType.transparency, child: Builder(builder: body)));
  if (skin != null) {
    return Navigator.of(context, rootNavigator: true).push(SkinDialogRoute<V>(context: context, skin: skin, role: role, width: width, card: (context) => A4Theme(colors: c, child: inside(context))));
  }
  return showDialog<V>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: .6),
    builder: (context) => A4Theme(
      colors: c,
      child: Center(
        child: SingleChildScrollView(
          child: Container(
            width: width,
            margin: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(28)),
            child: inside(context),
          ),
        ),
      ),
    ),
  );
}

Future<V?> openCard<V>(BuildContext context, WidgetBuilder body, {double pad = 24, double width = 340, bool danger = false}) => _overlay<V>(context, EdgeInsets.all(pad), body, danger ? FxRole.danger : FxRole.read, width);

Future<V?> openDialog<V>(BuildContext context, String title, WidgetBuilder body, List<(String, V)> actions, {bool danger = false}) {
  final c = context.c;
  return _overlay<V>(
    context,
    const EdgeInsets.fromLTRB(24, 24, 12, 12),
    (context) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: T.titleL.copyWith(color: c.text)),
              ),
              const SizedBox(height: 12),
              Builder(builder: body),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: Wrap(
            alignment: WrapAlignment.end,
            children: [
              for (final (i, a) in actions.indexed) A4Button(a.$1, () => Navigator.pop(context, a.$2), look: danger && i == actions.length - 1 ? Look.danger : Look.text),
            ],
          ),
        ),
      ],
    ),
    danger ? FxRole.danger : FxRole.read,
  );
}

Future<String?> askText(BuildContext context, String title, {String text = '', String? hint, String? yes, int lines = 1, bool secret = false}) {
  final field = TextEditingController(text: text)..selection = TextSelection(baseOffset: 0, extentOffset: text.length);
  final c = context.c, stuck = ValueNotifier(false), ok = yes ?? t('common.save'), place = lines > 1 ? Place.write : Place.field, sends = lines > 1 && Motion.read(context).at(place) != null;
  return showDialog<String>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: .6),
    builder: (context) => ListenableBuilder(listenable: field, builder: (context, child) => PopScope(
      // A tap beside it doesn't throw away what was written.
      canPop: field.text == text, onPopInvokedWithResult: (did, _) => did ? null : stuck.value = true, child: child!), child: A4Theme(
      colors: c,
      child: Padding(
        padding: MediaQuery.viewInsetsOf(context),
        child: Center(
          child: SingleChildScrollView(child: Container(
            width: min(340, MediaQuery.sizeOf(context).width - 24),
            decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(28)),
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: T.titleL.copyWith(color: c.text)),
                  const SizedBox(height: 12),
                  Placed(place, FieldData(field, hint: hint, lines: lines, auto: true, secret: secret, number: secret, onSubmit: lines > 1 && !sends ? null : (v) => Navigator.pop(context, v.trim())), plain: (context, _) => Container(
                    decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: TextField(
                      controller: field,
                      autofocus: true,
                      onTapOutside: (_) {},
                      obscureText: secret,
                      keyboardType: secret ? TextInputType.number : null,
                      minLines: 1,
                      maxLines: lines,
                      cursorColor: c.accent,
                      style: T.bodyL.copyWith(color: c.text),
                      decoration: InputDecoration.collapsed(
                        hintText: hint,
                        hintStyle: T.bodyL.copyWith(color: c.text3),
                      ),
                      onSubmitted: lines > 1 ? null : (v) => Navigator.pop(context, v.trim()),
                    ),
                  )),
                  ValueListenableBuilder(
                    valueListenable: stuck,
                    builder: (context, on, _) => on
                        ? Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(t('library.notSaved', {'yes': ok, 'cancel': t('common.cancel')}), style: T.bodyS.copyWith(color: c.text2)),
                          )
                        : const SizedBox(),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.end,
                    children: [
                      A4Button(t('common.cancel'), () => Navigator.pop(context), look: Look.text),
                      A4Button(ok, () => Navigator.pop(context, field.text.trim()), look: Look.text),
                    ],
                  ),
                ],
              ),
            ),
          )),
        ),
      ),
    )),
  );
}

/// One choice out of a list, as a sheet.
Future<V?> pickOne<V>(BuildContext context, String title, Map<V, String> options, V value, {String? sub, Map<V, String> subs = const {}, Place place = Place.pick}) => openSheet<V>(
  context,
  (context) => ListView(
    shrinkWrap: true,
    padding: EdgeInsets.zero,
    children: [
      SheetTitle(title, sub: sub),
      Placed(
        place,
        ChoiceData([for (final e in options.entries) Option(e.value, sub: subs[e.key])], options.keys.toList().indexOf(value), (i) => Navigator.pop(context, options.keys.elementAt(i))),
        plain: (context, _) => Column(children: [
          for (final e in options.entries)
            A4Row(
              e.value,
              sub: subs[e.key],
              onTap: () => Navigator.pop(context, e.key),
              trailing: e.key == value ? A4Icon(A4Icons.check, color: context.c.accent, label: t('library.chosen')) : null,
            ),
        ]),
      ),
    ],
  ),
);

/// The menu behind a "more" button, opened where the button is.
Future<void> openMenu(BuildContext context, List<MenuItem> items, {Offset? at, Place place = Place.menu}) async {
  final c = context.c, skin = Motion.read(context).at(place);
  final box = context.findRenderObject()! as RenderBox;
  final over = Navigator.of(context, rootNavigator: true).overlay!.context.findRenderObject()! as RenderBox;
  if (skin != null) {
    final from = at == null ? box.localToGlobal(Offset.zero, ancestor: over) & box.size : at & Size.zero;
    final pick = await Navigator.of(context, rootNavigator: true).push(SkinMenuRoute(context: context, skin: skin, from: from, items: items));
    return pick?.onTap();
  }
  final p = at ?? box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: over);
  final pick = await showMenu<MenuItem>(
    context: context,
    useRootNavigator: true,
    color: c.surface3,
    elevation: 8,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    position: RelativeRect.fromLTRB(p.dx, p.dy, over.size.width - p.dx, 0),
    items: [
      for (final m in items)
        PopupMenuItem(
          value: m,
          height: 48,
          child: Row(
            children: [
              A4Icon(m.icon, size: 20, color: m.danger ? c.error : c.icon),
              const SizedBox(width: 14),
              Flexible(
                child: Text(m.label, style: T.bodyM.copyWith(color: m.danger ? c.error : c.text)),
              ),
            ],
          ),
        ),
    ],
  );
  pick?.onTap();
}

class MoreBtn extends StatelessWidget {
  const MoreBtn(this.items, {super.key, this.color});
  final List<MenuItem> Function() items;
  final Color? color;
  @override
  Widget build(BuildContext context) =>
      Builder(builder: (context) => IconBtn(A4Icons.ellipsisVertical, t('common.moreOptions'), () => openMenu(context, items()), color: color));
}

class Note {
  const Note(this.text, {this.action, this.onAction});
  final String text;
  final String? action;
  final VoidCallback? onAction;
}

final _note = ValueNotifier<Note?>(null);
Timer? _noteEnd;

/// A short message at the bottom of the window, with at most one action.
void showNote(String text, {String? action, VoidCallback? onAction, int? seconds}) {
  _noteEnd?.cancel();
  _many.value = const [];
  _note.value = Note(text, action: action, onAction: onAction);
  _noteEnd = Timer(Duration(seconds: seconds ?? (action == null ? 4 : 7)), () => _note.value = null);
}

final _many = ValueNotifier<List<Note>>(const []);

/// Several messages that belong together, the most important one first.
void showNotes(List<Note> notes) {
  if (notes.isEmpty) return;
  if (notes.length == 1) return showNote(notes.single.text, action: notes.single.action, onAction: notes.single.onAction);
  _noteEnd?.cancel();
  _note.value = null;
  _many.value = notes;
  _noteEnd = Timer(const Duration(seconds: 12), () => _many.value = const []);
}

void _drop(Note n) => _many.value = [for (final x in _many.value) if (x != n) x];

/// How far short notes stay above the bottom. The page on top decides.
final noteLift = ValueNotifier<double>(16);
double _shellLift = 16;
final _lifts = <_NoteLiftState>[];
void _relift() => noteLift.value = _lifts.lastOrNull?.widget.by ?? _shellLift;
void liftNotes(double by) {
  _shellLift = by;
  _relift();
}

/// Keeps short notes above what a page has at its bottom.
class NoteLift extends StatefulWidget {
  const NoteLift(this.by, {super.key});
  final double by;
  @override
  State<NoteLift> createState() => _NoteLiftState();
}

class _NoteLiftState extends State<NoteLift> {
  void _later() => WidgetsBinding.instance.addPostFrameCallback((_) => _relift());

  @override
  void initState() {
    super.initState();
    _lifts.add(this);
    _later();
  }

  @override
  void didUpdateWidget(NoteLift old) {
    super.didUpdateWidget(old);
    if (old.by != widget.by) _later();
  }

  @override
  void dispose() {
    _lifts.remove(this);
    _later();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

class NoteLayer extends StatelessWidget {
  const NoteLayer({super.key, required this.child});
  final Widget child;

  static final _stays = ValueNotifier(false);

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      child,
      ListenableBuilder(
        listenable: Listenable.merge([_note, _many, noteLift, _sheets]),
        builder: (context, _) {
          final n = _note.value, look = Motion.of(context), skin = look.at(Place.note), pile = look.at(Place.notes), all = _many.value;
          final up = _sheets.value > 0, pad = MediaQuery.paddingOf(context);
          Widget text(Widget child) => Material(type: MaterialType.transparency, child: DefaultTextStyle(style: T.bodyM.copyWith(color: context.c.text), child: child));
          final one = skin == null
              ? AnimatedSwitcher(duration: const Duration(milliseconds: 180), child: n == null ? const SizedBox(width: double.infinity) : Center(key: ValueKey(n), child: _plain(context, n)))
              : Leaving(
                  seconds: look.reduced ? 0 : skin.leave,
                  here: n != null,
                  builder: (context, leaving) => Center(
                    key: ValueKey(n),
                    child: Semantics(
                      liveRegion: true,
                      child: text(skin.wear(NoteData(n!.text, action: n.action, onAction: n.onAction == null ? null : () => _answer(n), leaving: leaving, close: () => _note.value = null))!),
                    ),
                  ),
                );
          return Positioned(
            left: 8,
            right: 8,
            top: up ? pad.top + 8 : null,
            bottom: up ? null : noteLift.value + pad.bottom,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (pile != null)
                Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Semantics(
                      liveRegion: true,
                      child: text(pile.wear(NotesData([for (final n in all) NoteData(n.text, action: n.action, onAction: n.onAction == null ? null : () => _answer(n), leaving: _stays, close: () => _drop(n))], clear: t('common.clear'), onClear: () => _many.value = const []))!),
                    ),
                  ),
                )
              else
                for (final n in all) Padding(padding: const EdgeInsets.only(bottom: 8), child: Center(heightFactor: 1, child: _plain(context, n))),
              one,
            ]),
          );
        },
      ),
    ],
  );

  static void _answer(Note n) {
    _note.value = null;
    _drop(n);
    n.onAction?.call();
  }

  static Widget _plain(BuildContext context, Note n) {
    final c = context.c;
    return Semantics(
      liveRegion: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52, maxWidth: 560),
        padding: const EdgeInsets.only(left: 16, right: 6),
        decoration: BoxDecoration(
          color: c.surface3,
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 12, offset: Offset(0, 4))],
        ),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(n.text, style: T.bodyM.copyWith(color: c.text)),
              ),
            ),
            if (n.action != null) A4Button(n.action!, () => _answer(n), look: Look.text),
          ],
        ),
      ),
    );
  }
}

class Empty extends StatelessWidget {
  const Empty(this.icon, this.title, this.body, {super.key, this.action});
  final IconPaths icon;
  final String title, body;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 320),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            A4Icon(icon, size: 36, color: context.c.text3),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: T.titleM.copyWith(color: context.c.text),
            ),
            const SizedBox(height: 6),
            Text(
              body,
              textAlign: TextAlign.center,
              style: T.bodyM.copyWith(color: context.c.text2),
            ),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    ),
  );
}

/// How far something is. With a [place] it is something that is running right now, and may be more than a bar.
class Bar extends StatelessWidget {
  const Bar(this.read, {super.key, this.listen = 0, this.height = 8, this.place, this.label, this.done, this.failed = false, this.marks = const []});
  final double read, listen;

  /// Where others are.
  final List<double> marks;
  final double height;
  final Place? place;
  final String? label, done;
  final bool failed;
  @override
  Widget build(BuildContext context) => Semantics(container: true, label: label, value: percent((read + listen).clamp(0, 1).toDouble()), child: ExcludeSemantics(child: marks.isEmpty ? _bar(context) : _marked(context)));

  Widget _marked(BuildContext context) {
    final c = context.c;
    return Stack(clipBehavior: Clip.none, children: [
      _bar(context),
      for (final m in marks)
        Positioned.fill(
          child: Align(
            alignment: Alignment(m.clamp(0, 1) * 2 - 1, 0),
            child: OverflowBox(
              maxHeight: height + 8,
              maxWidth: 6,
              child: Container(width: 6, height: height + 8, decoration: BoxDecoration(color: c.text, borderRadius: BorderRadius.circular(3), border: Border.all(color: c.canvas, width: 1.5))),
            ),
          ),
        ),
    ]);
  }

  Widget _bar(BuildContext context) => place == null
      ? _plain(context)
      : Placed(place!, ProgressData((read + listen).clamp(0, 1).toDouble(), label: label, done: done, height: height, failed: failed, role: listen > 0 || read == 0 ? FxRole.listen : FxRole.read), plain: (context, _) => _plain(context));

  Widget _plain(BuildContext context) {
    final c = context.c;
    return LayoutBuilder(
      builder: (context, box) => ClipRRect(
        borderRadius: BorderRadius.circular(height / 2),
        child: Container(
          height: height,
          color: c.track,
          alignment: Alignment.centerLeft,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(height / 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: box.maxWidth * read.clamp(0, 1), color: c.accent),
                Container(width: box.maxWidth * listen.clamp(0, 1), color: c.listen),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
