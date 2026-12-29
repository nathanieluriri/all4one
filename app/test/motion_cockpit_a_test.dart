import 'package:all4one/motion/art.dart';
import 'package:all4one/motion/cockpit/checklist.dart';
import 'package:all4one/motion/cockpit/dial.dart';
import 'package:all4one/motion/cockpit/launch.dart';
import 'package:all4one/motion/cockpit/loading.dart';
import 'package:all4one/motion/cockpit/lock.dart';
import 'package:all4one/motion/cockpit/mode.dart';
import 'package:all4one/motion/controls.dart';
import 'package:all4one/motion/kit.dart';
import 'package:all4one/motion/signs.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget frame(Widget child, {bool less = false, double scale = 1, A4Colors? colors}) => A4Theme(
      colors: colors ?? A4Colors.night,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: MediaQuery(
          data: MediaQueryData(size: const Size(800, 600), textScaler: TextScaler.linear(scale)),
          child: Motion(
            look: MotionLook(reduced: less),
            child: Shortcuts(shortcuts: WidgetsApp.defaultShortcuts, child: Actions(actions: WidgetsApp.defaultActions, child: FocusScope(autofocus: true, child: FxOverlay(child: Center(child: child))))),
          ),
        ),
      ),
    );

Future<void> art(WidgetTester t) async {
  await t.pump();
  await t.runAsync(ArtBook.settled);
  await t.pump();
}

Future<void> run(WidgetTester t, double seconds) async {
  for (var i = 0; i < seconds * 60; i++) {
    await t.pump(const Duration(microseconds: 16667));
  }
}

Future<void> rest(WidgetTester t) async {
  for (var i = 0; i < 1500 && (stage.running || i == 0); i++) {
    await t.pump(const Duration(milliseconds: 16));
  }
  expect(stage.running, isFalse);
  expect(stage.pieces, 0);
}

/// Shows [build] again whenever it asks for it.
class Live extends StatefulWidget {
  const Live(this.build, {super.key});
  final Widget Function(StateSetter set) build;
  @override
  State<Live> createState() => _LiveState();
}

class _LiveState extends State<Live> {
  @override
  Widget build(BuildContext context) => widget.build(setState);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Opened inside a test they would belong to its clock, which stops with it.
  setUpAll(() => Future.wait([Words.load('en'), ArtBook.cockpit.open()]));

  test('each of them is worn at its places', () {
    for (final (id, places) in const [
      ('cockpit.launch', [Place.bigReset, Place.sendOff]),
      ('cockpit.dial', [Place.speed, Place.volume]),
      ('cockpit.checklist', [Place.setUp]),
      ('cockpit.lock', [Place.unlock]),
      ('cockpit.mode', [Place.focus, Place.toggle]),
    ]) {
      expect(controls[id]!.places.toSet(), places.toSet());
      for (final p in places) {
        expect(MotionLook(places: {p: id}).at(p)?.id, id);
      }
    }
  });

  testWidgets('worn in a wide room they keep their own size, in a low one they fit', (t) async {
    final worn = <(String, Object)>[
      ('cockpit.launch', HoldData('Put every setting back', () {}, done: 'Done')),
      ('cockpit.dial', AmountData(3, min: 0, max: 12, onChanged: (_) {})),
      ('cockpit.checklist', const StepsData(['One', 'Two', 'Three', 'Four', 'Five'], 2)),
      ('cockpit.lock', UnlockData(open: false, onOpened: () {})),
      ('cockpit.mode', ToggleData(true, onChanged: (_) {})),
    ];
    for (final (id, data) in worn) {
      for (final (w, h) in [(780.0, 590.0), (328.0, 200.0), (328.0, 110.0), (200.0, 90.0)]) {
        await t.pumpWidget(frame(SizedBox(width: w, height: h, child: controls[id]!.wear(data))));
        await art(t);
        expect(t.takeException(), isNull, reason: '$id in $w by $h');
        final own = t.getSize(find.byWidgetPredicate((x) => x.runtimeType.toString() == 'Cockpit${id[8].toUpperCase()}${id.substring(9)}'));
        expect(own.width <= 460 && own.height <= h, isTrue, reason: '$id is $own in $w by $h');
      }
    }
    await rest(t);
  });

