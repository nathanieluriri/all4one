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
import 'fall.dart';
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

  /// The colour behind the words, from the top of the screen, 0, to its end, 1.
  final Color Function(double at) back;

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _Line {
  _Line(this.phrase, this.dim, this.lit, this.boxes, this.rows) : row = [for (final b in boxes) max(0, rows.lastIndexWhere((y) => b.center.dy >= y))];
  final Phrase phrase;
  final TextPainter dim, lit;

  /// Where each word is, and on which row.
  final List<Rect> boxes;
  final List<int> row;

  /// The top of each row.
  final List<double> rows;

  /// From 0, waiting or over, to 1, being said.
  double light = 0;

  /// The row the buddy walks on. The rows above it have made room.
  double turn = 0;
  double get height => dim.height;

  /// How far row [r] stands above its usual place when the room is [room] high.
  double rise(int r, double room) => -room * Curves.easeInOutCubic.transform((turn - r).clamp(0, 1));
  double end(int r) => r + 1 < rows.length ? rows[r + 1] : height;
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
      _return?.cancel();
      _lines.clear();
      _jump = true;
      _free = false;
      _off = _speed = _fling = 0;
      _said = -1;
      _anchor = _now = _all.isEmpty ? 0 : widget.lyrics.phraseAt(widget.ms());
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
        final rows = <double>[];
        for (final m in dim.computeLineMetrics()) {
          rows.add(rows.isEmpty ? 0 : m.baseline - m.ascent);
        }
        return _Line(p, dim, lit, [
          for (final (a, b) in p.spots)
            dim.getBoxesForSelection(TextSelection(baseOffset: a, extentOffset: b)).map((x) => x.toRect()).fold<Rect?>(null, (a, b) => a == null || (b.top - a.top).abs() > 4 ? b : a.expandToInclude(b)) ?? Rect.zero,
        ], rows);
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

  /// The word being said, and how much of it.
  int _said = -1;
  double _part = 0;

  bool _tick(double dt) {
    if (_all.isEmpty || _height == 0 || !mounted) return true;
    final running = widget.running();
    final still = MediaQuery.disableAnimationsOf(context), jumped = _jump;
    var ms = widget.ms();
    // The player's reports can be a blink behind. Words never go dark again.
    if (running && !jumped && ms < _ms && _ms - ms < 400) ms = _ms;
    // The line lights up a moment before its first word, as the eye needs time.
    final now = widget.lyrics.phraseAt(ms + 140);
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
          e.value.light = e.value.turn = 0;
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
      if (l.light == 0) l.turn = 0;
      moved = true;
    }
    final line = _line(_now);
    var step = 0;
    while (step + 1 < line.boxes.length && widget.lyrics.words[line.phrase.first + step + 1].start <= ms + 170) {
      step++;
    }
    final row = _buddy ? line.row[step].toDouble() : 0.0;
    if (line.turn != row) {
      line.turn = still || jumped || line.light < .2 ? row : row > line.turn ? min(row, line.turn + dt / .30) : max(row, line.turn - dt / .30);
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
    final walk = _walker!..size = _size * 2.1 * Guide.sizeOf(s.buddySize);
    final w = widget.lyrics.words[l.phrase.first + i], box = l.boxes[i];
    final done = ((ahead - w.start) / max(1, w.end - w.start)).clamp(0.0, 1.0);
    final still = s.buddyReduceMotion && MediaQuery.disableAnimationsOf(context);
    final edge = walk.size * .55;
    final x = still ? edge : (box.left + box.width * done).clamp(edge, max(edge, _width - edge * .4)).toDouble();
    // Counted in lines and rows, so it rides along when the text moves.
    final target = Offset(x, _now * 1000.0 + l.row[i] * 10);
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

  /// Where the feet are on a line and row, as counted by [_walk].
  double _ground(double at) {
    final i = (at ~/ 1000).clamp(0, _all.length - 1), r = (at % 1000) ~/ 10;
    var y = _start;
    if ((i - _anchor).abs() <= 12) {
      for (var k = _anchor; k < i; k++) {
        y += _pitch(k);
      }
      for (var k = _anchor - 1; k >= i; k--) {
        y -= _pitch(k);
      }
    }
    final l = _line(i);
    return y + _size * .06 + (r < l.rows.length ? l.rows[r] + l.rise(r, _room * _ease(l.light)) : 0);
  }

  Color _backAt(double y) {
    final box = context.findRenderObject() as RenderBox?;
    return widget.back(((box?.localToGlobal(Offset(0, y)).dy ?? y) / MediaQuery.sizeOf(context).height).clamp(0, 1));
  }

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
              label: widget.lyrics.whole,
              readOnly: true,
              child: Stack(fit: StackFit.expand, children: [
                RepaintBoundary(child: CustomPaint(painter: _WordsPainter(this, left, c))),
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
  _WordsPainter(this.s, this.left, this.c) : super(repaint: s._words);
  final _LyricsViewState s;
  final double left;
  final A4Colors c;

  /// Runs [paint] for each row where it stands now.
  static void rows(_LyricsViewState s, _Line l, Canvas canvas, void Function(int row) paint) {
    final room = s._room * s._ease(l.light);
    if (l.turn == 0 || l.light == 0) return paint(-1);
    for (var r = 0; r < l.rows.length; r++) {
      canvas
        ..save()
        ..translate(0, l.rise(r, room))
        ..clipRect(Rect.fromLTRB(-s._size, l.rows[r], s._width + s._size, l.end(r)));
      paint(r);
      canvas.restore();
    }
  }

  void _paint(Canvas canvas, int i, double y) {
    final l = s._line(i), light = s._ease(l.light);
    canvas
      ..save()
      ..translate(left, y);
    rows(s, l, canvas, (_) => l.dim.paint(canvas, Offset.zero));
    if (light > 0) {
      if (light < .99) canvas.saveLayer(Rect.fromLTRB(-s._size, -s._room, s._width + s._size, l.height), Paint()..color = Color.fromRGBO(0, 0, 0, light));
      rows(s, l, canvas, (r) {
        if (i != s._now) return l.lit.paint(canvas, Offset.zero);
        // Only what has been said is lit. The word being said fills up on top.
        Rect? run;
        void show() {
          if (run == null) return;
          canvas
            ..save()
            ..clipRect(run);
          l.lit.paint(canvas, Offset.zero);
          canvas.restore();
        }

        for (final (k, b) in l.boxes.indexed) {
          final w = l.phrase.first + k;
          if (w > s._said || w == s._said && s._part < 1) break;
          if (r >= 0 && l.row[k] != r) continue;
          final wide = Rect.fromLTRB(b.left - s._size * .14, b.top, b.right + s._size * .14, b.bottom);
          if (run != null && (run.top - wide.top).abs() < 4) {
            run = run.expandToInclude(wide);
          } else {
            show();
            run = wide;
          }
        }
        show();
      });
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
    final top = Rect.fromLTWH(0, 0, size.width, size.height * .12), low = Rect.fromLTRB(0, size.height * .74, size.width, size.height);
    final high = s._backAt(0), deep = s._backAt(size.height);
    paintFall(canvas, top, high, high.withValues(alpha: 0));
    paintFall(canvas, low, deep.withValues(alpha: 0), deep);
  }

  @override
  bool shouldRepaint(_WordsPainter old) => old.left != left || old.c != c || old.s.widget.back != s.widget.back;
}

/// What moves all the time: the word that is being said and the buddy.
class _BuddyPainter extends CustomPainter {
  _BuddyPainter(this.s, this.left) : super(repaint: s._over);
  final _LyricsViewState s;
  final double left;

  void _word(Canvas canvas) {
    final l = s._lines[s._now], k = l == null ? -1 : s._said - l.phrase.first, light = l == null ? 0.0 : s._ease(l.light);
    if (l == null || k < 0 || k >= l.boxes.length || s._part >= 1 || s._part <= 0 || light <= 0 || (s._now - s._anchor).abs() > 20) return;
    var y = s._start;
    for (var i = s._anchor; i < s._now; i++) {
      y += s._pitch(i);
    }
    for (var i = s._anchor - 1; i >= s._now; i--) {
      y -= s._pitch(i);
    }
    final b = l.boxes[k].inflate(s._size * .1), soft = s._size * .5, edge = b.left - soft + (b.width + soft) * s._part;
    canvas
      ..save()
      ..translate(left, y + l.rise(l.row[k], s._room * light))
      ..clipRect(b)
      ..saveLayer(b, Paint());
    l.lit.paint(canvas, Offset.zero);
    final on = Color.fromRGBO(0, 0, 0, light);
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
    // The feet stand on top of the letters of the row being said.
    final y = w.hopping ? s._ground(w.hopFrom) + (s._ground(w.hopTo) - s._ground(w.hopFrom)) * w.hopPart : s._ground(w.at.dy);
    canvas.translate(left, y - w.at.dy);
    w.paint(canvas);
  }

  @override
  bool shouldRepaint(_BuddyPainter old) => old.left != left;
}
