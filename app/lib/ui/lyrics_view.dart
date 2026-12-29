import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';

import '../audio/phrases.dart';
import '../audio/read_along.dart';
import '../buddy/buddy.dart';
import '../data/lang.dart';
import '../motion/haptics.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'buddies.dart';
import 'fall.dart';
import 'guide.dart';
import 'listening_settings.dart' show openBuddies;
import 'widgets.dart';

/// The words of a chapter, a line at a time. Only the line being said is lit,
/// word by word as the voice gets to it, with the buddy walking along on top.
class LyricsView extends StatefulWidget {
  const LyricsView({super.key, required this.lyrics, required this.ms, required this.onSeek, required this.running, required this.back});
  final Lyrics lyrics;
  final int Function() ms;
  final ValueChanged<int> onSeek;
  final bool Function() running;

  /// The colour behind the words, from the top of the screen, 0, to its end, 1.
  final Color Function(double at) back;

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _Line {
  _Line(this.phrase, this.dim, this.lit, this.past, this.words);
  final Phrase phrase;
  final TextPainter dim, lit;

  /// For lines that are over, a little darker than those to come.
  final TextPainter Function() past;
  late final TextPainter gone = past();

  final List<Rect> words;

  /// From 0, waiting or over, to 1, being said.
  double light = 0;
  double get height => dim.height;
}

class _LyricsViewState extends State<LyricsView> with SingleTickerProviderStateMixin {
  late final _beat = Beat(this, _tick);
  final _words = ValueNotifier(0), _steps = ValueNotifier(0);
  late final _over = Listenable.merge([_steps, _words]);
  final _lines = <int, _Line>{};
  double _width = 0, _height = 0, _size = 27;
  A4Colors? _colors;

  /// The line that everything else is measured from, and how far its top is
  /// below the resting height.
  int _anchor = 0;
  double _off = 0, _speed = 0;
  int _now = 0, _ms = 0;
  bool _free = false, _jump = true;
  double _fling = 0;
  Walker? _walker;
  Timer? _return;

  /// Every line takes one row, so that no row lights up before it is said.
  List<Phrase> _all = const [];
  double get _rest => _height * .30;
  double get _space => _size * .74;
  double get _room => _buddy ? _size * 1.72 * Guide.sizeOf(app.settings.buddySize) : _size * .2;

  bool get _buddy => app.settings.buddyOn && buddyOpen(app.settings.buddy);

  @override
  void initState() {
    super.initState();
    app.settings.addListener(_restyle);
    _beat.start();
  }

  void _restyle() {
    _words.value++;
    _beat.wake();
  }

  @override
  void didUpdateWidget(LyricsView old) {
    super.didUpdateWidget(old);
    if (old.lyrics != widget.lyrics) {
      _return?.cancel();
      _cut();
      _free = false;
      _off = _speed = _fling = 0;
      _said = -1;
      _beat.wake();
    }
  }

  @override
  void dispose() {
    app.settings.removeListener(_restyle);
    _return?.cancel();
    _beat.dispose();
    _words.dispose();
    _steps.dispose();
    super.dispose();
  }

  TextStyle get _style => T.lyrics.copyWith(fontSize: _size, height: 1.24, fontWeight: FontWeight.w700, letterSpacing: -.2);

  /// Cuts the words into lines that fit the screen.
  void _cut() {
    final each = <int, double>{}, ruler = TextPainter(textDirection: TextDirection.ltr);
    _all = phrasesOf(widget.lyrics, most: _width, wide: (t) {
      var w = 0.0;
      for (final r in t.runes) {
        w += each[r] ??= (ruler
              ..text = TextSpan(text: String.fromCharCode(r), style: _style)
              ..layout())
            .width;
      }
      return w;
    });
    ruler.dispose();
    _lines.clear();
    _jump = true;
    _anchor = _now = _all.isEmpty ? 0 : _lineAt(widget.ms());
  }

