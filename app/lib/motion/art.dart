import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';
import 'fx.dart';
import 'stage.dart';

/// Where something was written in the painting: [box] is the old word, [room] how far a longer one may grow, [size] the
/// height of a capital letter. All in parts of the picture.
class ArtSlot {
  ArtSlot._(Map<String, dynamic> j)
      : key = j['key'] as String,
        was = j['was'] as String?,
        box = _rect(j['box']),
        room = _rect(j['room'] ?? j['box']),
        line = j['line'] == null ? null : _rect(j['line']),
        size = _num(j['size']),
        turn = _num(j['turn'] ?? 0),
        lines = (j['lines'] ?? 1) as int,
        align = switch (j['align']) { 'left' => TextAlign.left, 'right' => TextAlign.right, _ => TextAlign.center },
        color = j['color'] == null ? null : Color(0xFF000000 | int.parse(j['color'] as String, radix: 16));
  final String key;
  final String? was;
  final Rect box, room;
  final Rect? line;
  final double size, turn;
  final int lines;
  final TextAlign align;
  final Color? color;
}

double _num(Object? v) => (v! as num).toDouble();
Rect _rect(Object? v) => switch ((v! as List).map(_num).toList()) { [final x, final y, final w, final h] => Rect.fromLTWH(x, y, w, h), _ => Rect.zero };

/// The turning drawings of a clip: how many, in how many columns, and which part of the clip they show.
typedef ArtStrip = ({int frames, int cols, Rect box});

/// What the list of a family says about one picture.
class Drawing {
  Drawing._(this.name, Map<String, dynamic> j)
      : size = Size(_num((j['size'] as List)[0]), _num((j['size'] as List)[1])),
        anchor = Offset(_num((j['anchor'] as List)[0]), _num((j['anchor'] as List)[1])),
        base = FxRole.values.byName(j['base'] as String? ?? 'read'),
        own = {for (final r in j['own'] as List? ?? const []) FxRole.values.byName(r as String)},
        patch = {for (final e in (j['patch'] as Map? ?? const {}).entries) FxRole.values.byName(e.key as String): _rect(e.value)},
        tint = {for (final e in (j['tint'] as Map? ?? const {}).entries) FxRole.values.byName(e.key as String): _tint((e.value as List).map(_num).toList())},
        slots = {for (final s in j['slots'] as List? ?? const []) (s as Map)['key'] as String: ArtSlot._(s.cast())},
        strip = switch (j['strip']) { final Map s => (frames: s['frames'] as int, cols: s['cols'] as int, box: _rect(s['box'])), _ => null },
        _spots = (j['spots'] as Map? ?? const {}).cast();
  final String name;

  /// Of the original painting. The numbers of its own source are made for this, the file may be smaller.
  final Size size;

  /// Where the original holds it, in parts of it.
  final Offset anchor;

  /// The role it is painted in.
  final FxRole base;
  final Set<FxRole> own;
  final Map<FxRole, Rect> patch;
  final Map<FxRole, ColorFilter> tint;
  final Map<String, ArtSlot> slots;
  final ArtStrip? strip;
  final Map<String, dynamic> _spots;

  double get aspect => size.width / size.height;

  /// One named place in it, in parts of it: a screen, a cap, a lamp.
  Rect spot(String name) => _rect(_spots[name]);
  List<Rect> spots(String name) => [for (final v in _spots[name] as List) _rect(v)];
  Offset point(String name) => _point(_spots[name]);
  List<Offset> points(String name) => [for (final v in _spots[name] as List) _point(v)];
  double number(String name) => _num(_spots[name]);

  static Offset _point(Object? v) => Offset(_num((v! as List)[0]), _num((v as List)[1]));
  static ColorFilter _tint(List<double> m) => ColorFilter.matrix([for (var r = 0; r < 3; r++) ...[...m.sublist(r * 4, r * 4 + 3), 0, m[r * 4 + 3] * 255], 0, 0, 0, 1, 0]);

  /// Its files for a role, the picture first.
  (String, String?) _files(FxRole role) => own.contains(role) ? ('$name-${role.name}', null) : (name, patch.containsKey(role) ? '$name-${role.name}' : null);
  String _key(FxRole role) => own.contains(role) || patch.containsKey(role) ? '$name-${role.name}' : name;
}

/// The page of the original that a control was laid out on: its size, and where each picture lies.
typedef ArtPage = ({Size size, Map<String, Rect> parts});

