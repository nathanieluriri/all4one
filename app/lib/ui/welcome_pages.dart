import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../buddy/buddy.dart';
import '../data/lang.dart';
import '../data/settings.dart';
import '../motion/controls.dart';
import '../motion/gallery.dart' show switchFamily;
import '../motion/kit.dart' hide MenuItem;
import '../platform/files.dart';
import 'app.dart';
import 'buddies.dart';
import 'language_page.dart';
import 'nook.dart';
import 'shell.dart';
import 'splash.dart';
import 'widgets.dart';

/// Comes in from below when its page is opened. Under the opening film [Rise] does that.
class _In extends StatefulWidget {
  const _In(this.wait, {required this.child});
  final double wait;
  final Widget child;
  @override
  State<_In> createState() => _InState();
}

class _InState extends State<_In> with SingleTickerProviderStateMixin {
  late final _way = AnimationController(vsync: this, duration: Duration(milliseconds: 380 + (widget.wait * 1000).round()), value: arrival.playing ? 1 : 0);
  late final _k = CurvedAnimation(parent: _way, curve: Interval(widget.wait * 1000 / _way.duration!.inMilliseconds, 1, curve: Curves.easeOutBack));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final look = Motion.of(context);
    if (!look.on || look.reduced) {
      _way.value = 1;
    } else if (_way.value < 1) {
      _way.forward();
    }
  }

  @override
  void dispose() {
    _k.dispose();
    _way.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Rise(
        wait: widget.wait,
        child: AnimatedBuilder(
          animation: _way,
          builder: (context, child) => _way.value == 1 ? child! : Opacity(opacity: (_k.value * 2).clamp(0, 1), child: Transform.translate(offset: Offset(0, (1 - _k.value) * 36), child: child)),
          child: widget.child,
        ),
      );
}

/// How a page lies: [head] over [body], or beside it on a screen that is wider than high. It scrolls when it has to.
class _Leaf extends StatelessWidget {
  const _Leaf(this.side, {required this.head, required this.body, this.under});
  final double side;
  final Widget head;

  /// [under] stands below the body, or below the head when they are beside each other.
  final Widget? under;
  final Widget Function(BuildContext context, bool split) body;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, room) {
        final split = room.maxWidth >= 600 && room.maxWidth > room.maxHeight * 1.15;
        Widget scroll(List<Widget> parts, {double left = 0, double right = 0, double wide = 560}) => LayoutBuilder(builder: (context, room) {
              final more = max(0.0, (room.maxWidth - left - right - wide) / 2), roomy = room.maxHeight > 760;
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(left + more, 4, right + more, 4),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: max(0, room.maxHeight - 8)),
                  child: Column(mainAxisAlignment: roomy ? MainAxisAlignment.center : MainAxisAlignment.spaceEvenly, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final (i, part) in parts.indexed) ...[if (roomy && i > 0) const SizedBox(height: 32), part],
                  ]),
                ),
              );
            });
        if (!split) return scroll([head, body(context, false), ?under], left: side, right: side);
        return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            flex: 9,
            child: scroll([
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [head, if (under != null) ...[SizedBox(height: room.maxHeight < 420 ? 12 : 28), under!]]),
            ], left: side, right: 12, wide: 440),
          ),
          Expanded(flex: 11, child: scroll([body(context, true)], left: 12, right: side, wide: 620)),
        ]);
      });
}

class _Title extends StatelessWidget {
  const _Title(this.title, this.line);
  final String title, line;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(header: true, child: Text(title, style: T.headline.copyWith(fontSize: MediaQuery.sizeOf(context).width >= 1000 ? 34 : 26, height: 1.2, fontWeight: FontWeight.w700, color: c.text))),
      const SizedBox(height: 6),
      Text(line, style: T.bodyM.copyWith(color: c.text2)),
    ]);
  }
}

/// The reader's buddy, or the one who lives in the logo when there is none.
class _Host extends StatelessWidget {
  const _Host(this.size);
  final double size;
  @override
  Widget build(BuildContext context) {
    final s = app.settings, who = speciesOf(s.buddy);
    return SizedBox.square(
      dimension: size,
      child: s.buddyOn ? LiveBuddy(who, fill: .74, day: !context.c.dark, still: BuddyPicture(who, size: size)) : Center(child: Nook(word: false, scale: size / 92)),
    );
  }
}

