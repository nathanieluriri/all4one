import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:all4one/buddy/buddy.dart';
import 'package:all4one/data/lang.dart';
import 'package:all4one/data/models.dart';
import 'package:all4one/main.dart';
import 'package:all4one/motion/stage.dart';
import 'package:all4one/motion/words.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/language_page.dart';
import 'package:all4one/ui/shell.dart' show goTo;
import 'package:all4one/ui/splash.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Started by tool/start_film.sh.
void main() {
  final many = Platform.environment['JOBS'];
  if (many == null) return _film(Platform.environment);
  for (final line in File(many).readAsLinesSync()) {
    _film({for (final [key, value] in line.split('\t').map((e) => [e.substring(0, e.indexOf('=')), e.substring(e.indexOf('=') + 1)])) key: value});
  }
}

void _film(Map<String, String> env) {
  final out = env['OUT'];
  final [go, ...rest] = (env['GO'] ?? 'welcome').split(':');
  final size = (env['SIZE'] ?? '390x844').split('x').map(double.parse).toList(), dpr = double.parse(env['DPR'] ?? '1.5');
  final at = env['AT']?.split(',').map(double.parse).toList(), long = double.parse(env['LONG'] ?? '${at?.last ?? 5}');
  final taps = [for (final x in (env['TAPS'] ?? '').split(';')) if (x.split('=') case [final s, final what]) (double.parse(s), what)];

  testWidgets('film', (t) async {
    final dir = Directory.systemTemp.createTempSync('a4start'), lang = env['SPEAK'] ?? 'en';
    await t.runAsync(() async {
      for (final f in jsonDecode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>) {
        final load = FontLoader(f['family'] as String);
        for (final a in f['fonts'] as List<dynamic>) {
          load.addFont(rootBundle.load(a['asset'] as String));
        }
        await load.load();
      }
      await Words.load(lang);
      for (final s in Species.values) {
        await buddyShelf.need(s);
      }
    });
    app = App.open(dir.path);
    final s = app.settings
      ..set('lang', lang)
      ..set('theme', env['THEME'] ?? 'dark')
      ..set('motion', env['MOTION'] != 'off')
      ..note('welcomePage', int.tryParse(rest.firstOrNull ?? ''));
    for (final e in (env['SET'] ?? '').split(',').where((e) => e.contains('='))) {
      final [key, value] = e.split('=');
      s.set(key, bool.tryParse(value) ?? num.tryParse(value) ?? value);
    }
    if (go == 'news' || go == 'library') {
      for (final (i, (title, art)) in const [('Moby-Dick', 'waves'), ('Frankenstein', 'peak'), ('Dracula', 'moon'), ('The Time Machine', 'dial'), ('Little Nemo', 'panels'), ('Winnie-the-Pooh', 'bear'), ('The Hound', 'eyes')].indexed) {
        app.lib.add(Item(id: '$i', kind: Kind.ebook, fmt: 'epub', title: title, author: '', addedAt: DateTime(2026))..extra = {'art': art});
      }
      s.note('welcomed', true);
    }
    if (go == 'library') s.note('newsSeen', 'x');
    await t.runAsync(() => Lang.use(s.lang));
    final phone = size[0] < 700;
    t.view
      ..physicalSize = Size(size[0], size[1]) * dpr
      ..devicePixelRatio = dpr
      ..padding = phone ? FakeViewPadding(top: 24 * dpr, bottom: 16 * dpr) : size[1] < 480 ? FakeViewPadding(left: 32 * dpr, top: 20 * dpr, bottom: 12 * dpr) : FakeViewPadding.zero;
    t.platformDispatcher.textScaleFactorTestValue = double.parse(env['TEXT'] ?? '1');
    if (env['MOTION'] == 'reduced') t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    stage.reset(7);
    final shot = GlobalKey();
    await t.pumpWidget(RepaintBoundary(key: shot, child: All4one(opening: go == 'first' ? Opening.full : Opening.none, welcome: go == 'welcome' || go == 'first')));
    await t.pump();
    if (go == 'language') goTo(const LanguagePage());

    final frames = Directory('${dir.path}/frames')..createSync(), pictures = <ui.Image>[], done = <(double, String)>{};
    ui.Image take() => (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImageSync(pixelRatio: dpr);
    Offset spot(String p) => switch (p.split(',').map(double.parse).toList()) { [final x, final y] => Offset(x, y), _ => throw ArgumentError(p) };
    TestGesture? finger;
    var lift = 0.0;
    for (var n = 0; n / 30 <= long + .001; n++) {
      final now = n / 30;
      if (finger != null && now >= lift) {
        await finger.up();
        finger = null;
      }
      for (final act in taps) {
        final (start, what) = act;
        if (start > now || !done.add(act)) continue;
        if (what.contains('>')) {
          final [a, b] = what.split('>').map(spot).toList();
          final g = await t.startGesture(a);
          for (var i = 1; i <= 10; i++) {
            await g.moveTo(Offset.lerp(a, b, i / 10)!);
            await t.pump(const Duration(milliseconds: 16));
          }
          await g.up();
        } else {
          final by = RegExp(r'^[\d.]+,[\d.]+$').hasMatch(what) ? null : find.text(what).evaluate().isNotEmpty ? find.text(what).last : find.bySemanticsLabel(RegExp('^${RegExp.escape(what)}')).last;
          finger = await t.startGesture(by == null ? spot(what) : t.getCenter(by));
          lift = now + .12;
        }
      }
      if (at == null) {
        final image = take();
        await t.runAsync(() async {
          File('${frames.path}/${'$n'.padLeft(5, '0')}.png').writeAsBytesSync((await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        });
        image.dispose();
      } else {
        for (final _ in at.where((x) => (x * 30).round() == n)) {
          pictures.add(take());
        }
        // Pictures and files come in real time.
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      }
      // A book is fetched in many small steps. Before that, frames that take no time would only confuse the clocks.
      for (var i = 0; i < 4 && done.any((d) => d.$2.contains('Alice')); i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
        await t.pump(Duration.zero);
      }
      await t.pump(const Duration(microseconds: 33333));
    }
    expect(t.takeException(), isNull);
    await t.runAsync(() async {
      if (at == null) {
        final r = await Process.run('ffmpeg', ['-y', '-loglevel', 'error', '-framerate', '30', '-i', '${frames.path}/%05d.png', '-vf', 'scale=trunc(iw/2)*2:trunc(ih/2)*2', '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '20', out!]);
        return stdout.writeln('${r.stderr}$out');
      }
      const gap = 8.0;
      final record = ui.PictureRecorder(), canvas = Canvas(record)..drawColor(const Color(0xFF3A3648), BlendMode.src);
      for (final (i, image) in pictures.indexed) {
        canvas.drawImage(image, Offset(i * (size[0] * dpr + gap), 0), Paint());
      }
      final image = await record.endRecording().toImage(((size[0] * dpr + gap) * pictures.length - gap).ceil(), (size[1] * dpr).ceil());
      File(out!)
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync((await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      stdout.writeln('$out ${image.width}x${image.height}');
    });
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
    t.view.reset();
    t.platformDispatcher.clearAllTestValues();
    app.store.close();
    dir.deleteSync(recursive: true);
  }, skip: out == null, timeout: const Timeout(Duration(minutes: 20)));
}
