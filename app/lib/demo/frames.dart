import 'dart:async';
import 'dart:io';
import 'package:flutter/scheduler.dart';

/// Prints how long frames take, for measuring before and after a change.
void measureFrames() {
  final build = <int>[], raster = <int>[];
  final from = int.parse(Platform.environment['A4_FRAMES'] ?? '0');
  if (from == 0) return;
  Timer(Duration(seconds: from), () {
    SchedulerBinding.instance.addTimingsCallback((t) {
      for (final f in t) {
        build.add(f.buildDuration.inMicroseconds);
        raster.add(f.rasterDuration.inMicroseconds);
      }
    });
    Timer(const Duration(seconds: 12), () {
      String line(List<int> l) {
        if (l.isEmpty) return 'none';
        l.sort();
        return 'mean ${(l.reduce((a, b) => a + b) / l.length / 1000).toStringAsFixed(2)} p90 ${(l[l.length * 9 ~/ 10] / 1000).toStringAsFixed(2)} p99 ${(l[l.length * 99 ~/ 100] / 1000).toStringAsFixed(2)}';
      }

      stdout.writeln('FRAMES ${build.length} build ${line(build)} raster ${line(raster)}');
      exit(0);
    });
  });
}
