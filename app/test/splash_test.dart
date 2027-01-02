import 'dart:io';

import 'package:all4one/buddy/buddy.dart';
import 'package:all4one/main.dart';
import 'package:all4one/motion/kit.dart';
import 'package:all4one/ui/about_screen.dart' show appVersion;
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/lock_screen.dart';
import 'package:all4one/ui/nook.dart';
import 'package:all4one/ui/settings_screen.dart' show hashPin;
import 'package:all4one/ui/shell.dart' show shellTab;
import 'package:all4one/ui/splash.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4splash');
    app = App.open(dir.path);
    arrival.end();
  });
  tearDown(() {
    app.store.close();
    dir.deleteSync(recursive: true);
  });

  /// Everything of the finished app but main().
  Future<void> open(WidgetTester t, Opening opening, {Size size = const Size(390, 844)}) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      await Words.load('en');
      await buddyShelf.need(Species.silk);
    });
    await t.pumpWidget(All4one(opening: opening));
    await t.pump();
  }

  /// A few frames more than [seconds], as the clock starts after the first ones.
  Future<void> play(WidgetTester t, double seconds) async {
    for (var i = 0; i < seconds * 60; i++) {
      await t.pump(const Duration(microseconds: 16667));
    }
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  }

  Finder splash() => find.byType(Splash);

  test('which film a start gets', () {
    final s = app.settings;
    Opening of({bool plain = true, bool still = false, bool phone = true}) => openingOf(s, plain: plain, still: still, phone: phone);
    expect(of(), Opening.full, reason: 'the first start');
    expect(of(plain: false), Opening.none, reason: 'a file, a notification, a media button, or back from the background');
    expect(of(still: true), Opening.fade);
    s.note('lastVersion', appVersion);
    expect(of(), Opening.short);
    s.note('lastVersion', '0.2.0');
    expect(of(), Opening.full, reason: 'after an update');
    s.set('splash', 'short');
    s.note('lastVersion', appVersion);
    expect(of(), Opening.short);
    s.set('splash', 'full');
    expect(of(), Opening.full);
    expect(of(still: true), Opening.fade);
    s.set('splash', 'off');
    expect(of(phone: false), Opening.none);
    expect(of(), Opening.fade, reason: 'the picture of the system has to go');
    expect(of(plain: false), Opening.none);
  });

  test('every language has its boom and its welcome', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final l in Words.codes) {
      await Words.load(l);
      expect(Words.of('don', l), isNotNull, reason: l);
      expect(welcomeHome[l], isNotEmpty, reason: l);
    }
    app.settings.set('lang', 'sw');
    expect(splashLang(app.settings), 'sw');
    app.settings.set('soundWords', 'ja');
    expect(splashLang(app.settings), 'ja');
  });

  for (final (opening, long) in [(Opening.full, 2.52), (Opening.short, 1.24)]) {
    testWidgets('the ${opening.name} film ends by itself, on time, and nothing runs after it', (t) async {
      await open(t, opening);
      expect(arrival.playing, isTrue);
      expect(arrival.covered, isTrue);
      await play(t, long - .15);
      expect(splash(), findsOneWidget);
      await play(t, .25);
      expect(splash(), findsNothing);
      expect(arrival.playing, isFalse);
      expect(arrival.covered, isFalse);
      expect(app.settings.raw('lastVersion'), appVersion);
      await t.pump(const Duration(seconds: 1));
      // The buddy of the library begins to move once its picture has been read, and goes by the real clock.
      for (var i = 0; i < 200 && t.binding.hasScheduledFrame; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 20));
      }
      expect(t.binding.hasScheduledFrame, isFalse);
      expect(stage.running, isFalse);
      await close(t);
    });
  }

  for (final (name, size, word) in [('the library', const Size(390, 844), true), ('a small phone', const Size(360, 640), true), ('the wide rail', const Size(1180, 780), true), ('the narrow rail', const Size(800, 700), false)]) {
    testWidgets('it lands on $name', (t) async {
      await open(t, Opening.short, size: size);
      final box = t.renderObject<RenderBox>(splash()), to = Nook.landing(box)!, there = t.getRect(find.byType(Nook));
      expect(to.word, word);
      final mark = to.at + Mark.top * to.scale;
      expect(there.contains(mark), isTrue, reason: '$mark in $there');
      expect(there.left, lessThan(60));
      expect(there.top, lessThan(24));
      await close(t);
    });
  }

  testWidgets('with a lock it lands there, and the keyboard waits for it', (t) async {
    app.settings.set('pinHash', hashPin('1234', 'salt'));
    await open(t, Opening.short);
    final to = Nook.landing(t.renderObject<RenderBox>(splash()))!;
    final there = t.getRect(find.descendant(of: find.byType(LockScreen), matching: find.byType(Nook)));
    expect(there.contains(to.at + Mark.top * to.scale), isTrue);
    expect(t.testTextInput.isVisible, isFalse);
    await play(t, 1.4);
    expect(splash(), findsNothing);
    expect(find.byType(LockScreen), findsOneWidget);
    expect(t.testTextInput.isVisible, isTrue);
    await close(t);
  });

  testWidgets('the lock has the keyboard, and gives it back to the app', (t) async {
    app.settings.set('pinHash', hashPin('1234', 'salt'));
    await open(t, Opening.none, size: const Size(1180, 780));
    await play(t, .4);
    expect(t.testTextInput.isVisible, isTrue);
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.digit4);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await play(t, .1);
    expect(shellTab.value, 0, reason: 'nothing below hears a key');
    await t.enterText(find.byType(EditableText), '1234');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await play(t, .8);
    expect(find.byType(LockScreen), findsNothing);
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.digit4);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await play(t, .1);
    expect(shellTab.value, 3);
    shellTab.value = 0;
    await close(t);
  });

  test('on a phone it begins where the system had its picture, and the leap lifts it', () {
    for (final short in [true, false]) {
      final film = SplashFilm(short: short, colors: A4Colors.night, window: 900)..size = const Size(400, 852);
      expect(film.cy, 450);
      film.step(short ? .2 : .4);
      expect(film.cy, 450);
      film.step(.25);
      expect(film.cy, closeTo(852 * .46, .01));
    }
  });

  testWidgets('a welcome page takes it before the library, and the lock before that', (t) async {
    await t.pumpWidget(const Directionality(textDirection: TextDirection.ltr, child: Column(children: [Nook(home: 1), SizedBox(height: 50), Nook(home: 2, scale: .5)])));
    final space = t.renderObject<RenderBox>(find.byType(Column));
    expect(Nook.landing(space)!.scale, .5);
    await t.pumpWidget(const Directionality(textDirection: TextDirection.ltr, child: Column(children: [Nook(home: 1), Nook(home: 3, scale: .7), Nook(home: 2, scale: .5)])));
    expect(Nook.landing(space)!.scale, .7);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a tap skips it, and the next one is for the app', (t) async {
    await open(t, Opening.full);
    await play(t, .3);
    await t.tapAt(const Offset(343, 805));
    await t.pump();
    // The name is on its way: the bar below hears this one already.
    await t.tapAt(const Offset(343, 805));
    await play(t, .4);
    expect(splash(), findsNothing);
    expect(find.text('Books stay on this device'), findsOneWidget);
    await close(t);
  });

  testWidgets('a file that comes in ends it at once', (t) async {
    await open(t, Opening.full);
    await play(t, .5);
    arrival.end();
    await t.pump();
    expect(splash(), findsNothing);
    expect(arrival.covered, isFalse);
    await close(t);
  });

  testWidgets('it does not go on in the background', (t) async {
    await open(t, Opening.full);
    await play(t, .2);
    t.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump();
    t.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(splash(), findsNothing);
    await close(t);
  });

  testWidgets('less motion fades in a sixth of a second, also when the device tells late', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    for (final o in [Opening.fade, Opening.full]) {
      await open(t, o);
      expect(splash(), findsOneWidget);
      await play(t, .08);
      expect(splash(), findsOneWidget);
      expect(arrival.playing, isFalse);
      await play(t, .12);
      expect(splash(), findsNothing);
      await close(t);
    }
    expect(app.settings.raw('lastVersion'), isNull);
  });

  testWidgets('without a buddy it plays all the same', (t) async {
    app.settings.set('buddyOn', false);
    await open(t, Opening.full);
    await play(t, 2.7);
    expect(splash(), findsNothing);
    await close(t);
  });

  group('the logo', () {
    Widget frame({bool less = false}) => A4Theme(
        colors: A4Colors.night,
        child: MediaQuery(
          data: MediaQueryData(size: const Size(800, 600), disableAnimations: less),
          child: Directionality(textDirection: TextDirection.ltr, child: MotionScope(settings: app.settings, child: const FxOverlay(child: Center(child: Nook(scale: 1))))),
        ));

    testWidgets('moves now and then, falls asleep and wakes up, with no clock in between', (t) async {
      await t.pumpWidget(frame());
      await t.pump();
      expect(t.binding.hasScheduledFrame, isFalse);
      var moved = 0;
      Future<void> pass(int seconds) async {
        for (var s = 0; s < seconds; s++) {
          await t.pump(const Duration(seconds: 1));
          if (!t.binding.hasScheduledFrame) continue;
          moved++;
          await play(t, .8);
          expect(t.binding.hasScheduledFrame, isFalse);
        }
      }

      await pass(118);
      expect(moved, inInclusiveRange(1, 6));
      moved = 0;
      await pass(6);
      moved = 0;
      await pass(300);
      expect(moved, 0, reason: 'asleep');
      await t.tapAt(const Offset(5, 5));
      expect(t.binding.hasScheduledFrame, isTrue);
      await play(t, .8);
      await pass(62);
      expect(moved, greaterThan(0), reason: 'awake again');
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('a tap lets the buddy out once, over everything and never in the way', (t) async {
      await t.runAsync(() => buddyShelf.need(Species.silk));
      await t.pumpWidget(frame());
      final before = t.getRect(find.byType(Nook));
      await t.tap(find.byType(Nook));
      await t.pump();
      expect(stage.running, isTrue);
      expect(t.getRect(find.byType(Nook)), before);
      await play(t, 2.4);
      expect(stage.running, isFalse);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('looks after a file that is dragged', (t) async {
      await t.pumpWidget(frame());
      nookSees.value = const Offset(10, 10);
      await t.pump();
      expect(t.binding.hasScheduledFrame, isTrue);
      await play(t, .8);
      expect(t.binding.hasScheduledFrame, isFalse);
      nookSees.value = null;
      await play(t, .8);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('stands still with less motion', (t) async {
      await t.pumpWidget(frame(less: true));
      for (var s = 0; s < 70; s++) {
        await t.pump(const Duration(seconds: 1));
        expect(t.binding.hasScheduledFrame, isFalse);
      }
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('is read as the name', (t) async {
      final s = t.ensureSemantics();
      await t.pumpWidget(frame());
      expect(find.bySemanticsLabel('one4all'), findsOneWidget);
      s.dispose();
      await t.pumpWidget(const SizedBox());
    });
  });
}
