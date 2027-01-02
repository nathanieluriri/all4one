import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';

import '../audio/narrator.dart';
import '../audio/sound.dart';
import '../data/fmt.dart';
import '../data/lang.dart';
import '../motion/haptics.dart';
import '../motion/style.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'narration_bar.dart';
import 'player_screen.dart';
import 'widgets.dart';

/// The place a finger on the bar is over, while the page behind shows it. Null when nobody holds the bar.
final barPeek = ValueNotifier<int?>(null);

Map<Type, GestureRecognizerFactory> _hold({required Duration after, required void Function(Offset local, Offset global) start, required void Function(Offset local, Offset global) move, required VoidCallback end, required VoidCallback cancel, bool slides = false}) => {
      LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
        () => LongPressGestureRecognizer(duration: after),
        (r) => r
          ..onLongPressStart = ((d) => start(d.localPosition, d.globalPosition))
          ..onLongPressMoveUpdate = ((d) => move(d.localPosition, d.globalPosition))
          ..onLongPressEnd = ((_) => end())
          ..onLongPressCancel = cancel,
      ),
      if (slides)
        HorizontalDragGestureRecognizer: GestureRecognizerFactoryWithHandlers<HorizontalDragGestureRecognizer>(
          HorizontalDragGestureRecognizer.new,
          (r) => r
            ..onStart = ((d) => start(d.localPosition, d.globalPosition))
            ..onUpdate = ((d) => move(d.localPosition, d.globalPosition))
            ..onEnd = ((_) => end())
            ..onCancel = cancel,
        ),
    };

/// The bar at the bottom. A tap goes somewhere. Held, a pill follows the finger from place to place while the page
/// behind shows each of them, and held still, a short list opens.
class HoldBar extends StatefulWidget {
  const HoldBar({super.key, required this.places, required this.at, required this.onPick, required this.quick, required this.height, required this.child});
  final List<(String, IconPaths)> places;
  final int at;
  final ValueChanged<int> onPick;
  final List<MenuItem> Function(int place) quick;
  final double height;

  /// The bar while nobody holds it.
  final Widget child;

  @override
  State<HoldBar> createState() => _HoldBarState();
}

class _HoldBarState extends State<HoldBar> with SingleTickerProviderStateMixin {
  static const _side = 12.0, _half = 34.0;
  late final Ticker _ticker = createTicker(_tick);
  Duration _before = Duration.zero;
  bool _held = false, _away = false, _fresh = false;
  double _width = 1, _x = 0, _from = 0, _l = 0, _r = 0, _show = 0;
  int _over = 0;
  Timer? _still;
  OverlayEntry? _list;
  LocalHistoryEntry? _back;
  List<MenuItem> _items = const [];
  final _hot = ValueNotifier(-1);

  double get _step => (_width - _side * 2) / widget.places.length;
  double _centre(int i) => _side + _step * (i + .5);

  void _rest(int i) {
    _l = _centre(i) - _half;
    _r = _centre(i) + _half;
  }

  (double, double) get _goal {
    final c = _centre(_over), pull = _held && !_away ? (_x - c).clamp(-_step * .55, _step * .55) * .75 : 0.0;
    return (c - _half + min(0, pull), c + _half + max(0, pull));
  }

  void _tick(Duration now) {
    final dt = ((now - _before).inMicroseconds / 1e6).clamp(0.0, .05);
    _before = now;
    final (l, r) = _goal;
    final still = Motion.read(context).reduced;
    // The side that leads is quicker, so that the pill stretches on its way.
    double near(double v, double to, bool leads) => still ? to : v + (to - v) * (1 - exp(-(leads ? 30 : 15) * dt));
    setState(() {
      _show = still ? (_held ? 1 : 0) : (_show + (_held ? 9 : -6) * dt).clamp(0, 1);
      _l = near(_l, l, l < _l);
      _r = near(_r, r, r > _r);
    });
    if (!_held && _show == 0) _ticker.stop();
  }

  void _start(Offset at, Offset global) {
    _shut();
    _held = true;
    _away = false;
    _x = _from = at.dx;
    _over = ((at.dx - _side) / _step).floor().clamp(0, widget.places.length - 1);
    if (_show == 0) _rest(_over);
    Haptic.beat();
    barPeek.value = _over;
    _before = Duration.zero;
    if (!_ticker.isActive) _ticker.start();
    _wait();
    setState(() {});
  }

  void _wait() {
    _still?.cancel();
    _still = Timer(const Duration(milliseconds: 380), _open);
  }

