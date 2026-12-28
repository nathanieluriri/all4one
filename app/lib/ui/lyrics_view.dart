import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';

import '../audio/read_along.dart';
import '../buddy/buddy.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'buddies.dart';
import 'widgets.dart';

class _Row {
  _Row(this.para, this.from, this.to, this.y, this.top, this.height, this.baseline);
  final int para, from, to;

  /// From the top of all the text, and inside the paragraph.
  final double y, top, height, baseline;
}

/// The words of a chapter, moving with the voice. The line being read stays at
/// one height, lines already read go quiet, and the buddy walks above the word.
class LyricsView extends StatefulWidget {
  const LyricsView({super.key, required this.lyrics, required this.ms, required this.onSeek, required this.running});
  final Lyrics lyrics;
  final int Function() ms;
  final ValueChanged<int> onSeek;
  final bool Function() running;

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _paint = ValueNotifier(0);
  List<TextPainter> _bright = [], _quiet = [], _edge = [];
  List<_Row> _rows = [];
  List<double> _tops = [];
  double _width = 0, _height = 0, _all = 0, _scroll = 0, _size = 24;
  Walker? _walker;
  int _word = 0, _line = 0;
  Duration _last = Duration.zero;
  bool _free = false, _jump = true;
  double _fling = 0;
  Timer? _return;
  A4Colors? _colors;

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  @override
  void didUpdateWidget(LyricsView old) {
    super.didUpdateWidget(old);
    if (old.lyrics != widget.lyrics) {
      _width = 0;
      _jump = true;
      _free = false;
    }
  }

  @override
  void dispose() {
    _return?.cancel();
    _ticker.dispose();
    _paint.dispose();
    super.dispose();
  }

  void _lay(double w, double h, A4Colors c, double size) {
    if (w == _width && h == _height && c == _colors && size == _size) return;
    _width = w;
    _height = h;
    _colors = c;
    _size = size;
    _bright = [];
    _quiet = [];
    _edge = [];
    _rows = [];
    _tops = [];
    var y = 0.0;
    final style = T.lyrics.copyWith(fontSize: size, height: 50 / 24);
    for (final (i, p) in widget.lyrics.paras.indexed) {
      TextPainter make(TextStyle s) => TextPainter(
          text: TextSpan(text: p, style: s),
          textDirection: TextDirection.ltr,
          strutStyle: StrutStyle(fontFamily: 'Reddit Sans', fontSize: size, height: 50 / 24, forceStrutHeight: true, leadingDistribution: TextLeadingDistribution.even))
        ..layout(maxWidth: w);
      final tp = make(style.copyWith(color: c.text));
      _bright.add(tp);
      _quiet.add(make(style.copyWith(color: c.text3)));
      _edge.add(make(TextStyle(
          fontFamily: 'Reddit Sans', fontSize: size, height: 50 / 24, fontWeight: FontWeight.w600, leadingDistribution: TextLeadingDistribution.even,
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..strokeJoin = StrokeJoin.round
            ..color = c.canvas)));
      _tops.add(y);
      var top = 0.0, from = 0;
      final lines = tp.computeLineMetrics();
      for (final (n, m) in lines.indexed) {
        var to = p.length;
        if (n < lines.length - 1) {
          to = tp.getLineBoundary(TextPosition(offset: from)).end;
          while (to < p.length && (p[to] == ' ' || p[to] == '\n')) {
            to++;
          }
        }
        _rows.add(_Row(i, from, to, y + top, top, m.height, m.baseline - top));
        from = to;
        top += m.height;
      }
      y += tp.height + size * .9;
    }
    _all = y;
    _jump = true;
  }

  double get _rest => _height * .26;

  int _rowOf(SungWord w) {
    for (var i = _rows.length - 1; i >= 0; i--) {
      if (_rows[i].para == w.para && _rows[i].from <= w.from) return i;
    }
    return 0;
  }

  Rect _box(SungWord w) =>
      _bright[w.para].getBoxesForSelection(TextSelection(baseOffset: w.from, extentOffset: w.to)).map((b) => b.toRect()).fold<Rect?>(null, (a, b) => a == null ? b : a.expandToInclude(b)) ??
      Rect.zero;

  void _tick(Duration t) {
    final dt = min(.05, (t - _last).inMicroseconds / 1e6);
    _last = t;
    if (_rows.isEmpty || widget.lyrics.words.isEmpty || !mounted) return;
    final ms = widget.ms();
    _word = widget.lyrics.wordAt(ms);
    final w = widget.lyrics.words[_word];
    _line = _rowOf(w);
    final row = _rows[_line];
    var moved = false;
    if (!_free) {
      final to = (row.y - _rest).clamp(-_rest, max(0.0, _all - _height * .5)).toDouble();
      final next = _jump || MediaQuery.disableAnimationsOf(context) ? to : _scroll + (to - _scroll) * (1 - exp(-dt / .14));
      moved = (next - _scroll).abs() > .05;
      _scroll = moved ? next.toDouble() : to;
    } else if (_fling.abs() > 8) {
      _scroll = (_scroll - _fling * dt).clamp(-_rest, max(0.0, _all - _height * .5));
      _fling *= exp(-dt * 3.2);
      moved = true;
    }
    final set = app.settings;
    final want = set.buddyOn && buddyOpen(set.buddy) && !_free;
    if (want) {
      final s = speciesOf(set.buddy);
      if (_walker?.species != s) _walker = Walker(s);
      final walk = _walker!..scale = _size / 24 * buddyScale(set.buddySize);
      final box = _box(w), done = ((ms - w.start) / max(1, w.end - w.start)).clamp(0.0, 1.0);
      final still = set.buddyReduceMotion && MediaQuery.disableAnimationsOf(context);
      final x = still ? 40 * walk.scale : box.left + box.width * done;
      final base = row.y + row.baseline, prev = _line > 0 && _rows[_line - 1].para == row.para ? _rows[_line - 1] : null;
      walk.ink = (x, {required above}) {
        if (above) {
          if (prev == null) return base - row.height;
          return prev.y + prev.baseline + (_glyph(prev, x, 'gjpqy,;Q') ? .21 : .01) * _size;
        }
        return base - (_glyph(row, x, 'bdfhkltij\'"“”‘’0123456789') || _capital(row, x) ? .74 : .52) * _size;
      };
      final target = Offset(x, base - 1.33 * _size);
      if (_jump || still) {
        walk.place(target);
      } else {
        walk.step(dt, target);
      }
      moved = true;
    } else {
      _walker?.hide();
    }
    _jump = false;
    if (moved || widget.running()) _paint.value++;
  }