  group('launch', () {
    const button = Offset(.755, .42);
    late int done;
    setUp(() => done = 0);
    Widget at({double seconds = 1.2, Work work = Work.idle, bool less = false, double scale = 1, String label = 'Put every setting back', double width = 340}) => frame(less: less, scale: scale, SizedBox(width: width, child: CockpitLaunch(HoldData(label, () => done++, seconds: seconds, work: work, done: 'All back'))));
    Offset hit(WidgetTester t) {
      final r = t.getRect(find.byType(CockpitLaunch));
      return r.topLeft + Offset(r.width * button.dx, r.width * 924 / 1500 * button.dy);
    }

    testWidgets('one touch that stays lifts the guard, counts and goes off once', (t) async {
      await t.pumpWidget(at());
      await art(t);
      final finger = await t.startGesture(hit(t));
      await run(t, 1);
      expect(done, 0);
      await run(t, .6);
      expect(done, 1);
      await finger.up();
      await run(t, 1);
      expect(find.text('All back'), findsOneWidget);
      await rest(t);
      expect(done, 1);
    });

    testWidgets('letting go early is safe, says so, and the box stays', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(at());
      await art(t);
      final size = t.getSize(find.byType(CockpitLaunch));
      final finger = await t.startGesture(hit(t));
      await run(t, 1.1);
      await finger.up();
      await t.pump();
      expect(t.getSemantics(find.byType(CockpitLaunch)).label, contains(Signs.of('stopped')));
      expect(t.getSize(find.byType(CockpitLaunch)), size);
      await rest(t);
      expect(done, 0);
      expect(t.getSemantics(find.byType(CockpitLaunch)).label, 'Put every setting back');
      handle.dispose();
    });

    testWidgets('ten quick taps do nothing but answer, and sliding off stops it', (t) async {
      await t.pumpWidget(at());
      await art(t);
      for (var i = 0; i < 10; i++) {
        await t.tapAt(hit(t));
        await t.pump(const Duration(milliseconds: 70));
      }
      expect(done, 0);
      final finger = await t.startGesture(hit(t));
      await run(t, .6);
      await finger.moveBy(const Offset(200, 0));
      await run(t, 2);
      expect(done, 0);
      await finger.up();
      await rest(t);
    });

    testWidgets('a list under the finger still scrolls, and nothing goes off', (t) async {
      final list = ScrollController();
      await t.pumpWidget(frame(SizedBox(width: 340, height: 300, child: SingleChildScrollView(controller: list, child: Column(children: [CockpitLaunch(HoldData('Reset', () => done++)), const SizedBox(height: 900)])))));
      await art(t);
      await t.dragFrom(hit(t), const Offset(0, -80));
      expect(list.offset, greaterThan(20));
      await rest(t);
      expect(done, 0);
    });

    testWidgets('0 seconds: a tap is enough, ten taps are ten', (t) async {
      await t.pumpWidget(at(seconds: 0));
      await art(t);
      for (var i = 1; i <= 10; i++) {
        await t.tapAt(hit(t));
        expect(done, i);
        await t.pump(const Duration(milliseconds: 60));
      }
      await rest(t);
    });

    testWidgets('works from the keyboard and from a screen reader', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(at());
      await art(t);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      await t.sendKeyDownEvent(LogicalKeyboardKey.space);
      await run(t, .8);
      await t.sendKeyUpEvent(LogicalKeyboardKey.space);
      await run(t, 1);
      expect(done, 0);
      await t.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await run(t, 1.8);
      await t.sendKeyUpEvent(LogicalKeyboardKey.enter);
      expect(done, 1);
      await rest(t);
      final node = t.getSemantics(find.byType(CockpitLaunch));
      expect(node, isSemantics(label: 'Put every setting back', isButton: true, hasTapAction: true, hasLongPressAction: true));
      t.semantics.tap(find.semantics.byLabel('Put every setting back'));
      await run(t, 1);
      t.semantics.tap(find.semantics.byLabel('Put every setting back'));
      await run(t, 2);
      expect(done, 1, reason: 'the second one stops it');
      await rest(t);
      t.semantics.tap(find.semantics.byLabel('Put every setting back'));
      await run(t, 3.2);
      expect(done, 2);
      await rest(t);
      handle.dispose();
    });