// ------------------------------------------------------------------- 1: your language

class LanguageStep extends StatefulWidget {
  const LanguageStep(this.side, {super.key});
  final double side;
  @override
  State<LanguageStep> createState() => _LanguageStepState();
}

class _LanguageStepState extends State<LanguageStep> with FxControl {
  final _bubble = Spring(1, 420, 14), _here = GlobalKey();
  @override
  FxRole get role => FxRole.read;

  @override
  bool move(double dt) {
    _bubble.step(dt);
    return !_bubble.rests;
  }

  /// The page speaks it at once, and its sound word jumps out of the bubble.
  Future<void> _pick(String code) async {
    final s = app.settings..set('lang', code);
    _bubble.x = .86;
    wake();
    await Words.load(s.soundWords ?? code);
    if (!mounted || s.lang != code || strike() == 0) return;
    final o = spot, b = _here.currentContext?.findRenderObject();
    if (o == null || b is! RenderBox) return;
    final mid = b.localToGlobal(b.size.center(Offset.zero)) - o;
    Haptic.beat();
    shout(mid);
    front
      ..burst(mid, r: 84, life: .4)
      ..puff(mid - Offset(b.size.width * .42, 0), size: 14, v: const Offset(-50, -8))
      ..puff(mid + Offset(b.size.width * .42, 0), size: 14, v: const Offset(50, -8))
      ..sfx('don', mid, size: 230, life: 1, lang: s.soundWords ?? code);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: app.settings, builder: (context, _) {
        final c = context.c, s = app.settings, screen = MediaQuery.sizeOf(context), low = screen.height < 700, big = !low && screen.width >= 600, tall = low ? 96.0 : big ? 148.0 : 116.0;
        return _Leaf(
          widget.side,
          head: _In(
            0,
            child: Row(children: [
              _Host(tall),
              Expanded(
                child: ListenableBuilder(
                  listenable: frame,
                  builder: (context, child) => Transform.scale(scale: _bubble.x, alignment: Alignment.centerLeft, child: child),
                  child: CustomPaint(
                    key: _here,
                    painter: _Bubble(c.surface2, mangaInk(c, colors)),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: tall - 18),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(28, 12, 16, 12),
                        child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(t('welcome.language.hello'), style: T.headline.copyWith(fontSize: 26, height: 1.2, fontWeight: FontWeight.w700, color: c.text)),
                          const SizedBox(height: 2),
                          Semantics(header: true, child: Text(t('welcome.language.title'), style: T.bodyL.copyWith(height: 1.3, color: c.text2))),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          ),
          body: (context, split) => _In(
            .08,
            child: LayoutBuilder(builder: (context, room) {
              final n = room.maxWidth >= 400 ? 3 : 2, w = ((room.maxWidth - 8 * (n - 1)) / n).floorToDouble();
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final MapEntry(key: code, value: name) in Lang.names.entries) SizedBox(width: w, child: _tile(context, code, name, code == s.lang, low ? 46 : big ? 64 : 52)),
                ]),
              );
            }),
          ),
          under: _In(
            .16,
            child: Center(
              child: A4Button(s.soundWords == null ? t('welcome.language.wordsSame') : t('welcome.language.words', {'language': soundWordsNow()}), () => pickSoundWords(context), look: Look.text),
            ),
          ),
        );
      });

  Widget _tile(BuildContext context, String code, String name, bool on, double high) {
    final c = context.c;
    return Tap(
      radius: 16,
      label: name,
      selected: on,
      onTap: () => _pick(code),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: high * (1 + (grow(context) - 1) * .5),
        padding: const EdgeInsets.only(left: 14, right: 10),
        decoration: BoxDecoration(color: on ? c.accentBox : c.surface2, borderRadius: BorderRadius.circular(16), border: Border.all(color: on ? c.accent : c.surface2, width: 2)),
        child: Row(children: [
          Expanded(
            child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(name, locale: Locale(code), maxLines: 1, style: T.titleS.copyWith(fontSize: 15, color: on ? c.onAccentBox : c.text))),
          ),
          if (on) ...[const SizedBox(width: 6), A4Icon2(A4Icons.check, c.onAccentBox, size: 20)],
        ]),
      ),
    );
  }
}