  /// The line being said. It stays until the next one starts.
  int _lineAt(int ms) {
    var lo = 0, hi = _all.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) ~/ 2;
      _all[mid].start <= ms ? lo = mid : hi = mid - 1;
    }
    return lo;
  }

  void _fit(double w, double h, A4Colors c, double size) {
    if (w == _width && h == _height && c == _colors && size == _size) return;
    final anew = w != _width || size != _size;
    _width = w;
    _height = h;
    _colors = c;
    _size = size;
    _lines.clear();
    if (anew) _cut();
    _jump = true;
  }

  _Line _line(int i) => _lines[i] ??= () {
        final p = _all[i];
        TextPainter make(Color color) => TextPainter(text: TextSpan(text: p.text, style: _style.copyWith(color: color)), textDirection: TextDirection.ltr)..layout(maxWidth: _width + 1);
        final dim = make(_colors!.text.withValues(alpha: _colors!.dark ? .44 : .54)), lit = make(_colors!.text);
        TextPainter past() => make(_colors!.text.withValues(alpha: _colors!.dark ? .30 : .38));
        return _Line(p, dim, lit, past, [
          for (final (a, b) in p.spots) dim.getBoxesForSelection(TextSelection(baseOffset: a, extentOffset: b)).map((x) => x.toRect()).fold<Rect?>(null, (a, b) => a?.expandToInclude(b) ?? b) ?? Rect.zero,
        ]);
      }();

  /// How far the top of line [i] is from the next one's.
  double _pitch(int i) => _line(i).height + _space + (i + 1 < _all.length ? _room * _ease(_line(i + 1).light) : 0);
  double _ease(double t) => Curves.easeInOutCubic.transform(t);

  void _settle() {
    while (_off < -_pitch(_anchor) && _anchor < _all.length - 1) {
      _off += _pitch(_anchor);
      _anchor++;
    }
    while (_off > 0 && _anchor > 0) {
      _anchor--;
      _off -= _pitch(_anchor);
    }
  }

  /// Moves the text by hand, no further than its two ends.
  void _push(double by) {
    _off += by;
    _settle();
    if (_anchor == 0 && _off > _rest * .8) _off = _rest * .8;
    if (_anchor == _all.length - 1) _off = max(_off, -_line(_anchor).height);
    _words.value++;
  }

  /// The word being said, and how much of it.
  int _said = -1;
  double _part = 0;

  /// Whether it is time to go to word [i]. The buddy needs a moment to get there,
  /// so it leaves as soon as the word before is over.
  bool _soon(int i, int ms) {
    final w = widget.lyrics.words;
    return w[i].start <= ms + 140 || i > 0 && w[i].start <= ms + 420 && w[i - 1].end <= ms + 40;
  }

  int _due(int ms) {
    final i = _lineAt(ms + 140);
    return i + 1 < _all.length && _soon(_all[i + 1].first, ms) ? i + 1 : i;
  }

  bool _tick(double dt) {
    if (_all.isEmpty || _height == 0 || !mounted) return true;
    final running = widget.running();
    final still = MediaQuery.disableAnimationsOf(context), jumped = _jump;
    var ms = widget.ms();
    // The player's reports can be a blink behind. Words never go dark again.
    if (running && !jumped && ms < _ms && _ms - ms < 400) ms = _ms;
    // The line lights up a moment before its first word, as the eye needs time.
    final now = _due(ms);
    final said = widget.lyrics.wordAt(ms + 60), w = widget.lyrics.words[said];
    final part = ((ms + 60 - w.start) / (w.end - w.start).clamp(140, 900)).clamp(0.0, 1.0);
    var moved = said != _said || part == 1 && _part != 1 || part < _part || jumped;
    if (part != _part) _steps.value++;
    _said = said;
    _part = part;
    _ms = ms;
    if (now != _now || jumped) {
      if (!_free) {
        if (jumped || (now - _anchor).abs() > 9) {
          _off = jumped || still ? 0 : (now > _anchor ? 1 : -1) * _size * 2.5;
          _speed = 0;
        } else {
          for (var i = _anchor; i < now; i++) {
            _off += _pitch(i);
          }
          for (var i = _anchor - 1; i >= now; i--) {
            _off -= _pitch(i);
          }
        }
        _anchor = now;
      }
      _now = now;
      if (jumped) {
        for (final e in _lines.entries) {
          e.value.light = 0;
        }
        _line(now).light = 1;
      }
      _lines.removeWhere((i, _) => (i - now).abs() > 40 && (i - _anchor).abs() > 40);
    }
    for (final MapEntry(key: i, value: l) in _lines.entries) {
      final to = i == _now ? 1.0 : 0.0;
      if (l.light == to) continue;
      final before = l.light;
      l.light = still ? to : to > before ? min(to, before + dt / .34) : max(to, before - dt / .42);
      moved = true;
    }
    final line = _line(_now);
    var step = 0;
    while (step + 1 < line.words.length) {
      if (widget.lyrics.words[line.phrase.first + step + 1].start > ms + 170) break;
      step++;
    }
    if (_free) {
      if (_fling.abs() > 8) {
        _push(_fling * dt);
        _fling *= exp(-dt * 3.2);
      }
    } else if (_off != 0 || _speed != 0) {
      if (still) {
        _off = _speed = 0;
      } else {
        const w = 10.5;
        final k = (_speed + w * _off) * dt, e = exp(-w * dt);
        _off = (_off + k) * e;
        _speed = (_speed - w * k) * e;
        if (_off.abs() < .15 && _speed.abs() < 2) _off = _speed = 0;
      }
      moved = true;
    }
    if (moved) _words.value++;
    _walk(dt, line, step, ms + 170, running, jumped);
    _jump = false;
    return !running && !moved && _fling.abs() < 8 && (_walker?.resting ?? true);
  }

  void _walk(double dt, _Line l, int i, int ahead, bool running, bool jumped) {
    final s = app.settings;
    if (!_buddy || _free) {
      if (_walker?.shown ?? false) {
        _walker!.hide();
        _steps.value++;
      }
      return;
    }
    final kind = speciesOf(s.buddy);
    if (_walker?.species != kind) _walker = Walker(kind, listens: true);
    final walk = _walker!
      ..size = _size * 2.1 * Guide.sizeOf(s.buddySize)
      ..sleepy = app.player.drowse.depth > .45;
    final w = widget.lyrics.words[l.phrase.first + i];
    final along = ((ahead - w.start) / max(1, w.end - w.start)).clamp(0.0, 1.0), at = l.words[i];
    final still = s.buddyReduceMotion && MediaQuery.disableAnimationsOf(context);
    final edge = walk.size * .55;
    final x = still ? edge : (at.left + at.width * along).clamp(edge, max(edge, _width - edge * .4)).toDouble();
    // Counted in lines, so it rides along when the text moves.
    final target = Offset(x, _now * 1000.0);
    if (jumped || still) {
      walk.place(target);
    } else {
      walk.step(dt, target, awake: running);
    }
    _steps.value++;
  }

  void _loose() {
    _beat.wake();
    _free = true;
    _speed = 0;
    _return?.cancel();
    _return = Timer(const Duration(seconds: 5), () {
      if (mounted) _back();
    });
    setState(() {});
  }

  void _back() {
    _beat.wake();
    _fling = 0;
    setState(() => _free = false);
    if ((_now - _anchor).abs() > 9) {
      _jump = true;
      return;
    }
    for (var i = _anchor; i < _now; i++) {
      _off += _pitch(i);
    }
    for (var i = _anchor - 1; i >= _now; i--) {
      _off -= _pitch(i);
    }
    _anchor = _now;
  }

  double get _start => _rest + _off;

  /// Where the feet are on a line, as counted by [_walk].
  double _ground(double at) {
    final i = (at ~/ 1000).clamp(0, _all.length - 1);
    var y = _start;
    if ((i - _anchor).abs() <= 12) {
      for (var k = _anchor; k < i; k++) {
        y += _pitch(k);
      }
      for (var k = _anchor - 1; k >= i; k--) {
        y -= _pitch(k);
      }
    }
    // No part of the feet reaches down into the letters.
    return y + _size * .1 - (_walker?.sole ?? 0);
  }

  Color _backAt(double y) {
    final box = context.findRenderObject() as RenderBox?;
    return widget.back(((box?.localToGlobal(Offset(0, y)).dy ?? y) / MediaQuery.sizeOf(context).height).clamp(0, 1));
  }

  /// The feet stand on top of the letters of the row being said.
  double get _feet {
    final w = _walker!;
    return w.hopping ? _ground(w.hopFrom) + (_ground(w.hopTo) - _ground(w.hopFrom)) * w.hopPart : _ground(w.at.dy);
  }

  void _tap(double y) {
    var top = _start, i = _anchor;
    while (y < top - _space / 2 && i > 0) {
      top -= _pitch(--i);
    }
    while (i < _all.length - 1 && y > top + _pitch(i) - _space / 2) {
      top += _pitch(i++);
    }
    Haptic.tick();
    widget.onSeek(_all[i].start);
    _beat.wake();
    _return?.cancel();
    _free = false;
    // It glides up from where it was tapped.
    _anchor = i;
    _off = top - _rest;
    _speed = 0;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth > 560;
      final size = MediaQuery.textScalerOf(context).scale(wide ? 32 : 27), side = wide ? 40.0 : 24.0;
      final w = min(box.maxWidth - side * 2, 720.0), left = (box.maxWidth - w) / 2;
      _fit(w, box.maxHeight, c, size);
      if (_all.isEmpty) return const SizedBox();
      return Stack(children: [
        Listener(
          onPointerSignal: (e) {
            if (e is! PointerScrollEvent) return;
            _fling = 0;
            _loose();
            _push(-e.scrollDelta.dy);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              final b = _walker;
              if (b != null && b.shown && b.bounds.shift(Offset(left, _feet - b.at.dy)).contains(d.localPosition)) {
                b.cheer();
                _beat.wake();
                unawaited(openBuddies(context));
                return;
              }
              _tap(d.localPosition.dy);
            },
            onVerticalDragStart: (_) {
              _fling = 0;
              _loose();
            },
            onVerticalDragUpdate: (d) {
              _return?.cancel();
              _push(d.delta.dy);
            },
            onVerticalDragEnd: (d) {
              _fling = d.velocity.pixelsPerSecond.dy;
              _loose();
            },
            child: Semantics(
              label: widget.lyrics.whole,
              readOnly: true,
              child: Stack(fit: StackFit.expand, children: [
                RepaintBoundary(child: CustomPaint(painter: _WordsPainter(this, left, c, widget.back(0), widget.back(1)))),
                RepaintBoundary(child: CustomPaint(painter: _BuddyPainter(this, left))),
              ]),
            ),
          ),
        ),
        if (_free)
          Positioned(
            right: 16,
            bottom: 12,
            child: ValueListenableBuilder(valueListenable: _words, builder: (context, _, _) => A4Button(t('lyrics.backToNow'), _back, icon: _now < _anchor ? _up : A4Icons.arrowDownToLine, look: Look.listenTonal)),
          ),
      ]);
    });
  }
}

