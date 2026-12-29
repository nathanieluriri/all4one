import 'dart:ui' show PictureRecorder;

import 'package:all4one/motion/art.dart';
import 'package:all4one/motion/cockpit/agent.dart';
import 'package:all4one/motion/cockpit/alert.dart';
import 'package:all4one/motion/cockpit/input.dart';
import 'package:all4one/motion/cockpit/paint.dart' show impactFrames;
import 'package:all4one/motion/cockpit/stepper.dart';
import 'package:all4one/motion/cockpit/tabs.dart';
import 'package:all4one/motion/controls.dart';
import 'package:all4one/motion/kit.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Material, MaterialApp, TextField;

Widget frame(Widget child, {bool less = false, double scale = 1, A4Colors? colors, Strength strength = Strength.normal}) => A4Theme(
      colors: colors ?? A4Colors.night,
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: Motion(look: MotionLook(reduced: less, strength: strength), child: FxOverlay(child: child!)),
        ),
        home: Material(child: Center(child: child)),
      ),
    );

/// In a column, as in a sheet or a form: as high as it likes.
Widget column(double wide, Widget child) => SizedBox(width: wide, child: Column(mainAxisSize: MainAxisSize.min, children: [child]));

Future<void> art(WidgetTester t) async {
  await t.pump();
  await t.runAsync(ArtBook.settled);
  await t.pump();
  await t.pump();
}