/// What somebody on its left says.
class _Bubble extends CustomPainter {
  const _Bubble(this.fill, this.line);
  final Color fill, line;

  @override
  void paint(Canvas c, Size s) {
    final y = s.height * .56;
    final path = Path.combine(
      PathOperation.union,
      Path()..addRRect(RRect.fromLTRBR(12, 0, s.width, s.height, const Radius.circular(22))),
      Path()
        ..moveTo(16, y - 13)
        ..quadraticBezierTo(8, y, 0, y + 5)
        ..quadraticBezierTo(10, y + 11, 18, y + 9)
        ..close(),
    );
    c
      ..drawPath(path, flat(fill))
      ..drawPath(path, pen(line, 2));
  }

  @override
  bool shouldRepaint(_Bubble old) => old.fill != fill || old.line != line;
}

// ------------------------------------------------------------------- 2: your buddy

class BuddyStep extends StatefulWidget {
  const BuddyStep(this.side, {super.key});
  final double side;
  @override
  State<BuddyStep> createState() => _BuddyStepState();
}

class _BuddyStepState extends State<BuddyStep> {
  /// Who stands in the light. A Pro one can be watched, but not taken.
  late Species? _seen = app.settings.buddyOn ? speciesOf(app.settings.buddy) : null;

  void _pick(Species who) {
    setState(() => _seen = who);
    if (!buddyOpen(who.name)) return;
    app.settings
      ..set('buddy', who.name)
      ..set('buddyOn', true);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: app.settings, builder: (context, _) {
        final c = context.c, s = app.settings, who = _seen, pro = who != null && !buddyOpen(who.name);
        return _Leaf(
          widget.side,
          head: _In(0, child: _Title(t('welcome.buddy.title'), t('welcome.buddy.line'))),
          body: (context, split) => _In(
            .06,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(children: [
                _Company(who, mine: s.buddyOn ? speciesOf(s.buddy) : null, onPick: _pick),
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: Column(key: ValueKey(who), children: [
                      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Flexible(child: Text(who?.title ?? t('welcome.buddy.nobody'), textAlign: TextAlign.center, style: T.titleL.copyWith(color: c.text))),
                        if (pro) ...[const SizedBox(width: 8), Tap(radius: 10, label: t('welcome.buddy.aboutPro'), onTap: () => openPro(context), child: const ProBadge())],
                      ]),
                      const SizedBox(height: 2),
                      Text(who == null ? t('welcome.buddy.nobodyLine') : pro ? t('welcome.buddy.pro') : who.line, textAlign: TextAlign.center, style: T.bodyM.copyWith(color: c.text2)),
                    ]),
                  ),
                ),
              ]),
            ),
          ),
          under: _In(
            .14,
            child: Center(
              child: A4Button(
                t('welcome.buddy.none'),
                s.buddyOn
                    ? () {
                        s.set('buddyOn', false);
                        setState(() => _seen = null);
                      }
                    : null,
                look: Look.text,
              ),
            ),
          ),
        );
      });
}

/// The five on their shelf. They walk in, the one in the light hops, and all of them can be tapped.
class _Company extends StatefulWidget {
  const _Company(this.seen, {required this.mine, required this.onPick});
  final Species? seen, mine;
  final ValueChanged<Species> onPick;
  @override
  State<_Company> createState() => _CompanyState();
}

class _CompanyState extends State<_Company> with SingleTickerProviderStateMixin {
  static const _rows = [[Species.inko, Species.tako], [Species.silk, Species.lumen, Species.pip]], _row = [Species.inko, Species.silk, Species.lumen, Species.pip, Species.tako];
  final _them = {for (final s in Species.values) s: Walker(s)};
  final _lamp = Spring(0, 90, 16), _lampX = Spring(0, 120, 19), _lampY = Spring(0, 120, 19), _frame = FxFrame();
  late final _beat = Beat(this, _tick);
  var _spots = <Species, Offset>{};
  Size _size = Size.zero;
  double _t = 0;
  bool _still = false;

