import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:all4one/audio/narrator.dart';
import 'package:all4one/audio/packs.dart';
import 'package:all4one/audio/speech.dart';
import 'package:all4one/audio/voices.dart';
import 'package:all4one/buddy/buddy.dart';
import 'package:all4one/motion/kit.dart';
import 'package:all4one/motion/manga/reel.dart';
import 'package:all4one/motion/manga/reel_draw.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/narration_bar.dart';
import 'package:all4one/ui/speech_wait.dart';
import 'package:all4one/ui/widgets.dart' show A4Button, IconBtn, TopBar;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Material, MaterialApp;

const _next = ['There was nothing so very remarkable in that.', 'Oh dear! Oh dear! I shall be late!', 'Down, down, down.'];

void main() {
  late Directory dir;
  late _Speech speech;
  final shot = GlobalKey();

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

  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4reel');
    waitFolded.value = buddyOnReel = false;
    stage.reset(7);
    app = App.open(dir.path, narrator: (a) => Narrator(a.lib, a.settings, a.packs, '${dir.path}/speech', speech: speech = _Speech(a)));
    app.narrator;
  });
  tearDown(() {
    app.store.close();
    dir.deleteSync(recursive: true);
  });

  Widget frame(Widget child, {double text = 1, bool less = false, A4Colors colors = A4Colors.night, EdgeInsets pad = EdgeInsets.zero}) => RepaintBoundary(
        key: shot,
        child: A4Theme(
          colors: colors,
          child: MaterialApp(
            navigatorKey: app.navigator,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text), disableAnimations: less, padding: pad),
              child: MotionScope(settings: app.settings, child: FxOverlay(child: child!)),
            ),
            home: Material(child: child),
          ),
        ),
      );

  Future<void> bar(WidgetTester t, {double w = 390, double h = 844, double text = 1, bool less = false, A4Colors colors = A4Colors.night, String words = 'en', EdgeInsets pad = EdgeInsets.zero}) async {
    t.view
      ..physicalSize = Size(w, h)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() => Future.wait([Words.use(words), buddyShelf.need(speciesOf(app.settings.buddy))]));
    app.settings.set('soundWords', words);
    await t.pumpWidget(frame(Align(alignment: Alignment.bottomCenter, child: NarrationBar(marked: false, onMark: () {}, onStop: () {})), text: text, less: less, colors: colors, pad: pad));
  }

  Future<void> run(WidgetTester t, double seconds, [void Function(double t)? each]) async {
    for (var i = 0; i < seconds * 60; i++) {
      each?.call(i / 60);
      await t.pump(const Duration(microseconds: 16667));
    }
  }

  Future<void> away(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  }

  Finder button(String tip) => find.byWidgetPredicate((w) => w is IconBtn && w.tip == tip);

  group('the buddy', () {
    for (final s in Species.values.where((s) => !s.flies)) {
      testWidgets('${s.title} never slides: its feet go as far as the rim under them', (t) async {
        t.view
          ..physicalSize = const Size(390, 152)
          ..devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.runAsync(() => buddyShelf.need(s));
        final data = ValueNotifier(WaitData(0, buddy: s.name, rate: 2, coming: _next));
        await t.pumpWidget(frame(ValueListenableBuilder(valueListenable: data, builder: (_, d, _) => MangaReel(d))));
        final r = t.state<ReelStage>(find.byType(MangaReel));
        var rim = 0.0, feet = 0.0, far = 0.0, round = 0.0;
        await run(t, 24, (at) {
          final on = r.aboard && r.hop == 1;
          if (on && far != 0) {
            expect((r.steps - feet) * r.stride, closeTo(r.ran - rim - (r.lean - far) * r.rim, .01), reason: 'at $at s');
          }
          (rim, feet, far) = (r.ran, r.steps, r.hop < 1 ? 0 : r.lean);
          round = max(round, r.lean.abs());
          // A sentence now and then, a faster voice after a while, a push, and a hello.
          if ((at * 60).round() % 40 == 0) data.value = WaitData(at / 30, ready: at * 20, rate: at < 8 ? 2 : 12, made: (at * 1.5).floor(), buddy: s.name, coming: _next);
          if (at == 10) r.spin();
          if (at == 14) r.greet();
        });
        expect(r.ran, greaterThan(500));
        expect(round, s == Species.pip ? greaterThan(6) : lessThan(1.2), reason: 'only Pip runs all the way round');
        await away(t);
      });
    }

    testWidgets('walks for a slow voice, sprints for a fast one, and stands when nothing comes', (t) async {
      final speeds = <double, double>{};
      for (final rate in [.5, 3.0, 12.0]) {
        await t.pumpWidget(frame(SizedBox(width: 390, height: 152, child: MangaReel(WaitData(.1, buddy: 'silk', rate: rate, coming: _next)))));
        await run(t, 3.5);
        speeds[rate] = t.state<ReelStage>(find.byType(MangaReel)).speed;
        if (rate == 12) {
          await run(t, 8);
          expect(t.state<ReelStage>(find.byType(MangaReel)).speed, lessThan(1), reason: 'no sentence for eight seconds');
        }
        await away(t);
      }
      expect(speeds[.5], greaterThan(10));
      expect(speeds[3.0]! / speeds[.5]!, greaterThan(1.4));
      expect(speeds[12.0]! / speeds[3.0]!, greaterThan(1.4));
    });

    testWidgets('is not on the page as long as it is on the reel', (t) async {
      speech.at(ready: 500000);
      await bar(t);
      await run(t, 1.5);
      expect(buddyOnReel, isTrue);
      speech.done();
      await run(t, .3);
      expect(buddyOnReel, isTrue);
      await run(t, .8);
      expect(buddyOnReel, isFalse, reason: 'it leapt to the words');
      await run(t, 2);
      await away(t);
      expect(buddyOnReel, isFalse);
    });
  });

  testWidgets('the wound ring grows so that every minute can be seen', (t) async {
    for (final colors in [A4Colors.night, A4Colors.day]) {
      final p = FxRole.listen.colors(colors), seen = <int>[];
      for (var m = 0; m <= 10; m++) {
        final record = ui.PictureRecorder(), c = Canvas(record)..translate(50, 60);
        paintReel(c, p, radius: reelRim, part: m / 10);
        final data = await t.runAsync(() async => (await (await record.endRecording().toImage(100, 110)).toByteData())!);
        var dark = 0;
        for (var i = 0; i < data!.lengthInBytes; i += 4) {
          if (Color.fromARGB(255, data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2)) == p.line) dark++;
        }
        seen.add(dark);
      }
      for (var m = 1; m <= 10; m++) {
        expect(reelWound(m / 10) - reelWound((m - 1) / 10), greaterThan(1.6));
        expect(seen[m - 1] - seen[m], greaterThan(120), reason: 'less of the empty reel is left after minute $m: $seen');
      }
    }
  });

  group('the finish', () {
    for (final (lang, w, text) in const [('en', 390.0, 1.0), ('ha', 390.0, 1.0), ('ja', 360.0, 1.0), ('pcm', 390.0, 1.3)]) {
      testWidgets('in $lang never covers the numbers or the buttons', (t) async {
        speech.at(ready: 500000);
        await bar(t, w: w, words: lang, text: text);
        await run(t, 2);
        speech.done();
        await run(t, .55);
        final numbers = t.getRect(find.text('10:00 of 10 min ready')), start = t.getRect(find.widgetWithText(A4Button, 'Start now'));
        final part = Rect.fromLTRB(0, numbers.top, w, start.bottom);
        Future<List<int>> pixels() async {
          final image = (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImageSync();
          final d = (await t.runAsync(() => image.toByteData()))!, wide = image.width;
          return [for (var y = part.top.ceil(); y < part.bottom; y++) for (var x = 0; x < wide; x++) d.getUint32((y * wide + x) * 4)];
        }

        final shots = <List<int>>[];
        for (var i = 0; i < 8; i++) {
          shots.add(await pixels());
          await run(t, .1);
        }
        final rest = shots.last;
        for (final (i, s) in shots.indexed) {
          final off = [for (var k = 0; k < s.length; k++) if (s[k] != rest[k]) k].length / s.length;
          expect(off, lessThan(.04), reason: 'some dust may fall there, but no word (picture $i)');
        }
        await run(t, 1.5);
        await away(t);
      });
    }

    testWidgets('folds into the bar, where the small reel stays, and then nothing runs', (t) async {
      speech.at(ready: 540000);
      await bar(t);
      await run(t, 1.5);
      expect(find.text('GETTING READY'), findsOneWidget);
      speech.done();
      await run(t, 1);
      expect(find.byType(SpeechWait), findsOneWidget);
      expect(find.text('READY'), findsOneWidget);
      expect(speech.started, 0);
      await run(t, 1.4);
      expect(find.byType(SpeechWait), findsNothing);
      expect(find.byType(StillReel), findsOneWidget);
      expect(find.text('NARRATING · ON DEVICE'), findsOneWidget);
      expect(t.getSize(find.byType(NarrationBar)).height, 131);
      expect(stage.running, isFalse);
      await away(t);
    });

    testWidgets('"Start now" begins the reading at once and only once, and the panel is gone in a second', (t) async {
      speech.at(ready: 100000);
      await bar(t);
      await run(t, 1.5);
      await t.tap(find.text('Start now'));
      expect(speech.started, 1);
      await run(t, .05);
      await t.tap(find.text('Start now'), warnIfMissed: false);
      await run(t, 1.25);
      expect(speech.started, 1);
      expect(find.byType(SpeechWait), findsNothing);
      await run(t, 2);
      expect(stage.running, isFalse);
      await away(t);
    });

    testWidgets('that comes before the reel has rolled in shouts nothing over the buttons of the bar', (t) async {
      speech.at(ready: 580000, rate: 1);
      await bar(t);
      await run(t, .3);
      speech.done();
      await run(t, 1.7);
      expect(stage.pieces, 0);
      await run(t, 1.5);
      expect(find.byType(SpeechWait), findsNothing);
      await away(t);
    });
  });

  testWidgets('folds with the chevron, and then rests', (t) async {
    speech.at(ready: 120000);
    await bar(t);
    await run(t, 2);
    expect(stage.running, isTrue);
    await t.tap(button('Make this small'));
    await run(t, 1.6);
    expect(find.byType(SpeechWait), findsNothing);
    expect(stage.running, isFalse);
    speech.at(ready: 180000);
    await t.pump();
    expect(stage.running, isFalse);
    expect(find.text('GETTING READY · 3:00 OF 10 MIN READY'), findsOneWidget);
    await t.tap(button('Show how far it is'));
    await run(t, 1);
    expect(find.text('Start now'), findsOneWidget);
    // The next wait begins big again.
    await t.tap(button('Make this small'));
    await run(t, 1);
    speech.done();
    await run(t, .1);
    speech.at(ready: 0, goal: 120000, why: Why.dry, rate: .5);
    await run(t, 1.2);
    expect(find.text('CATCHING UP'), findsOneWidget);
    await away(t);
  });

  testWidgets('a jump that is ready in a moment doesn\'t open the panel', (t) async {
    speech.at(ready: 20000, goal: 30000, why: Why.jump, rate: 8);
    await bar(t);
    await run(t, .5);
    expect(find.byType(SpeechWait), findsNothing);
    speech.done();
    await run(t, 1.5);
    expect(find.byType(SpeechWait), findsNothing);
    speech.at(ready: 2000, goal: 30000, why: Why.jump, rate: 2);
    await run(t, 1);
    expect(find.byType(SpeechWait), findsOneWidget);
    await away(t);
  });

  testWidgets('less motion: a still reel that fills, and no clock', (t) async {
    speech.at(ready: 60000);
    await bar(t, less: true);
    await run(t, .1);
    expect(stage.running, isFalse);
    expect(find.text('1:00 of 10 min ready'), findsOneWidget);
    speech.at(ready: 300000);
    await run(t, .1);
    expect(find.text('5:00 of 10 min ready'), findsOneWidget);
    expect(stage.running, isFalse);
    expect(t.state<ReelStage>(find.byType(MangaReel)).ran, 0);
    speech.done();
    await t.pump();
    expect(find.byType(SpeechWait), findsNothing);
    await away(t);
  });

  testWidgets('without animations the reel fills as well', (t) async {
    app.settings.set('motion', false);
    speech.at(ready: 300000);
    await bar(t);
    expect(find.byType(MangaReel), findsNothing);
    expect(t.widget<StillReel>(find.byType(StillReel)).part, .5);
    speech.done();
    await t.pump();
    expect(find.byType(SpeechWait), findsNothing);
    await away(t);
  });

  testWidgets('screen readers hear it three times a minute at most', (t) async {
    final h = t.ensureSemantics();
    speech.at(ready: 60000);
    await bar(t);
    final heard = <String>{};
    for (var s = 0; s < 58; s++) {
      speech.at(ready: 60000 + s * 5000);
      await t.pump(const Duration(seconds: 1));
      final said = find.bySemanticsLabel(RegExp(r'^\d+ of 10 minutes ready$'));
      expect(said, findsOneWidget);
      heard.add(t.getSemantics(said).label);
    }
    expect(heard, hasLength(3));
    h.dispose();
    await away(t);
  });

  group('fits', () {
    for (final (w, h) in const [(320.0, 568.0), (360.0, 640.0), (390.0, 844.0), (640.0, 360.0), (844.0, 390.0), (800.0, 1280.0), (1180.0, 780.0)]) {
      for (final text in const [1.0, 1.3, 1.6, 2.0]) {
        testWidgets('${w.round()} x ${h.round()} with text $text, in every state', (t) async {
          app.settings.set('buddy', 'tako');
          speech.voice = naturalVoices.first;
          speech.at(ready: 60000);
          await bar(t, w: w, h: h, text: text, colors: A4Colors.day);
          Future<void> look(String state) async {
            await run(t, 1.2);
            expect(t.takeException(), isNull, reason: state);
            final high = t.getSize(find.byType(NarrationBar)).height;
            expect(high, lessThan(h * .92), reason: state);
            // Four lines of the book stay, from under the bar at the top.
            if (h >= 640 && w < 660 && text <= 1.6) expect(h - 94 - high, greaterThanOrEqualTo(4 * 36 * text - .5), reason: state);
          }

          await look('the usual');
          speech.at(ready: 60000, rate: .55);
          await look('a slow voice');
          speech.at(ready: 20000, goal: 120000, why: Why.dry, rate: .8);
          await look('dry');
          speech.fits = Engine.natural;
          speech.at(ready: 0);
          await look('fitting');
          speech.fits = null;
          speech.stop('There is no space left on this device for more speech.');
          await look('stuck');
          expect(find.text('Try again'), findsOneWidget);
          speech.at(ready: 590000);
          await look('nearly');
          speech.done();
          await look('the finish');
          await run(t, 1.5);
          await away(t);
        });
      }
    }

    testWidgets('the bar on top with two lines of large text', (t) async {
      t.view
        ..physicalSize = const Size(360, 640)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      for (final text in [1.0, 1.6, 2.0]) {
        await t.pumpWidget(frame(const Align(alignment: Alignment.topCenter, child: TopBar('Alice in Wonderland', sub: 'Down the Rabbit-Hole')), text: text));
        expect(t.takeException(), isNull);
        expect(t.getSize(find.byType(TopBar)).height, text == 1 ? 64 : lessThan(94));
      }
    });
  });

  testWidgets('costs less than four milliseconds a frame', (t) async {
    speech.at(ready: 30000);
    await bar(t);
    await run(t, 1);
    FxPainter.cost.reset();
    var n = 0;
    await run(t, 4, (at) => ++n % 30 == 0 ? speech.at(ready: 30000 + n * 1500) : null);
    expect(FxPainter.cost.elapsedMicroseconds / n, lessThan(4000));
    await away(t);
  });
}

