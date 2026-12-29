import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:all4one/audio/speech.dart';
import 'package:all4one/buddy/buddy.dart';
import 'package:all4one/demo/wait.dart';
import 'package:all4one/motion/stage.dart';
import 'package:all4one/motion/style.dart';
import 'package:all4one/motion/words.dart';
import 'package:all4one/theme/tokens.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/ebook_reader.dart';
import 'package:all4one/ui/narration_bar.dart';
import 'package:all4one/ui/player_screen.dart' show SpeedPill;
import 'package:all4one/ui/speech_wait.dart';
import 'package:all4one/ui/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _sizes = [(390.0, 844.0), (360.0, 640.0), (360.0, 780.0), (800.0, 1280.0), (1180.0, 780.0), (844.0, 390.0)], _texts = [1.0, 1.3, 1.6];

/// Every state of the wait in the real reader, at every size of screen and text. The phone is turned and the text grows
/// while it goes on. With SHEETS=folder each of them is kept as a picture.
void main() {
  final sheets = Platform.environment['SHEETS'], light = Platform.environment['THEME'] == 'light';

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final f in jsonDecode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>) {
      final load = FontLoader(f['family'] as String);
      for (final a in f['fonts'] as List<dynamic>) {
        load.addFont(rootBundle.load(a['asset'] as String));
      }
      await load.load();
    }
  });

  for (final (state, go) in const [
    ('start', 'wait:0:5'), ('slow', 'wait:1:.8'), ('dry', 'wait:0:.6'), ('jump', 'wait:9.9:1.4:jump'), //
    ('fitting', 'wait:.2:.05:fit'), ('stuck', 'wait:2:5:stuck'), ('full', 'wait:2:5:full'), ('natural', 'wait:.5:.8:natural'),
  ]) {
    testWidgets('$state: nothing overflows, no number is cut and no button is hidden', (t) async {
      var time = 0.0;
      final dir = Directory.systemTemp.createTempSync('a4sizes'), wait = DemoWait.of(go), film = DemoWait(minutes: wait.minutes, rate: wait.rate, words: wait.words, clock: () => time);
      app = App.open(dir.path, narrator: film.narrator);
      app.settings.set('buddy', 'silk');
      late final Widget page;
      await t.runAsync(() async {
        await Words.use('en');
        await buddyShelf.need(Species.silk);
        page = EbookReader(item: await DemoWait.book(app), narrate: true);
      });
      final shot = GlobalKey(), text = ValueNotifier(1.0), colors = light ? A4Colors.day : A4Colors.night, speech = app.narrator.speech;
      late EdgeInsets pad;
      void size(double w, double h) {
        t.view
          ..physicalSize = Size(w, h)
          ..devicePixelRatio = 1;
        pad = w < 700 ? const EdgeInsets.only(top: 24, bottom: 16) : h > w ? const EdgeInsets.only(top: 24) : EdgeInsets.zero;
      }

      addTearDown(t.view.reset);
      size(390, 844);
      stage.reset(7);
      await t.pumpWidget(RepaintBoundary(
        key: shot,
        child: A4Theme(
          colors: colors,
          child: MaterialApp(
            navigatorKey: app.navigator,
            theme: ThemeData(brightness: colors.dark ? Brightness.dark : Brightness.light, fontFamily: 'Reddit Sans', scaffoldBackgroundColor: colors.canvas),
            builder: (context, child) => ValueListenableBuilder(
              valueListenable: text,
              builder: (context, by, _) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(by), padding: pad),
                child: MotionScope(settings: app.settings, child: FxOverlay(child: NoteLayer(child: child!))),
              ),
            ),
            home: Builder(builder: (context) => Material(color: colors.canvas, child: page)),
          ),
        ),
      ));
      Future<void> step(double dt) async {
        time += dt;
        film.tick();
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
        await t.pump(Duration(microseconds: (dt * 1e6).round()));
      }

      Future<void> until(bool Function() done, [double dt = 1 / 30]) async {
        for (var i = 0; !done(); i++) {
          if (i > 6000) fail('$state never came: ${speech.readyMs} of ${speech.goalMs}, ${app.narrator.problem}');
          await step(dt);
        }
      }

      await until(() => speech.waiting && speech.readyMs >= film.minutes * 60000 * .97);
      film.act(app);
      await until(switch (state) {
        'stuck' || 'full' => () => app.narrator.problem != null,
        'fitting' => () => speech.fitting != null,
        'jump' => () => speech.waiting && speech.why == Why.jump,
        'dry' => () {
            if (speech.canStartNow && speech.why == Why.start) app.narrator.startNow();
            return speech.waiting && speech.why == Why.dry;
          },
        _ => () => speech.waiting,
      }, .1);
      await until(() => find.byType(SpeechWait).evaluate().isNotEmpty);

      Future<void> keep(String name) async {
        if (sheets == null) return;
        final image = (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImageSync();
        await t.runAsync(() async {
          File('$sheets/$name.png')
            ..parent.createSync(recursive: true)
            ..writeAsBytesSync((await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        });
        image.dispose();
      }

      final wrong = <String>[];
      for (final (w, h) in _sizes) {
        for (final by in _texts) {
          size(w, h);
          text.value = by;
          for (var i = 0; i < 14; i++) {
            await step(.06);
          }
          final at = '${w.round()}x${h.round()} text $by', bar = find.byType(NarrationBar), n = app.narrator;
          void no(String what) => wrong.add('$at: $what');
          if (t.takeException() case final e?) no('$e'.split('\n').first);
          expect(find.byType(SpeechWait), findsOneWidget, reason: at);

          for (final e in find.descendant(of: bar, matching: find.byType(RichText)).evaluate()) {
            final p = e.renderObject! as RenderParagraph, said = p.text.toPlainText();
            if (p.didExceedMaxLines && said != n.chapterTitle) no('"$said" is cut');
            final scale = MatrixUtils.transformRect(p.getTransformTo(null), Offset.zero & const Size(1, 100)).height / 100;
            if (scale < .85) no('"$said" is drawn at $scale');
          }
          if (find.descendant(of: bar, matching: find.byType(Scrollable)).evaluate().isNotEmpty) no('the panel has to be scrolled');
          final open = Rect.fromLTRB(0, pad.top, w, h - pad.bottom);
          var buttons = 0;
          for (final e in find.descendant(of: bar, matching: find.byWidgetPredicate((x) => x is A4Button || x is IconBtn || x is SpeedPill)).evaluate()) {
            final o = e.renderObject! as RenderBox, r = o.localToGlobal(Offset.zero) & o.size, name = e.widget is A4Button ? (e.widget as A4Button).label : e.widget is IconBtn ? (e.widget as IconBtn).tip : 'speed';
            buttons++;
            if (!open.contains(r.topLeft) || !open.contains(r.bottomRight - const Offset(.1, .1))) no('$name lies at $r');
            final all = <RenderObject>{};
            void add(RenderObject o) {
              all.add(o);
              o.visitChildren(add);
            }

            add(o);
            if (!t.hitTestOnBinding(r.center).path.any((x) => all.contains(x.target))) no('$name can\'t be tapped');
          }
          if (buttons < 3) no('only $buttons buttons');
          final top = t.getTopLeft(bar).dy, title = t.getRect(find.byType(TopBar)).bottom, lines = (top - title) / (36 * by);
          if (lines < (h < 520 ? 1.9 : 3)) no('only ${lines.toStringAsFixed(1)} lines of the book are left');

          await keep('$state-${w.round()}x${h.round()}-$by');
        }
      }
      expect(wrong, isEmpty, reason: '\n${wrong.join('\n')}');

      if (state == 'start') {
        // The reader looks at another page meanwhile, and finds the way back.
        for (final ((w, h), by) in const [((390.0, 844.0), 1.0), ((360.0, 640.0), 1.6), ((844.0, 390.0), 1.0)]) {
          size(w, h);
          text.value = by;
          for (var i = 0; i < 5; i++) {
            await step(.06);
          }
          await t.dragFrom(Offset(w * .8, 130), Offset(-w * .6, 0));
          for (var i = 0; i < 14; i++) {
            await step(.06);
          }
          final back = find.text('Back to the voice');
          expect(back, findsOneWidget, reason: '$w x $h');
          expect(t.getRect(back).bottom, lessThan(t.getRect(find.byType(SpeechWait)).top - 40 * by));
          await keep('away-${w.round()}x${h.round()}-$by');
          await t.tap(back);
          await step(.1);
          await step(.3);
          expect(back, findsNothing);
        }
      }
      await t.runAsync(() => app.narrator.close());
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(minutes: 4));
      app.store.close();
      dir.deleteSync(recursive: true);
    }, timeout: const Timeout(Duration(minutes: 4)));
  }
}
