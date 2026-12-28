import 'dart:io';
import 'dart:ui' as ui;

import 'package:all4one/buddy/buddy.dart';
import 'package:all4one/theme/tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('planted feet keep still between steps and never cross the ink', () {
    for (final s in [Species.silk, Species.pip]) {
      final w = Walker(s)..scale = 1;
      w.ink = (x, {required above}) => above ? 82.0 : 118.0;
      w.place(const Offset(100, 100));
      var still = 0;
      List<Offset> feet() => [for (final f in w.pose.feet) f + w.at];
      var last = feet();
      for (var i = 0; i < 240; i++) {
        w.step(1 / 60, Offset(100 + i * 1.2, 100));
        final now = feet();
        for (var k = 0; k < now.length; k++) {
          if ((now[k] - last[k]).distance < .01) still++;
          expect(now[k].dy, inInclusiveRange(84.9, 115.1));
        }
        last = now;
      }
      expect(still, greaterThan(240));
      expect((w.at.dx - 386).abs(), lessThan(14));
    }
  });

  test('draws', () async {
    final out = Platform.environment['A4_PICTURE'];
    if (out == null) return;
    final rec = ui.PictureRecorder(), c = Canvas(rec);
    c.drawRect(const Rect.fromLTWH(0, 0, 1200, 900), Paint()..color = A4Colors.night.canvas);
    for (final (i, s) in Species.values.indexed) {
      for (var k = 0; k < 3; k++) {
        c
          ..save()
          ..translate(200 + k * 400, 90 + i * 170)
          ..scale(4);
        final p = Pose(s, rail: s == Species.silk && k == 2)
          ..time = k * .4
          ..travel = k * 5
          ..moving = k / 2;
        paintBuddy(c, p, A4Colors.night, ring: k == 2 ? A4Colors.night.canvas : null);
        c.restore();
      }
    }
    final img = await rec.endRecording().toImage(1200, 900);
    File(out).writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
  });
}