const _up = IconPaths(['M12 7V21', 'M6 13L12 7L18 13', 'M19 3H5']);

class _WordsPainter extends CustomPainter {
  _WordsPainter(this.s, this.left, this.c, this.top, this.end) : super(repaint: s._words);
  final _LyricsViewState s;
  final double left;
  final A4Colors c;

  /// The colours of the page, which the text fades into.
  final Color top, end;

  void _paint(Canvas canvas, int i, double y) {
    final l = s._line(i), light = s._ease(l.light);
    canvas
      ..save()
      ..translate(left, y);
    (i < s._now ? l.gone : l.dim).paint(canvas, Offset.zero);
    if (light > 0) {
      if (light < .99) canvas.saveLayer(Rect.fromLTRB(-s._size, 0, s._width + s._size, l.height), Paint()..color = Color.fromRGBO(0, 0, 0, light));
      // Only what has been said is lit. The word being said fills up on top.
      final said = i != s._now ? l.words.length : s._said - l.phrase.first + (s._part < 1 ? 0 : 1);
      if (said > 0) {
        canvas.clipRect(said >= l.words.length ? Rect.fromLTRB(-s._size, 0, s._width + s._size, l.height) : Rect.fromLTRB(-s._size, 0, l.words[said - 1].right + s._size * .1, l.height));
        l.lit.paint(canvas, Offset.zero);
      }
      if (light < .99) canvas.restore();
    }
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (s._all.isEmpty) return;
    canvas.clipRect(Offset.zero & size);
    var y = s._start;
    for (var i = s._anchor; i < s._all.length && y < size.height; i++) {
      _paint(canvas, i, y);
      y += s._pitch(i);
    }
    y = s._start;
    for (var i = s._anchor - 1; i >= 0; i--) {
      y -= s._pitch(i);
      if (y + s._line(i).height < 0) break;
      _paint(canvas, i, y);
    }
    final above = Rect.fromLTWH(0, 0, size.width, size.height * .12), low = Rect.fromLTRB(0, size.height * .74, size.width, size.height);
    final high = s._backAt(0), deep = s._backAt(size.height);
    paintFall(canvas, above, high, high.withValues(alpha: 0));
    paintFall(canvas, low, deep.withValues(alpha: 0), deep);
  }

