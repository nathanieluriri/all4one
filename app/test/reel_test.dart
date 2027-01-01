import 'dart:async';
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
import 'package:all4one/ui/voice_sheet.dart' show MoreRow, about;
import 'package:all4one/ui/widgets.dart' show A4Button, IconBtn, NoteLayer, TopBar, openSheet;
import 'package:flutter/foundation.dart' show listEquals;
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
    app = App.open(dir.path, narrator: (a) => _Reader(a.lib, a.settings, a.packs, '${dir.path}/speech', speech: speech = _Speech(a)));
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
              child: MotionScope(settings: app.settings, child: FxOverlay(child: NoteLayer(child: child!))),
            ),
            home: Material(child: child),
          ),
        ),
      );

  Future<void> bar(WidgetTester t, {double w = 390, double h = 844, double text = 1, bool less = false, A4Colors colors = A4Colors.night, String words = 'en', EdgeInsets pad = EdgeInsets.zero, Widget? above}) async {
    t.view
      ..physicalSize = Size(w, h)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() => Future.wait([Words.use(words), buddyShelf.need(speciesOf(app.settings.buddy))]));
    app.settings.set('soundWords', words);
    await t.pumpWidget(frame(Align(alignment: Alignment.bottomCenter, child: NarrationBar(marked: false, onMark: () {}, onStop: () {}, above: above)), text: text, less: less, colors: colors, pad: pad));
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

  /// The screen, or a part of it, as numbers.
  Future<List<int>> pixels(WidgetTester t, [Rect? part]) async {
    final image = (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImageSync(), wide = image.width, all = part ?? Offset.zero & Size(wide.toDouble(), image.height.toDouble());
    final d = (await t.runAsync(() => image.toByteData()))!;
    image.dispose();
    return [for (var y = all.top.ceil(); y < all.bottom.floor(); y++) for (var x = all.left.ceil(); x < all.right.floor(); x++) d.getUint32((y * wide + x) * 4)];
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

  testWidgets('nothing that the reel throws shows above a sheet that lies on it, and a button in a sheet still bursts when it closes it', (t) async {
    speech.at(ready: 590000);
    await bar(t);
    await run(t, 2);
    expect(stage.pieces, greaterThan(0));
    unawaited(openSheet<void>(app.navigator.currentContext!, (context) => SizedBox(height: 600, child: Align(alignment: Alignment.topCenter, child: A4Button('Close it', () => Navigator.pop(context))))));
    await run(t, 1);
    final sheet = t.getRect(find.ancestor(of: find.text('Close it'), matching: find.byType(SizedBox)).first), before = await pixels(t, sheet);
    speech.at(ready: 595000);
    await run(t, .2);
    speech.done();
    for (var i = 0; i < 12; i++) {
      await run(t, .1);
      expect(listEquals(await pixels(t, sheet), before), isTrue, reason: 'picture $i of the finish');
    }
    await run(t, 3);
    await t.tap(find.text('Close it'));
    await run(t, .1);
    expect(stage.pieces, greaterThan(4));
    await run(t, 3);
    await away(t);
  });

  testWidgets('turning the phone keeps the one buddy on the reel, and the reel goes on', (t) async {
    speech.at(ready: 200000);
    await bar(t);
    await run(t, 3);
    final reel = t.state<ReelStage>(find.byType(MangaReel)), ran = reel.ran;
    for (final size in const [Size(844, 390), Size(390, 844), Size(1180, 780)]) {
      t.view.physicalSize = size;
      await run(t, .5);
      expect(buddyOnReel, isTrue, reason: '$size');
      expect(t.state<ReelStage>(find.byType(MangaReel)), same(reel));
    }
    expect(reel.ran, greaterThan(ran));
    await t.pumpWidget(const SizedBox());
    expect(buddyOnReel, isFalse);
    // Another stage may come before the old one goes.
    app.settings.set('buddy', 'silk');
    Widget one(Key k) => SizedBox(key: k, width: 390, height: 152, child: MangaReel(const WaitData(.2, buddy: 'silk', rate: 3, coming: _next)));
    await t.pumpWidget(frame(one(const ValueKey(1))));
    await run(t, 1.5);
    await t.pumpWidget(frame(one(const ValueKey(2))));
    await run(t, .1);
    expect(buddyOnReel, isTrue);
    await away(t);
  });

  testWidgets('a voice that fails at once finds the buddy on the reel, and Lumen off the title', (t) async {
    for (final s in Species.values) {
      await t.runAsync(() => buddyShelf.need(s));
      final data = ValueNotifier(WaitData(.2, buddy: s.name, rate: 5, coming: _next));
      await t.pumpWidget(frame(Align(alignment: Alignment.bottomLeft, child: SizedBox(width: 390, height: 152, child: ValueListenableBuilder(valueListenable: data, builder: (_, d, _) => MangaReel(d))))));
      await run(t, .4);
      data.value = WaitData(.2, buddy: s.name, rate: 0, failed: true, coming: _next);
      await run(t, 1.5);
      final r = t.state<ReelStage>(find.byType(MangaReel));
      expect(r.aboard && r.arrived, isTrue, reason: s.title);
      expect(r.on(const Offset(0, -1)).dy, greaterThan(s.flies ? 30 : -4), reason: s.title);
      await run(t, 3);
      expect(stage.running, isFalse, reason: s.title);
      await away(t);
    }
  });

  group('the numbers', () {
    String sec(WidgetTester t) => t.widgetList<Text>(find.textContaining(' of 10 min')).map((x) => x.textSpan?.toPlainText() ?? x.data!).firstWhere((x) => x.contains(':'));
    int shown(WidgetTester t) => sec(t).split(' ').first.split(':').fold(0, (a, b) => a * 60 + int.parse(b));

    testWidgets('are never more than there is, never two seconds late, and never deny the button', (t) async {
      speech.at(ready: 0, rate: 5);
      await bar(t);
      await run(t, 1);
      var ready = 0, last = 0.0;
      for (var i = 0; i < 60 * 20; i++) {
        // A long sentence every two and a half seconds.
        if (i % 150 == 0) {
          speech.at(ready: ready += 12500, rate: 5);
          last = i / 60;
        }
        await t.pump(const Duration(microseconds: 16667));
        final n = shown(t) * 1000;
        expect(n, lessThanOrEqualTo(ready));
        if (i / 60 - last > 1.8) expect(n, greaterThan(ready - 1000), reason: 'at ${i / 60}');
        if (speech.canStartNow && i % 150 > 1) expect(n, greaterThanOrEqualTo(20000), reason: 'the button is there from 20 seconds on');
      }
      await away(t);
    });

    testWidgets('come to their goal after a jump and after running dry, and stay honest when the reader begins early', (t) async {
      for (final (why, goal) in const [(Why.jump, 30000), (Why.dry, 120000)]) {
        speech.at(ready: goal - 8000, goal: goal, why: why, rate: 1);
        await bar(t);
        await run(t, 2);
        speech.done();
        await run(t, .4);
        expect(find.text(goal == 30000 ? '0:30 of 0:30 ready' : '2:00 of 2 min ready'), findsOneWidget);
        expect(find.text('Ready'), findsOneWidget);
        await run(t, 2);
        await away(t);
      }
      speech.at(ready: 65000);
      await bar(t);
      await run(t, 2);
      await t.tap(find.text('Start now'));
      await run(t, .4);
      expect(find.text('1:05 of 10 min ready'), findsOneWidget);
      expect((find.text('Ready').evaluate().length, find.text('READY').evaluate().length, find.text('Starting').evaluate().length), (0, 0, 1));
      expect(find.text('The rest gets ready while you listen'), findsOneWidget);
      await away(t);
    });

    testWidgets('keep their lines from the first second to the last, so that the panel never jumps', (t) async {
      for (final (w, text) in const [(360.0, 1.0), (360.0, 1.3), (390.0, 1.3), (390.0, 1.6)]) {
        speech.at(ready: 1000, rate: 3);
        await bar(t, w: w, h: 780, text: text);
        await run(t, 1);
        final high = <double>{};
        for (var ready = 1000; ready <= 600000; ready += 13000) {
          speech.at(ready: ready, rate: 3);
          await t.pump(const Duration(milliseconds: 100));
          high.add(t.getSize(find.byType(NarrationBar)).height);
        }
        speech.done();
        await t.pump(const Duration(milliseconds: 100));
        high.add(t.getSize(find.byType(NarrationBar)).height);
        expect(high, hasLength(1), reason: '$w text $text');
        await away(t);
      }
    });

    test('the time that is left is never more than a fifth off', () {
      for (var ms = 4000; ms < 3600000; ms = (ms * 1.01).ceil()) {
        final said = about(Duration(milliseconds: ms)), n = said == 'about a minute' ? 60.0 : double.parse(RegExp(r'\d+').firstMatch(said)![0]!) + (said.contains('½') ? .5 : 0);
        final real = said.endsWith('s') || said == 'about a minute' ? ms / 1000 : ms / 60000;
        expect((n / real - 1).abs(), lessThan(.26), reason: '$ms ms: $said');
      }
    });
  });

  testWidgets('Start now throws no word over the numbers', (t) async {
    speech.at(ready: 100000);
    await bar(t);
    await run(t, 2);
    final numbers = t.getRect(find.text('1:40 of 10 min ready'));
    await t.tap(find.text('Start now'));
    await run(t, .1);
    final all = <List<int>>[];
    for (var i = 0; i < 5; i++) {
      all.add(await pixels(t, numbers));
      await run(t, .1);
    }
    for (final (i, s) in all.indexed) {
      expect([for (var k = 0; k < s.length; k++) if (s[k] != all.last[k]) k].length / s.length, lessThan(.02), reason: 'picture $i');
    }
    await run(t, 2);
    await away(t);
  });

  testWidgets('the finish leaves the title and the book above alone', (t) async {
    app.settings.set('buddyOn', false);
    speech.at(ready: 500000);
    await bar(t);
    await run(t, 2);
    final panel = t.getRect(find.byType(NarrationBar)), above = Rect.fromLTRB(0, 0, 390, panel.top + 51), before = await pixels(t, above);
    speech.done();
    await run(t, .1);
    // Only the label and the button beside it change.
    var least = 1 << 30, most = 0;
    for (var i = 0; i < 10; i++) {
      await run(t, .08);
      final now = await pixels(t, above), n = [for (var k = 0; k < now.length; k++) if (now[k] != before[k]) k].length;
      least = min(least, n);
      most = max(most, n);
    }
    expect(most - least, lessThan(40));
    await run(t, 2);
    await away(t);
  });

  testWidgets('has more than fifteen things to tell, and none twice in three minutes', (t) async {
    speech.at(ready: 60000);
    await bar(t);
    await run(t, .5);
    await t.pump(const Duration(seconds: 30));
    final seen = <String>[];
    for (var i = 0; i < 16; i++) {
      await t.pump(const Duration(milliseconds: 500));
      final numbers = t.getRect(find.textContaining(' of 10 min ready')), start = t.getRect(find.text('Start now'));
      seen.add(t.widgetList<Text>(find.byType(Text)).firstWhere((x) {
        final at = t.getCenter(find.byWidget(x)).dy;
        return at > numbers.bottom && at < start.top;
      }).data!);
      expect(t.renderObject<RenderParagraph>(find.descendant(of: find.text(seen.last), matching: find.byType(RichText))).didExceedMaxLines, isFalse);
      await t.pump(const Duration(milliseconds: 11500));
    }
    expect(seen.toSet(), hasLength(16));
    await away(t);
  });

  testWidgets('what helps comes first when nothing more can be made', (t) async {
    double x(String label) => t.getTopLeft(find.widgetWithText(A4Button, label)).dx;
    speech.at(ready: 60000);
    speech.stop(noRoom);
    await bar(t);
    await run(t, 1);
    expect(x('Free some space'), lessThan(x('Try again')));
    await t.tap(find.text('Free some space'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Kept speech'), findsOneWidget);
    await away(t);
    speech.stop('This voice couldn\'t speak. Try another one.');
    await bar(t);
    await run(t, 1);
    expect(x('Choose a voice'), lessThan(x('Try again')));
    await away(t);
  });

  testWidgets('"Tell me" leaves the transport free and says all of how far it is', (t) async {
    speech.at(ready: 125000);
    await bar(t);
    await run(t, 1.5);
    app.narrator.waiting = true;
    await t.tap(find.text('Tell me when it\'s ready'));
    await run(t, 1.5);
    expect(speech.telling, isTrue);
    final note = find.text('It gets ready while you do something else');
    expect(note, findsOneWidget);
    expect(t.getRect(note).bottom, lessThan(t.getRect(find.byType(NarrationBar)).bottom - 131));
    expect(t.hitTestOnBinding(t.getCenter(button('Read aloud'))).path.any((x) => x.target == t.renderObject(find.descendant(of: button('Read aloud'), matching: find.byType(GestureDetector)).first) || x.target is RenderPointerListener), isTrue);
    for (final said in ['GETTING READY', '2:05 of 10 min ready']) {
      expect(t.renderObject<RenderParagraph>(find.descendant(of: find.text(said), matching: find.byType(RichText))).didExceedMaxLines, isFalse, reason: said);
    }
    await away(t);
  });

  testWidgets('the way back to the voice lies above the panel', (t) async {
    speech.at(ready: 60000);
    var back = 0;
    await bar(t, above: FloatingBars(children: [VoiceAway(onBack: () => back++, onHere: () {})]));
    await run(t, 1.5);
    expect(t.getRect(find.text('Back to the voice')).bottom, lessThan(t.getRect(find.byType(SpeechWait)).top));
    await t.tap(find.text('Back to the voice'));
    expect(back, 1);
    await away(t);
  });

  testWidgets('the voice sheet counts seconds before the first minute', (t) async {
    speech.at(ready: 42000);
    await t.pumpWidget(frame(const MoreRow()));
    expect(find.text('42 seconds are ready from here'), findsOneWidget);
    speech.at(ready: 0);
    await t.pump();
    expect(find.text('Nothing is ready from here yet'), findsOneWidget);
    await away(t);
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

/// Has its first sentence as soon as nothing has to be waited for.
class _Reader extends Narrator {
  _Reader(super.lib, super.settings, super.packs, super.cache, {super.speech});
  @override
  bool get begins => speech.waiting;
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

  bool _told = false;
  @override
  bool get telling => _told;
  @override
  void tellMe() {
    _on = false;
    _told = true;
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