class _Plate {
  int users = 0;
  ui.Image? image;
  Future<void>? coming;
  final edges = <int, ui.Image>{};
  void dispose() {
    image?.dispose();
    image = null;
    coming = null;
    for (final e in edges.values) {
      e.dispose();
    }
    edges.clear();
  }
}

/// The painted pictures of one family, made by tool/art/make.sh from Rubber Hose UI and Cockpit UI, Copyright (c) 2026
/// Justin Finkelman, MIT licence. Only those that somebody holds are in memory.
class ArtBook {
  ArtBook._(this.family);
  static final cartoon = ArtBook._('cartoon'), cockpit = ArtBook._('cockpit');
  final String family;
  Map<String, Drawing>? _list;
  final _controls = <String, List<String>>{};
  final _pages = <String, ArtPage>{};
  final _plates = <String, _Plate>{};
  Future<void>? _opening;

  static int _busy = 0;

  /// Something that was asked for is still on its way.
  static bool get busy => _busy > 0;

  /// Ends when all that was asked for is there. For tests and films, inside `runAsync`.
  static Future<void> settled() async {
    while (_busy > 0) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  /// Makes [settled] wait for something else as well.
  static Future<V> wait<V>(Future<V> work) async {
    _busy++;
    try {
      return await work;
    } finally {
      _busy--;
    }
  }

  /// How many pictures are decoded now.
  int get held => _plates.values.where((p) => p.image != null).length;

  Drawing? drawing(String name) => _list?[name];
  ArtPage? page(String control) => _pages[control];

  Future<void> open() => _opening ??= () async {
        final all = jsonDecode(await rootBundle.loadString('assets/motion/$family/art.json')) as Map<String, dynamic>;
        for (final e in (all['controls'] as Map<String, dynamic>).entries) {
          final v = e.value as Map<String, dynamic>, size = v['stage'] as List?;
          _controls[e.key] = [for (final n in v['pictures'] as List) n as String];
          if (size == null) continue;
          final own = (all['pictures'] as Map).cast<String, dynamic>();
          double high(String n) => _num(((own[n] as Map)['size'] as List)[1]) / _num((own[n]['size'] as List)[0]);
          _pages[e.key] = (
            size: Size(_num(size[0]), _num(size[1])),
            parts: {for (final p in (v['parts'] as Map).entries) p.key as String: switch ((p.value as List).map(_num).toList()) { [final x, final y, final w] => Rect.fromLTWH(x, y, w, w * high(p.key as String)), _ => Rect.zero }},
          );
        }
        _list = {for (final e in (all['pictures'] as Map<String, dynamic>).entries) e.key: Drawing._(e.key, e.value as Map<String, dynamic>)};
      }();

  /// Takes hold of [pictures] in the colours of [role]. Give it back with [Art.leave].
  Art hold(List<String> pictures, FxRole role) => Art._(this, pictures, role);

  void _take(Drawing d, FxRole role) {
    final plate = _plates.putIfAbsent(d._key(role), _Plate.new);
    plate.users++;
    plate.coming ??= _read(d, role, plate);
  }

  // The last frame may still show it, so it goes after the next one.
  void _drop(Drawing d, FxRole role) {
    final key = d._key(role), plate = _plates[key]!;
    if (--plate.users > 0) return;
    void go(_) {
      if (plate.users > 0 || _plates[key] != plate) return;
      _plates.remove(key);
      plate.dispose();
    }

    WidgetsBinding.instance.addPostFrameCallback(go);
  }

  Future<void> _read(Drawing d, FxRole role, _Plate plate) async {
    _busy++;
    try {
      final (file, patch) = d._files(role);
      final both = await Future.wait([_decode(file), if (patch != null) _decode(patch)]);
      var image = both.first;
      if (patch != null) {
        final box = d.patch[role]!, w = image.width.toDouble(), h = image.height.toDouble(), top = both.last, record = ui.PictureRecorder();
        Canvas(record)
          ..drawImage(image, Offset.zero, Paint())
          ..drawImageRect(top, Offset.zero & Size(top.width.toDouble(), top.height.toDouble()), Rect.fromLTWH(box.left * w, box.top * h, box.width * w, box.height * h), Paint()..filterQuality = FilterQuality.low);
        final picture = record.endRecording(), whole = picture.toImageSync(image.width, image.height);
        picture.dispose();
        image.dispose();
        top.dispose();
        image = whole;
      }
      if (plate.users > 0) {
        plate.image = image;
      } else {
        image.dispose();
        plate.coming = null;
      }
    } finally {
      _busy--;
    }
  }

  Future<ui.Image> _decode(String file) async {
    final codec = await ui.instantiateImageCodecFromBuffer(await rootBundle.loadBuffer('assets/motion/$family/$file.webp'));
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    return image;
  }

  /// The pictures of one control, as the list has them.
  List<String> of(String control) => _controls[control] ?? const [];
}

/// Some pictures of a book in the colours of one role, held for as long as somebody draws them.
class Art {
  Art._(this.book, this.names, this.role) {
    if (book._list != null) _take();
  }
  final ArtBook book;
  final List<String> names;
  final FxRole role;
  bool _taken = false, _left = false;