    testWidgets('waits for the work behind it, and shows when that fails', (t) async {
      await t.pumpWidget(at(seconds: 0));
      await art(t);
      await t.tapAt(hit(t));
      await t.pumpWidget(at(seconds: 0, work: Work.writing));
      await run(t, 3);
      await t.pumpWidget(at(seconds: 0, work: Work.done));
      await run(t, 1);
      expect(find.text('All back'), findsOneWidget);
      await t.pumpWidget(at(seconds: 0, work: Work.writing));
      await t.pumpWidget(at(seconds: 0, work: Work.failed));
      await rest(t);
    });

    testWidgets('less motion: the same rules, and nothing flies', (t) async {
      await t.pumpWidget(at(less: true));
      await art(t);
      final finger = await t.startGesture(hit(t));
      await run(t, .8);
      expect(stage.pieces, 0);
      expect(done, 0);
      await run(t, 1);
      expect(done, 1);
      await finger.up();
      expect(stage.pieces, 0);
      await rest(t);
    });

    testWidgets('long words at 360 and text size 1.6', (t) async {
      await t.pumpWidget(at(scale: 1.6, width: 328, label: 'Alle Einstellungen wieder so machen wie am allerersten Tag'));
      await art(t);
      expect(t.takeException(), isNull);
      expect(t.getSize(find.byType(CockpitLaunch)).width, 328);
    });
  });

  group('dial', () {
    late double v;
    late int ends;
    setUp(() {
      v = 1;
      ends = 0;
    });
    Widget at({bool less = false, double min = .5, double max = 3, int? steps = 50, double width = 340}) => frame(less: less, SizedBox(width: width, child: Live((set) => CockpitDial(AmountData(v, min: min, max: max, steps: steps, usual: 1, label: 'Speed', say: (v) => '${v.toStringAsFixed(2)}x', onChanged: (n) => set(() => v = n), onEnd: (_) => ends++)))));
    Offset mid(WidgetTester t) {
      final r = t.getRect(find.byType(CockpitDial));
      return r.topLeft + Offset(r.width * .236, r.width * 913 / 1500 * .432);
    }

    testWidgets('turns with the finger, always on a step, in the same frame', (t) async {
      await t.pumpWidget(at());
      await art(t);
      final o = mid(t), finger = await t.startGesture(o + const Offset(-20, 0));
      expect(v, 1);
      await finger.moveTo(o + const Offset(-14, -14));
      final first = v;
      expect(first, greaterThan(1.2));
      expect(((first - .5) / .05 - ((first - .5) / .05).round()).abs(), lessThan(1e-6));
      await finger.moveTo(o + const Offset(0, -20));
      expect(v, greaterThan(first));
      for (var a = -90; a <= 60; a += 15) {
        await finger.moveTo(o + Offset.fromDirection(a * 3.14159 / 180, 20));
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(v, 3);
      expect(ends, 0);
      await finger.up();
      expect(ends, 1);
      await run(t, .3);
      expect(stage.pieces, greaterThan(0));
      await rest(t);
    });

    testWidgets('a touch on the lamps goes there at once', (t) async {
      await t.pumpWidget(at());
      await art(t);
      await t.tapAt(mid(t) + const Offset(0, -40));
      expect(v, closeTo(1.8, .11));
      await rest(t);
    });

    testWidgets('keyboard, screen reader, and it says its number', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(at());
      await art(t);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      for (var i = 0; i < 10; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await t.pump(const Duration(milliseconds: 20));
      }
      expect(v, closeTo(1.5, 1e-6));
      await t.sendKeyEvent(LogicalKeyboardKey.end);
      expect(v, 3);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await t.pump();
      expect(t.getSemantics(find.bySemanticsLabel('Speed')), isSemantics(label: 'Speed', value: '2.95x', isSlider: true, hasIncreaseAction: true, hasDecreaseAction: true));
      await rest(t);
      handle.dispose();
    });

    testWidgets('a drag on it does not scroll the page', (t) async {
      final list = ScrollController();
      await t.pumpWidget(frame(SizedBox(width: 340, height: 300, child: SingleChildScrollView(controller: list, child: Column(children: [CockpitDial(AmountData(3, min: 0, max: 12, onChanged: (_) {})), const SizedBox(height: 900)])))));
      await art(t);
      await t.dragFrom(mid(t) + const Offset(10, 0), const Offset(0, -80));
      expect(list.offset, 0);
      await rest(t);
    });

    testWidgets('with less motion it only shows, and without a hand it is off', (t) async {
      await t.pumpWidget(at(less: true));
      await art(t);
      await t.tapAt(mid(t) + const Offset(0, -40));
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      expect(v, isNot(1));
      expect(stage.running, isFalse);
      expect(stage.pieces, 0);
      await t.pumpWidget(frame(const SizedBox(width: 328, child: CockpitDial(AmountData(3, min: 3, max: 3, onChanged: null)))));
      await art(t);
      await t.tapAt(mid(t));
      expect(t.takeException(), isNull);
      await rest(t);
    });
  });

  group('checklist', () {
    const long = ['Find your other device', 'Compare the two libraries', 'Send 214 books', 'Send your places, marks and notes', 'Get what is new over there', 'Look for clashes', 'All the same'];
    Widget at(List<String> steps, int done, {bool failed = false, bool less = false, double scale = 1, double width = 328}) => frame(less: less, scale: scale, SizedBox(width: width, child: SingleChildScrollView(child: CockpitChecklist(StepsData(steps, done, failed: failed)))));

    testWidgets('takes 2 to 7 steps with any words, at any size', (t) async {
      for (final n in [2, 3, 4, 7]) {
        for (final (width, scale) in [(240.0, 1.0), (328.0, 1.0), (328.0, 1.6), (460.0, 1.0), (460.0, 1.6)]) {
          await t.pumpWidget(at(long.sublist(0, n), n ~/ 2, scale: scale, width: width, failed: n == 3));
          await art(t);
          expect(t.takeException(), isNull);
        }
      }
      await t.pumpWidget(at(['Ein'.padRight(60, 'ß'), 'b'], 0, scale: 1.6));
      expect(t.takeException(), isNull);
      await rest(t);
    });

    testWidgets('says each step and whether it is done, before the picture has got there', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(at(long, 0));
      await art(t);
      await t.pumpWidget(at(long, 5));
      for (final (i, s) in long.indexed) {
        expect(t.getSemantics(find.bySemanticsLabel(s)), isSemantics(hasCheckedState: true, isChecked: i < 5));
      }
      await run(t, .3);
      expect(stage.pieces, greaterThan(0));
      await rest(t);
      handle.dispose();
    });

    testWidgets('the last one strikes, it comes to rest, and going back is quiet', (t) async {
      await t.pumpWidget(at(long.sublist(0, 3), 2));
      await art(t);
      await t.pumpWidget(at(long.sublist(0, 3), 3));
      await run(t, .5);
      expect(stage.pieces, greaterThan(0));
      await rest(t);
      await t.pumpWidget(at(long.sublist(0, 3), 1));
      await run(t, .2);
      expect(stage.pieces, 0);
      await rest(t);
    });

    testWidgets('with less motion it only shows', (t) async {
      await t.pumpWidget(at(long, 1, less: true));
      await art(t);
      await t.pumpWidget(at(long, 7, less: true));
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      expect(stage.running, isFalse);
      expect(stage.pieces, 0);
    });
  });

  group('lock', () {
    late int opened;
    setUp(() => opened = 0);
    Widget at(bool open, {bool less = false, double width = 280}) => frame(less: less, SizedBox(width: width, child: CockpitLock(UnlockData(open: open, onOpened: () => opened++))));

    testWidgets('lets the reader in once, in less than a second', (t) async {
      for (final w in [280.0, 160.0]) {
        opened = 0;
        await t.pumpWidget(at(false, width: w));
        await art(t);
        await t.pumpWidget(at(true, width: w));
        expect(opened, 0);
        await run(t, .7);
        expect(opened, 1);
        // The page behind it takes over while the band still runs.
        await t.pumpWidget(frame(const SizedBox()));
        await run(t, .1);
        expect(t.takeException(), isNull);
        await rest(t);
        expect(opened, 1);
        await t.pump();
        expect(ArtBook.cockpit.held, 0);
      }
    });

    testWidgets('a touch opens at once, and it does not open twice', (t) async {
      await t.pumpWidget(at(false));
      await art(t);
      await t.tap(find.byType(CockpitLock));
      expect(opened, 0);
      await t.pumpWidget(at(true));
      await t.pump(const Duration(milliseconds: 50));
      await t.tap(find.byType(CockpitLock));
      expect(opened, 1);
      await rest(t);
      expect(opened, 1);
    });

    testWidgets('never holds anybody up: less motion, no pictures yet, open from the start', (t) async {
      await t.pumpWidget(at(false, less: true));
      await art(t);
      await t.pumpWidget(at(true, less: true));
      expect(opened, 1);
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      expect(stage.running, isFalse);
      expect(stage.pieces, 0);
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(at(false));
      await t.pumpWidget(at(true));
      expect(opened, 2);
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(at(true));
      expect(opened, 3);
      await rest(t);
    });
  });

  group('mode', () {
    late bool on;
    late int n;
    setUp(() {
      on = false;
      n = 0;
    });
    Widget at({bool less = false, double width = 340}) => frame(less: less, SizedBox(width: width, child: Center(child: Live((set) => CockpitMode(ToggleData(on, onChanged: (v) => set(() {
          on = v;
          n++;
        }), label: 'Incognito'))))));
    Offset key(WidgetTester t, bool on) {
      final r = t.getRect(find.byType(CockpitMode));
      return r.topLeft + Offset(r.width * (on ? .335 : .16), r.width * 922 / 1500 * .67);
    }

    testWidgets('changes in the same frame, ten times, large and small', (t) async {
      for (final w in [340.0, 75.0]) {
        on = false;
        n = 0;
        await t.pumpWidget(at(width: w));
        await art(t);
        for (var i = 1; i <= 10; i++) {
          await t.tapAt(t.getRect(find.byType(Touch)).topRight + const Offset(-6, 20));
          expect(n, i);
          expect(on, i.isOdd);
          await t.pump(const Duration(milliseconds: 60));
        }
        await rest(t);
      }
    });

    testWidgets('each key is what it says', (t) async {
      await t.pumpWidget(at());
      await art(t);
      await t.tapAt(key(t, false));
      expect((on, n), (false, 0));
      await t.pump();
      await t.tapAt(key(t, true));
      expect((on, n), (true, 1));
      await t.pump();
      await t.tapAt(key(t, true));
      expect((on, n), (true, 1));
      await t.pump();
      await t.tapAt(key(t, false));
      expect((on, n), (false, 2));
      await rest(t);
    });

    testWidgets('keyboard and screen reader turn it over, and in a row it only shows', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(at());
      await art(t);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await t.pump();
      expect(on, isTrue);
      expect(t.getSemantics(find.byType(Touch)), isSemantics(label: 'Incognito', hasToggledState: true, isToggled: true, hasTapAction: true));
      t.semantics.tap(find.semantics.byLabel('Incognito'));
      await t.pump();
      expect(on, isFalse);
      await rest(t);
      final down = ValueNotifier(false);
      await t.pumpWidget(frame(Pressed(down: down, child: const Row(children: [CockpitMode(ToggleData(true))]))));
      await art(t);
      expect(find.byType(Touch), findsNothing);
      expect(t.getSize(find.byType(CockpitMode)).height, lessThan(46));
      down.value = true;
      await t.pump(const Duration(milliseconds: 50));
      down.value = false;
      await rest(t);
      await t.pumpWidget(const SizedBox());
      down.dispose();
      handle.dispose();
    });

    testWidgets('with less motion it is there at once, and small ones are 44 to touch', (t) async {
      await t.pumpWidget(at(less: true));
      await art(t);
      await t.tapAt(key(t, true));
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      expect(on, isTrue);
      expect(stage.running, isFalse);
      expect(stage.pieces, 0);
      await t.pumpWidget(at(width: 75));
      expect(t.getSize(find.byType(Touch)).height, greaterThanOrEqualTo(44));
    });
  });

  testWidgets('the gauge says what it is and how far it is', (t) async {
    final handle = t.ensureSemantics();
    Widget at(double v) => frame(SizedBox(width: 340, child: CockpitLoading(ProgressData(v, label: 'Getting the voice', done: 'Ready'))));
    await t.pumpWidget(at(.42));
    await art(t);
    expect(t.getSemantics(find.bySemanticsLabel('Getting the voice')), isSemantics(value: '42%'));
    await t.pumpWidget(at(1));
    expect(find.bySemanticsLabel('Ready'), findsOneWidget);
    await rest(t);
    handle.dispose();
  });
}
