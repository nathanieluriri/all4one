// Ported from Pixel Worlds (sage), Copyright (c) 2026 Justin Finkelman, MIT licence.
import 'dart:math';

import '../kit.dart';
import 'paint.dart';
import 'paint_b.dart';
import 'sage_study.dart';

final pixelSage = Control(
  Style.pixel,
  'sage',
  skins: [Skin<WorkData>(PixelSage.new)],
  film: Film(
    (toy) {
      const says = ['Nothing to do', 'Getting ready', 'Finding the chapters', 'Reading the ebook', 'Writing down chapter 3', 'Which book is it?', 'Every word has its time', 'No space left', 'Matching chapter 3'];
      final i = toy.index, w = i == 8 ? Work.thinking : Work.values[i];
      return WorkData(w, says[i], part: i == 8 || w == Work.writing ? toy.value : null, onTap: w == Work.asking || w == Work.failed ? () => toy.count++ : null, role: toy.role);
    },
    acts: [
      for (final (t, i) in const [(3.0, 2), (6.0, 3), (9.4, 8), (12.2, 4), (15.0, 5), (18.0, 6), (22.4, 7)]) (t, (f) => f.toy.index = i),
      ...run(9.4, 2.8, .1, .44),
      ...run(12.2, 2.8, .44, .93),
    ],
    start: (toy) => toy.index = 1,
    pose: (toy) => toy.index = 3,
    shots: const [.6, 2.6, 3.13, 4.2, 7, 8.75, 10.2, 13.6, 15.4, 19, 22.55, 23.4],
    size: const Size(330, 130),
  ),
);

/// A window into the study of a wizard: whatever is going on, he is doing. When there was no news for a while he keeps
/// still in the middle of it.
class PixelSage extends StatefulWidget {
  const PixelSage(this.data, {super.key});
  final WorkData data;
  @override
  State<PixelSage> createState() => _PixelSageState();
}

class _Plan {
  _Plan(this.px, this.w, this.x, this.lines, this.size, this.small, {required this.below}) {
    line = (size * 1.27).round();
    // Two lines and a number always have their place, so that it does not jump with each thing he does.
    h = max(46, 3 + max(2, lines.length) * line + (small * 1.27).round() + 9);
  }
  final double px, size, small;
  final int w, x;
  final List<String> lines;
  final bool below;
  late final int line, h;
}

class _PixelSageState extends State<PixelSage> with FxControl, Pixels {
  static const _busy = {Doing.think, Doing.search, Doing.read, Doing.stir, Doing.write};
  static const _patience = 12.0, _swap = .26;
  final _study = Study();
  late Doing _act = _of(d);
  Doing? _from;
  double _t = 0, _since = 0, _was = 0, _turn = 1, _news = 0;

  WorkData get d => widget.data;
  @override
  FxRole get role => d.role;
  @override
  PixelPalette get palette => sagePalette;

  /// When it is known how far it is, something brews.
  static Doing _of(WorkData d) => switch (d.work) {
        Work.idle => Doing.rest,
        Work.thinking => d.part == null ? Doing.think : Doing.stir,
        Work.searching => Doing.search,
        Work.reading => Doing.read,
        Work.writing => Doing.write,
        Work.asking => Doing.ask,
        Work.done => Doing.done,
        Work.failed => Doing.failed,
      };

  /// Where a scene is worth looking at when it stands still.
  static double _best(Doing a) => switch (a) { Doing.think => .9, Doing.search => 1.4, Doing.read => 1.1, Doing.stir => .6, Doing.write => 2.4, Doing.ask => .1, Doing.done => 6, Doing.failed => 9, Doing.rest => 1 };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  @override
  void didUpdateWidget(PixelSage old) {
    super.didUpdateWidget(old);
    final now = _of(d);
    if (now != _act) {
      _from = _act;
      _was = _since;
      _act = now;
      _since = _turn = 0;
      _hit = false;
    } else if (d.label == old.data.label && d.part == old.data.part) {
      return;
    }
    _news = 0;
    wake();
  }

  bool _hit = false;

  @override
  bool move(double dt) {
    if (!lively) {
      _turn = 1;
      _from = null;
      _since = _best(_act);
      return false;
    }
    _t += dt;
    _since += dt;
    _news += dt;
    if (_turn < 1) {
      _turn = min(1, _turn + dt / _swap);
      if (_turn < .5) _was += dt;
      if (_turn >= .5 && !_hit) _arrive();
    }
    return !_still;
  }

  /// The new scene is lit: what is heard and felt of it.
  void _arrive() {
    _hit = true;
    _since = 0;
    if (const {Doing.ask, Doing.done, Doing.failed}.contains(_act)) Haptic.beat();
    final s = box;
    if (_act == Doing.failed && s != null && strike() > 0) {
      shout(Offset(80, s.height / 2));
      final px = s.width / _wide;
      chips(front, Offset(54 * px, s.height - 14 * px), px, const [0xFFF89A38, 0xFFE0641E], n: 16);
    }
  }

  int _wide = 200;

  /// True once it may stop, which is only on a good drawing.
  bool get _still {
    if (_turn < 1) return false;
    if (_busy.contains(_act)) {
      if (_news < _patience) return false;
      return switch (_act) {
        Doing.think => _since % 3.8 > .7 && _since % 3.8 < 2.8 && _since % 2.4 < 1.3,
        Doing.read => _since % 3.2 > .4 && _since % 3.2 < 2.2,
        Doing.write => _since % 4.5 > 2 && _since % 4.5 < 4,
        _ => true,
      };
    }
    return switch (_act) { Doing.ask => _since > 7 && _since % 2.4 < 1.2, Doing.done => _since > 7 && _since * .45 % .5 > .2 && _since * .45 % .5 < .3, Doing.failed => _since > 8, _ => _since > .3 };
  }

