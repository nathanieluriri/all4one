import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:all4one/buddy/buddy.dart';
import 'package:all4one/motion/art.dart';
import 'package:all4one/motion/control.dart';
import 'package:all4one/motion/controls.dart';
import 'package:all4one/motion/film.dart';
import 'package:all4one/motion/fx.dart';
import 'package:all4one/motion/stage.dart';
import 'package:all4one/motion/style.dart';
import 'package:all4one/motion/words.dart';
import 'package:all4one/theme/tokens.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'motion_pieces.dart';

/// Films controls at their chosen moments and lays the pictures side by side. Started by tool/motion_sheet.sh.
void main() {
  final env = Platform.environment, ids = (env['SHEET'] ?? '').split(',').where((s) => s.isNotEmpty);
  List<String> list(String key, String or) => (env[key] ?? or).split(',');
  final themes = list('THEME', 'dark'), roles = list('ROLE', 'read'), langs = list('WORDS', 'en'), strengths = list('STRENGTH', 'normal');
  final at = env['AT']?.split(',').map(double.parse).toList(), dpr = double.parse(env['DPR'] ?? '1.5');
  final buddy = env['BUDDY'] == null ? null : Species.values.byName(env['BUDDY']!);
  final taps = env['TAPS']?.trim().split(RegExp(r'\s*;\s*')).map((s) => s.split(' ').map(double.parse).toList());
  Control pressed(Control c) {
    final f = c.film!;
    if (taps == null) return c;
    return Control(c.style, c.name, words: c.words, skins: c.skins, leave: c.leave, film: Film(f.data, acts: [for (final p in taps) ...tap(p[0], x: p[1], y: p[2], hold: .05)], shots: f.shots, size: f.size, width: f.width, start: f.start, pose: f.pose, show: f.show));
  }

  final wanted = [
    for (final c in controls.values) if (c.ready && c.film != null && ids.any((i) => i == c.style.name || i == c.id)) pressed(c),
    for (final c in pieceControls) if (ids.any((i) => i == 'fx' || i == 'fx.${c.name}')) c,
  ];

  testWidgets('sheet', (t) async {
    expect(wanted, isNotEmpty, reason: 'nothing is built under $ids');
    await t.runAsync(() async {
      for (final f in jsonDecode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>) {
        final load = FontLoader(f['family'] as String);
        for (final a in f['fonts'] as List<dynamic>) {
          load.addFont(rootBundle.load(a['asset'] as String));
        }
        await load.load();
      }
      for (final l in langs) {
        await Words.load(l);
      }
    });
    final rows = <(String, List<(double, ui.Image)>, Size)>[], cost = StringBuffer();
    for (final c in wanted) {
      for (final theme in themes) {
        for (final role in roles) {
          for (final lang in langs) {
            for (final s in strengths) {
              final film = c.film!, key = GlobalKey<FilmPageState>(), shot = GlobalKey(), colors = switch (theme) { 'light' => A4Colors.day, 'black' => A4Colors.black, _ => A4Colors.night };
              Words.use(lang);
              await t.runAsync(() => buddyShelf.need(buddy ?? Species.silk));
              t.platformDispatcher.textScaleFactorTestValue = double.parse(env['TEXT'] ?? '1');
              t.view
                ..physicalSize = film.size * dpr
                ..devicePixelRatio = dpr;
              await t.pumpWidget(RepaintBoundary(key: shot, child: FilmPage(c, key: key, colors: colors, role: FxRole.values.byName(role), seed: int.parse(env['SEED'] ?? '7'), look: MotionLook(words: lang, strength: Strength.values.byName(s), places: {for (final p in c.places) p: c.id}))));
              await t.runAsync(ArtBook.settled);
              if (buddy != null) key.currentState!.toy.index = buddy.index;
              await t.pump();
              final pictures = <(double, ui.Image)>[];
              FxPainter.cost.reset();
              var frames = 0;
              for (final m in at ?? film.shots) {
                while (key.currentState!.film.t < m - 1e-6) {
                  key.currentState!.film.step(1 / 60);
                  await t.pump(const Duration(microseconds: 16667));
                  if (ArtBook.busy) await t.runAsync(ArtBook.settled);
                  frames++;
                }
                pictures.add((m, (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImageSync(pixelRatio: dpr)));
              }
              if (frames > 0) cost.writeln('${c.id} $theme $role $s: painting took ${(FxPainter.cost.elapsedMicroseconds / frames / 1000).toStringAsFixed(2)} ms a frame');
              rows.add(([c.name, if (themes.length > 1) theme, if (roles.length > 1) role, if (langs.length > 1) lang, if (strengths.length > 1) s].join(' '), pictures, film.size * dpr));
              await t.pumpWidget(const SizedBox());
              await t.pump(const Duration(seconds: 3));
            }
          }
        }
      }
    }
    const left = 150.0, gap = 6.0, head = 20.0;
    if (double.tryParse(env['WIDE'] ?? '') case final wide?) {
      final all = [...rows];
      rows.clear();
      for (final (name, pictures, size) in all) {
        final n = ((wide - left) / (size.width + gap)).floor().clamp(1, 99);
        for (var i = 0; i < pictures.length; i += n) {
          rows.add((i == 0 ? name : '', pictures.skip(i).take(n).toList(), size));
        }
      }
    }
    final wide = rows.map((r) => left + (r.$3.width + gap) * r.$2.length).reduce((a, b) => a > b ? a : b), high = rows.fold(0.0, (h, r) => h + r.$3.height + head + gap);
    final record = ui.PictureRecorder(), canvas = Canvas(record)..drawColor(const Color(0xFF3A3648), BlendMode.src);
    void say(String text, Offset at, double size) => (TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: text, style: TextStyle(fontFamily: 'Reddit Sans', fontSize: size, color: const Color(0xFFF2F1F6))))..layout(maxWidth: left - 12)).paint(canvas, at);
    var y = gap;
    for (final (name, pictures, size) in rows) {
      say(name, Offset(8, y + head + size.height / 2 - 12), 17);
      for (final (i, (m, image)) in pictures.indexed) {
        final x = left + i * (size.width + gap);
        say('${m.toStringAsFixed(2)} s', Offset(x + 2, y + 1), 13);
        canvas.drawImage(image, Offset(x, y + head), Paint());
      }
      y += size.height + head + gap;
    }
    await t.runAsync(() async {
      final image = await record.endRecording().toImage(wide.ceil(), high.ceil()), out = File(env['OUT'] ?? '/tmp/sheet.png');
      out.parent.createSync(recursive: true);
      out.writeAsBytesSync((await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      stdout.writeln('$cost${out.path} ${image.width}x${image.height}');
    });
  }, skip: ids.isEmpty);
}