Future<void> rest(WidgetTester t) async {
  for (var i = 0; i < 700 && (stage.running || i == 0); i++) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

/// Nothing moves any more, and the box and what was thrown are quiet too.
void still({int callbacks = 0}) {
  expect(stage.running, isFalse);
  expect(stage.pieces, 0);
  expect(SchedulerBinding.instance.transientCallbackCount, callbacks);
}

void main() {
  // Outside of any test, or its clock would take the list along.
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    return ArtBook.cockpit.open();
  });
  setUp(() => stage.reset(7));

  test('each can be worn at its places', () {
    for (final (p, id) in const [(Place.alarm, 'alert'), (Place.segments, 'tabs'), (Place.tabs, 'tabs'), (Place.find, 'tabs'), (Place.narrator, 'agent'), (Place.step, 'stepper'), (Place.sleep, 'stepper'), (Place.deviceName, 'input'), (Place.field, 'input')]) {
      final look = MotionLook(places: {p: 'cockpit.$id'});
      expect(p.fits, contains('cockpit.$id'));
      expect(look.at(p)?.id, 'cockpit.$id', reason: p.name);
    }
    expect(controls['cockpit.agent']!.words, contains('kanryo'));
  });

  group('the alert', () {
    Widget at({required VoidCallback close, VoidCallback? go, String title = 'This file is damaged', String body = 'It can’t be opened.', FxRole role = FxRole.danger}) => CockpitAlert(AlarmData(title, body, action: go == null ? null : 'Remove it', onAction: go, close: close, role: role));

    testWidgets('is put away at once, also while the missiles fly, and comes to rest', (t) async {
      await t.runAsync(() => Words.load('en'));
      var closed = 0, went = 0;
      await t.pumpWidget(frame(column(330, at(close: () => closed++, go: () => went++))));
      await art(t);
      expect(stage.running, isTrue);
      await t.pump(const Duration(milliseconds: 100));
      await t.tap(find.bySemanticsLabel('Close'));
      expect(closed, 1);
      await t.tap(find.text('Remove it'));
      expect(went, 1);
      for (var i = 2; i <= 10; i++) {
        await t.tap(find.bySemanticsLabel('Close'));
        expect(closed, i);
        await t.pump(const Duration(milliseconds: 40));
      }
      await rest(t);
      still();
    });

    testWidgets('says all there is and works from the keyboard', (t) async {
      final handle = t.ensureSemantics();
      var closed = 0, went = 0;
      await t.pumpWidget(frame(column(330, at(close: () => closed++, go: () => went++))));
      await art(t);
      expect(find.semantics.byLabel(RegExp('This file is damaged')), findsOne);
      expect(find.semantics.byLabel(RegExp('It can’t be opened')), findsOne);
      expect(t.getSemantics(find.widgetWithText(Touch, 'Remove it')), isSemantics(label: 'Remove it', isButton: true, hasTapAction: true));
      for (var i = 0; i < 2; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pump();
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pump();
      }
      expect((closed, went), (1, 1));
      await rest(t);
      handle.dispose();
    });

    testWidgets('has room for long words at every size, and 44 points to touch', (t) async {
      for (final w in [280.0, 328.0, 460.0]) {
        for (final scale in [1.0, 1.6]) {
          await t.pumpWidget(frame(scale: scale, SingleChildScrollView(child: column(w, at(close: () {}, go: () {}, title: 'Der Speicherplatz auf diesem Gerät reicht nicht mehr aus', body: 'Neue Bücher passen vielleicht nicht mehr darauf. ' * 3, role: FxRole.listen)))));
          await art(t);
          expect(t.takeException(), isNull);
          for (final e in find.byType(Touch).evaluate()) {
            expect(e.size!.height, greaterThanOrEqualTo(44));
          }
          await rest(t);
        }
      }
    });

    testWidgets('with less motion it only stands there', (t) async {
      var closed = 0;
      await t.pumpWidget(frame(less: true, column(330, at(close: () => closed++))));
      await art(t);
      await t.pump(const Duration(milliseconds: 16));
      still();
      await t.tap(find.bySemanticsLabel('Close'));
      expect(closed, 1);
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      still();
    });
  });

  group('the keys', () {
    Widget at(List<Option> all, {double wide = 320, bool bounded = false, Animation<double>? along, void Function(int)? heard}) {
      var index = 0;
      return StatefulBuilder(builder: (context, set) {
        final w = CockpitTabs(ChoiceData(all, index, (i) {
          set(() => index = i);
          heard?.call(i);
        }, along: along));
        return bounded ? SizedBox(width: wide, height: 260, child: w) : column(wide, w);
      });
    }

    for (final bounded in [false, true]) {
      testWidgets('answer ten quick taps${bounded ? ' on the whole panel' : ''} and come to rest', (t) async {
        await t.runAsync(() => Words.load('en'));
        final got = <int>[];
        await t.pumpWidget(frame(at(const [Option('Books'), Option('Comics'), Option('Audio')], bounded: bounded, heard: got.add)));
        await art(t);
        for (var i = 1; i <= 10; i++) {
          await t.tap(find.byType(Touch).at(i % 3));
          expect(got.length, i);
          expect(got.last, i % 3);
          await t.pump(const Duration(milliseconds: 40));
        }
        await t.tap(find.byType(Touch).at(2));
        await rest(t);
        still();
        if (bounded) expect(ArtBook.cockpit.held, greaterThan(4));
      });
    }

    testWidgets('are said with what is picked, and are pressed from the keyboard', (t) async {
      final handle = t.ensureSemantics();
      var got = 0;
      await t.pumpWidget(frame(at(const [Option('All', count: 12), Option('Saved')], heard: (i) => got = i)));
      await art(t);
      expect(t.getSemantics(find.byType(Touch).first), isSemantics(label: 'All, 12', isSelected: true, hasTapAction: true));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await t.pump();
      expect(got, 1);
      expect(t.getSemantics(find.byType(Touch).last), isSemantics(label: 'Saved', isSelected: true));
      await rest(t);
      handle.dispose();
    });

    testWidgets('fit the bar of the app, the row of the library and large text', (t) async {
      final along = AnimationController(vsync: const TestVSync(), upperBound: 9, value: 0);
      addTearDown(along.dispose);
      for (final scale in [1.0, 1.6]) {
        for (final all in [
          const [Option('Library', icon: A4Icons.libraryBig), Option('History', icon: A4Icons.history), Option('Stats', icon: A4Icons.chartLine), Option('More', icon: A4Icons.ellipsis)],
          const [Option('Speichereinstellungen'), Option('Inhaltsverzeichnis'), Option('Lesezeichen'), Option('x')],
        ]) {
          await t.pumpWidget(frame(scale: scale, at(all)));
          await art(t);
          expect(t.takeException(), isNull);
          expect(t.getSize(find.byType(Touch).first).height, greaterThanOrEqualTo(44));
        }
        await t.pumpWidget(frame(scale: scale, at([for (var i = 0; i < 9; i++) Option('Tab number $i', count: i)], along: along)));
        await art(t);
        along.value = 1.5;
        await t.pump();
        await t.tap(find.text('Tab number 1'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }
      still();
    });

    testWidgets('with less motion the light is under the other one at once', (t) async {
      await t.pumpWidget(frame(less: true, at(const [Option('Books'), Option('Comics'), Option('Audio')], bounded: true)));
      await art(t);
      await t.tap(find.text('Audio'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      still();
      expect(find.text('Audio'), findsOneWidget);
    });
  });

  group('the search', () {
    Widget at(TextEditingController text, List<String> all, {required void Function(int) pick, bool busy = false, Widget? child, VoidCallback? typed}) => StatefulBuilder(
          builder: (context, set) {
            final found = [for (final s in all) if (s.toLowerCase().contains(text.text.toLowerCase())) Option(s, sub: 'Somebody', mark: (0, 2))];
            return SizedBox(
              width: 330,
              height: 420,
              child: Align(
                alignment: Alignment.topCenter,
                child: CockpitFind(FindData(FieldData(text, hint: 'Search', label: 'Search your library', onChanged: (_) {
                  set(() {});
                  typed?.call();
                }), found, 0, pick, busy: busy, note: '${found.length} places', child: child)),
              ),
            );
          },
        );

    testWidgets('finds while one types, goes by arrows and opens with Enter', (t) async {
      await t.runAsync(() => Words.load('en'));
      final text = TextEditingController(), got = <int>[];
      addTearDown(text.dispose);
      await t.pumpWidget(frame(at(text, const ['Alice in Wonderland', 'Dracula', 'Emma', 'Alone'], pick: got.add)));
      await t.enterText(find.byType(TextField), 'al');
      await t.pump();
      expect(find.byType(Touch), findsNWidgets(3), reason: 'two books, and the cross that clears it');
      expect(find.text('2 places'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.pump();
      await t.testTextInput.receiveAction(TextInputAction.search);
      expect(got, [1]);
      await t.tap(find.bySemanticsLabel('Clear'));
      await t.pump();
      expect(text.text, '');
      expect(find.text('4 places'), findsOneWidget);
      await t.tap(find.text('Dracula'));
      expect(got, [1, 1]);
      await t.pump(const Duration(seconds: 1));
      await rest(t);
      expect(stage.running, isFalse);
    });

    testWidgets('looks busy only while it is, and shows a page of its own', (t) async {
      final text = TextEditingController(text: 'x');
      addTearDown(text.dispose);
      await t.pumpWidget(frame(at(text, const [], pick: (_) {}, busy: true)));
      await t.pump(const Duration(seconds: 2));
      expect(stage.running, isTrue);
      await t.pumpWidget(frame(at(text, const [], pick: (_) {}, child: const Text('A grid'))));
      await rest(t);
      still();
      expect(find.text('A grid'), findsOneWidget);
    });
  });

  group('the narrator', () {
    Widget at(Work w, {String says = 'Speaking', double? part, VoidCallback? tap, bool whole = true}) {
      final it = CockpitAgent(WorkData(w, says, part: part, onTap: tap));
      return whole ? SizedBox(width: 330, height: 330, child: it) : column(330, it);
    }

    testWidgets('turns only while there is work, and rests facing us', (t) async {
      await t.runAsync(() => Words.load('en'));
      for (final whole in [true, false]) {
        for (final w in Work.values) {
          await t.pumpWidget(frame(at(w, whole: whole)));
          await art(t);
          expect(find.text('Speaking'), findsOneWidget);
          for (var i = 0; i < 500; i++) {
            await t.pump(const Duration(milliseconds: 16));
          }
          final busy = const {Work.thinking, Work.searching, Work.reading, Work.writing}.contains(w);
          expect(stage.running, busy, reason: w.name);
          expect(t.takeException(), isNull);
        }
      }
      await t.pumpWidget(const SizedBox());
      await t.pump();
      await t.pump();
      expect(ArtBook.cockpit.held, 0);
    });

    testWidgets('holds one strip at a time', (t) async {
      await t.pumpWidget(frame(at(Work.idle)));
      await art(t);
      expect(ArtBook.cockpit.held, 2);
      await t.pumpWidget(frame(at(Work.reading)));
      await art(t);
      await t.pump();
      expect(ArtBook.cockpit.held, 2);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('tells what it does, and has a button only when it asks', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(frame(at(Work.thinking, says: 'Getting ready', part: .42)));
      await art(t);
      expect(find.semantics.byLabel('Getting ready').evaluate().single, isSemantics(label: 'Getting ready', value: '42%', isLiveRegion: true, isButton: false));
      var n = 0;
      await t.pumpWidget(frame(at(Work.asking, says: 'Go on?', tap: () => n++)));
      await t.tap(find.byType(CockpitAgent));
      expect(n, 1);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(n, 2);
      expect(find.semantics.byLabel('Go on?'), findsOne);
      await rest(t);
      handle.dispose();
    });

    testWidgets('with less motion each pose just stands there', (t) async {
      await t.pumpWidget(frame(at(Work.idle), less: true));
      await art(t);
      for (final w in Work.values) {
        await t.pumpWidget(frame(at(w), less: true));
        await art(t);
        await t.pump(const Duration(milliseconds: 16));
        still();
      }
    });

    testWidgets('has room for long words', (t) async {
      for (final whole in [true, false]) {
        for (final scale in [1.0, 1.6]) {
          await t.pumpWidget(frame(at(Work.thinking, says: 'Die Stimme wird gerade für dieses Kapitel vorbereitet', part: .5, whole: whole, tap: () {}), scale: scale));
          await art(t);
          expect(t.takeException(), isNull);
        }
      }
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    });
  });

  group('the stepper', () {
    Widget at({double value = 30, double wide = 320, bool on = true, bool loop = false, List<double>? heard, List<double>? ends, VoidCallback? ask}) {
      var v = value;
      return StatefulBuilder(
        builder: (context, set) => column(
          wide,
          CockpitStepper(AmountData(v, min: 5, max: 90, steps: 17, loop: loop, label: 'Sleep timer', say: (v) => '${v.round()} min', onChanged: !on
              ? null
              : (x) {
                  set(() => v = x);
                  heard?.add(x);
                }, onEnd: ends?.add, onAsk: ask)),
        ),
      );
    }

    Offset key(WidgetTester t, double x) {
      final r = t.getRect(find.byType(CockpitStepper));
      return Offset(r.left + r.width * x, r.center.dy);
    }

    testWidgets('takes ten quick taps, reaches the most with a bang and rests', (t) async {
      await t.runAsync(() => Words.load('en'));
      final got = <double>[], ends = <double>[];
      await t.pumpWidget(frame(at(heard: got, ends: ends)));
      await art(t);
      for (var i = 1; i <= 10; i++) {
        await t.tapAt(key(t, .46));
        expect(got.length, i);
        expect(got.last, 30 + i * 5);
        await t.pump(const Duration(milliseconds: 40));
      }
      expect(ends, got);
      await t.tapAt(key(t, .46));
      await t.pump(const Duration(milliseconds: 30));
      await t.tapAt(key(t, .46));
      expect(got.last, 90);
      final n = got.length;
      await t.pump(const Duration(milliseconds: 300));
      await t.tapAt(key(t, .46));
      expect(got.length, n, reason: 'there is no more');
      await t.tapAt(key(t, .14));
      expect(got.last, 85, reason: 'the picture never holds up a tap');
      await rest(t);
      still();
    });

    testWidgets('runs on while it is held, and says so once at the end', (t) async {
      final got = <double>[], ends = <double>[];
      await t.pumpWidget(frame(at(heard: got, ends: ends)));
      await art(t);
      final finger = await t.startGesture(key(t, .46));
      for (var i = 0; i < 60; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(got.length, greaterThan(3));
      await finger.up();
      final n = got.length;
      await t.pump(const Duration(milliseconds: 500));
      expect(got.length, n);
      expect(ends, [got.last]);
      await rest(t);
      still();
    });

    testWidgets('is a slider for the screen reader and the keyboard, and the number can be asked for', (t) async {
      final handle = t.ensureSemantics();
      final got = <double>[];
      var asked = 0;
      await t.pumpWidget(frame(at(heard: got, ask: () => asked++)));
      await art(t);
      final node = find.semantics.byLabel('Sleep timer');
      expect(node, findsOne);
      expect(node.evaluate().single, isSemantics(label: 'Sleep timer', value: '30 min', increasedValue: '35 min', decreasedValue: '25 min', isSlider: true, hasIncreaseAction: true, hasDecreaseAction: true));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      expect(got, [35]);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      expect(got, [35, 30]);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.tapAt(key(t, .3));
      expect(asked, 2);
      await rest(t);
      handle.dispose();
    });

    testWidgets('fits from 160 to 440 points, off too, and stands still with less motion', (t) async {
      for (final w in [160.0, 230.0, 292.0, 440.0]) {
        for (final scale in [1.0, 1.6]) {
          for (final on in [true, false]) {
            await t.pumpWidget(frame(at(wide: w, on: on), scale: scale, less: true));
            await art(t);
            await t.tapAt(key(t, w < 236 ? .8 : .46));
            await t.pump();
            await t.pump(const Duration(milliseconds: 16));
            expect(t.takeException(), isNull);
            still();
          }
        }
      }
    });
  });

  group('the field', () {
    Widget at(TextEditingController text, {bool whole = false, String? label, int lines = 1, bool secret = false, ValueChanged<String>? send, ValueChanged<String>? typed}) {
      final it = CockpitInput(FieldData(text, hint: 'Name this phone', label: label, lines: lines, secret: secret, onSubmit: send, onChanged: typed));
      return whole ? SizedBox(width: 340, height: 200, child: it) : column(320, it);
    }

    for (final whole in [false, true]) {
      testWidgets('is a real one${whole ? ' on the whole panel' : ''}: it types, selects, sends and rests', (t) async {
        await t.runAsync(() => Words.load('en'));
        final text = TextEditingController(), typed = <String>[], sent = <String>[];
        addTearDown(text.dispose);
        await t.pumpWidget(frame(at(text, whole: whole, typed: typed.add, send: sent.add)));
        await art(t);
        await t.tap(find.byType(CockpitInput));
        await t.pump();
        expect(t.testTextInput.isVisible, isTrue);
        var all = '';
        for (final l in 'Grandma 10'.split('')) {
          all += l;
          t.testTextInput.enterText(all);
          await t.pump(const Duration(milliseconds: 40));
          expect(text.text, all);
        }
        expect(typed.last, 'Grandma 10');
        await t.sendKeyDownEvent(LogicalKeyboardKey.shift);
        await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await t.sendKeyUpEvent(LogicalKeyboardKey.shift);
        expect(text.selection.textInside(text.text), '10');
        await t.testTextInput.receiveAction(TextInputAction.done);
        expect(sent, ['Grandma 10']);
        await t.pump(const Duration(milliseconds: 200));
        await rest(t);
        expect(stage.running, isFalse);
        expect(stage.pieces, 0);
        expect(find.byType(TextField), findsOneWidget);
      });
    }

    testWidgets('refuses nothing, but shakes when nothing is sent', (t) async {
      final text = TextEditingController(), sent = <String>[];
      addTearDown(text.dispose);
      await t.pumpWidget(frame(at(text, send: sent.add)));
      await t.tap(find.byType(TextField));
      await t.pump();
      await rest(t);
      await t.testTextInput.receiveAction(TextInputAction.done);
      expect(sent, ['']);
      await t.pump(const Duration(milliseconds: 16));
      expect(stage.running, isTrue);
      await rest(t);
      expect(stage.running, isFalse);
    });

    testWidgets('keeps the caret when the room gets low, and fits long names, lines and large text', (t) async {
      final text = TextEditingController(text: 'The very old kitchen tablet of Grandma, second floor');
      addTearDown(text.dispose);
      Widget high(double h, double scale) => frame(scale: scale, SizedBox(width: 340, height: h, child: CockpitInput(FieldData(text))));
      await t.pumpWidget(high(200, 1));
      await art(t);
      await t.tap(find.byType(TextField));
      await t.pump();
      await t.pumpWidget(high(90, 1));
      await art(t);
      expect(t.state<EditableTextState>(find.byType(EditableText)).widget.focusNode.hasFocus, isTrue);
      await t.pumpWidget(high(200, 1.6));
      await art(t);
      expect(t.takeException(), isNull);
      for (final lines in [1, 4]) {
        await t.pumpWidget(frame(scale: 1.6, at(text, label: 'Name', lines: lines)));
        await art(t);
        expect(t.takeException(), isNull);
        expect(t.getSize(find.byType(CockpitInput)).height, greaterThanOrEqualTo(48));
      }
      await rest(t);
    });

    testWidgets('with less motion it only changes', (t) async {
      final text = TextEditingController(), sent = <String>[];
      addTearDown(text.dispose);
      await t.pumpWidget(frame(less: true, at(text, whole: true, send: sent.add)));
      await art(t);
      await t.tap(find.byType(TextField));
      await t.enterText(find.byType(TextField), 'Raven');
      await t.testTextInput.receiveAction(TextInputAction.done);
      expect(sent, ['Raven']);
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      expect(stage.running, isFalse);
      expect(stage.pieces, 0);
    });
  });

  test('calm means no flashes', () {
    final canvas = Canvas(PictureRecorder()), colors = FxRole.danger.colors(A4Colors.night);
    addTearDown(() => stage.strength = Strength.normal);
    var drawn = 0;
    for (final (strength, flash) in const [(Strength.normal, true), (Strength.calm, false)]) {
      stage.strength = strength;
      expect(impactFrames(canvas, const Rect.fromLTWH(0, 0, 10, 10), .05, colors, () => drawn++), flash);
    }
    expect(drawn, 2);
  });
}