  @override
  bool shouldRepaint(_WordsPainter old) => old.left != left || old.c != c || old.top != top || old.end != end;
}

/// What moves all the time: the word that is being said and the buddy.
class _BuddyPainter extends CustomPainter {
  _BuddyPainter(this.s, this.left) : super(repaint: s._over);
  final _LyricsViewState s;
  final double left;

  void _word(Canvas canvas) {
    final l = s._lines[s._now], k = l == null ? -1 : s._said - l.phrase.first, light = l == null ? 0.0 : s._ease(l.light);
    if (l == null || k < 0 || k >= l.words.length || s._part >= 1 || s._part <= 0 || light <= 0 || (s._now - s._anchor).abs() > 20) return;
    var y = s._start;
    for (var i = s._anchor; i < s._now; i++) {
      y += s._pitch(i);
    }
    for (var i = s._anchor - 1; i >= s._now; i--) {
      y -= s._pitch(i);
    }
    final b = l.words[k].inflate(s._size * .1), soft = s._size * .5, edge = b.left - soft + (b.width + soft) * s._part, on = Color.fromRGBO(0, 0, 0, light);
    canvas
      ..save()
      ..translate(left, y)
      ..clipRect(b)
      ..saveLayer(b, Paint());
    l.lit.paint(canvas, Offset.zero);
    canvas
      ..drawRect(b, Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = LinearGradient(colors: [on, on.withValues(alpha: 0)]).createShader(Rect.fromLTWH(edge, b.top, soft, b.height)))
      ..restore()
      ..restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (s._all.isEmpty) return;
    canvas.clipRect(Offset.zero & size);
    _word(canvas);
    final w = s._walker;
    if (w == null || !w.shown) return;
    canvas.translate(left, s._feet - w.at.dy);
    w.paint(canvas, day: !(s._colors?.dark ?? true));
  }

  @override
  bool shouldRepaint(_BuddyPainter old) => old.left != left;
}