  _Plan _lay(BuildContext context, double width) {
    final wide = min(width, 360.0), px = artSize(wide, least: 160), w = (wide / px).floor() - 4, x = w < 184 ? 84 : 96, size = letters(context, 15, px), small = letters(context, 13, px), room = (w - x - 7).toDouble(), below = d.part != null || _busy.contains(_act);
    return _Plan(px, w, x, wrapped(d.label, size, room, most: 3), size, small, below: below);
  }

  void _paint(Canvas c, _Plan p) {
    final w = p.w, h = p.h, old = _turn < .5 && _from != null, dark = _turn < 1 && (old || _act != Doing.failed) ? 1 - (_turn * 2 - 1).abs() : 0.0, still = !lively || _still;
    c.scale(p.px);
    void put(Rect r, int color) => c.drawRect(r, flat(Color(color))..isAntiAlias = false);
    // A plain frame, because it is no button.
    final fw = w + 4.0, fh = h + 4.0;
    put(Rect.fromLTWH(1, 0, fw - 2, fh), 0xFF26221C);
    put(Rect.fromLTWH(0, 1, fw, fh - 2), 0xFF26221C);
    put(Rect.fromLTWH(1, 1, fw - 2, 1), 0xFF6A5C70);
    put(Rect.fromLTWH(1, 1, 1, fh - 2), 0xFF6A5C70);
    put(Rect.fromLTWH(1, fh - 2, fw - 2, 1), 0xFF3C3444);
    put(Rect.fromLTWH(fw - 2, 1, 1, fh - 2), 0xFF3C3444);
    final act = old ? _from! : _act, t = still ? _since : beat(old ? _was : _since, 24);
    final image = small(w, h, still ? (act, 'still', _since) : (act, beat(_t, 24), old, _turn == 1), (s) {
      _study.scene(s, w, h, act, t, still ? 1 : beat(_t, 24), room: small(w, h, 'room', (s) => _study.room(s, w, h), as: 'room', crush: false), desk: small(w, h, 'desk', (s) => _study.desk(s, w, h), as: 'desk', crush: false), text: p.x - 4, dark: dark);
    }, as: 'scene');
    c.drawImage(image, const Offset(2, 2), nearest);
    if (old) return;
    // The words, and how far it is: a light that runs along the edge of the desk.
    final faint = dark > .5, main = role == FxRole.read ? 0xFFC9B5FF : 0xFFFFC15C, tone = switch (_act) { Doing.ask => 0xFFFFD58A, Doing.done => 0xFF7CC8A4, Doing.failed => 0xFFFFA08C, _ => 0xFFF2F1F6 };
    void write(PixelWord t, double x, double y, int color) {
      t
        ..draw(c, Offset(x + 1, y + 1), const Color(0xFF090B15))
        ..draw(c, Offset(x, y), Color(color));
    }

    final x = p.x + 2.0, top = ((h - 7 - p.lines.length * p.line - (p.below ? p.small * 1.27 + 2 : 0)) / 2 + 2).roundToDouble();
    for (final (i, l) in p.lines.indexed) {
      write(word(l, size: p.size), x, top + i * p.line - (p.size * .12).roundToDouble(), faint ? 0xFF62528A : tone);
    }
    final y = top + p.lines.length * p.line + 2;
    if (_act == Doing.done && !faint) {
      final at = x + wordWidth(p.lines.last, p.size) + 5;
      if (at + 8 < w + 1) {
        for (final (i, dy) in const [3, 4, 5, 4, 3, 2, 1, 0].indexed) {
          put(Rect.fromLTWH(at + i, y - 2 - p.line + (p.size * .42).round() + dy, 1, 2), tone);
        }
      }
    }
    if (!p.below || faint) return;
    if (d.part case final part?) {
      write(word('${(clamp01(part) * 100).floor()}%', size: p.small), x, y - (p.small * .12).roundToDouble(), main);
      final long = w - p.x - 6, on = (long * clamp01(part)).round();
      put(Rect.fromLTWH(x - 1, h - 2, long + 2, 4), 0xFF1A0E10);
      put(Rect.fromLTWH(x, h - 1, on.toDouble(), 2), main);
      if (on > 0) put(Rect.fromLTWH(x, h - 1, on.toDouble(), 1), role == FxRole.read ? 0xFFE4DBFF : 0xFFFFE9B0);
      if (on > 1 && on < long) put(Rect.fromLTWH(x + on - 1, h - 2, 2, 4), 0xFFFFFFFF);
    } else {
      final n = still ? 3 : 1 + (_since * 2.5).floor() % 3;
      for (var i = 0; i < 3; i++) {
        put(Rect.fromLTWH(x + 1 + i * 5, y + 4, 2, 2), i < n ? main : 0xFF473A6C);
      }
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, room) {
        final p = _lay(context, room.maxWidth.isFinite ? room.maxWidth : 306), part = d.part == null ? null : '${(clamp01(d.part!) * 100).floor()}%';
        _wide = p.w + 4;
        final face = SizedBox(width: (p.w + 4) * p.px, height: (p.h + 4) * p.px, child: CustomPaint(painter: FxPainter((c, _) => _paint(c, p), frame)));
        return Center(
          widthFactor: 1,
          heightFactor: 1,
          // Every new number would be read out loud, so only news in words is.
          child: Semantics(
            container: true,
            liveRegion: part == null,
            value: part,
            label: d.onTap == null ? d.label : null,
            child: d.onTap == null ? face : Touch(label: d.label, radius: 3, onTap: d.onTap, onUp: (_) => Haptic.tick(), child: face),
          ),
        );
      });
}