  @override
  void initState() {
    super.initState();
    buddyShelf.addListener(_frame.next);
    _beat.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final look = Motion.of(context);
    _still = !look.on || look.reduced;
  }

  @override
  void didUpdateWidget(_Company old) {
    super.didUpdateWidget(old);
    if (old.seen == widget.seen) return;
    _aim();
    _hop();
    _beat.wake();
  }

  @override
  void dispose() {
    buddyShelf.removeListener(_frame.next);
    _beat.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _hop() => _still ? null : _them[widget.seen]?.cheer(high: .34);

  void _aim() {
    _lamp.to = widget.seen == null ? 0 : 1;
    if (_spots[widget.seen] case final at?) {
      _lampX.to = at.dx;
      _lampY.to = at.dy;
    }
  }

  /// Everybody has a place. The first time they come from both sides, one after the other.
  void _place(Map<Species, Offset> spots, double size, Size room) {
    if (room == _size && mapEquals(spots, _spots)) return;
    final first = _size == Size.zero;
    _spots = spots;
    _size = room;
    for (final (i, MapEntry(key: who, value: at)) in spots.entries.indexed) {
      final w = _them[who]!..size = size;
      if (!first || _still) {
        w.place(at);
      } else {
        w.place(Offset(i < 2 ? room.width + size * (1 + i) : -size * (i - 1), at.dy));
      }
    }
    _aim();
    if (first || _still) {
      _lampX.x = _lampX.to;
      _lampY.x = _lampY.to;
    }
    _beat.wake();
  }

  bool _tick(double dt) {
    _t += dt;
    var calm = true;
    for (final (i, MapEntry(key: who, value: at)) in _spots.entries.indexed) {
      final w = _them[who]!;
      if (_t < .15 + i * .16) {
        calm = false;
        continue;
      }
      final came = (w.at.dx - at.dx).abs() < 2;
      w.step(dt, at, pull: 4.2);
      if (!came && (w.at.dx - at.dx).abs() < 2 && who == widget.seen) _hop();
      calm &= w.resting;
    }
    for (final s in [_lamp, _lampX, _lampY]) {
      s.step(dt);
      if (_still) s.x = s.to;
      calm &= s.rests;
    }
    _frame.next();
    return calm;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, room) {
        final c = context.c, w = room.maxWidth, screen = MediaQuery.sizeOf(context), one = screen.height < 480, rows = one ? const [_row] : _rows, label = 14 + 16 * grow(context);
        final cell = min(w / (one ? 5 : 3), screen.height < 700 ? 96.0 : screen.width >= 600 ? 150.0 : 128.0), size = cell / 1.42, high = size * 1.42, all = Size(w, (high + label + 10) * rows.length);
        final cells = <(Species, Rect)>[
          for (final (r, row) in rows.indexed)
            for (final (i, who) in row.indexed) (who, Rect.fromLTWH((w - cell * row.length) / 2 + cell * i, r * (high + label + 10), cell, high + label)),
        ];
        _place({for (final (who, at) in cells) who: Offset(at.center.dx, at.top + high - 5)}, size, all);
        return SizedBox.fromSize(
          size: all,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: FxPainter((canvas, s) => _paint(canvas, c, rows.length, high, label, cell), _frame)))),
            for (final (who, at) in cells)
              Positioned.fromRect(
                rect: at,
                child: Tap(
                  radius: 16,
                  label: '${who.title}, ${who.line}${buddyOpen(who.name) ? '' : ', PRO'}',
                  selected: widget.mine == who,
                  onTap: () {
                    widget.onPick(who);
                    if (widget.seen == who) {
                      _hop();
                      _beat.wake();
                    }
                  },
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: SizedBox(
                      height: label,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        if (widget.mine == who) ...[A4Icon2(A4Icons.check, c.listenText, size: 14), const SizedBox(width: 3)],
                        Flexible(child: Text(who.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.labelM.copyWith(color: widget.mine == who ? c.listenText : c.text2))),
                        if (!buddyOpen(who.name)) ...[const SizedBox(width: 3), A4Icon2(A4Icons.crown, c.text2, size: 12)],
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        );
      });

