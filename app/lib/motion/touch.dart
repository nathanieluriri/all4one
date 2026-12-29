import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'fx.dart';
import 'haptics.dart';
import 'stage.dart';

/// Makes [child] a button without giving it a look: finger, mouse, keyboard, focus ring and screen reader. The action
/// runs first and at once; [onDown], [onUp] and [onCancel] are for the drawing. The box that takes the finger never changes.
class Touch extends StatefulWidget {
  const Touch({super.key, required this.child, this.onTap, this.onDown, this.onUp, this.onCancel, this.onLongPress, this.label, this.tip, this.selected, this.toggled, this.checked, this.radius = 0, this.ring, this.gap = 4, this.button = true});
  final Widget child;

  /// What it does. Null switches it off.
  final VoidCallback? onTap;

  /// After [onTap], where the finger was. From the keyboard, the middle.
  final ValueChanged<Offset>? onUp;
  final ValueChanged<Offset>? onDown;
  final VoidCallback? onCancel, onLongPress;

  /// Said instead of everything in [child].
  final String? label;
  final String? tip;
  final bool? selected, toggled, checked;
  final double radius;
  final Color? ring;

  /// How far the focus ring stands off the box, less than nothing where something would cut it off.
  final double gap;
  final bool button;
  @override
  State<Touch> createState() => _TouchState();
}

class _TouchState extends State<Touch> {
  bool _ring = false;
  Offset? _at;

  void _fire() {
    Feedback.forTap(context);
    widget.onTap!();
    if (mounted) widget.onUp?.call(_at ?? context.size!.center(Offset.zero));
    _at = null;
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    Widget w = FocusableActionDetector(
      enabled: on,
      mouseCursor: on ? SystemMouseCursors.click : MouseCursor.defer,
      onShowFocusHighlight: (v) => setState(() => _ring = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => _fire()),
        ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(onInvoke: (_) => _fire()),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: on
            ? (d) {
                _at = d.localPosition;
                widget.onDown?.call(d.localPosition);
              }
            : null,
        onTapCancel: on ? widget.onCancel : null,
        onTap: on ? _fire : null,
        onLongPress: widget.onLongPress,
        child: CustomPaint(foregroundPainter: _ring && on ? _Ring(widget.ring ?? context.c.accent, widget.radius, widget.gap) : null, child: ExcludeSemantics(excluding: widget.label != null, child: widget.child)),
      ),
    );
    if (widget.tip != null) w = Tooltip(message: widget.tip!, waitDuration: const Duration(milliseconds: 500), excludeFromSemantics: true, child: w);
    return Semantics(button: widget.button, label: widget.label ?? widget.tip, selected: widget.selected, toggled: widget.toggled, checked: widget.checked, enabled: on || widget.onLongPress != null, container: true, child: w);
  }
}

class _Ring extends CustomPainter {
  _Ring(this.color, this.radius, this.gap);
  final Color color;
  final double radius, gap;
  @override
  void paint(Canvas c, Size size) => c.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)).inflate(gap), pen(color, 2.5));
  @override
  bool shouldRepaint(_Ring old) => old.color != color || old.radius != radius || old.gap != gap;
}

/// Tells what lies in a pressed row that a finger is on it, so that a switch can wind up.
class Pressed extends InheritedWidget {
  const Pressed({super.key, required this.down, required super.child});
  final ValueNotifier<bool> down;
  static ValueNotifier<bool>? of(BuildContext context) => context.getInheritedWidgetOfExactType<Pressed>()?.down;
  @override
  bool updateShouldNotify(Pressed old) => false;
}

/// The small answer of everything that has no control of its own (icon buttons, chips, rows, covers): it gives way under
/// the finger, and two or three ticks fly off.
class LiveTap extends StatefulWidget {
  const LiveTap({super.key, required this.child, this.onTap, this.onLongPress, this.onSecondary, this.radius = 0, this.circle = false, this.role = FxRole.read});
  final Widget child;
  final VoidCallback? onTap, onLongPress, onSecondary;
  final double radius;
  final bool circle;
  final FxRole role;
  @override
  State<LiveTap> createState() => _LiveTapState();
}

class _LiveTapState extends State<LiveTap> with FxControl {
  final _squash = Spring(1, 620, 18), _down = ValueNotifier(false);
  Offset? _at;

  @override
  FxRole get role => widget.role;

  @override
  bool move(double dt) {
    _squash.step(dt);
    return !_squash.rests;
  }

  void _press(TapDownDetails d) {
    _at = d.localPosition;
    _down.value = true;
    _squash.to = 0;
    wake();
  }

  void _let() {
    _down.value = false;
    _squash.to = 1;
    wake();
  }

  void _tap() {
    widget.onTap!();
    if (!mounted) return;
    Haptic.tick();
    _squash.x = min(_squash.x, .25);
    _let();
    final size = context.size!;
    if (strike() == 0) return;
    // On something large they fly off the finger, on something small off its corner.
    final small = size.width < 90 && size.height < 90;
    small
        ? front.ticks(Offset(size.width * .5, size.height * .5), dir: -pi / 4 + rnd(-.2, .2), n: 3, r: size.shortestSide * (widget.circle ? .36 : .5), len: 8, life: .34)
        : front.ticks(_at ?? size.center(Offset.zero), dir: -pi / 2 + rnd(-.3, .3), n: 3, r: 18, len: 10, life: .34, fan: .5);
    _at = null;
  }

  @override
  void dispose() {
    _down.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Pressed(
      down: _down,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onTap == null ? null : _tap,
          onTapDown: widget.onTap == null ? null : _press,
          onTapCancel: widget.onTap == null ? null : _let,
          onLongPress: widget.onLongPress == null
              ? null
              : () {
                  _let();
                  widget.onLongPress!();
                },
          onSecondaryTap: widget.onSecondary,
          customBorder: widget.circle ? const CircleBorder() : RoundedRectangleBorder(borderRadius: BorderRadius.circular(widget.radius)),
          focusColor: c.accent.withValues(alpha: .22),
          hoverColor: c.text.withValues(alpha: .05),
          highlightColor: c.text.withValues(alpha: .06),
          splashFactory: NoSplash.splashFactory,
          child: ListenableBuilder(
            listenable: frame,
            builder: (context, child) {
              if (_squash.rests && _squash.x == 1) return Transform(transform: Matrix4.identity(), child: child);
              final size = box ?? const Size(48, 48), give = 1 - _squash.x;
              return Transform.scale(scaleX: 1 - give * min(.06, 6 / size.width), scaleY: 1 - give * min(.16, 7 / size.height), child: child);
            },
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
