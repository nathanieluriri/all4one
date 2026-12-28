import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Finds the edges and the panels of a comic page from a small grey copy.
class PageScan {
  PageScan(this.grey, this.w, this.h) : paper = _paper(grey, w, h);
  final Uint8List grey;
  final int w, h, paper;

  static Future<PageScan> of(ui.Image image) async {
    final k = min(1.0, 360 / image.width);
    final w = max(1, (image.width * k).round()), h = max(1, (image.height * k).round());
    final rec = ui.PictureRecorder();
    ui.Canvas(rec).drawImageRect(image, ui.Offset.zero & ui.Size(image.width.toDouble(), image.height.toDouble()), ui.Offset.zero & ui.Size(w.toDouble(), h.toDouble()),
        ui.Paint()..filterQuality = ui.FilterQuality.medium);
    final pic = rec.endRecording();
    final small = await pic.toImage(w, h);
    pic.dispose();
    final data = (await small.toByteData())!.buffer.asUint8List();
    small.dispose();
    final grey = Uint8List(w * h);
    for (var i = 0; i < grey.length; i++) {
      grey[i] = (data[i * 4] * 77 + data[i * 4 + 1] * 151 + data[i * 4 + 2] * 28) >> 8;
    }
    return PageScan(grey, w, h);
  }

  /// The most common shade along the edges.
  static int _paper(Uint8List g, int w, int h) {
    final seen = List.filled(32, 0);
    void add(int x, int y) => seen[g[y * w + x] >> 3]++;
    for (final d in [1, 2]) {
      if (w <= d * 2 || h <= d * 2) continue;
      for (var x = 0; x < w; x++) {
        add(x, d);
        add(x, h - 1 - d);
      }
      for (var y = 0; y < h; y++) {
        add(d, y);
        add(w - 1 - d, y);
      }
    }
    var best = 31;
    for (var i = 0; i < 32; i++) {
      if (seen[i] > seen[best]) best = i;
    }
    return best * 8 + 4;
  }

  bool _blank(int x, int y) => (grey[y * w + x] - paper).abs() < 26;

  double _row(int y, int x0, int x1) {
    var n = 0;
    for (var x = x0; x < x1; x++) {
      if (_blank(x, y)) n++;
    }
    return n / max(1, x1 - x0);
  }

  double _col(int x, int y0, int y1) {
    var n = 0;
    for (var y = y0; y < y1; y++) {
      if (_blank(x, y)) n++;
    }
    return n / max(1, y1 - y0);
  }

  /// The page without its blank edges, as parts of the whole.
  late final ui.Rect crop = () {
    const clear = .995, most = .28;
    var t = 0, b = h, l = 0, r = w;
    while (t < h * most && _row(t, 0, w) > clear) {
      t++;
    }
    while (b > h * (1 - most) && _row(b - 1, 0, w) > clear) {
      b--;
    }
    while (l < w * most && _col(l, t, b) > clear) {
      l++;
    }
    while (r > w * (1 - most) && _col(r - 1, t, b) > clear) {
      r--;
    }
    if (t >= h * most && b <= h * (1 - most)) return const ui.Rect.fromLTWH(0, 0, 1, 1);
    const pad = 3;
    return ui.Rect.fromLTRB(max(0, l - pad) / w, max(0, t - pad) / h, min(w, r + pad) / w, min(h, b + pad) / h);
  }();

  /// Panels in reading order. One panel means there is nothing to step through.
  List<ui.Rect> panels({required bool rtl}) {
    final out = <ui.Rect>[];
    void cut(int x0, int y0, int x1, int y1, int depth) {
      while (y0 < y1 && _row(y0, x0, x1) > .985) {
        y0++;
      }
      while (y1 > y0 && _row(y1 - 1, x0, x1) > .985) {
        y1--;
      }
      while (x0 < x1 && _col(x0, y0, y1) > .985) {
        x0++;
      }
      while (x1 > x0 && _col(x1 - 1, y0, y1) > .985) {
        x1--;
      }
      if (x1 - x0 < w * .08 || y1 - y0 < h * .05 || (x1 - x0) * (y1 - y0) < w * h * .012) return;
      if (depth < 7) {
        final rows = _gaps(y0, y1, max(2, (h * .005).round()), (y) => _row(y, x0, x1) > .985);
        if (rows.length > 1) {
          for (final (a, b) in rows) {
            cut(x0, a, x1, b, depth + 1);
          }
          return;
        }
        final cols = _gaps(x0, x1, max(2, (w * .006).round()), (x) => _col(x, y0, y1) > .985);
        if (cols.length > 1) {
          for (final (a, b) in rtl ? cols.reversed : cols) {
            cut(a, y0, b, y1, depth + 1);
          }
          return;
        }
      }
      out.add(ui.Rect.fromLTRB(x0 / w, y0 / h, x1 / w, y1 / h));
    }

    cut(0, 0, w, h, 0);
    if (out.length < 2 || out.length > 24) return const [ui.Rect.fromLTWH(0, 0, 1, 1)];
    return out;
  }

  static List<(int, int)> _gaps(int from, int to, int least, bool Function(int) blank) {
    final out = <(int, int)>[];
    var start = from, run = 0;
    for (var i = from; i < to; i++) {
      if (blank(i)) {
        run++;
        continue;
      }
      if (run >= least && i - run > start) {
        out.add((start, i - run));
        start = i;
      }
      run = 0;
    }
    out.add((start, to));
    return out;
  }
}