  static const _spines = [(0, .60, 13.0, Dye.vermilion), (0, .74, 10.0, Dye.navy), (0, .52, 15.0, Dye.mustard), (1, .66, 12.0, Dye.forest), (1, .50, 14.0, Dye.plum), (1, .70, 9.0, Dye.teal)];

  void _paint(Canvas c, A4Colors a, int rows, double high, double label, double cell) {
    final w = _size.width;
    if (_lamp.x > .01) {
      final at = Offset(_lampX.x, _lampY.x - high * .36), r = high * .95 * _lamp.x;
      c.drawCircle(at, r, Paint()..shader = RadialGradient(colors: [a.listen.withValues(alpha: a.dark ? .34 : .5), a.listen.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: at, radius: r)));
    }
    for (var r = 0; r < rows; r++) {
      final y = r * (high + label + 10) + high;
      // The row of two leaves room for some books.
      if (rows == 2 && r == 0) {
        final k = cell / 116;
        var left = 10.0, right = w - 10;
        for (final (side, tall, wide, color) in _spines) {
          final x = side == 0 ? left : right - wide * k, book = Rect.fromLTWH(x, y - high * tall, wide * k, high * tall);
          side == 0 ? left += wide * k + 1.5 : right -= wide * k + 1.5;
          c
            ..drawRRect(RRect.fromRectAndCorners(book, topLeft: const Radius.circular(3), topRight: const Radius.circular(3)), flat(color))
            ..drawRect(Rect.fromLTWH(x, book.top + 7, wide * k, 2), flat(Dye.paper.withValues(alpha: .7)));
        }
      }
      c
        ..drawRRect(RRect.fromLTRBR(0, y, w, y + label, const Radius.circular(8)), flat(a.surface2))
        ..drawRRect(RRect.fromLTRBR(0, y, w, y + 3, const Radius.circular(1.5)), flat(a.lineStrong));
    }
    for (final who in _spots.keys) {
      _them[who]!.paint(c, day: !a.dark);
    }
  }
}

// ------------------------------------------------------------------- 3: how lively

class LivelyStep extends StatefulWidget {
  const LivelyStep(this.side, {super.key});
  final double side;
  @override
  State<LivelyStep> createState() => _LivelyStepState();
}

/// What was played with, kept when the page is laid out in another way.
class _Toys {
  /// The row of cards has no end, so that there is one on either side of the first one too.
  int card = 500;
  bool lamp = false, panel = false;
  double dial = 40;
}

class _LivelyStepState extends State<LivelyStep> {
  final _toys = _Toys();

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: app.settings, builder: (context, _) {
        final c = context.c, s = app.settings, size = MediaQuery.sizeOf(context);
        final choices = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Seg({for (final v in Strength.values) v: t('welcome.lively.${v.name}')}, s.motionStrength, (v) => s.set('motionStrength', v == Strength.normal ? null : v.name)),
          const SizedBox(height: 14),
          const _Themes(),
        ]);
        final head = Row(children: [
          Expanded(child: _Title(t('welcome.lively.title'), t('welcome.lively.line'))),
          if (size.height >= 480) ...[const SizedBox(width: 8), _Host(size.height < 700 ? 64 : size.width >= 600 ? 104 : 84)],
        ]);
        final board = size.width >= 1000 && size.height >= 700;
        if (board) {
          return _Leaf(
            widget.side,
            head: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [head, const SizedBox(height: 24), choices]),
            body: (context, split) => _In(.08, child: _Families(c, _toys, board: true)),
          );
        }
        return _Leaf(widget.side, head: _In(0, child: head), body: (context, split) => _In(.08, child: _Families(c, _toys, bleed: split ? 12 : null)), under: _In(.16, child: Padding(padding: const EdgeInsets.only(bottom: 4), child: choices)));
      });
}

/// Dark, light, black, or what the device wears. The logo shows how it will look.
class _Themes extends StatelessWidget {
  const _Themes();

