import 'dart:io';

import 'package:all4one/data/settings.dart';
import 'package:all4one/motion/controls.dart';
import 'package:all4one/motion/kit.dart';
import 'package:all4one/motion/manga/checkbox.dart';
import 'package:all4one/motion/manga/input.dart';
import 'package:all4one/motion/manga/radio.dart';
import 'package:all4one/motion/manga/segmented.dart';
import 'package:all4one/motion/manga/slider.dart';
import 'package:all4one/motion/manga/small.dart';
import 'package:all4one/motion/manga/tabs.dart';
import 'package:all4one/motion/manga/tooltip.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/widgets.dart' hide MenuItem, Look;
import 'package:flutter/semantics.dart' show SemanticsNode;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';

/// The controls that are under the thumb all day: slider, checkbox, radio, field, tabs, segments and hints.
void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4daily');
    app = App.open(dir.path);
  });
  tearDown(() {
    app.store.close();
    dir.deleteSync(recursive: true);
  });

  Widget frame(Widget child, {bool less = false, double text = 1, A4Colors colors = A4Colors.night}) => A4Theme(
        colors: colors,
        child: MaterialApp(
          navigatorKey: app.navigator,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: less, textScaler: TextScaler.linear(text)),
            child: MotionScope(settings: app.settings, child: FxOverlay(child: NoteLayer(child: child!))),
          ),
          home: Material(child: Center(child: child)),
        ),
      );

  void phone(WidgetTester t, [Size size = const Size(360, 640)]) {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Future<void> rest(WidgetTester t) async {
    for (var i = 0; i < 400 && (stage.running || i == 0); i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(stage.running, isFalse);
    expect(stage.pieces, 0);
  }

  Future<void> words(WidgetTester t) => t.runAsync(() => Words.load('en'));

  Widget live<V>(V first, Widget Function(V v, void Function(V) set) build) {
    var v = first;
    return StatefulBuilder(builder: (context, set) => build(v, (n) => set(() => v = n)));
  }

  testWidgets('all seven are worn where the app wears them', (t) async {
    const look = MotionLook();
    for (final (p, id) in const [(Place.slide, 'slider'), (Place.check, 'checkbox'), (Place.pick, 'radio'), (Place.field, 'input'), (Place.tabs, 'tabs'), (Place.segments, 'segmented')]) {
      expect(look.at(p)?.id, 'manga.$id');
    }
    for (final (p, id) in const [(Place.tip, 'tooltip'), (Place.warmth, 'slider'), (Place.shelves, 'checkbox'), (Place.finished, 'checkbox'), (Place.deviceName, 'input')]) {
      expect(look.copy(places: {p: 'manga.$id'}).at(p)?.id, 'manga.$id');
    }
  });

  group('the slider', () {
    testWidgets('follows the finger in the same frame, with its steps, and tells where it ended', (t) async {
      phone(t);
      final log = <double>[], ends = <double>[];
      await t.pumpWidget(frame(live(18.0, (v, set) => A4Slider(value: v, min: 12, max: 36, steps: 24, label: 'Size', say: (v) => '${v.round()} points', onEnd: ends.add, onChanged: (n) {
            log.add(n);
            set(n);
          }))));
      final box = t.getRect(find.byType(MangaSlider)), hand = await t.startGesture(Offset(box.left + 100, box.center.dy));
      for (var x = 120.0; x < 340; x += 20) {
        await hand.moveTo(Offset(box.left + x, box.center.dy));
        final n = log.length;
        await t.pump(const Duration(milliseconds: 16));
        expect(log.length, n, reason: 'nothing is told later');
      }
      expect(log.last, greaterThan(30));
      expect(log.every((v) => v == v.roundToDouble()), isTrue);
      expect(find.text('${log.last.round()} points'), findsOneWidget);
      await hand.up();
      expect(ends, [log.last]);
      expect(stage.pieces, greaterThan(0));
      await rest(t);
    });

    testWidgets('takes ten quick taps', (t) async {
      phone(t);
      final log = <double>[];
      await t.pumpWidget(frame(live(.5, (v, set) => A4Slider(value: v, min: 0, max: 1, onChanged: (n) {
            log.add(n);
            set(n);
          }))));
      final box = t.getRect(find.byType(MangaSlider));
      for (var i = 1; i <= 10; i++) {
        await t.tapAt(Offset(box.left + (i.isOdd ? 60 : 300), box.center.dy));
        expect(log.length, i);
        await t.pump(const Duration(milliseconds: 40));
      }
      await rest(t);
    });

    testWidgets('works by keyboard and screen reader', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(frame(live(50.0, (v, set) => A4Slider(value: v, min: 0, max: 100, steps: 10, label: 'Warmth', onChanged: set))));
      SemanticsNode node() => t.getSemantics(find.byType(MangaSlider));
      expect(node(), isSemantics(label: 'Warmth', value: '50%', increasedValue: '60%', decreasedValue: '40%', isSlider: true, hasIncreaseAction: true, hasDecreaseAction: true));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await t.pump();
      expect(node().value, '60%');
      for (var i = 0; i < 2; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await t.pump();
      }
      expect(node().value, '40%');
      await rest(t);
      handle.dispose();
    });

    testWidgets('throws nothing when the value moves by itself', (t) async {
      late void Function(double) push;
      await t.pumpWidget(frame(live(.1, (v, set) {
        push = set;
        return A4Slider(value: v, min: 0, max: 1, listen: true, onChanged: set);
      })));
      for (final v in [.105, .11, .9]) {
        push(v);
        await t.pump();
        await t.pump(const Duration(milliseconds: 60));
        expect(stage.pieces, 0);
      }
      await rest(t);
    });

    testWidgets('mirrored for a book that is read from the right, its value can still be read', (t) async {
      phone(t);
      final log = <double>[];
      await t.pumpWidget(frame(Transform.flip(flipX: true, child: live(.5, (v, set) => A4Slider(value: v, min: 0, max: 1, onChanged: (n) {
            log.add(n);
            set(n);
          })))));
      final hand = await t.startGesture(const Offset(100, 320));
      await hand.moveBy(const Offset(-40, 0));
      await hand.moveBy(const Offset(-20, 0));
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(log.last, greaterThan(.8));
      final text = find.text('${(log.last * 100).round()}%'), one = t.renderObject<RenderBox>(text);
      expect(one.localToGlobal(Offset.zero).dx, lessThan(one.localToGlobal(Offset(one.size.width, 0)).dx));
      expect(one.localToGlobal(one.size.center(Offset.zero)).dx, closeTo(40, 40));
      await hand.up();
      await rest(t);
    });

    testWidgets('that is off takes nothing', (t) async {
      await t.pumpWidget(frame(const A4Slider(value: .5, min: 0, max: 1, onChanged: null)));
      await t.tap(find.byType(MangaSlider));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(stage.pieces, 0);
    });
  });

  group('the checkbox', () {
    testWidgets('follows its row, ten times, and leaves the word out most times', (t) async {
      await words(t);
      final log = <bool>[];
      stage.reset(7);
      await t.pumpWidget(frame(live(false, (on, set) => Tap(onTap: () {
            log.add(!on);
            set(!on);
          }, child: MangaCheckbox(CheckData(on))))));
      var said = 0;
      for (var i = 1; i <= 10; i++) {
        await t.tap(find.byType(MangaCheckbox));
        expect(log.length, i);
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));
        if (freshWord()) said++;
      }
      expect(said, lessThan(3));
      await rest(t);
    });

    testWidgets('alone is a switch for screen readers', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(frame(live(false, (on, set) => MangaCheckbox(CheckData(on, label: 'Remember', onChanged: set)))));
      expect(t.getSemantics(find.byType(MangaCheckbox)), isSemantics(label: 'Remember', hasToggledState: true, isToggled: false, hasTapAction: true));
      expect(t.getSize(find.byType(MangaCheckbox)).shortestSide, greaterThanOrEqualTo(44));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await t.pump();
      expect(t.getSemantics(find.byType(MangaCheckbox)), isSemantics(isToggled: true));
      await rest(t);
      handle.dispose();
    });

    testWidgets('as names with boxes, any number may be on, and long ones fit', (t) async {
      phone(t);
      final handle = t.ensureSemantics();
      await t.pumpWidget(frame(live(<int>{0}, (on, set) => MangaTags(TagsData([const Option('Reading', count: 6), const Option('Listening'), Option('A very long name of a tab ' * 4)], on, (i) => set(on.contains(i) ? ({...on}..remove(i)) : {...on, i})))), text: 1.6));
      expect(t.takeException(), isNull);
      expect(t.getSemantics(find.text('Reading')), isSemantics(label: 'Reading, 6', isSelected: true));
      await t.tap(find.text('Listening'));
      await t.pump();
      expect(t.getSemantics(find.text('Listening')), isSemantics(isSelected: true));
      await t.tap(find.text('Reading'));
      await t.pump();
      expect(t.getSemantics(find.text('Reading')), isSemantics(isSelected: false));
      await rest(t);
      handle.dispose();
    });
  });

  group('the radio', () {
    testWidgets('answers a sheet at once', (t) async {
      phone(t);
      await words(t);
      String? got;
      await t.pumpWidget(frame(Builder(builder: (context) => A4Button('Ask', () async => got = await pickOne(context, 'Speed', const {'a': 'Slow', 'b': 'Fast'}, 'a', subs: const {'b': 'For those who know the book already and only want to be reminded'})))));
      await t.tap(find.text('Ask'));
      await t.pumpAndSettle();
      expect(find.byType(MangaRadio), findsOneWidget);
      await t.tap(find.text('Fast'));
      await t.pump();
      expect(got, 'b');
      await t.pump(const Duration(milliseconds: 60));
      expect(stage.pieces, greaterThan(0));
      await t.pumpAndSettle();
      expect(find.byType(MangaRadio), findsNothing);
      await rest(t);
    });

    testWidgets('says which one is chosen, and takes ten quick picks', (t) async {
      final handle = t.ensureSemantics();
      final log = <int>[];
      await t.pumpWidget(frame(live(0, (i, set) => MangaRadio(ChoiceData(const [Option('One'), Option('Two', sub: 'With a line below')], i, (n) {
            log.add(n);
            set(n);
          })))));
      for (var i = 1; i <= 10; i++) {
        await t.tap(find.text(i.isOdd ? 'Two' : 'One'));
        expect(log.length, i);
        await t.pump(const Duration(milliseconds: 30));
        expect(t.getSemantics(find.text(i.isOdd ? 'Two' : 'One')), isSemantics(isSelected: true));
      }
      await rest(t);
      handle.dispose();
    });
  });

  group('the field', () {
    testWidgets('takes focus and every key, and keeps dust off when nobody is in it', (t) async {
      final text = TextEditingController(text: 'old'), log = <String>[], sent = <String>[];
      addTearDown(text.dispose);
      await t.pumpWidget(frame(Field(controller: text, label: 'Name', hint: 'Unknown', onChanged: log.add, onSubmit: sent.add)));
      text.text = 'from elsewhere';
      await t.pump();
      expect(stage.pieces, 0);
      await t.tap(find.byType(TextField));
      await t.pump();
      final size = t.getSize(find.byType(MangaInput));
      for (final s in ['a', 'ab', 'abc', 'ab', 'a whole line at once', '']) {
        await t.enterText(find.byType(TextField), s);
        expect(log.last, s);
        await t.pump(const Duration(milliseconds: 30));
      }
      expect(stage.pieces, greaterThan(0));
      expect(t.getSize(find.byType(MangaInput)), size);
      await t.testTextInput.receiveAction(TextInputAction.done);
      expect(sent, ['']);
      await rest(t);
    });

    testWidgets('shows a PIN to nobody and grows with its lines', (t) async {
      phone(t);
      final pin = TextEditingController(text: '1234'), long = TextEditingController(text: 'word ' * 80);
      addTearDown(() {
        pin.dispose();
        long.dispose();
      });
      await t.pumpWidget(frame(Column(mainAxisSize: MainAxisSize.min, children: [Field(controller: pin, secret: true, number: true), Field(controller: long, lines: 4)]), text: 1.6));
      expect(t.takeException(), isNull);
      expect(t.widget<TextField>(find.byType(TextField).first).obscureText, isTrue);
      expect(t.getSize(find.byType(MangaInput).last).height, greaterThan(150));
      await rest(t);
    });
  });

  group('tabs', () {
    const bar = [Option('Library', icon: A4Icons.libraryBig), Option('History', icon: A4Icons.history), Option('Stats', icon: A4Icons.chartLine), Option('More', icon: A4Icons.ellipsis)];

    testWidgets('of the bar open at once, ten times, and say their names', (t) async {
      phone(t);
      final handle = t.ensureSemantics(), log = <int>[];
      await t.pumpWidget(frame(SizedBox(height: 76, child: live(0, (i, set) => MangaTabs(ChoiceData(bar, i, (n) {
            log.add(n);
            set(n);
          })))), text: 1.6));
      expect(t.takeException(), isNull);
      for (var i = 0; i < 10; i++) {
        await t.tap(find.text(bar[(i * 3 + 1) % 4].label));
        expect(log.length, i + 1);
        await t.pump(const Duration(milliseconds: 40));
      }
      expect(t.getSemantics(find.text(bar[log.last].label)), isSemantics(label: bar[log.last].label, isSelected: true, hasTapAction: true));
      await rest(t);
      handle.dispose();
    });

    testWidgets('of the library follow the pages and roll into sight', (t) async {
      phone(t);
      final names = ['All', 'Unsorted', 'Reading', 'Listening', 'Somewhere far to the right'], pages = TabController(length: 5, vsync: t);
      addTearDown(pages.dispose);
      await t.pumpWidget(frame(Column(children: [
        SizedBox(height: 48, child: ListenableBuilder(listenable: pages, builder: (context, _) => MangaTabs(ChoiceData([for (final n in names) Option(n, count: 3)], pages.index, pages.animateTo, along: pages.animation)))),
        Expanded(child: TabBarView(controller: pages, children: [for (final n in names) Center(child: Text('page $n'))])),
      ])));
      final hand = await t.startGesture(const Offset(300, 400));
      await hand.moveBy(const Offset(-30, 0));
      await hand.moveBy(const Offset(-150, 0));
      await t.pump();
      expect(pages.index, 0);
      expect(pages.animation!.value, greaterThan(.3));
      await hand.moveBy(const Offset(-120, 0));
      await hand.up();
      await t.pumpAndSettle();
      expect(pages.index, 1);
      await t.ensureVisible(find.text('Listening'));
      await t.pumpAndSettle();
      await t.tap(find.text('Listening'));
      expect(pages.index, 3);
      await t.pumpAndSettle();
      pages.animateTo(4);
      await t.pumpAndSettle();
      expect(t.getRect(find.text(names.last)).right, lessThanOrEqualTo(360));
      expect(t.takeException(), isNull);
      await rest(t);
    });
  });

  group('segments', () {
    testWidgets('answer at once, also while the pill is away', (t) async {
      phone(t);
      await words(t);
      final handle = t.ensureSemantics(), log = <int>[];
      await t.pumpWidget(frame(live(0, (i, set) => Seg(const {0: 'Contents', 1: 'Pages', 2: 'A longer word'}, i, (n) {
            log.add(n);
            set(n);
          })), text: 1.6));
      expect(t.takeException(), isNull);
      final order = [2, 0, 1, 2, 1, 0, 2, 1, 0, 2];
      for (final (k, i) in order.indexed) {
        await t.tap(find.text(const ['Contents', 'Pages', 'A longer word'][i]));
        expect(log.length, k + 1);
        await t.pump(Duration(milliseconds: 30 + k * 12));
        expect(t.getSemantics(find.text(const ['Contents', 'Pages', 'A longer word'][i])), isSemantics(isSelected: true));
      }
      await rest(t);
      expect(log, order);
      handle.dispose();
    });

    testWidgets('that go away in the middle of it leave nothing running', (t) async {
      await t.pumpWidget(frame(live(0, (i, set) => Seg(const {0: 'A', 1: 'B'}, i, set))));
      await t.tap(find.text('B'));
      await t.pump(const Duration(milliseconds: 90));
      await t.pumpWidget(frame(const SizedBox()));
      await rest(t);
      expect(t.takeException(), isNull);
    });
  });

  group('the hint', () {
    testWidgets('stands beside its button, on the screen, and goes', (t) async {
      phone(t);
      await words(t);
      app.settings.set('motionPlaces', {'tip': 'manga.tooltip'});
      for (final at in const [Alignment.topRight, Alignment.bottomLeft, Alignment.center]) {
        await t.pumpWidget(frame(Align(alignment: at, child: IconBtn(A4Icons.bookmark, 'A hint with some words in it, so that it needs two lines', key: ValueKey(at), () {})), text: 1.6));
        await t.longPress(find.byType(IconBtn));
        for (var i = 0; i < 30; i++) {
          await t.pump(const Duration(milliseconds: 16));
        }
        final tip = t.getRect(find.descendant(of: find.byType(MangaTooltip), matching: find.byType(Text))), button = t.getRect(find.byType(IconBtn));
        expect(const Rect.fromLTWH(0, 0, 360, 640).contains(tip.topLeft) && const Rect.fromLTWH(0, 0, 360, 640).contains(tip.bottomRight), isTrue, reason: '$at $tip');
        expect(tip.overlaps(button), isFalse, reason: '$at');
        await t.pump(const Duration(seconds: 3));
        await t.pumpAndSettle();
        expect(find.byType(MangaTooltip), findsNothing);
        await rest(t);
      }
    });
  });

  testWidgets('with less motion all are at their end at once and nothing flies', (t) async {
    phone(t, const Size(360, 900));
    await words(t);
    final text = TextEditingController();
    addTearDown(text.dispose);
    var v = .2;
    var i = 0;
    var on = false;
    await t.pumpWidget(frame(
        StatefulBuilder(builder: (context, set) {
          const two = [Option('One'), Option('Two')];
          return Column(mainAxisSize: MainAxisSize.min, children: [
            A4Slider(value: v, min: 0, max: 1, onChanged: (n) => set(() => v = n)),
            MangaCheckbox(CheckData(on, onChanged: (n) => set(() => on = n))),
            MangaRadio(ChoiceData(two, i, (n) => set(() => i = n))),
            MangaTabs(ChoiceData(two, i, (n) => set(() => i = n))),
            MangaSegmented(ChoiceData(two, i, (n) => set(() => i = n))),
            Field(controller: text),
          ]);
        }),
        less: true));
    for (final tap in [find.byType(MangaSlider), find.byType(MangaCheckbox), find.text('Two').at(0), find.text('One').at(1), find.text('Two').at(2), find.byType(TextField)]) {
      await t.tap(tap);
      await t.pump();
      expect(stage.pieces, 0);
      await t.pump(const Duration(milliseconds: 16));
      await t.pump(const Duration(milliseconds: 16));
      expect(stage.running, isFalse, reason: '$tap');
    }
    expect((v, on, i), (.5, true, 1));
  });

  testWidgets('each paints in under 4 ms a frame', (t) async {
    await words(t);
    app.settings.set('motionStrength', 'wild');
    await t.pumpWidget(frame(Column(mainAxisSize: MainAxisSize.min, children: [
      live(.1, (v, set) => A4Slider(value: v, min: 0, max: 1, onChanged: set)),
      live(0, (i, set) => Seg(const {0: 'A', 1: 'B', 2: 'C'}, i, set)),
    ])));
    final box = t.getRect(find.byType(MangaSlider));
    await t.dragFrom(box.centerLeft + const Offset(60, 0), Offset(box.width * .7, 0));
    await t.tap(find.text('C'));
    final each = <int>[];
    for (var i = 0; i < 40; i++) {
      FxPainter.cost.reset();
      await t.pump(const Duration(milliseconds: 16));
      each.add(FxPainter.cost.elapsedMicroseconds);
    }
    each.sort();
    expect(each[20], lessThan(4000));
    await rest(t);
  });

  test('the seven have a film, and the four that shout have their words', () {
    for (final (name, n) in const [('slider', 0), ('checkbox', 1), ('radio', 1), ('input', 0), ('tabs', 0), ('segmented', 2), ('tooltip', 1)]) {
      final c = controls['manga.$name']!;
      expect(c.film, isNotNull);
      expect(c.words.length, n, reason: name);
    }
    expect(Settings(app.store).motion, isTrue);
  });
}
