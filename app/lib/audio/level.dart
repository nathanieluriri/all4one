import 'dart:math';
import 'dart:typed_data';

/// How loud every voice is made, in LUFS, and the highest peak that is left.
const loudness = -18.0, _top = .89;

/// Brings speech to [loudness], so one voice is not louder than the next. Peaks that would stand out are pressed
/// down softly, and nothing is ever cut off.
Float32List levelled(Float32List x, int rate) {
  final now = loudnessOf(x, rate);
  if (now == null) return x;
  final gain = pow(10, (loudness - now).clamp(-24, 24) / 20).toDouble(), out = Float32List(x.length);
  // Each peak is known this much before it comes.
  final ahead = max(1, rate ~/ 200), back = exp(-1 / (rate * .06));
  final need = Float64List(x.length + ahead)..fillRange(0, x.length + ahead, 1);
  for (var i = 0; i < x.length; i++) {
    final v = x[i].abs() * gain;
    if (v > _top) need[i] = _top / v;
  }
  var held = 1.0;
  final least = _slide(need, ahead);
  final sum = Float64List(ahead)..fillRange(0, ahead, 1);
  var total = ahead.toDouble();
  for (var i = 0; i < x.length; i++) {
    held = min(least[i], 1 - (1 - held) * back);
    total += held - sum[i % ahead];
    sum[i % ahead] = held;
    out[i] = (x[i] * gain * total / ahead).clamp(-_top, _top);
  }
  return out;
}

/// The least of the next [n] values.
Float64List _slide(Float64List x, int n) {
  final out = Float64List(x.length), at = <int>[];
  var head = 0;
  for (var i = x.length - 1; i >= 0; i--) {
    while (at.length > head && x[at.last] >= x[i]) {
      at.removeLast();
    }
    at.add(i);
    if (at[head] >= i + n) head++;
    out[i] = x[at[head]];
  }
  return out;
}

/// The loudness of speech the way ITU-R BS.1770 hears it, without its pauses. Null for silence.
double? loudnessOf(Float32List x, int rate) {
  // A shelf that lifts what lies above 1.7 kHz, then a filter that takes the rumble away.
  final k = tan(pi * 1681.974450955533 / rate), vh = pow(10, 3.999843853973347 / 20).toDouble(), vb = pow(vh, .4996667741545416).toDouble(), a0 = 1 + k / .7071752369554196 + k * k;
  final b = [(vh + vb * k / .7071752369554196 + k * k) / a0, 2 * (k * k - vh) / a0, (vh - vb * k / .7071752369554196 + k * k) / a0], a1 = 2 * (k * k - 1) / a0, a2 = (1 - k / .7071752369554196 + k * k) / a0;
  final h = tan(pi * 38.13547087602444 / rate), c0 = 1 + h / .5003270373238773 + h * h, c1 = 2 * (h * h - 1) / c0, c2 = (1 - h / .5003270373238773 + h * h) / c0;
  var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0, z1 = 0.0, z2 = 0.0;
  final step = rate ~/ 20, parts = <double>[];
  var sum = 0.0;
  for (var i = 0; i < x.length; i++) {
    final v = x[i], y = b[0] * v + b[1] * x1 + b[2] * x2 - a1 * y1 - a2 * y2, z = y - 2 * y1 + y2 - c1 * z1 - c2 * z2;
    x2 = x1;
    x1 = v;
    y2 = y1;
    y1 = y;
    z2 = z1;
    z1 = z;
    sum += z * z;
    if ((i + 1) % step == 0) {
      parts.add(sum / step);
      sum = 0;
    }
  }
  double? mean(double over) {
    final loud = parts.where((p) => p > over);
    return loud.isEmpty ? null : loud.reduce((a, b) => a + b) / loud.length;
  }

  final all = mean(1e-7), speech = all == null ? null : mean(all / 10);
  return speech == null ? null : -.691 + 10 * log(speech) / ln10;
}