  void _take() {
    _taken = true;
    for (final n in names) {
      book._take(book._list![n]!, role);
    }
  }

  /// True when all of them can be drawn.
  bool get ready => _taken && !_left && names.every((n) => _plate(n)?.image != null);

  Future<void> load() async {
    ArtBook._busy++;
    try {
      if (book._list == null) await book.open();
      if (_left) return;
      if (!_taken) _take();
      await Future.wait([for (final n in names) if (_plate(n)?.image == null) ?_plate(n)?.coming]);
    } finally {
      ArtBook._busy--;
    }
  }

  void leave() {
    if (_left) return;
    _left = true;
    if (!_taken) return;
    for (final n in names) {
      book._drop(book._list![n]!, role);
    }
  }

  _Plate? _plate(String name, [FxRole? as]) => book._plates[book._list![name]!._key(as ?? role)];
  Drawing drawing(String name) => book._list![name]!;
  Map<String, ArtSlot> slots(String name) => drawing(name).slots;

  /// The picture as it was decoded.
  ui.Image? image(String name) => _plate(name)?.image;

  // A shared paint for each colour, because hundreds are needed in a second.
  static final _paints = <ColorFilter?, Paint>{};
  Paint _paint(Drawing d, FxRole role) {
    final tint = role == d.base ? null : d.tint[role];
    return _paints[tint] ??= Paint()
      ..filterQuality = FilterQuality.medium
      ..colorFilter = tint;
  }

  /// Draws a whole picture into [to]. [paint] replaces the colours of the role.
  void draw(Canvas c, String name, Rect to, {FxRole? role, Paint? paint}) {
    final image = _plate(name)?.image, d = drawing(name);
    if (image == null || _left) return;
    c.drawImageRect(image, Offset.zero & Size(image.width.toDouble(), image.height.toDouble()), to, paint ?? _paint(d, role ?? this.role));
  }

  /// Draws a picture [width] wide with its anchor on [at], turned and squashed about that anchor. The numbers are those
  /// of place() in the originals. With [edge] it draws only the cream sticker under it, [edge] wider on all sides.
  void place(Canvas c, String name, Offset at, double width, {double turn = 0, double sx = 1, double sy = 1, Offset? anchor, bool flip = false, FxRole? role, double edge = 0, Color edgeColor = cream}) {
    final d = drawing(name), h = width / d.aspect, a = anchor ?? d.anchor;
    if (sx == 0 || sy == 0) return;
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(turn)
      ..scale(flip ? -sx : sx, sy);
    final to = Rect.fromLTWH(-width * a.dx, -h * a.dy, width, h);
    if (edge > 0) {
      _sticker(c, name, to, edge / sqrt(max(.04, (sx * sy).abs())), edgeColor);
    } else {
      draw(c, name, to, role: role);
    }
    c.restore();
  }

  static const cream = Color(0xFFFFF6E3);

  // The shape grown on all sides. Drawn once for each width it is needed at, then moved as a picture.
  void _sticker(Canvas c, String name, Rect to, double edge, Color color) {
    final plate = _plate(name), image = plate?.image;
    if (plate == null || image == null || _left) return;
    // Twice the size it is shown at is plenty for one flat colour.
    // Things that fly change their size in every frame, so it is cut in steps.
    double step(double v, double by) => pow(by, (log(v) / log(by)).round()).toDouble();
    final scale = min(1.0, step(to.width * stage.dpr * 1.5 / image.width, 1.4)), w = image.width * scale, h = image.height * scale, grown = step(max(.01, edge * w / to.width), 1.15), key = (grown * 16).round() * 4096 + w.round();
    if (grown < .3) return;
    final pad = grown.ceil() + 2;
    final cut = plate.edges[key] ??= () {
      if (plate.edges.length > 7) plate.edges.remove(plate.edges.keys.first)!.dispose();
      final record = ui.PictureRecorder(), canvas = Canvas(record), paint = Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = const ColorFilter.mode(Color(0xFFFFFFFF), BlendMode.srcIn);
      final from = Offset.zero & Size(image.width.toDouble(), image.height.toDouble()), n = max(12, (grown * 2.6).ceil());
      for (var r = grown; r > 0; r -= max(3, grown / 3)) {
        for (var i = 0; i < n; i++) {
          canvas.drawImageRect(image, from, Offset(pad + cos(i / n * tau) * r, pad + sin(i / n * tau) * r) & Size(w, h), paint);
        }
      }
      final picture = record.endRecording(), sheet = picture.toImageSync((w + pad * 2).ceil(), (h + pad * 2).ceil());
      picture.dispose();
      return sheet;
    }();
    final s = to.width / w, p = pad * s;
    c.drawImageRect(cut, Offset.zero & Size(cut.width.toDouble(), cut.height.toDouble()), Rect.fromLTWH(to.left - p, to.top - p, cut.width * s, cut.height * s), _edges[color] ??= Paint()
      ..filterQuality = FilterQuality.medium
      ..colorFilter = ColorFilter.mode(color, BlendMode.srcIn));
  }

