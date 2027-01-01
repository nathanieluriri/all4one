import 'dart:io';
import 'dart:ui' as ui;

import 'package:all4one/motion/art.dart';
import 'package:all4one/motion/kit.dart';
import 'package:all4one/motion/pixel/keep.dart';
import 'package:all4one/motion/pixel/keep_world.dart';
import 'package:all4one/motion/pixel/paint.dart';
import 'package:all4one/motion/pixel/round.dart';
import 'package:all4one/motion/pixel/sigil.dart';
import 'package:all4one/motion/pixel/sigil_stone.dart';
import 'package:all4one/motion/pixel/tavern.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/widgets.dart' hide MenuItem, Look;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4pixel');
    app = App.open(dir.path);
    stage.reset(7);
  });
  tearDown(() {
    app.store.close();
    dir.deleteSync(recursive: true);
  });

  Widget frame(Widget child, {bool less = false, double scale = 1, A4Colors? colors, GlobalKey? shot}) => A4Theme(
        colors: colors ?? A4Colors.night,
        child: MaterialApp(
          navigatorKey: app.navigator,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: less, textScaler: TextScaler.linear(scale)),
            child: MotionScope(settings: app.settings, child: FxOverlay(child: NoteLayer(child: child!))),
          ),
          home: Material(child: Center(child: RepaintBoundary(key: shot, child: child))),
        ),
      );

  Future<void> ready(WidgetTester t) async {
    await t.pump();
    await t.runAsync(ArtBook.settled);
    await t.pump();
  }

  Future<void> go(WidgetTester t, double seconds) async {
    for (var i = 0; i < seconds * 60; i++) {
      await t.pump(const Duration(microseconds: 16667));
    }
  }

  Future<double> rest(WidgetTester t, [double most = 40]) async {
    var s = 0.0;
    while (stage.running && s < most) {
      await t.pump(const Duration(microseconds: 16667));
      s += 1 / 60;
    }
    expect(stage.running, isFalse, reason: 'the clock still runs after $most s');
    return s;
  }

  Future<Set<int>> colorsOf(WidgetTester t, GlobalKey shot, [void Function(int)? each]) async {
    final seen = <int>{};
    await t.runAsync(() async {
      final image = await (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(), data = (await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!;
      for (var i = 0; i < data.lengthInBytes; i += 4) {
        if (data.getUint8(i + 3) < 255) continue;
        final color = 0xFF000000 | data.getUint8(i) << 16 | data.getUint8(i + 1) << 8 | data.getUint8(i + 2);
        seen.add(color);
        each?.call(color);
      }
      image.dispose();
    });
    return seen;
  }

  group('paint', () {
    test('the dice and the noise are those of the original', () {
      final die = mulberry(5);
      expect([for (var i = 0; i < 3; i++) (die() * 1e6).floor()], everyElement(inInclusiveRange(0, 999999)));
      expect(mulberry(5)(), mulberry(5)());
      for (final (x, y) in const [(0, 0), (3, 7), (-5, 12), (123456, 9)]) {
        expect(hash(x, y), inInclusiveRange(0, 1));
        expect(vnoise(x + .4, y + .3), inInclusiveRange(0, 1));
      }
    });

    test('a hue is turned without a change of light', () {
      const green = 0xFF38C4A6;
      final violet = turned(green, const Color(0xFFA98BFF));
      expect((Color(violet).computeLuminance() - const Color(green).computeLuminance()).abs(), lessThan(.09));
      expect(violet & 255, greaterThan(violet >> 8 & 255));
      expect(turned(green, const Color(0xFFA98BFF), by: 0) >> 16 & 255, closeTo(0x38, 2));
      expect(between(0xFF000000, 0xFFFFFFFF, 1), 0xFFFFFFFF);
    });

    test('one art pixel covers whole device pixels', () {
      for (final dpr in [1.0, 1.5, 2.0, 2.625, 3.0]) {
        stage.dpr = dpr;
        final px = artPixel(const Size(328, 200), 180, 96);
        expect((px * dpr - (px * dpr).round()).abs(), lessThan(1e-9), reason: '$dpr');
        expect(px * 180 <= 328.01, isTrue);
      }
      stage.dpr = 1;
    });

    test('words keep their marks in every language', () {
      for (final s in const ['Loading 38%', 'Ń kó àwọn ìwé wọlé', 'Na-ebubata akwụkwọ', 'Größe überprüfen', '¿Añadir más?', '読込中', '']) {
        final w = PixelWord(s, size: 13);
        expect(w.width, greaterThan(0));
        expect(w.base, inInclusiveRange(1, w.height));
        w.dispose();
      }
    });
  });

  group('round', () {
    test('each guest has his turn, and all cups come down at the end', () {
      for (var i = 0; i < guests; i++) {
        expect(Pose.of(i, 0, -1, 0).full, isTrue);
        expect(Pose.of(i, (i + .7) / guests, -1, 0).lift, greaterThan(.9), reason: '$i drinks');
        expect(Pose.of(i, (i + 1) / guests, -1, 0).full, isFalse, reason: '$i is done');
        expect(Pose.of(i, 1, 1.2, 0).toast, closeTo(1, .13), reason: '$i holds his cup up');
        expect(Pose.of(i, 1, 1.35 + i * Pose.wave + .13, 0).hit, greaterThanOrEqualTo(0), reason: '$i slams it');
        final after = Pose.of(i, 1, 9, 0);
        expect((after.toast, after.lift, after.full), (0, 0, false));
      }
    });

    testWidgets('it stands in every size, says how far it is and comes to rest', (t) async {
      final handle = t.ensureSemantics(), part = ValueNotifier(0.0);
      for (final (w, h) in const [(328.0, 8.0), (328.0, 60.0), (390.0, 152.0), (340.0, 142.0), (700.0, 200.0), (60.0, 30.0)]) {
        part.value = 0;
        await t.pumpWidget(frame(SizedBox(key: ValueKey((w, h)), width: w, child: ValueListenableBuilder(valueListenable: part, builder: (_, v, _) => PixelRound(ProgressData(v, label: 'New books', done: 'All here', height: h))))));
        await ready(t);
        expect(t.getSize(find.byType(PixelRound)), Size(w, h));
        part.value = .4;
        await t.pump();
        expect(t.getSemantics(find.byType(PixelRound)), isSemantics(label: 'New books', value: '40%'));
        await go(t, 1);
        part.value = 1;
        await t.pump();
        await rest(t);
        expect(t.takeException(), isNull);
      }
      handle.dispose();
    });

    testWidgets('its light is painted once, and not again for every picture', (t) async {
      await t.pumpWidget(frame(const SizedBox(width: 340, child: PixelRound(ProgressData(null, height: 142)))));
      await ready(t);
      await go(t, 8);
      final made = Ramp.made;
      await go(t, 4);
      expect(stage.running, isTrue);
      expect(Ramp.made - made, lessThan(30));
    });

    testWidgets('a bar that stands still stops the clock, news start it again, and failing is no loop', (t) async {
      final data = ValueNotifier<ProgressData>(const ProgressData(.3, height: 120));
      await t.pumpWidget(frame(SizedBox(width: 340, child: ValueListenableBuilder(valueListenable: data, builder: (_, d, _) => PixelRound(d)))));
      await ready(t);
      await rest(t, 12);
      data.value = const ProgressData(.5, height: 120);
      await t.pump();
      await t.pump();
      expect(stage.running, isTrue);
      data.value = const ProgressData(.5, height: 120, failed: true);
      await t.pump();
      await rest(t, 4);
      data.value = const ProgressData(null, height: 120);
      await t.pump();
      await go(t, 12);
      expect(stage.running, isTrue, reason: 'nobody knows how long it takes');
      await t.pumpWidget(const SizedBox());
      await rest(t, 2);
    });

    testWidgets('it does the wait before a book is read aloud, also in a hurry', (t) async {
      for (final small in [false, true]) {
        final data = ValueNotifier(WaitData(.7, small: small));
        await t.pumpWidget(frame(SizedBox(key: ValueKey(small), width: 390, height: 152, child: ValueListenableBuilder(valueListenable: data, builder: (_, d, _) => PixelRound(d)))));
        await ready(t);
        await go(t, .5);
        data.value = WaitData(.7, over: true, small: small);
        await go(t, small ? .7 : pixelRound.leave);
        await rest(t, 6);
        expect(t.takeException(), isNull);
      }
    });

    testWidgets('less motion shows how far it is at once', (t) async {
      final shot = GlobalKey(), part = ValueNotifier(0.0);
      await t.pumpWidget(frame(SizedBox(width: 340, child: ValueListenableBuilder(valueListenable: part, builder: (_, v, _) => PixelRound(ProgressData(v, height: 120)))), less: true, shot: shot));
      await ready(t);
      expect(stage.running, isFalse);
      final rail = {...tavernColors.table(FxRole.listen, A4Colors.night)}.difference({...tavernColors.table(FxRole.read, A4Colors.night)});
      Future<int> lit() async {
        var n = 0;
        await colorsOf(t, shot, (c) => n += rail.contains(c) ? 1 : 0);
        return n;
      }

      final before = await lit();
      part.value = .8;
      await t.pump();
      await t.pump();
      expect(await lit(), greaterThan(before + 800));
      expect(stage.running, isFalse);
    });

    testWidgets('only colours of the palette are on the screen', (t) async {
      final shot = GlobalKey();
      await t.pumpWidget(frame(const SizedBox(width: 340, child: PixelRound(ProgressData(.5, height: 116))), shot: shot));
      await ready(t);
      await go(t, 1);
      final all = {...tavernColors.table(FxRole.listen, A4Colors.night)};
      expect((await colorsOf(t, shot)).difference(all), isEmpty);
    });
  });

  group('keep', () {
    test('what a PIN is worth', () {
      expect([for (final p in const ['', '4', '47', '471', '4719', '47193', '471936', '4719360', '47193602', '471936025', '4719360258']) pinWorth(p)], [0, 0, 0, 0, 1, 2, 3, 3, 4, 4, 5]);
      for (final (easy, good) in const [('1111', '4719'), ('12345', '47193'), ('987654', '471936'), ('121212', '471936'), ('12341234', '47193602'), ('55555555', '47193602'), ('1122', '4719'), ('0123456789', '4719360258')]) {
        expect(easyPin(easy), isTrue, reason: easy);
        expect(pinWorth(easy), pinWorth(good) - 1, reason: easy);
        expect(easyPin(good), isFalse, reason: good);
      }
      expect(keepEnds, [0, 9, 26, 67, 100]);
    });

    late ValueNotifier<PinData> pin;
    var submitted = 0;
    String told(WidgetTester t) => t.widgetList<Text>(find.descendant(of: find.byType(PixelKeep), matching: find.byType(Text))).last.data!;
    PinData data(String v, [PinState s = PinState.typing]) => PinData(v, state: s, label: 'A new PIN', onChanged: (v) => pin.value = data(v), onSubmit: () => submitted++);
    Widget keep() => SizedBox(width: 330, child: ValueListenableBuilder(valueListenable: pin, builder: (_, d, _) => PixelKeep(d)));

    testWidgets('it is typed into a real field, and each digit arrives at once', (t) async {
      final handle = t.ensureSemantics();
      pin = ValueNotifier(data(''));
      submitted = 0;
      await t.pumpWidget(frame(keep()));
      await ready(t);
      await t.tapAt(t.getTopLeft(find.byType(PixelKeep)) + const Offset(100, 60));
      await t.pump();
      expect(t.testTextInput.isVisible, isTrue, reason: 'a press on the picture opens the keyboard');
      for (final v in const ['4', '47', '471', '4719', '47193', '471936', '4719360', '47193602', '4719360', '471936']) {
        t.testTextInput.enterText(v);
        await t.pump();
        expect(pin.value.value, v);
      }
      t.testTextInput.enterText('4719a');
      await t.pump();
      expect(pin.value.value, '4719');
      await t.testTextInput.receiveAction(TextInputAction.done);
      expect(submitted, 1);
      expect(find.semantics.byLabel('A new PIN'), findsAtLeast(1));
      await go(t, 1);
      expect(find.semantics.byLabel(RegExp('^Rope fence. .*step over a rope')), findsOne);
      await rest(t);
      handle.dispose();
    });

    for (final (v, tale) in const [('4719', 'Gone. It took him'), ('47193', 'Gone. The ladder took him'), ('471936', 'He fell in the moat'), ('47193602', 'He went home'), ('4719360258', 'He is on fire')]) {
      testWidgets('the raccoon and $v: $tale', (t) async {
        pin = ValueNotifier(data(''));
        await t.pumpWidget(frame(keep()));
        await ready(t);
        pin.value = data(v);
        await t.pump();
        final left = await rest(t, 30);
        expect(left, greaterThan(2));
        expect(told(t), startsWith(tale));
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('typing on sends him home, a wrong one falls to pieces, and the right one ends it', (t) async {
      pin = ValueNotifier(data('4719'));
      await t.pumpWidget(frame(keep()));
      await ready(t);
      pin.value = data('47193');
      await go(t, 2.6);
      pin.value = data('471936');
      await go(t, 1);
      expect(told(t), isNot(startsWith('Gone')));
      pin.value = data('471936', PinState.wrong);
      await t.pump();
      await t.pump();
      expect(pin.value.value, '');
      expect(told(t), 'That was a different one. Once more');
      await rest(t);
      pin.value = data('4719', PinState.right);
      await t.pump();
      expect(told(t), 'Locked. Nobody gets in');
      await rest(t);
    });

    testWidgets('less motion builds at once and nobody comes', (t) async {
      final shot = GlobalKey();
      pin = ValueNotifier(data(''));
      await t.pumpWidget(frame(keep(), less: true, shot: shot));
      await ready(t);
      pin.value = data('4719360258');
      await t.pump();
      await t.pump();
      expect(told(t), 'There is a dragon now');
      expect(await colorsOf(t, shot), contains(0xFFFFE14A), reason: 'the eye of the dragon');
      expect(stage.running, isFalse);
    });

    testWidgets('it fits a small phone with large letters', (t) async {
      t.view
        ..physicalSize = const Size(720, 1280)
        ..devicePixelRatio = 2;
      addTearDown(t.view.reset);
      pin = ValueNotifier(data('471936025814'));
      await t.pumpWidget(frame(keep(), scale: 1.6));
      await ready(t);
      final before = t.getSize(find.byType(PixelKeep));
      expect(before.width, lessThanOrEqualTo(330));
      await t.tap(find.byType(Touch));
      await t.pump();
      pin.value = data('47');
      await go(t, 1);
      expect(t.getSize(find.byType(PixelKeep)), before, reason: 'nothing round it may jump');
      expect(t.takeException(), isNull);
      await rest(t);
    });
  });

  group('sigil', () {
    testWidgets('from 24 to 160 points, and never without a size', (t) async {
      for (final (wish, room, side) in const [(24.0, 400.0, 24.0), (160.0, 400.0, 160.0), (8.0, 400.0, 48.0), (100.0, 40.0, 40.0), (300.0, 400.0, 160.0)]) {
        await t.pumpWidget(frame(SizedBox(key: ValueKey(wish), width: room, height: room, child: PixelSigil(ProgressData(null, height: wish)))));
        await go(t, .2);
        expect(t.getSize(find.descendant(of: find.byType(PixelSigil), matching: find.byType(CustomPaint))), Size.square(side));
        expect(t.takeException(), isNull);
      }
    });

    test('its states', () {
      final s = SigilState();
      void go(double seconds) {
        for (var i = 0; i < seconds * 60; i++) {
          s.step(1 / 60);
        }
      }

      go(2);
      expect(s.done || s.failed, isFalse);
      expect(s.heat.any((h) => h > .5) && s.heat.any((h) => h < .1), isTrue, reason: 'a comet of runes');
      s.want = .5;
      go(1);
      expect(s.p, closeTo(.5, 1e-6));
      expect([for (final h in s.heat) h.round()], [for (var i = 0; i < 16; i++) i < 8 ? 1 : 0]);
      go(2);
      expect(s.stall, greaterThan(.9));
      s.want = 1;
      go(.4);
      expect(s.done, isTrue);
      s
        ..reset()
        ..want = .3;
      go(1);
      s.fail();
      go(3);
      expect(s.failed, isTrue);
      expect(s.heat, everyElement(closeTo(.45, .01)));
      s
        ..reset()
        ..want = null;
      go(1);
      expect(s.done || s.failed, isFalse);
    });

    testWidgets('it turns while it waits, glows, cracks, starts again and rests', (t) async {
      final handle = t.ensureSemantics(), d = ValueNotifier<ProgressData>(const ProgressData(null, label: 'Looking it up', height: 97));
      await t.pumpWidget(frame(ValueListenableBuilder(valueListenable: d, builder: (_, d, _) => PixelSigil(d))));
      await go(t, 5);
      expect(stage.running, isTrue);
      expect(t.getSemantics(find.byType(PixelSigil)).label, 'Looking it up');
      d.value = const ProgressData(1, label: 'Looking it up', height: 97);
      await t.pump();
      expect(t.getSemantics(find.byType(PixelSigil)).value, '100%');
      await rest(t, 8);
      d.value = const ProgressData(.2, height: 97, failed: true);
      await t.pump();
      await rest(t, 6);
      d.value = const ProgressData(null, height: 97);
      await go(t, 1);
      expect(stage.running, isTrue);
      await t.pumpWidget(const SizedBox());
      await rest(t, 2);
      handle.dispose();
    });

    testWidgets('less motion: a still picture for each state, in the colours of the palette', (t) async {
      final shot = GlobalKey(), d = ValueNotifier<ProgressData>(const ProgressData(null, height: 97, role: FxRole.read));
      await t.pumpWidget(frame(ValueListenableBuilder(valueListenable: d, builder: (_, d, _) => PixelSigil(d)), less: true, shot: shot));
      await t.pump();
      final all = {...sigilColors.table(FxRole.read, A4Colors.night)};
      final pictures = <Set<int>>[];
      for (final next in const [ProgressData(.4, height: 97, role: FxRole.read), ProgressData(1, height: 97, role: FxRole.read), ProgressData(1, height: 97, role: FxRole.read, failed: true)]) {
        pictures.add(await colorsOf(t, shot));
        d.value = next;
        await t.pump();
        await t.pump();
        expect(stage.running, isFalse);
      }
      pictures.add(await colorsOf(t, shot));
      for (final p in pictures) {
        expect(p.length, greaterThan(8));
        expect(p.difference(all), isEmpty);
      }
    });
  });

  testWidgets('what a picture costs', (t) async {
    Future<double> cost(Widget w, double seconds) async {
      await t.pumpWidget(frame(w));
      await ready(t);
      await go(t, .5);
      FxPainter.cost.reset();
      await go(t, seconds);
      return FxPainter.cost.elapsedMicroseconds / 1000 / (seconds * 60);
    }

    // Counted in the slow mode of tests. The app needs a fraction of it.
    expect(await cost(const PixelSigil(ProgressData(null, height: 97)), 2), lessThan(12));
    expect(await cost(const SizedBox(width: 340, child: PixelRound(ProgressData(null, height: 140))), 2), lessThan(40));
    await t.pumpWidget(const SizedBox());
  });
}