class _Speech extends Speech {
  _Speech(App a) : super(a.lib, a.settings, _Packs(), '/nowhere');
  int _ready = 0, _goal = 600000, _made = 0, started = 0;
  double _rate = 8;
  bool _on = false;
  Why _why = Why.start;
  Engine? fits;

  void at({required int ready, int goal = 600000, double rate = 8, Why why = Why.start}) {
    voice ??= quickVoices.first;
    app.narrator
      ..playing = true
      ..problem = null;
    _made++;
    _ready = ready;
    _goal = goal;
    _rate = rate;
    _why = why;
    _on = true;
    notifyListeners();
  }

  void done() {
    _on = false;
    _ready = max(_ready, _goal);
    notifyListeners();
  }

  void stop(String said) {
    _on = false;
    app.narrator
      ..playing = false
      ..problem = said;
    notifyListeners();
  }

  @override
  bool get waiting => _on;
  @override
  int get readyMs => _ready;
  @override
  int get goalMs => _goal;
  @override
  double? get rate => _rate;
  @override
  double? rateOf(Engine e) => null;
  @override
  Why get why => _why;
  @override
  int get count => _made;
  @override
  List<String> get coming => _next;
  @override
  Engine? get fitting => fits;
  @override
  bool get canStartNow => _on && _ready >= soonest;
  @override
  void startNow() {
    started++;
    _on = false;
    notifyListeners();
  }
}

class _Packs extends PackStore {
  _Packs() : super('/nowhere');
}
