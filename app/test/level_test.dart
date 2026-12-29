import 'dart:math';
import 'dart:typed_data';

import 'package:all4one/audio/level.dart';
import 'package:flutter_test/flutter_test.dart';

/// Two seconds of a buzz with pauses, and a click where [peak] is.
Float32List buzz(double loud, int rate, {double peak = 0}) => Float32List.fromList([
      for (var i = 0; i < rate * 2; i++)
        if (i == rate && peak > 0) peak else (i ~/ (rate ~/ 4)).isEven ? loud * sin(i * 440 * 2 * pi / rate) : 0,
    ]);

void main() {
  test('loudness is measured the way everybody does', () {
    // A sine of full height at 997 Hz is -3.01 LUFS.
    for (final rate in [24000, 44100]) {
      final x = Float32List.fromList([for (var i = 0; i < rate; i++) sin(i * 997 * 2 * pi / rate)]);
      expect(loudnessOf(x, rate), closeTo(-3.01, .1));
    }
    expect(loudnessOf(Float32List(24000), 24000), isNull);
    expect(levelled(Float32List(100), 24000), Float32List(100));
  });

  test('quiet and loud speech end at one loudness, and no peak is cut off', () {
    for (final (loud, rate) in const [(.02, 24000), (.1, 24000), (.9, 44100), (1.4, 24000)]) {
      final y = levelled(buzz(loud, rate), rate);
      expect(loudnessOf(y, rate), closeTo(loudness, .3), reason: '$loud');
    }
    final y = levelled(buzz(.05, 24000, peak: .9), 24000), top = y.map((s) => s.abs()).reduce(max);
    expect(top, lessThanOrEqualTo(.8901));
    expect(y.where((s) => s.abs() >= .889).length, lessThan(3), reason: 'pressed, not cut');
    // The sound around the click is turned down in good time, without a step.
    for (var i = 1; i < y.length; i++) {
      if ((i - 24000).abs() > 1) expect((y[i] - y[i - 1]).abs(), lessThan(.08));
    }
  });
}