  String? _char(_Row r, double x) {
    final o = _bright[r.para].getPositionForOffset(Offset(x, r.top + r.height / 2)).offset, t = widget.lyrics.paras[r.para];
    return o < 0 || o >= t.length || x > _width ? null : t[o];
  }

  bool _glyph(_Row r, double x, String set) => switch (_char(r, x)) { final ch? => set.contains(ch), _ => false };
  bool _capital(_Row r, double x) => switch (_char(r, x)) { final ch? => ch != ch.toLowerCase(), _ => false };

  void _loose() {
    _free = true;
    _return?.cancel();
    _return = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _free = false);
    });
    setState(() {});
  }

  void _tap(Offset p) {
    final y = p.dy + _scroll;
    for (final r in _rows) {
      if (y < r.y || y > r.y + r.height) continue;
      final o = _bright[r.para].getPositionForOffset(Offset(p.dx, r.top + r.height / 2)).offset;
      SungWord? hit;
      for (final w in widget.lyrics.words) {
        if (w.para == r.para && w.from <= o) hit = w;
        if (w.para > r.para) break;
      }
      if (hit != null) {
        widget.onSeek(hit.start);
        setState(() => _free = false);
      }
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final size = MediaQuery.textScalerOf(context).scale(24);
    return LayoutBuilder(builder: (context, box) {
      final side = 24.0, w = min(box.maxWidth - side * 2, 640.0), left = (box.maxWidth - w) / 2;
      _lay(w, box.maxHeight, c, size);
      return Stack(children: [
        Listener(
          onPointerSignal: (e) {
            if (e is! PointerScrollEvent) return;
            _scroll = (_scroll + e.scrollDelta.dy).clamp(-_rest, max(0.0, _all - _height * .5));
            _fling = 0;
            _loose();
            _paint.value++;
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => _tap(d.localPosition - Offset(left, 0)),
            onVerticalDragStart: (_) {
              _fling = 0;
              _loose();
            },
            onVerticalDragUpdate: (d) {
              _scroll = (_scroll - d.delta.dy).clamp(-_rest, max(0.0, _all - _height * .5));
              _return?.cancel();
              _paint.value++;
            },
            onVerticalDragEnd: (d) {
              _fling = d.velocity.pixelsPerSecond.dy;
              _loose();
            },
            child: Semantics(
              label: widget.lyrics.paras.join('\n'),
              readOnly: true,
              child: ShaderMask(
                shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, stops: [0, .1, .82, 1], colors: [Color(0x00FFFFFF), Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)]).createShader(r),
                blendMode: BlendMode.dstIn,
                child: CustomPaint(size: box.biggest, painter: _LyricsPainter(this, left, c)),
              ),
            ),
          ),
        ),
        if (_free)
          Positioned(
            right: 16,
            bottom: 12,
            child: A4Button('Back to now', () => setState(() => _free = false), icon: A4Icons.arrowDownToLine, look: Look.listenTonal),
          ),
      ]);
    });
  }
}

double buddyScale(String size) => switch (size) { 'medium' => 1.18, 'large' => 1.36, _ => 1.0 };

class _LyricsPainter extends CustomPainter {
  _LyricsPainter(this.s, this.left, this.colors) : super(repaint: s._paint);
  final _LyricsViewState s;
  final double left;
  final A4Colors colors;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..clipRect(Offset.zero & size)
      ..translate(left, -s._scroll);
    final top = s._scroll, bottom = top + size.height, now = s._line;
    final walk = s._walker;
    final shown = walk != null && walk.shown;
    if (shown) {
      canvas
        ..save()
        ..translate(walk.at.dx, walk.at.dy)
        ..scale(walk.scale);
      paintBuddy(canvas, walk.pose, colors);
      canvas.restore();
    }
    for (var i = 0; i < s._rows.length; i++) {
      final r = s._rows[i];
      if (r.y + r.height < top || r.y > bottom) continue;
      final at = Offset(0, s._tops[r.para]);
      canvas
        ..save()
        ..clipRect(Rect.fromLTWH(-30, r.y, size.width + 60, r.height));
      if (shown && walk.bounds.inflate(4).overlaps(Rect.fromLTWH(0, r.y, size.width, r.height))) {
        canvas
          ..save()
          ..clipRect(walk.bounds.inflate(4));
        s._edge[r.para].paint(canvas, at);
        canvas.restore();
      }
      (i < now ? s._quiet : s._bright)[r.para].paint(canvas, at);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_LyricsPainter old) => true;
}
