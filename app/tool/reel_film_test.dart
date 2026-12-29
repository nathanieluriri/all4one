import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:all4one/buddy/buddy.dart';
import 'package:all4one/demo/wait.dart';
import 'package:all4one/motion/stage.dart';
import 'package:all4one/motion/style.dart';
import 'package:all4one/motion/words.dart';
import 'package:all4one/theme/tokens.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/ebook_reader.dart';
import 'package:all4one/ui/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Started by tool/reel_film.sh.
void main() {
  final env = Platform.environment, out = env['OUT'];
  final size = (env['SIZE'] ?? '390x844').split('x').map(double.parse).toList(), dpr = double.parse(env['DPR'] ?? '1.5');
  final colors = switch (env['THEME']) { 'light' => A4Colors.day, 'black' => A4Colors.black, _ => A4Colors.night }, lang = env['WORDS'] ?? 'en';
  // e.5 is half a second after the end of the wait.
  final all = env['AT']?.split(','), at = all?.map(double.tryParse).nonNulls.toList(), late = [for (final x in all ?? const <String>[]) if (x.startsWith('e')) double.parse(x.substring(1))];
  final long = double.parse(env['LONG'] ?? '${late.isNotEmpty ? 60 : at?.lastOrNull ?? 5}'), from = double.parse(env['FROM'] ?? '0');
  final taps = [for (final t in (env['TAPS'] ?? '').split(';')) if (t.trim().isNotEmpty) t.trim().split(' ').map(double.parse).toList()];

  testWidgets('film', (t) async {
    var time = 0.0;
    final dir = Directory.systemTemp.createTempSync('a4film'), wait = DemoWait.of(env['GO'] ?? 'wait:0'), film = DemoWait(minutes: wait.minutes, rate: wait.rate, words: wait.words, clock: () => time);
    await t.runAsync(() async {
      for (final f in jsonDecode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>) {
        final load = FontLoader(f['family'] as String);
        for (final a in f['fonts'] as List<dynamic>) {
          load.addFont(rootBundle.load(a['asset'] as String));
        }
        await load.load();
      }
      await Words.use(lang);
    });
    app = App.open(dir.path, narrator: film.narrator);
    app.settings
      ..set('proPreview', true)
      ..set('soundWords', lang)
      ..set('motion', env['MOTION'] != 'off')
      ..set('buddyOn', env['BUDDY'] != 'none')
      ..set('buddy', env['BUDDY'] == 'none' ? 'silk' : env['BUDDY'] ?? 'silk');
    for (final e in (env['SET'] ?? '').split(',').where((e) => e.contains('='))) {
      final [key, value] = e.split('=');
      app.settings.set(key, bool.tryParse(value) ?? num.tryParse(value) ?? value);
    }
    final tall = size[1] > size[0];
    t.view
      ..physicalSize = Size(size[0], size[1]) * dpr
      ..devicePixelRatio = dpr;
    final shot = GlobalKey();
    late final Widget page;
    await t.runAsync(() async {
      await buddyShelf.need(speciesOf(app.settings.buddy));
      page = EbookReader(item: await DemoWait.book(app), narrate: true);
    });
    stage.reset(7);
    await t.pumpWidget(RepaintBoundary(
      key: shot,
      child: A4Theme(
        colors: colors,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorKey: app.navigator,
          theme: ThemeData(brightness: colors.dark ? Brightness.dark : Brightness.light, fontFamily: 'Reddit Sans', scaffoldBackgroundColor: colors.canvas),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(double.parse(env['TEXT'] ?? '1')),
              disableAnimations: env['MOTION'] == 'reduced',
              padding: size[0] < 700 ? const EdgeInsets.only(top: 24, bottom: 16) : tall ? const EdgeInsets.only(top: 24) : EdgeInsets.zero,
            ),
            child: MotionScope(settings: app.settings, child: FxOverlay(child: NoteLayer(child: child!))),
          ),
          home: Builder(builder: (context) => Material(color: colors.canvas, child: page)),
        ),
      ),
    ));
    // The book is opened and laid out before the film begins.
    for (var i = 0; i < 400 && !(app.narrator.speech.waiting && app.narrator.speech.readyMs >= film.minutes * 60000 * .97); i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await t.pump(const Duration(milliseconds: 1));
    }
    film.act(app);

    final film0 = at == null, frames = Directory('${dir.path}/frames')..createSync(), pictures = <(double, ui.Image)>[];
    final crop = double.tryParse(env['CROP'] ?? ''), high = crop ?? size[1];
    ui.Image take() => (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImageSync(pixelRatio: dpr);
    FxPainter.cost.reset();
    var n = 0, kept = 0, most = 0, was = true;
    double? end;
    for (; time < long && (late.isEmpty || end == null || time < end + late.last + .02); n++) {
      final before = FxPainter.cost.elapsedMicroseconds;
      time += 1 / 60;
      for (final x in taps) {
        if (x[0] <= time && x[0] > time - 1 / 60) await t.tapAt(Offset(x[1] * size[0], x[2] * size[1]));
      }
      film.tick();
      if (was && !app.narrator.speech.waiting) end ??= time;
      if (was != app.narrator.speech.waiting) stdout.writeln('${(was = !was) ? 'waits' : 'waits no more'} at ${time.toStringAsFixed(2)} png');
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 4)));
      await t.pump(const Duration(microseconds: 16667));
      if (FxPainter.cost.elapsedMicroseconds - before > most) most = FxPainter.cost.elapsedMicroseconds - before;
      if (film0 && n.isOdd && time >= from) {
        final image = take();
        await t.runAsync(() async {
          File('${frames.path}/${'${kept++}'.padLeft(5, '0')}.png').writeAsBytesSync((await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        });
        image.dispose();
      }
      if (at != null && [...at, for (final x in late) if (end != null) end + x].any((m) => m <= time && m > time - 1 / 60)) pictures.add((time, take()));
    }
    stdout.writeln('painting took ${(FxPainter.cost.elapsedMicroseconds / n / 1000).toStringAsFixed(2)} ms a frame, ${(most / 1000).toStringAsFixed(1)} at most; ready ${app.narrator.speech.readyMs} of ${app.narrator.speech.goalMs}, rate ${app.narrator.speech.rate?.toStringAsFixed(1)}, ${app.narrator.playing && !app.narrator.waiting ? 'reading' : 'waiting'} ${app.narrator.problem ?? ''}, clock ${stage.running ? 'runs' : 'rests'}');
    await t.runAsync(() async {
      if (film0) {
        final r = await Process.run('ffmpeg', ['-y', '-loglevel', 'error', '-framerate', '30', '-i', '${frames.path}/%05d.png', '-vf', 'scale=trunc(iw/2)*2:trunc(ih/2)*2', '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '20', out!]);
        stdout.writeln('${r.stderr}$out');
        return;
      }
      const gap = 8.0;
      final record = ui.PictureRecorder(), canvas = Canvas(record)..drawColor(const Color(0xFF3A3648), BlendMode.src);
      for (final (i, (_, image)) in pictures.indexed) {
        canvas.save();
        canvas.translate(i * (size[0] * dpr + gap), 0);
        canvas.clipRect(Rect.fromLTWH(0, 0, size[0] * dpr, high * dpr));
        canvas.drawImage(image, Offset(0, (high - size[1]) * dpr), Paint());
        canvas.restore();
      }
      final image = await record.endRecording().toImage(((size[0] * dpr + gap) * pictures.length - gap).ceil(), (high * dpr).ceil());
      File(out!)
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync((await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      stdout.writeln('$out ${image.width}x${image.height}');
    });
    await t.runAsync(() async {
      await app.narrator.close();
    });
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
    dir.deleteSync(recursive: true);
  }, skip: out == null, timeout: const Timeout(Duration(minutes: 20)));
}