  static final _edges = <Color, Paint>{};

  /// Draws one drawing of a strip into [clip], the box of the whole clip, in the colour of light [color].
  void turn(Canvas c, String name, Rect clip, double seconds, Color color, {double bright = 1}) {
    final image = _plate(name)?.image, d = drawing(name), s = d.strip!;
    if (image == null || _left) return;
    final i = (seconds * 12).floor() % s.frames, w = image.width / s.cols, h = image.height / (s.frames / s.cols).ceil(), b = s.box;
    // Its grey is how bright it is: that becomes alpha, and white where it is brightest.
    List<double> light(double v) => [(1 - v) * 2, 0, 0, 0, (v - (1 - v) * 1.2) * 255];
    c.drawImageRect(
      image,
      Rect.fromLTWH(i % s.cols * w, i ~/ s.cols * h, w, h).deflate(.5),
      Rect.fromLTWH(clip.left + b.left * clip.width, clip.top + b.top * clip.height, b.width * clip.width, b.height * clip.height),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = ColorFilter.matrix([...light(color.r), ...light(color.g), ...light(color.b), bright, 0, 0, 0, 0]),
    );
  }

  /// Writes into a slot of a picture that was drawn into [to]. It starts at the size of the old word, shrinks until it
  /// fits the room, and breaks where the slot has more than one line. Answers how wide it became, or null when it would
  /// be too small to read and was left out.
  double? write(Canvas c, String name, String key, String text, Rect to, {Color? color, TextStyle? style, double least = 5, double? most, bool upper = false}) {
    final (s, at, free) = _slot(name, key, to);
    return letter(c, upper ? text.toUpperCase() : text, at & Size.zero, size: min(most ?? double.infinity, s.size * to.height), room: free.size, color: color ?? s.color ?? const Color(0xFF251D16), align: s.align, turn: s.turn, lines: s.lines, style: style, least: least);
  }

  /// How high the capitals of [text] would be in that slot.
  double tall(String name, String key, String text, Rect to, {TextStyle? style, bool upper = false}) {
    final (s, _, free) = _slot(name, key, to);
    return _setIn(upper ? text.toUpperCase() : text, size: s.size * to.height, room: free.size, color: const Color(0xFF251D16), align: s.align, lines: s.lines, style: style).$2;
  }