  @override
  Widget build(BuildContext context) {
    final c = context.c, s = app.settings;
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final v in ThemePick.values)
        Expanded(
          child: Tap(
            radius: 14,
            label: t('welcome.theme.${v.name}'),
            selected: s.theme == v,
            onTap: () => s.set('theme', v.name),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(children: [
                CustomPaint(size: const Size.square(44), painter: _Look(v, s.theme == v ? c.accent : c.lineStrong, s.theme == v ? 3 : 1.5)),
                const SizedBox(height: 4),
                Text(t('welcome.theme.${v.name}'), maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: T.labelM.copyWith(color: s.theme == v ? c.text : c.text2)),
              ]),
            ),
          ),
        ),
    ]);
  }
}

class _Look extends CustomPainter {
  const _Look(this.pick, this.ring, this.wide);
  final ThemePick pick;
  final Color ring;
  final double wide;

  @override
  void paint(Canvas c, Size s) {
    final mid = s.center(Offset.zero), r = s.width / 2 - 2;
    void half(A4Colors a, [Path? clip]) {
      c.save();
      if (clip != null) c.clipPath(clip);
      c
        ..drawCircle(mid, r, flat(a.canvas))
        ..translate(mid.dx, mid.dy)
        ..scale(.37)
        ..translate(-Mark.mid.dx, -Mark.mid.dy);
      Mark.paint(c, a);
      c.restore();
    }

    switch (pick) {
      case ThemePick.light:
        half(A4Colors.day);
      case ThemePick.black:
        half(A4Colors.black);
      case ThemePick.dark:
        half(A4Colors.night);
      case ThemePick.system:
        half(A4Colors.night);
        half(A4Colors.day, poly([Offset(s.width, 0), Offset(s.width, s.height), Offset(0, s.height)]));
    }
    c.drawCircle(mid, r, pen(ring, wide));
  }

  @override
  bool shouldRepaint(_Look old) => old.ring != ring || old.wide != wide;
}

/// A card for each of the five families, with a real control of it to play with and the switch of the family.
class _Families extends StatefulWidget {
  const _Families(this.colors, this.toys, {this.board = false, this.bleed});
  final A4Colors colors;
  final _Toys toys;

  /// All of them side by side, where there is room.
  final bool board;

  /// How far the row of cards reaches out of its column on both sides, or null when that is to the edges of the screen.
  final double? bleed;
  @override
  State<_Families> createState() => _FamiliesState();
}

class _FamiliesState extends State<_Families> {
  late final _t = widget.toys;
  int get _now => _t.card % 5;
  PageController? _way;

  @override
  void dispose() {
    _way?.dispose();
    super.dispose();
  }

  /// Where to go when the window changes its shape, on the same card.
  PageController _cards(double part) {
    if (_way case final way? when (way.viewportFraction - part).abs() < .01) return way;
    final old = _way;
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
    return _way = PageController(viewportFraction: part, initialPage: _t.card);
  }

  Object _data(Style f) => switch (f) {
        Style.manga => ButtonData(t('welcome.lively.tap'), () {}),
        Style.cartoon => ToggleData(_t.lamp, onChanged: (v) => setState(() => _t.lamp = v), label: t('welcome.lively.lamp')),
        Style.pixel => HoldData(t('welcome.lively.raven'), () {}, seconds: 0, done: t('welcome.lively.ravenDone'), role: FxRole.read),
        Style.cockpit => ToggleData(_t.panel, onChanged: (v) => setState(() => _t.panel = v), label: t('welcome.lively.panel')),
        _ => AmountData(_t.dial, min: 0, max: 100, steps: 20, label: t('welcome.lively.dial'), say: (v) => '${v.round()} %', onChanged: (v) => setState(() => _t.dial = v)),
      };

  static const _toys = {Style.manga: 'manga.button', Style.cartoon: 'cartoon.toggle', Style.pixel: 'pixel.raven', Style.cockpit: 'cockpit.mode', Style.soap: 'soap.dial'};

