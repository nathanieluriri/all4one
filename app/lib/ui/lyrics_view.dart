import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';

import '../audio/phrases.dart';
import '../audio/read_along.dart';
import '../buddy/buddy.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'buddies.dart';
import 'guide.dart';
import 'widgets.dart';

/// The words of a chapter, a line at a time. Only the line being said is lit,
/// word by word as the voice gets to it, with the buddy walking along on top.
class LyricsView extends StatefulWidget {
  const LyricsView({super.key, required this.lyrics, required this.ms, required this.onSeek, required this.running, required this.back});
  final Lyrics lyrics;
  final int Function() ms;
  final ValueChanged<int> onSeek;
  final bool Function() running;

  /// The colour behind the words.
  final Color back;

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _Line {
  _Line(this.phrase, this.dim, this.lit, this.boxes);
  final Phrase phrase;
  final TextPainter dim, lit;

  /// Where each word is.
  final List<Rect> boxes;

  /// From 0, waiting or over, to 1, being said.
  double light = 0;
  double get height => dim.height;
}

class _LyricsViewState extends State<LyricsView> with SingleTickerProviderStateMixin {
  late final _beat = Beat(this, _tick);
  final _words = ValueNotifier(0), _steps = ValueNotifier(0);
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

  List<Phrase> get _all => widget.lyrics.phrases;
  double get _rest => _height * .30;
  double get _space => _size * .80;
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
      _lines.clear();
      _jump = true;
      _free = false;
    }
    if (old.back != widget.back) _words.value++;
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

  void _fit(double w, double h, A4Colors c, double size) {
    if (w == _width && h == _height && c == _colors && size == _size) return;
    if (w != _width || size != _size || c != _colors) _lines.clear();
    _width = w;
    _height = h;
    _colors = c;
    _size = size;
    _jump = true;
  }

  _Line _line(int i) => _lines[i] ??= () {
        final p = _all[i], style = T.lyrics.copyWith(fontSize: _size, height: 1.24, fontWeight: FontWeight.w700, letterSpacing: -.2);
        TextPainter make(Color color) => TextPainter(text: TextSpan(text: p.text, style: style.copyWith(color: color)), textDirection: TextDirection.ltr)..layout(maxWidth: _width);
        final dim = make(_colors!.text.withValues(alpha: _colors!.dark ? .36 : .34)), lit = make(_colors!.text);
        // No word is left alone on the last row.
        if (dim.width > _width * .5) {
          var a = dim.width / 2, b = min(dim.width, _width);
          final tall = dim.height;
          while (b - a > 6) {
            final mid = (a + b) / 2;
            dim.layout(maxWidth: mid);
            dim.height > tall + 1 ? a = mid : b = mid;
          }
          dim.layout(maxWidth: b + 1);
          lit.layout(maxWidth: b + 1);
        }
        return _Line(p, dim, lit, [
          for (final (a, b) in p.spots)
            dim.getBoxesForSelection(TextSelection(baseOffset: a, extentOffset: b)).map((x) => x.toRect()).fold<Rect?>(null, (a, b) => a == null || (b.top - a.top).abs() > 4 ? b : a.expandToInclude(b)) ?? Rect.zero,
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
    if (_anchor == _all.length - 1 && _off < -_line(_anchor).height) _off = -_line(_anchor).height;
    _words.value++;
  }

  /// Changes with every step in which a word lights up.
  int _glow = -1;

  bool _tick(double dt) {
    if (_all.isEmpty || _height == 0 || !mounted) return true;
    final running = widget.running();
    final ms = widget.ms(), still = MediaQuery.disableAnimationsOf(context);
    final jumped = _jump;
    // The line lights up a moment before its first word, as the eye needs time.
    final now = widget.lyrics.phraseAt(ms + 140);
    final said = widget.lyrics.wordAt(ms + 60), glow = said * 10 + ((ms + 60 - widget.lyrics.words[said].start) / 180 * 9).clamp(0, 9).toInt();
    var moved = glow != _glow || jumped;
    _glow = glow;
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
      if (_free && i <= _anchor && i > 0) _off += _room * (_ease(l.light) - _ease(before));
      moved = true;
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
    _walk(dt, ms, running, jumped);
    _jump = false;
    return !running && !moved && _fling.abs() < 8 && (_walker?.resting ?? true);
  }

  void _walk(double dt, int ms, bool running, bool jumped) {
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
    final walk = _walker!..size = _size * 2.1 * Guide.sizeOf(s.buddySize);
    final l = _line(_now), ahead = ms + 170;
    var i = 0;
    while (i + 1 < l.boxes.length && widget.lyrics.words[l.phrase.first + i + 1].start <= ahead) {
      i++;
    }
    final w = widget.lyrics.words[l.phrase.first + i], box = l.boxes[i];
    final done = ((ahead - w.start) / max(1, w.end - w.start)).clamp(0.0, 1.0);
    final still = s.buddyReduceMotion && MediaQuery.disableAnimationsOf(context);
    final edge = walk.size * .55;
    final x = still ? edge : (box.left + box.width * done).clamp(edge, max(edge, _width - edge * .4)).toDouble();
    // Measured from the top of the line, so it rides along when the text moves.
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

  void _tap(double y) {
    var top = _start, i = _anchor;
    while (y < top - _space / 2 && i > 0) {
      top -= _pitch(--i);
    }
    while (i < _all.length - 1 && y > top + _pitch(i) - _space / 2) {
      top += _pitch(i++);
    }
    widget.onSeek(_all[i].start);
    _beat.wake();
    _return?.cancel();
    _free = false;
    for (var k = _anchor; k < _now; k++) {
      _off += _pitch(k);
    }
    for (var k = _anchor - 1; k >= _now; k--) {
      _off -= _pitch(k);
    }
    _anchor = _now;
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
            onTapUp: (d) => _tap(d.localPosition.dy),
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
              label: widget.lyrics.paras.join('\n'),
              readOnly: true,
              child: Stack(fit: StackFit.expand, children: [
                RepaintBoundary(child: CustomPaint(painter: _WordsPainter(this, left, widget.back))),
                RepaintBoundary(child: CustomPaint(painter: _BuddyPainter(this, left))),
              ]),
            ),
          ),
        ),
        if (_free)
          Positioned(
            right: 16,
            bottom: 12,
            child: A4Button('Back to now', _back, icon: A4Icons.arrowDownToLine, look: Look.listenTonal),
          ),
      ]);
    });
  }
}

