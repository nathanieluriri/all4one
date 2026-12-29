import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'fx.dart';
import 'stage.dart';

/// Light with an edge, light with an ink edge, dots, or the bare letters.
enum WordLook { solid, hollow, dotted, plain }

/// The sound words of one language, drawn shapes made by tool/words.py.
abstract final class Words {
  static const codes = ['en', 'pcm', 'yo', 'ig', 'ha', 'sw', 'fr', 'es', 'pt', 'de', 'id', 'ja'];
  static final _books = <String, Map<String, Word>>{};
  static final _coming = <String, Future<void>>{};
  static String code = 'en';

  /// Takes the words of [lang] from now on, or the English ones where there are none.
  static Future<void> use(String lang) {
    code = codes.contains(lang) ? lang : 'en';
    return load(code);
  }

  static Future<void> load(String lang) => _coming[lang] ??= rootBundle.load('assets/words/$lang.bin').then((d) => _books[lang] = _parse(lang, d));

  static Iterable<String> get names => _books[code]?.keys ?? const [];
  static Word? of(String name, [String? lang]) => _books[lang ?? code]?[name];

  static Map<String, Word> _parse(String lang, ByteData d) {
    final all = <String, Word>{};
    for (var i = 0; i < d.lengthInBytes;) {
      final n = d.getUint8(i), key = String.fromCharCodes([for (var k = 0; k < n; k++) d.getUint8(i + 1 + k)]);
      i += n + 1;
      final w = d.getUint16(i), h = d.getUint16(i + 2), was = d.getUint16(i + 4), long = d.getUint16(i + 6);
      i += 8;
      all[key] = Word._('$lang.$key', Size(w.toDouble(), h.toDouble()), was / h, ByteData.sublistView(d, i, i + long));
      i += long;
    }
    return all;
  }
}

/// A brushed word.
class Word {
  Word._(this.id, this.size, this._tall, this._line);
  final String id;
  final Size size;

  /// How much taller the Japanese word is at the same width.
  final double _tall;
  final ByteData _line;

  /// How every word jumps out.
  static final pop = SpringSimulation(const SpringDescription(mass: 1, stiffness: 520, damping: 17), .2, 1, 0);

  late final Path path = _read();

  Path _read() {
    final path = Path();
    var i = 0, x = 0.0, y = 0.0, sx = 0.0, sy = 0.0;
    double step() {
      final v = _line.getInt8(i++);
      if (v != -128) return v.toDouble();
      i += 2;
      return _line.getInt16(i - 2).toDouble();
    }

    while (i < _line.lengthInBytes) {
      final head = _line.getUint8(i++);
      for (var n = head >> 2; n > 0; n--) {
        switch (head & 3) {
          case 0:
            path.moveTo(sx = x += step(), sy = y += step());
          case 1:
            path.lineTo(x += step(), y += step());
          case 2:
            final a = x + step(), b = y + step(), c = x + step(), d = y + step();
            path.cubicTo(a, b, c, d, x += step(), y += step());
          default:
            path.close();
            x = sx;
            y = sy;
        }
      }
    }
    return path;
  }

  /// The width to draw it at, so that it weighs as much as the Japanese word that was [wide], and its middle, moved so
  /// that all of it is on the screen.
  (double, Offset) fit(double wide, Offset mid, double lean) {
    var w = wide * sqrt(_tall).clamp(1.0, 1.45);
    final screen = stage.size, safe = stage.safe;
    if (screen.isEmpty) return (w, mid);
    // With its edge, and the moment when it is larger than it stays.
    Size box(double w) => Size((w * cos(lean).abs() + w * size.aspectInverse * sin(lean).abs()) * 1.14, (w * size.aspectInverse * cos(lean).abs() + w * sin(lean).abs()) * 1.14);
    var b = box(w);
    if (b.width > screen.width - 12) b = box(w *= (screen.width - 12) / b.width);
    double keep(double v, double half, double from, double to) => to - from < half * 2 ? (from + to) / 2 : v.clamp(from + half, to - half);
    return (w, Offset(keep(mid.dx, b.width / 2, 6, screen.width - 6), keep(mid.dy, b.height / 2, safe.top + 4, screen.height - safe.bottom - 4)));
  }

  static final _dots = Paint()
    ..strokeWidth = 10.4
    ..strokeCap = StrokeCap.round;

  void _draw(Canvas c, FxColors p, WordLook look) {
    // A wide line round a small drop leaves a ring of air inside, so a second one half as wide fills it.
    for (final wide in const [.072, .036]) {
      if (look == WordLook.solid) c.drawPath(path, pen(p.edge, size.width * wide));
      if (look == WordLook.hollow || look == WordLook.dotted) c.drawPath(path, pen(p.ink, size.width * wide));
    }
    c.drawPath(path, flat(look == WordLook.solid || look == WordLook.plain ? p.word : p.fill));
    if (look != WordLook.dotted) return;
    c
      ..clipPath(path)
      ..drawRawPoints(
        ui.PointMode.points,
        Float32List.fromList([
          for (var y = 0; y <= size.height; y += 22)
            for (var x = y % 44 / 4; x <= size.width; x += 22) ...[x, y.toDouble()],
        ]),
        _dots..color = p.ink,
      );
  }

  // A stroke this wide along so many curves costs more than all the rest, so each word is drawn once and then moved as
  // a picture. Only the last few are kept.
  static final _baked = <(String, FxColors, WordLook, int), ui.Image>{};
  static const _pad = 24.0;

  (String, FxColors, WordLook, int) _key(double width, FxColors p, WordLook look) => (id, p, look, (width * stage.dpr * 1.1 / 64).ceil() * 64);

  /// Draws it ahead of the frame that shows it.
  ui.Image warm(double width, FxColors p, [WordLook look = WordLook.solid]) {
    final key = _key(width, p, look), had = _baked.remove(key);
    if (had != null) return _baked[key] = had;
    if (_baked.length > 7) _baked.remove(_baked.keys.first)!.dispose();
    final s = key.$4 / size.width, record = ui.PictureRecorder();
    _draw(
        Canvas(record)
          ..scale(s)
          ..translate(_pad, _pad),
        p,
        look);
    final picture = record.endRecording(), image = picture.toImageSync(((size.width + _pad * 2) * s).ceil(), ((size.height + _pad * 2) * s).ceil());
    picture.dispose();
    return _baked[key] = image;
  }

  /// Paints it round the origin at [grown] of [width].
  void paint(Canvas c, double width, double grown, FxColors p, [WordLook look = WordLook.solid]) {
    final image = warm(width, p, look), s = width * grown / size.width;
    c.drawImageRect(image, Offset.zero & Size(image.width.toDouble(), image.height.toDouble()), Rect.fromCenter(center: Offset.zero, width: (size.width + _pad * 2) * s, height: (size.height + _pad * 2) * s), Paint()..filterQuality = FilterQuality.medium);
  }
}

extension on Size {
  double get aspectInverse => height / width;
}