  Widget _toyCard(BuildContext context, Style f, double high) {
    final c = context.c, on = !app.settings.motionOff.contains(f);
    return Container(
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(24), border: Border.all(color: c.line)),
      padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
      child: Column(children: [
        SizedBox(
          height: high,
          child: IgnorePointer(
            ignoring: !on,
            child: ExcludeFocus(
              excluding: !on,
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 180),
                opacity: on ? 1 : .3,
                child: CustomPaint(
                  painter: f == Style.manga ? _Rush(c.surface2) : null,
                  child: Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: switch (f) { Style.cartoon => min(260, high / .72), Style.cockpit => 330, _ => 300 }), child: controls[_toys[f]]!.wear(_data(f)))),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(f.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.titleM.copyWith(color: c.text)),
              if (!widget.board) Text(f.line, style: T.bodyS.copyWith(color: c.text2)),
            ]),
          ),
          const SizedBox(width: 10),
          A4Switch(on, label: f.title, onChanged: (_) => switchFamily(f)),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.board) {
      return LayoutBuilder(builder: (context, room) {
        final more = ((MediaQuery.sizeOf(context).height - 740) / 3).clamp(0.0, 50.0), half = (room.maxWidth - 12) / 2;
        return Wrap(spacing: 12, runSpacing: 12, children: [
          for (final (f, high) in [(Style.manga, 118.0), (Style.cartoon, 118.0), (Style.cockpit, 156.0), (Style.soap, 156.0)]) SizedBox(width: half, child: _toyCard(context, f, high + more)),
          SizedBox(width: room.maxWidth, child: _toyCard(context, Style.pixel, 60)),
        ]);
      });
    }
    return LayoutBuilder(builder: (context, room) {
      // As high as the longest of the five lines needs, in any language.
      final scale = MediaQuery.textScalerOf(context), lines = Style.families.map((f) => (TextPainter(textDirection: TextDirection.ltr, textScaler: scale, text: TextSpan(text: f.line, style: T.bodyS))..layout(maxWidth: max(80, room.maxWidth * .94 - 110))).height).reduce(max);
      final words = 34 + max(48, scale.scale(22) + lines + 4), screen = MediaQuery.sizeOf(context).height, bleed = widget.bleed ?? (MediaQuery.sizeOf(context).width - room.maxWidth) / 2, whole = room.maxWidth + bleed * 2, high = screen < 480 ? max(96.0, screen - 116 - words - 52) : screen < 700 ? 96.0 : 168.0;
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(children: [
          SizedBox(
            height: high + words,
            child: OverflowBox(
              maxWidth: whole,
              child: PageView.builder(
                key: ValueKey(_cards((room.maxWidth * .94 / whole).clamp(.3, .9))),
                controller: _way,
                onPageChanged: (i) => setState(() => _t.card = i),
                itemBuilder: (context, i) => Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: _toyCard(context, Style.families[i % 5], high)),
              ),
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (final (i, f) in Style.families.indexed)
              Tap(
                circle: true,
                label: f.title,
                selected: i == _now,
                onTap: () => _way!.animateToPage(_t.card - _now + i, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic),
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(child: AnimatedContainer(duration: const Duration(milliseconds: 180), width: i == _now ? 18 : 8, height: 8, decoration: BoxDecoration(color: i == _now ? widget.colors.accent : widget.colors.track, borderRadius: BorderRadius.circular(4)))),
                ),
              ),
          ]),
        ]),
      );
    });
  }
}

/// The lines that run to the middle of a panel.
class _Rush extends CustomPainter {
  const _Rush(this.color);
  final Color color;

  @override
  void paint(Canvas c, Size s) {
    final mid = s.center(Offset.zero), far = s.width * .62, luck = Random(4);
    c.clipRRect(RRect.fromRectAndRadius(Offset.zero & s, const Radius.circular(14)));
    for (var i = 0; i < 46; i++) {
      final way = i / 46 * tau + luck.nextDouble() * .08, from = 78 + luck.nextDouble() * 34, wide = .012 + luck.nextDouble() * .034;
      Offset at(double a, double r) => mid + Offset(cos(a) * r, sin(a) * r * .8);
      c.drawPath(poly([at(way, from), at(way - wide, far), at(way + wide, far)]), flat(color));
    }
  }

  @override
  bool shouldRepaint(_Rush old) => old.color != color;
}

// ------------------------------------------------------------------- 4: your books