class _WordsPainter extends CustomPainter {
  _WordsPainter(this.s, this.left, this.back) : super(repaint: s._words);
  final _LyricsViewState s;
  final double left;
  final Color back;

  void _paint(Canvas canvas, int i, double y) {
    final l = s._line(i), at = Offset(left, y), light = s._ease(l.light);
    l.dim.paint(canvas, at);
    if (light <= 0) return;
    // Words light up as they are said. The rest of the line only wakes a little.
    void show(Rect r, double a) {
      if (a <= .01) return;
      canvas
        ..save()
        ..clipRect(r.shift(at));
      if (a >= .99) {
        l.lit.paint(canvas, at);
      } else {
        canvas.saveLayer(r.shift(at), Paint()..color = Color.fromRGBO(0, 0, 0, a));
        l.lit.paint(canvas, at);
        canvas.restore();
      }
      canvas.restore();
    }

    final words = s.widget.lyrics.words, ms = s._ms + 60;
    Rect? run;
    for (final (k, b) in l.boxes.indexed) {
      final w = words[l.phrase.first + k];
      final a = i < s._now ? 1.0 : ((ms - w.start) / 180).clamp(0.0, 1.0);
      final wide = Rect.fromLTRB(b.left - s._size * .14, b.top, b.right + s._size * .14, b.bottom);
      if (a * light >= .99) {
        if (run != null && (run.top - wide.top).abs() < 4) {
          run = run.expandToInclude(wide);
        } else {
          if (run != null) show(run, 1);
          run = wide;
        }
        continue;
      }
      show(b, a * light);
    }
    if (run != null) show(run, 1);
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
    final clear = back.withValues(alpha: 0), top = Rect.fromLTWH(0, 0, size.width, size.height * .12), low = Rect.fromLTRB(0, size.height * .74, size.width, size.height);
    canvas
      ..drawRect(top, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [back, clear]).createShader(top))
      ..drawRect(low, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [clear, back]).createShader(low));
  }

  @override
  bool shouldRepaint(_WordsPainter old) => old.back != back || old.left != left;
}

class _BuddyPainter extends CustomPainter {
  _BuddyPainter(this.s, this.left) : super(repaint: s._steps);
  final _LyricsViewState s;
  final double left;

  @override
  void paint(Canvas canvas, Size size) {
    final w = s._walker;
    if (w == null || !w.shown) return;
    // The feet stand on top of the letters of the line being said.
    final row = w.at.dy / 1000, i = row.floor().clamp(0, s._all.length - 1), part = row - i;
    double top(int n) {
      var y = s._start;
      for (var k = s._anchor; k < n; k++) {
        y += s._pitch(k);
      }
      for (var k = s._anchor - 1; k >= n; k--) {
        y -= s._pitch(k);
      }
      return y;
    }

    final near = (i - s._anchor).abs() > 12 ? s._start : top(i);
    final y = part < .001 || i + 1 >= s._all.length ? near : near + (top(i + 1) - near) * part;
    canvas
      ..clipRect(Offset.zero & size)
      ..translate(left, y + s._size * .20 - w.at.dy);
    w.paint(canvas);
  }

  @override
  bool shouldRepaint(_BuddyPainter old) => old.left != left;
}