  (ArtSlot, Offset, Rect) _slot(String name, String key, Rect to) {
    final s = slots(name)[key]!;
    Rect at(Rect r) => Rect.fromLTWH(to.left + r.left * to.width, to.top + r.top * to.height, r.width * to.width, r.height * to.height);
    final box = at(s.box), room = at(s.room);
    // A word that stood on the left stays there and grows to the right.
    final free = switch (s.align) {
      TextAlign.left => Rect.fromLTRB(box.left, room.top, room.right, room.bottom),
      TextAlign.right => Rect.fromLTRB(room.left, room.top, box.right, room.bottom),
      _ => Rect.fromCenter(center: box.center, width: 2 * min(box.center.dx - room.left, room.right - box.center.dx), height: room.height),
    };
    return (s, Offset(free.center.dx, s.lines > 1 ? room.center.dy : box.center.dy), free);
  }
}

final _set = <(String, TextStyle, double, double, int, TextAlign), (TextPainter, double)>{};

/// Letters round the middle of [at], with capitals [size] high, made smaller until they fit into [room]. They are set
/// once and kept. Answers their width, or null when they would be smaller than [least] and were left out.
double? letter(Canvas c, String text, Rect at, {required double size, required Size room, required Color color, TextAlign align = TextAlign.center, double turn = 0, int lines = 1, TextStyle? style, double least = 5}) {
  if (text.isEmpty || room.width <= 0) return 0;
  final (painter, cap) = _setIn(text, size: size, room: room, color: color, align: align, lines: lines, style: style);
  if (cap < least * .7) return null;
  final x = switch (align) { TextAlign.left => -room.width / 2, TextAlign.right => room.width / 2 - painter.width, _ => -painter.width / 2 };
  c
    ..save()
    ..translate(at.center.dx, at.center.dy)
    ..rotate(turn);
  painter.paint(c, Offset(x, -painter.height / 2));
  c.restore();
  return painter.width;
}

/// The letters as large as they can be there, and how high their capitals are.
(TextPainter, double) _setIn(String text, {required double size, required Size room, required Color color, TextAlign align = TextAlign.center, int lines = 1, TextStyle? style}) {
  final look = (style ?? T.titleS).copyWith(color: color, letterSpacing: style?.letterSpacing ?? 0, height: 1.02, fontFamilyFallback: const ['Reddit Sans', 'Literata', ...T.letters]);
  final wide = (room.width * 2).floor() / 2, tall = (size * 4).round() / 4, key = (text, look, tall, wide, lines, align);
  final (painter, cap) = _set.remove(key) ??
      () {
        // A capital of Reddit Sans is seven tenths of its size.
        TextPainter at(double px) => TextPainter(text: TextSpan(text: text, style: look.copyWith(fontSize: px, letterSpacing: look.letterSpacing! * px / 14)), textAlign: align, textDirection: TextDirection.ltr, maxLines: lines)..layout(maxWidth: lines > 1 ? wide : double.infinity);
        var px = tall / .7, p = at(px);
        for (var i = 0; i < 40 && (p.width > wide || p.height > room.height * (lines > 1 ? 1 : 1.5) || p.didExceedMaxLines || (lines > 1 && _splits(p, text))); i++) {
          px *= lines > 1 || p.width <= wide ? .94 : max(.5, wide / p.width * .995);
          p.dispose();
          p = at(px);
        }
        return (p, px * .7);
      }();
  if (_set.length > 60) _set.remove(_set.keys.first)!.$1.dispose();
  return _set[key] = (painter, cap);
}

/// Whether a line break fell into the middle of a word.
bool _splits(TextPainter p, String text) {
  for (var i = 0;;) {
    final end = p.getLineBoundary(TextPosition(offset: i)).end;
    if (end >= text.length || end <= i) return false;
    if (text[end - 1] != ' ' && text[end] != ' ' && text[end].codeUnitAt(0) < 0x2E80) return true;
    i = end + (text[end] == ' ' ? 1 : 0);
  }
}

/// Holds the pictures of a control while it is on the page. They are decoded after its first frame; until all of them
/// are there [art] is null and nothing is drawn, so nothing waits and nothing appears in pieces.
mixin Painted<W extends StatefulWidget> on FxControl<W> {
  ArtBook get book;

  /// All that it may draw, by the names of the list. Kept short, because each one lies in memory.
  List<String> get pictures;

  Art? _shown, _next;

  /// The pictures, once they are all there.
  Art? get art => _shown;

  /// They have just arrived for the first time.
  void arrived() {}

  @override
  void initState() {
    super.initState();
    final now = book.hold(pictures, role);
    if (now.ready) {
      _shown = now;
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? arrived() : null);
    } else {
      _next = now;
      WidgetsBinding.instance.addPostFrameCallback((_) => _fetch(now));
    }
  }

  // The old pictures stay until the new ones can take their place.
  Future<void> _fetch(Art now) async {
    if (!mounted || _next != now) return;
    if (!now.ready) await now.load();
    if (!mounted || _next != now) return;
    final first = _shown == null;
    _shown?.leave();
    _shown = now;
    _next = null;
    if (first) arrived();
    wake();
  }

  @override
  void didUpdateWidget(W old) {
    super.didUpdateWidget(old);
    refresh();
  }

  /// Looks at [role] and [pictures] again. A control that wants others now without new data calls it itself.
  void refresh() {
    final last = _next ?? _shown!;
    if (last.role == role && _same(last.names, pictures)) return;
    _next?.leave();
    _next = null;
    final now = book.hold(pictures, role);
    if (now.ready) {
      _shown?.leave();
      _shown = now;
      return;
    }
    _next = now;
    _fetch(now);
  }

  static bool _same(List<String> a, List<String> b) => a.length == b.length && a.indexed.every((e) => e.$2 == b[e.$1]);

  @override
  void dispose() {
    _next?.leave();
    _shown?.leave();
    super.dispose();
  }
}
