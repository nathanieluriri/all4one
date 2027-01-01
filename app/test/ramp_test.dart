import 'package:all4one/motion/pixel/paint.dart';
import 'package:flutter_test/flutter_test.dart';

Future<List<int>> seen(void Function(Soft s) draw) async {
  final i = Soft.layer(64, 64, draw), bytes = (await i.toByteData())!.buffer.asUint8List().toList();
  i.dispose();
  return bytes;
}

void main() {
  testWidgets('light from the chip looks like a gradient', (t) async {
    final runs = <(String, List<int>, List<double>)>[
      ('two', [0xFFFFA054, 0x00FFA054], [0, 1]),
      ('three, uneven', [0xFF102040, 0x80FF6020, 0xFF40FF80], [0, .3, 1]),
      ('a hard edge', [0xFFFFFFFF, 0xFFFFFFFF, 0xFF000000, 0xFF000000], [0, .5, .5, 1]),
      ('not from the start', [0xFF2040FF, 0x40FF2040], [.25, .75]),
    ];
    await t.runAsync(() async {
      Future<List<List<int>>> all() async => [
            for (final (_, colors, stops) in runs) ...[
              await seen((s) => s.rc(0, 0, 64, 64, s.lin(8, 4, 50, 40, colors, stops))),
              await seen((s) => s.ell(32, 32, 30, 20, s.rad(30, 34, 24, colors, stops))),
              await seen((s) => s.group(() {
                    s.c.translate(10, 6);
                    s.c.scale(.7, 1.2);
                    s.rc(0, 0, 64, 40, s.rad(30, 20, 18, colors, stops));
                  })),
            ],
          ];
      final before = Ramp.textures, old = await all();
      expect(Ramp.textures - before, runs.length * 3);
      await Ramp.ready();
      final now = Ramp.textures, chip = await all();
      expect(Ramp.textures, now);
      for (var i = 0; i < old.length; i++) {
        var most = 0, sum = 0;
        for (var k = 0; k < old[i].length; k++) {
          final d = (old[i][k] - chip[i][k]).abs();
          sum += d;
          if (d > most) most = d;
        }
        expect(sum / old[i].length, lessThan(1), reason: '${runs[i ~/ 3].$1}, ${i % 3}, at most $most');
        expect(old[i].any((v) => v != 0), isTrue);
      }
    });
  });
}