  void _move(Offset at, Offset global) {
    if (!_held) return;
    final far = (at.dx - _from).abs();
    _x = at.dx;
    if (_list != null && at.dy < 0) {
      final n = _rowAt(global);
      if (n != _hot.value) {
        _hot.value = n;
        if (n >= 0) Haptic.tick();
      }
      return;
    }
    _hot.value = -1;
    if (far > 12) {
      _from = at.dx;
      if (_list != null && far > _step * .3) _shut();
      if (_list == null) _wait();
    }
    final away = at.dy < -140, over = away ? widget.at : ((at.dx - _side) / _step).floor().clamp(0, widget.places.length - 1);
    if (over != _over || away != _away) {
      if (over != _over) Haptic.tick();
      if (_list != null) _shut();
      _wait();
      setState(() {
        _over = over;
        _away = away;
      });
      barPeek.value = over;
    }
  }

  void _end() {
    if (!_held) return;
    _still?.cancel();
    _held = false;
    barPeek.value = null;
    if (_list != null) {
      final n = _hot.value;
      if (n >= 0) _run(n);
      // Without a choice the list stays, to be touched.
      return setState(() {});
    }
    if (!_away && _over != widget.at) {
      Haptic.beat();
      widget.onPick(_over);
    }
    setState(() {});
  }

  void _cancel() {
    if (!_held) return;
    _still?.cancel();
    _held = false;
    barPeek.value = null;
    setState(() {});
  }

  // The list.

  static const _row = 48.0, _head = 36.0, _pad = 8.0, _wide = 248.0;
  Rect _card = Rect.zero;

  int _rowAt(Offset global) {
    if (global.dx < _card.left - 24 || global.dx > _card.right + 24) return -1;
    final n = ((global.dy - _card.top - _head) / _row).floor();
    return n >= 0 && n < _items.length ? n : -1;
  }

  void _open() {
    if (!_held || !mounted || _away) return;
    _items = widget.quick(_over);
    if (_items.isEmpty) return;
    Haptic.beat();
    final box = context.findRenderObject()! as RenderBox, over = Overlay.of(context, rootOverlay: true);
    final top = box.localToGlobal(Offset.zero), h = _head + _row * _items.length + _pad;
    _card = Rect.fromLTWH((top.dx + _centre(_over) - _wide / 2).clamp(8, max(8, top.dx + _width - _wide - 8)), max(8, top.dy - h - 8), _wide, h);
    _hot.value = -1;
    final colors = context.c, motion = Motion.read(context).reduced, title = widget.places[_over].$1, x = ((top.dx + _centre(_over) - _card.left) / _wide * 2 - 1).clamp(-1.0, 1.0);
    _list = OverlayEntry(
      builder: (_) => A4Theme(
        colors: colors,
        child: Stack(children: [
          Positioned.fill(child: Semantics(label: t('common.close'), button: true, child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _shut, onPanStart: (_) => _shut()))),
          Positioned.fromRect(
            rect: _card,
            child: TweenAnimationBuilder(
              tween: Tween<double>(begin: motion ? 1 : 0, end: 1),
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutBack,
              builder: (_, k, child) => Opacity(opacity: k.clamp(0, 1), child: Transform.scale(scale: .82 + .18 * k, alignment: Alignment(x, 1), child: child)),
              child: _QuickList(title, _items, _hot, _run),
            ),
          ),
        ]),
      ),
    );
    over.insert(_list!);
    _back = LocalHistoryEntry(onRemove: () {
      _back = null;
      _shut();
    });
    ModalRoute.of(context)?.addLocalHistoryEntry(_back!);
  }

  void _run(int n) {
    final item = _items[n];
    _shut();
    Haptic.beat();
    item.onTap();
  }

  void _shut() {
    _list?.remove();
    _list?.dispose();
    _list = null;
    final b = _back;
    _back = null;
    b?.remove();
  }

  @override
  void dispose() {
    _still?.cancel();
    _list?.remove();
    _ticker.dispose();
    _hot.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final c = context.c, low = widget.height < 70;
        if (_width != box.maxWidth) {
          _width = box.maxWidth;
          _fresh = false;
        }
        if (!_fresh) {
          _fresh = true;
          _rest(widget.at);
        }
        return RawGestureDetector(
          gestures: _hold(after: const Duration(milliseconds: 200), start: _start, move: _move, end: _end, cancel: _cancel, slides: true),
          child: SizedBox(
            height: widget.height,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(child: Opacity(opacity: (1 - 2.5 * _show).clamp(0, 1), child: widget.child)),
              if (_show > 0) ...[
                Positioned.fill(
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: Opacity(
                        opacity: _show,
                        child: Stack(clipBehavior: Clip.none, children: [
                          Positioned(left: _l, width: max(0, _r - _l), top: low ? 3 : 8, bottom: low ? 3 : 8, child: DecoratedBox(decoration: BoxDecoration(color: c.accentBox, borderRadius: BorderRadius.circular(28)))),
                          for (final (i, (name, icon)) in widget.places.indexed)
                            Positioned(
                              left: _centre(i) - _step / 2,
                              width: _step,
                              top: 0,
                              bottom: 0,
                              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                                AnimatedScale(scale: i == _over ? 1.12 : 1, duration: const Duration(milliseconds: 160), curve: Curves.easeOutBack, child: A4Icon(icon, color: i == _over ? c.onAccentBox : c.text2)),
                                const SizedBox(height: 4),
                                FittedBox(fit: BoxFit.scaleDown, child: Text(name, maxLines: 1, style: T.labelM.copyWith(color: i == _over ? c.onAccentBox : c.text2))),
                              ]),
                            ),
                        ]),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: ((_l + _r) / 2 - 90).clamp(4, max(4, _width - 184)),
                  width: 180,
                  bottom: widget.height + 6 + 6 * _show,
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: Opacity(
                        opacity: _list == null ? _show : 0,
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                            decoration: BoxDecoration(color: c.text, borderRadius: BorderRadius.circular(22), boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 12, offset: Offset(0, 3))]),
                            child: Text(widget.places[_over].$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.titleS.copyWith(color: c.canvas)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ]),
          ),
        );
      });
}