/// The book that comes with the app, as a file to import.
Future<String> aliceFile() async {
  final d = await rootBundle.load('assets/books/alice.epub'), f = File(p.join(Directory.systemTemp.createTempSync('a4alice').path, 'alice.epub'));
  await f.writeAsBytes(d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
  return f.path;
}

Future<Uint8List?> _aliceCover() async {
  final d = await rootBundle.load('assets/books/alice.epub');
  return ZipDecoder().decodeBytes(d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes)).findFile('book/cover.png')?.readBytes();
}

class BooksStep extends StatefulWidget {
  const BooksStep(this.side, {super.key, required this.onSeal, required this.onEnd});
  final double side;

  /// The welcome is done, and closed by whoever comes next, or by [onEnd].
  final VoidCallback onSeal;
  final VoidCallback onEnd;
  @override
  State<BooksStep> createState() => _BooksStepState();
}

class _BooksStepState extends State<BooksStep> with SingleTickerProviderStateMixin {
  late final _cover = _aliceCover();

  /// The cover hops while its book is fetched.
  late final _hop = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  bool _busy = false, _opens = false;

  @override
  void dispose() {
    _hop.dispose();
    super.dispose();
  }

  /// Leaves the welcome only when there is something to add.
  Future<void> _bring(Future<List<String>> Function() pick) async {
    if (_busy) return;
    _busy = true;
    final paths = await pick();
    _busy = false;
    if (paths.isEmpty || !mounted) return;
    widget.onEnd();
    await importPaths(paths, move: Files.copies);
  }

  /// Goes from here straight into the book, without the empty library in between.
  Future<void> _alice() async {
    if (_busy) return;
    _busy = true;
    setState(() => _opens = true);
    final look = Motion.read(context);
    if (look.on && !look.reduced) unawaited(_hop.repeat());
    try {
      widget.onSeal();
      await importPaths([await aliceFile()], move: true, open: true);
    } finally {
      if (mounted) _hop.reset();
      widget.onEnd();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, screen = MediaQuery.sizeOf(context).height, wide = MediaQuery.sizeOf(context).width >= 600, high = screen < 480 ? 150.0 : screen < 700 ? 168.0 : wide ? 300.0 : 230.0;
    return _Leaf(
      widget.side,
      head: _In(0, child: _Title(t('welcome.books.title'), t('welcome.books.line'))),
      body: (context, split) => _In(
        .08,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(children: [
            SizedBox(
              height: high,
              child: Stack(alignment: Alignment.bottomCenter, children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: RadialGradient(center: const Alignment(0, .1), radius: 1.1, colors: [Color.lerp(c.surface2, c.listen, c.dark ? .16 : .3)!, c.surface2]),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 14,
                  child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    AnimatedBuilder(animation: _hop, builder: (context, child) => Transform.translate(offset: Offset(0, -12 * sin(_hop.value * pi)), child: child), child: Tap(
                      radius: 8,
                      label: t('welcome.books.alice'),
                      onTap: _alice,
                      child: Container(
                        width: (high - 34) / 1.5,
                        height: high - 34,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(color: Dye.plum, borderRadius: BorderRadius.circular(8), boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 6))]),
                        child: FutureBuilder(future: _cover, builder: (context, f) => f.data == null ? const SizedBox() : Image.memory(f.data!, fit: BoxFit.cover, filterQuality: FilterQuality.medium, gaplessPlayback: true, excludeFromSemantics: true)),
                      ),
                    )),
                    const SizedBox(width: 10),
                    _Host(high * .56),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            A4Button(_opens ? t('welcome.books.opening') : t('welcome.books.alice'), _alice, icon: A4Icons.sparkles, look: Look.tonal, expand: true),
            const SizedBox(height: 4),
            Text(t('welcome.books.aliceLine'), textAlign: TextAlign.center, style: T.bodyS.copyWith(color: c.text3)),
          ]),
        ),
      ),
      under: _In(
        .16,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          A4Button(t('welcome.books.files'), () => unawaited(_bring(Files.pickBooks)), icon: A4Icons.plus, expand: true),
          const SizedBox(height: 10),
          A4Button(t('welcome.books.folder'), () => unawaited(_bring(() async => [?await Files.pickFolder(button: t('welcome.books.thisFolder'))])), icon: A4Icons.folderPlus, look: Look.outline, expand: true),
          const SizedBox(height: 6),
        ]),
      ),
    );
  }
}
