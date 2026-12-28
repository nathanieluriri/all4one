import 'dart:typed_data';

import 'package:all4one/reader/comic_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  PageScan draw(List<(int, int, int, int)> boxes) {
    final g = Uint8List(200 * 300)..fillRange(0, 60000, 240);
    for (final (x0, y0, x1, y1) in boxes) {
      for (var y = y0; y < y1; y++) {
        g.fillRange(y * 200 + x0, y * 200 + x1, 60);
      }
    }
    return PageScan(g, 200, 300);
  }

  final page = draw([(30, 40, 170, 100), (30, 110, 95, 200), (105, 110, 170, 200), (30, 210, 170, 260)]);

  test('blank borders are trimmed, with a little room left', () {
    final c = page.crop;
    expect(c.left, closeTo(.135, .01));
    expect(c.right, closeTo(.865, .01));
    expect(c.top, closeTo(37 / 300, .01));
  });

  test('panels come in reading order, both ways', () {
    expect(page.panels(rtl: false).map((r) => (r.left * 200).round()), [30, 30, 105, 30]);
    expect(page.panels(rtl: true).map((r) => (r.left * 200).round()), [30, 105, 30, 30]);
  });

  test('a page with one picture has nothing to step through', () {
    expect(draw([(10, 10, 190, 290)]).panels(rtl: false), hasLength(1));
    expect(draw([]).crop.width, 1);
  });
}