class _QuickList extends StatelessWidget {
  const _QuickList(this.title, this.items, this.hot, this.onPick);
  final String title;
  final List<MenuItem> items;
  final ValueNotifier<int> hot;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: c.surface3,
      elevation: 10,
      shadowColor: Colors.black,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: ValueListenableBuilder(
            valueListenable: hot,
            builder: (context, at, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(height: _HoldBarState._head, child: Align(alignment: Alignment.bottomLeft, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: Text(title, style: T.labelM.copyWith(color: c.text2))))),
              for (final (n, x) in items.indexed)
                SizedBox(
                  height: _HoldBarState._row,
                  child: Tap(
                    onTap: () => onPick(n),
                    child: ColoredBox(
                      color: n == at ? c.accentBox : c.accentBox.withValues(alpha: 0),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Row(children: [
                          A4Icon(x.icon, size: 20, color: n == at ? c.onAccentBox : c.icon),
                          const SizedBox(width: 14),
                          Expanded(child: Text(x.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.bodyM.copyWith(color: n == at ? c.onAccentBox : c.text))),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Makes the small player answer to a long touch: moved to the side it goes through the chapter, held still it
/// offers what one rarely needs.
class HoldPlayer extends StatefulWidget {
  const HoldPlayer(this.sound, {super.key, required this.child});
  final Sound sound;
  final Widget child;
  @override
  State<HoldPlayer> createState() => _HoldPlayerState();
}

class _HoldPlayerState extends State<HoldPlayer> {
  double? _part;
  double _from = 0, _x = 0;
  int _notch = 0;
  bool _moved = false;

  void _start(Offset at, Offset _) {
    Haptic.beat();
    _x = at.dx;
    _moved = false;
    setState(() => _part = _from = widget.sound.part.clamp(0, 1));
    _notch = (_from * 24).floor();
  }

  void _move(Offset at, Offset _) {
    if (_part == null || !_moved && (at.dx - _x).abs() < 10) return;
    _moved = true;
    final part = (_from + (at.dx - _x) / max(1, context.size!.width) * 1.2).clamp(0.0, 1.0), notch = (part * 24).floor();
    if (notch != _notch) Haptic.tick();
    _notch = notch;
    setState(() => _part = part);
  }

  void _end() {
    final part = _part, s = widget.sound;
    if (part == null) return;
    setState(() => _part = null);
    if (_moved) {
      Haptic.beat();
      unawaited(s.seekInChapter((part * s.chapterLengthMs).round()));
      return;
    }
    unawaited(openMenu(context, [
      MenuItem(t('mini.sleep', {'n': 15}), A4Icons.moon, () => s.addTime(15)),
      MenuItem(t('player.speed'), A4Icons.gauge, () => openSheet<void>(app.rootContext, (_) => s is Narrator ? const NarrationSpeed() : const SoundSheet())),
      MenuItem(t('common.previousChapter'), A4Icons.skipBack, s.previousChapter),
      MenuItem(t('common.nextChapter'), A4Icons.skipForward, s.nextChapter),
      MenuItem(t('library.closePlayer'), A4Icons.x, s.close),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, part = _part, s = widget.sound;
    return RawGestureDetector(
      gestures: _hold(after: const Duration(milliseconds: 280), start: _start, move: _move, end: _end, cancel: () => _part == null ? null : setState(() => _part = null)),
      child: AnimatedScale(
        scale: part == null || Motion.of(context).reduced ? 1 : 1.03,
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutBack,
        child: Stack(children: [
          widget.child,
          if (part != null && _moved)
            Positioned.fill(
              child: IgnorePointer(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: ColoredBox(
                    color: c.surface3,
                    child: Stack(children: [
                      FractionallySizedBox(widthFactor: part, heightFactor: 1, alignment: Alignment.centerLeft, child: ColoredBox(color: c.listen.withValues(alpha: .3))),
                      Center(child: Text('${timer((part * s.chapterLengthMs).round())} / ${timer(s.chapterLengthMs)}', style: T.timer.copyWith(color: c.text))),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
