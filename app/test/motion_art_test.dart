import 'dart:io';

import 'package:all4one/motion/art.dart';
import 'package:all4one/motion/cartoon/toggle.dart';
import 'package:all4one/motion/cockpit/loading.dart';
import 'package:all4one/motion/kit.dart';
import 'package:all4one/motion/signs.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget frame(Widget child, {bool less = false, Map<Place, String> places = const {}, A4Colors? colors}) => A4Theme(
      colors: colors ?? A4Colors.night,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: const MediaQueryData(size: Size(800, 600)),
          child: Motion(look: MotionLook(reduced: less, places: places), child: FxOverlay(child: Center(child: child))),
        ),
      ),
    );

/// The pictures come after the first frame, from real files.
Future<void> art(WidgetTester t) async {
  await t.pump();
  await t.runAsync(ArtBook.settled);
  await t.pump();
}

Future<void> rest(WidgetTester t) async {
  for (var i = 0; i < 600 && (stage.running || i == 0); i++) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

void main() {
  for (final (book, controls) in [(ArtBook.cartoon, ['button', 'toggle', 'slider', 'checkbox', 'radio', 'input', 'tabs', 'progress', 'rating', 'toast', 'tooltip']), (ArtBook.cockpit, ['launch', 'dial', 'checklist', 'lock', 'mode', 'alert', 'tabs', 'agent', 'loading', 'stepper', 'input'])]) {
    testWidgets('every picture of the ${book.family} controls is there in three roles, and goes again', (t) async {
      await t.runAsync(() async {
        await book.open();
        for (final c in controls) {
          expect(book.of(c), isNotEmpty, reason: c);
          for (final role in [FxRole.read, FxRole.listen, FxRole.danger, FxRole.done]) {
            final held = book.hold(book.of(c), role);
            await held.load();
            expect(held.ready, isTrue, reason: '$c ${role.name}');
            for (final n in held.names) {
              final d = held.drawing(n), i = held.image(n)!;
              if (d.strip == null) expect(i.width / i.height, closeTo(d.aspect, d.aspect * .03), reason: n);
              for (final s in d.slots.values) {
                expect(const Rect.fromLTRB(0, 0, 1.001, 1.001).contains(s.box.bottomRight) && s.size > 0, isTrue, reason: '$n ${s.key}');
              }
            }
            held.leave();
          }
        }
      });
      WidgetsBinding.instance.scheduleFrame();
      await t.pump();
      expect(book.held, 0);
    });
  }

  test('all art together stays under 6 MB', () {
    final all = Directory('assets/motion').listSync(recursive: true).whereType<File>();
    expect(all.fold(0, (n, f) => n + f.lengthSync()), lessThan(6 * 1024 * 1024));
  });

  test('every sign has its word in twelve languages', () {
    addTearDown(() => Signs.code = null);
    for (final code in Words.codes) {
      Signs.code = code;
      for (final k in Signs.keys) {
        expect(Signs.of(k).trim(), isNotEmpty, reason: '$k in $code');
      }
    }
    Signs.code = 'ja';
    expect(Signs.of('on'), 'オン');
  });

  testWidgets('a picture that is still coming never holds anything up', (t) async {
    var on = false;
    await t.pumpWidget(frame(StatefulBuilder(builder: (context, set) => CartoonToggle(ToggleData(on, onChanged: (v) => set(() => on = v), label: 'Lamp')))));
    final size = t.getSize(find.byType(CartoonToggle));
    await t.tap(find.byType(CartoonToggle));
    expect(on, isTrue);
    await art(t);
    expect(t.getSize(find.byType(CartoonToggle)), size);
    await rest(t);
  });

  testWidgets('two that look the same share their pictures, and the last one lets go of them', (t) async {
    var n = 2;
    late StateSetter set;
    await t.pumpWidget(frame(StatefulBuilder(builder: (context, s) {
      set = s;
      return Row(mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < n; i++) const CartoonToggle(ToggleData(true))]);
    })));
    await art(t);
    expect(ArtBook.cartoon.held, 5);
    set(() => n = 1);
    await t.pump();
    await t.pump();
    expect(ArtBook.cartoon.held, 5);
    set(() => n = 0);
    await t.pump();
    await t.pump();
    expect(ArtBook.cartoon.held, 0);
  });

  group('the cartoon toggle', () {
    testWidgets('changes in the same frame, ten times in a row, and comes to rest', (t) async {
      await t.runAsync(() => Words.load('en'));
      var on = false, n = 0;
      await t.pumpWidget(frame(StatefulBuilder(builder: (context, set) => CartoonToggle(ToggleData(on, onChanged: (v) => set(() {
            on = v;
            n++;
          }), label: 'Lamp')))));
      await art(t);
      for (var i = 1; i <= 10; i++) {
        await t.tap(find.byType(CartoonToggle));
        expect(n, i);
        expect(on, i.isOdd);
        await t.pump(const Duration(milliseconds: 60));
      }
      expect(stage.running, isTrue);
      await rest(t);
      expect(stage.running, isFalse);
      expect(stage.pieces, 0);
    });

    testWidgets('says what it is and works from the keyboard', (t) async {
      final handle = t.ensureSemantics();
      var on = false;
      await t.pumpWidget(frame(Shortcuts(
        shortcuts: WidgetsApp.defaultShortcuts,
        child: Actions(
          actions: WidgetsApp.defaultActions,
          child: FocusScope(autofocus: true, child: StatefulBuilder(builder: (context, set) => CartoonToggle(ToggleData(on, onChanged: (v) => set(() => on = v), label: 'Lamp')))),
        ),
      )));
      await art(t);
      expect(t.getSemantics(find.byType(Touch)), isSemantics(label: 'Lamp', hasToggledState: true, isToggled: false, hasTapAction: true));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await t.pump();
      expect(on, isTrue);
      expect(t.getSemantics(find.byType(Touch)), isSemantics(isToggled: true));
      await rest(t);
      handle.dispose();
    });

    testWidgets('with less motion it is at its end at once', (t) async {
      var on = false;
      await t.pumpWidget(frame(less: true, StatefulBuilder(builder: (context, set) => CartoonToggle(ToggleData(on, onChanged: (v) => set(() => on = v))))));
      await art(t);
      await t.tap(find.byType(CartoonToggle));
      expect(on, isTrue);
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      expect(stage.pieces, 0);
      expect(stage.running, isFalse);
      expect(SchedulerBinding.instance.transientCallbackCount, 0);
    });

    testWidgets('is at least 44 high to touch, in a row and alone', (t) async {
      for (final w in [70.0, 160.0, 360.0]) {
        await t.pumpWidget(frame(SizedBox(width: w, child: Center(child: CartoonToggle(ToggleData(false, onChanged: (_) {}))))));
        await t.pump();
        final s = t.getSize(find.byType(Touch));
        expect(s.width <= w && s.height >= 44, isTrue, reason: '$w gave $s');
      }
    });
  });

  group('the cockpit gauge', () {
    Widget at(double? v, {bool failed = false, bool less = false, double? high}) =>
        frame(SizedBox(width: 340, height: high, child: CockpitLoading(ProgressData(v, failed: failed))), less: less);

    testWidgets('follows, is struck at the end and comes to rest', (t) async {
      await t.runAsync(() => Words.load('en'));
      await t.pumpWidget(at(.1));
      await art(t);
      await rest(t);
      expect(stage.running, isFalse);
      await t.pumpWidget(at(.7));
      await t.pump(const Duration(milliseconds: 16));
      expect(stage.running, isTrue);
      await rest(t);
      expect(stage.running, isFalse, reason: 'a bar that stands still draws nothing');
      await t.pumpWidget(at(1));
      await t.pump(const Duration(milliseconds: 600));
      for (var i = 0; i < 40; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(stage.pieces, greaterThan(0));
      await rest(t);
      expect(stage.running, isFalse);
      expect(stage.pieces, 0);
    });

    testWidgets('fits any height that a place gives, also when it breaks or nobody knows how far it is', (t) async {
      for (final h in [60.0, 84.0, 152.0, null]) {
        for (final (v, failed) in [(.4, false), (.4, true), (null, false), (1.0, false)]) {
          await t.pumpWidget(at(v, failed: failed, high: h));
          await art(t);
          expect(t.takeException(), isNull);
          expect(t.getSize(find.descendant(of: find.byType(CockpitLoading), matching: find.byType(CustomPaint))).height, lessThanOrEqualTo(h ?? 200));
        }
      }
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 3));
    });

    testWidgets('with less motion it only shows', (t) async {
      await t.pumpWidget(at(.4, less: true));
      await art(t);
      await t.pumpWidget(at(1, less: true));
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      expect(stage.running, isFalse);
      expect(stage.pieces, 0);
    });
  });
}
