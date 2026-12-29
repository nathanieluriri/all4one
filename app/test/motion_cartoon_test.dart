import 'dart:io';
import 'dart:ui' as ui;

import 'package:all4one/motion/art.dart';
import 'package:all4one/motion/cartoon/button.dart';
import 'package:all4one/motion/cartoon/cartoon.dart';
import 'package:all4one/motion/cartoon/checkbox.dart';
import 'package:all4one/motion/cartoon/input.dart';
import 'package:all4one/motion/cartoon/progress.dart';
import 'package:all4one/motion/cartoon/radio.dart';
import 'package:all4one/motion/cartoon/rating.dart';
import 'package:all4one/motion/cartoon/slider.dart';
import 'package:all4one/motion/cartoon/tabs.dart';
import 'package:all4one/motion/cartoon/toast.dart';
import 'package:all4one/motion/cartoon/toggle.dart';
import 'package:all4one/motion/cartoon/tooltip.dart';
import 'package:all4one/motion/film.dart';
import 'package:all4one/motion/kit.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/widgets.dart' hide MenuItem, Look;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';

/// All of the cartoon controls: what they answer, that they come to rest, and that everything fits.
void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4cartoon');
    app = App.open(dir.path);
  });
  tearDown(() {
    app.store.close();
    dir.deleteSync(recursive: true);
  });

  Widget frame(Widget child, {bool less = false, double text = 1}) => A4Theme(
        colors: A4Colors.night,
        child: MaterialApp(
          navigatorKey: app.navigator,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: less, textScaler: TextScaler.linear(text)),
            child: MotionScope(settings: app.settings, child: FxOverlay(child: NoteLayer(child: child!))),
          ),
          home: Material(child: Center(child: child)),
        ),
      );

  Widget play(Toy toy, Widget Function(Toy toy) make) => ListenableBuilder(listenable: toy, builder: (context, _) => make(toy));

  /// The first frame, the words and the pictures.
  Future<void> ready(WidgetTester t) async {
    await t.pump();
    await t.runAsync(() async {
      await Words.load('en');
      await ArtBook.settled();
    });
    await t.pump();
  }

  Future<void> run(WidgetTester t, double seconds) async {
    for (var i = 0; i < seconds * 60; i++) {
      await t.pump(const Duration(microseconds: 16667));
    }
  }

  Future<void> rest(WidgetTester t, [int most = 700]) async {
    for (var i = 0; i < most && (stage.running || i == 0); i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(stage.running, isFalse, reason: 'the clock stops');
    expect(stage.pieces, 0);
  }

  void phone(WidgetTester t, [Size size = const Size(360, 760)]) {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  test('all eleven are there', () {
    expect(cartoonControls.where((c) => c.ready).length, 11);
    for (final p in [Place.volume, Place.tip, Place.rate, Place.finished, Place.surprise, Place.storage, Place.dayNight]) {
      expect(const MotionLook().at(p)?.style, Style.cartoon, reason: p.name);
    }
  });

  testWidgets('every film plays to its end in every theme, for under 4 ms a frame, and rests', (t) async {
    for (final colors in [A4Colors.night, A4Colors.day, A4Colors.black]) {
      for (final c in cartoonControls) {
        final film = c.film!, key = GlobalKey<FilmPageState>();
        t.view
          ..physicalSize = film.size
          ..devicePixelRatio = 1;
        await t.pumpWidget(FilmPage(c, key: key, colors: colors, look: const MotionLook(strength: Strength.wild)));
        await ready(t);
        FxPainter.cost.reset();
        var n = 0;
        while (!key.currentState!.film.over || n < 60) {
          key.currentState!.film.step(1 / 60);
          await t.pump(const Duration(microseconds: 16667));
          // What opens on the way brings pictures of its own.
          if (film.show != null) await t.runAsync(ArtBook.settled);
          expect(t.takeException(), isNull, reason: c.id);
          n++;
        }
        expect(FxPainter.cost.elapsedMicroseconds / n, lessThan(4000), reason: c.id);
        // A hint goes by a clock of its own.
        await run(t, 2);
        await rest(t);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 3));
        await t.runAsync(ArtBook.settled);
      }
    }
    addTearDown(t.view.reset);
  });

  group('the button', () {
    testWidgets('runs at once, ten times, and he recovers', (t) async {
      final handle = t.ensureSemantics();
      var n = 0;
      await t.pumpWidget(frame(CartoonButton(ButtonData('Surprise me', () => n++))));
      await ready(t);
      final box = t.getSize(find.byType(CartoonButton));
      for (var i = 1; i <= 10; i++) {
        await t.tap(find.byType(CartoonButton));
        expect(n, i);
        await t.pump(const Duration(milliseconds: 60));
        expect(t.getSize(find.byType(CartoonButton)), box);
      }
      expect(t.getSemantics(find.bySemanticsLabel('Surprise me')), isSemantics(label: 'Surprise me', isButton: true, hasTapAction: true));
      await rest(t);
      handle.dispose();
    });

    testWidgets('a finger that slides off presses nothing', (t) async {
      var n = 0;
      await t.pumpWidget(frame(CartoonButton(ButtonData('Surprise me', () => n++))));
      await ready(t);
      final g = await t.startGesture(t.getCenter(find.byType(CartoonButton)));
      await run(t, .3);
      await g.moveBy(const Offset(0, 300));
      await g.up();
      await rest(t);
      expect(n, 0);
    });

    testWidgets('fits a row, a phone, long words and large text', (t) async {
      phone(t);
      for (final text in [1.0, 1.6]) {
        await t.pumpWidget(frame(
          Column(mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [CartoonButton(ButtonData('Go', () {}))]),
            CartoonButton(ButtonData('Überrasche mich mit einem Buch, das ich noch nicht gelesen habe', () {}, icon: A4Icons.play, expand: true)),
            SizedBox(height: 48, child: CartoonButton(ButtonData('Surprise me', () {}, look: Look.text))),
            const CartoonButton(ButtonData('Nothing left', null)),
          ]),
          text: text,
        ));
        await ready(t);
        expect(t.takeException(), isNull);
        expect(t.getSize(find.byType(CartoonButton).at(1)).width, 360);
        await rest(t);
      }
    });
  });

  group('the checkbox', () {
    testWidgets('changes at once, ten times, large and small', (t) async {
      final handle = t.ensureSemantics(), toy = Toy();
      for (final wide in [200.0, 60.0]) {
        await t.pumpWidget(frame(SizedBox(width: wide, child: play(toy, (toy) => CartoonCheckbox(CheckData(toy.on, onChanged: (v) => toy.on = v, label: 'Finished'))))));
        await ready(t);
        for (var i = 0; i < 10; i++) {
          final was = toy.on;
          await t.tap(find.byType(CartoonCheckbox));
          expect(toy.on, !was);
          await t.pump(const Duration(milliseconds: 50));
        }
        expect(t.getSemantics(find.bySemanticsLabel('Finished')), isSemantics(label: 'Finished', hasToggledState: true, isToggled: toy.on, hasTapAction: true));
        await rest(t);
      }
      handle.dispose();
    });

    testWidgets('follows its row, and is as large as the plain one there', (t) async {
      final toy = Toy();
      await t.pumpWidget(frame(play(toy, (toy) => A4Row('A book', onTap: () => toy.on = !toy.on, trailing: CartoonCheckbox(CheckData(toy.on))))));
      await ready(t);
      expect(t.getSize(find.byType(CartoonCheckbox)), const Size(32, 32));
      await t.tap(find.text('A book'));
      expect(toy.on, isTrue);
      await rest(t);
    });
  });

  group('the radio', () {
    testWidgets('picks at once and shows it, also when nobody tells it', (t) async {
      final handle = t.ensureSemantics(), log = <int>[];
      await t.pumpWidget(frame(CartoonRadio(ChoiceData(const [Option('One'), Option('Two', sub: 'And more'), Option('Three', count: 3)], 0, log.add))));
      await ready(t);
      for (var i = 0; i < 10; i++) {
        await t.tap(find.text(['One', 'Two', 'Three'][i % 3]));
        expect(log.length, i + 1);
        expect(log.last, i % 3);
        await t.pump(const Duration(milliseconds: 40));
      }
      expect(t.getSemantics(find.text('One')), isSemantics(label: 'One', hasSelectedState: true, isSelected: true, isButton: true));
      expect(t.getSemantics(find.text('Three')), isSemantics(label: 'Three\n3', hasSelectedState: true, isSelected: false));
      await rest(t);
      handle.dispose();
    });

    testWidgets('has room for long names', (t) async {
      phone(t);
      await t.pumpWidget(frame(SingleChildScrollView(child: CartoonRadio(ChoiceData(const [Option('A name that is so long that it needs three lines on a phone', sub: 'With something to say below it that is also long', icon: A4Icons.play, count: 1200), Option('B')], 1, (_) {}))), text: 1.6));
      await ready(t);
      expect(t.takeException(), isNull);
      await rest(t);
    });
  });

  group('the slider', () {
    AmountData amount(Toy toy, {ValueChanged<double>? end}) => AmountData(toy.value, min: 0, max: 12, steps: 12, onChanged: (v) => toy.value = v, onEnd: end, label: 'Louder', say: (v) => '${v.round()} decibels');

    testWidgets('follows the finger in the same frame, end to end, and tells where it was let go', (t) async {
      final toy = Toy(), ends = <double>[];
      await t.pumpWidget(frame(SizedBox(width: 320, child: play(toy, (toy) => CartoonSlider(amount(toy, end: ends.add))))));
      await ready(t);
      final r = t.getRect(find.byType(CartoonSlider)), g = await t.startGesture(r.centerRight - const Offset(60, 0));
      await g.moveBy(const Offset(20, 0));
      await g.moveBy(const Offset(60, 0));
      expect(toy.value, 12);
      await t.pump(const Duration(milliseconds: 16));
      await g.moveTo(Offset(r.left + 125, r.center.dy));
      expect(toy.value, 0);
      await g.up();
      expect(ends, [0]);
      await rest(t);
      expect(find.text('0 decibels'), findsOneWidget);
    });

    testWidgets('a tap on himself only honks', (t) async {
      final toy = Toy()..value = 4;
      await t.pumpWidget(frame(SizedBox(width: 320, child: play(toy, (toy) => CartoonSlider(amount(toy))))));
      await ready(t);
      await t.tapAt(t.getTopLeft(find.byType(CartoonSlider)) + const Offset(40, 60));
      await t.pump(const Duration(milliseconds: 50));
      expect(toy.value, 4);
      expect(stage.pieces, greaterThan(0));
      await rest(t);
    });

    testWidgets('has the keyboard and a screen reader', (t) async {
      final handle = t.ensureSemantics(), toy = Toy()..value = 4;
      await t.pumpWidget(frame(SizedBox(width: 320, child: play(toy, (toy) => CartoonSlider(amount(toy))))));
      await ready(t);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(toy.value, 5);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await t.pump();
      expect(toy.value, 4);
      final node = t.getSemantics(find.bySemanticsLabel('Louder'));
      expect(node, isSemantics(label: 'Louder', value: '4 decibels', increasedValue: '5 decibels', isSlider: true, hasIncreaseAction: true));
      await rest(t);
      handle.dispose();
    });

    testWidgets('fits what is narrow, low or wide', (t) async {
      for (final (w, h) in [(150.0, 300.0), (360.0, 70.0), (900.0, 200.0)]) {
        await t.pumpWidget(frame(SizedBox(width: w, child: ConstrainedBox(constraints: BoxConstraints(maxHeight: h), child: CartoonSlider(AmountData(5, min: 0, max: 12, onChanged: (_) {})))), text: 1.6));
        await ready(t);
        expect(t.takeException(), isNull);
        await rest(t);
      }
    });
  });

  group('the field', () {
    testWidgets('writes at once, he runs along and goes to rest in his corner', (t) async {
      final text = TextEditingController(), heard = <String>[];
      await t.pumpWidget(frame(SizedBox(width: 300, child: CartoonInput(FieldData(text, hint: 'Type', label: 'Name', onChanged: heard.add)))));
      await ready(t);
      final size = t.getSize(find.byType(CartoonInput));
      await t.tap(find.byType(TextField));
      await run(t, .3);
      for (final s in ['O', 'On', 'Onc', 'Once', 'Onc', 'On']) {
        await t.enterText(find.byType(TextField), s);
        expect(heard.last, s);
        await run(t, .06);
      }
      expect(t.getSize(find.byType(CartoonInput)), size);
      await rest(t);
      text.dispose();
    });

    testWidgets('takes many lines, secrets and a focus of its own', (t) async {
      phone(t);
      final text = TextEditingController(text: 'pass'), focus = FocusNode();
      await t.pumpWidget(frame(Column(mainAxisSize: MainAxisSize.min, children: [CartoonInput(FieldData(text, secret: true, number: true, focus: focus)), CartoonInput(FieldData(TextEditingController(text: 'A long note that goes over many lines on a phone with large text'), lines: 4))]), text: 1.6));
      await ready(t);
      focus.requestFocus();
      await run(t, .2);
      expect(t.takeException(), isNull);
      focus.unfocus();
      await rest(t);
      await t.pumpWidget(const SizedBox());
      focus.dispose();
    });
  });

  group('the tabs', () {
    const bar = [Option('Library', icon: A4Icons.libraryBig), Option('Geschiedenis', icon: A4Icons.history), Option('Stats', icon: A4Icons.chartLine), Option('More', icon: A4Icons.ellipsis)];

    testWidgets('open at once, ten times, and say which one is open', (t) async {
      final handle = t.ensureSemantics(), toy = Toy();
      await t.pumpWidget(frame(SizedBox(width: 336, height: 76, child: play(toy, (toy) => CartoonTabs(ChoiceData(bar, toy.index, (i) => toy.index = i)))), text: 1.6));
      await ready(t);
      expect(t.takeException(), isNull);
      for (var i = 1; i <= 10; i++) {
        await t.tap(find.text(bar[i % 4].label));
        expect(toy.index, i % 4);
        await t.pump(const Duration(milliseconds: 40));
      }
      expect(t.getSemantics(find.text('Stats')), isSemantics(label: 'Stats', hasSelectedState: true, isSelected: true));
      await rest(t);
      handle.dispose();
    });

    testWidgets('names in a row roll into view', (t) async {
      phone(t);
      final toy = Toy(), names = [for (var i = 0; i < 9; i++) Option('Tab number $i', count: i)];
      await t.pumpWidget(frame(SizedBox(height: 48, child: play(toy, (toy) => CartoonTabs(ChoiceData(names, toy.index, (i) => toy.index = i))))));
      await ready(t);
      toy.index = 7;
      await rest(t);
      await t.pumpAndSettle();
      expect(const Rect.fromLTWH(0, 0, 360, 760).contains(t.getCenter(find.text('Tab number 7'))), isTrue);
      await rest(t);
    });

    testWidgets('go with the pages when they are swiped', (t) async {
      final pages = TabController(length: 3, vsync: const TestVSync());
      await t.pumpWidget(frame(SizedBox(
        width: 300,
        height: 300,
        child: Column(children: [
          SizedBox(height: 48, child: ListenableBuilder(listenable: pages, builder: (context, _) => CartoonTabs(ChoiceData(const [Option('A'), Option('B'), Option('C')], pages.index, pages.animateTo, along: pages.animation)))),
          Expanded(child: TabBarView(controller: pages, children: const [Text('1'), Text('2'), Text('3')])),
        ]),
      )));
      await ready(t);
      await t.drag(find.text('1'), const Offset(-200, 0));
      await t.pumpAndSettle();
      expect(pages.index, 1);
      await t.tap(find.text('C'));
      await t.pumpAndSettle();
      expect(pages.index, 2);
      await rest(t);
      expect(t.takeException(), isNull);
      pages.dispose();
    });
  });

  group('the bar', () {
    testWidgets('is as high as the plain one, says its part, climbs, is done once, and starts again', (t) async {
      final handle = t.ensureSemantics(), toy = Toy();
      await t.pumpWidget(frame(SizedBox(width: 200, child: play(toy, (toy) => CartoonProgress(ProgressData(toy.value, label: 'Making speech'))))));
      await ready(t);
      expect(t.getSize(find.byType(CartoonProgress)), const Size(200, 8));
      for (final v in [.2, .5, 1.0, .1]) {
        toy.value = v;
        await t.pump();
        expect(t.getSemantics(find.bySemanticsLabel('Making speech')), isSemantics(label: 'Making speech', value: '${(v * 100).round()}%'));
        await run(t, .4);
      }
      await rest(t);
      handle.dispose();
    });

    testWidgets('with room it says how much, and rests where it stands', (t) async {
      phone(t);
      await t.pumpWidget(frame(const CartoonProgress(ProgressData(.62, height: 30, note: '1.2 GB of 4 GB, mostly voices that were not used for a long time')), text: 1.6));
      await ready(t);
      expect(find.text('62%'), findsOneWidget);
      expect(t.takeException(), isNull);
      await rest(t);
      await t.pumpWidget(frame(const CartoonProgress(ProgressData(1, height: 30, done: 'Ready'))));
      expect(find.text('Ready'), findsOneWidget);
      await rest(t);
    });

    testWidgets('strains for as long as nobody knows', (t) async {
      await t.pumpWidget(frame(const SizedBox(width: 200, child: CartoonProgress(ProgressData(null)))));
      await ready(t);
      await run(t, 5);
      expect(stage.running, isTrue);
      await t.pumpWidget(frame(const SizedBox(width: 200, child: CartoonProgress(ProgressData(.4, failed: true)))));
      await rest(t);
    });
  });

  group('the stars', () {
    testWidgets('are given at once, by tap, slide and key, and taken back', (t) async {
      final handle = t.ensureSemantics(), toy = Toy();
      await t.pumpWidget(frame(play(toy, (toy) => CartoonRating(RateData(toy.index, (n) => toy.index = n, label: 'Stars')))));
      await ready(t);
      final star = find.bySemanticsLabel(RegExp(r'^\d stars?$'));
      for (var i = 0; i < 10; i++) {
        await t.tap(star.at(i % 5));
        expect(toy.index, i % 5 + 1);
        await t.pump(const Duration(milliseconds: 40));
      }
      await t.tap(star.at(4));
      expect(toy.index, 0);
      await t.pump();
      final g = await t.startGesture(t.getCenter(star.at(0)));
      await g.moveBy(const Offset(25, 0));
      await g.moveBy(const Offset(75, 0));
      expect(toy.index, 3);
      await g.up();
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(toy.index, 4);
      await t.pump();
      expect(t.getSemantics(find.bySemanticsLabel('Stars')), isSemantics(label: 'Stars', value: '4 of 5'));
      expect(t.getSize(star.first).width, greaterThanOrEqualTo(44));
      await rest(t);
      handle.dispose();
    });

    testWidgets('fit where it is narrow or low', (t) async {
      for (final (w, h) in [(120.0, 300.0), (300.0, 50.0)]) {
        await t.pumpWidget(frame(ConstrainedBox(constraints: BoxConstraints(maxWidth: w, maxHeight: h), child: const CartoonRating(RateData(3, null)))));
        await ready(t);
        expect(t.takeException(), isNull);
        expect(t.getSize(find.byType(CartoonRating)).width, lessThanOrEqualTo(w));
        await rest(t);
      }
    });
  });

  group('the note', () {
    setUp(() => app.settings.set('motionPlaces', {'note': 'cartoon.toast'}));

    testWidgets('is there soon, its button works at once, and the next one takes its place', (t) async {
      phone(t);
      await t.pumpWidget(frame(const SizedBox(), text: 1.6));
      await ready(t);
      var undone = 0;
      showNote('Added 12 books to a tab with a name that takes more than one line', action: 'Undo', onAction: () => undone++);
      await t.pump();
      await t.runAsync(ArtBook.settled);
      await run(t, .7);
      expect(t.takeException(), isNull);
      expect(t.getRect(find.byType(CartoonToast)).width, lessThanOrEqualTo(344));
      showNote('Another', action: 'Undo', onAction: () => undone += 10);
      await t.pump();
      expect(find.text('Another'), findsOneWidget);
      await run(t, .5);
      await t.tap(find.text('Undo'));
      expect(undone, 10);
      await run(t, .6);
      expect(find.byType(CartoonToast), findsNothing);
      await run(t, 8);
      await rest(t);
    });

    testWidgets('goes with a flick, or with a tap on him', (t) async {
      await t.pumpWidget(frame(const SizedBox()));
      await ready(t);
      for (final flick in [true, false]) {
        showNote('Saved');
        await t.pump();
        await t.runAsync(ArtBook.settled);
        await run(t, .8);
        flick ? await t.fling(find.text('Saved'), const Offset(200, 0), 1200) : await t.tapAt(t.getRect(find.byType(CartoonToast)).bottomCenter - const Offset(0, 20));
        await run(t, .6);
        expect(find.byType(CartoonToast), findsNothing);
      }
      await run(t, 8);
      await rest(t);
    });
  });

  group('the hint', () {
    testWidgets('never lies on what it is about, and always on the screen', (t) async {
      for (final size in const [Size(360, 640), Size(1100, 700), Size(200, 400)]) {
        phone(t, size);
        for (final text in const ['More', 'Remove Fantasy from this book']) {
          for (final from in [for (final x in [4.0, size.width / 2 - 20, size.width - 44]) for (final y in [4.0, size.height / 2, size.height - 48]) Rect.fromLTWH(x, y, 40, 44)]) {
            await t.pumpWidget(frame(SizedBox.expand(child: CartoonTooltip(key: ValueKey((from, text)), TipData(text, from: from, leaving: ValueNotifier(false)))), text: size.width < 300 ? 1 : 1.3));
            await ready(t);
            await rest(t);
            final r = t.getRect(find.text(text)).inflate(8);
            expect(r.overlaps(from), isFalse, reason: '$from $r');
            expect(r.left >= 0 && r.top >= 0 && r.right <= size.width && r.bottom <= size.height, isTrue, reason: '$from $r in $size');
          }
        }
      }
    });

    testWidgets('comes with a held finger and goes again', (t) async {
      await t.pumpWidget(frame(IconBtn(A4Icons.bookmark, 'Bookmark this page', () {})));
      await ready(t);
      final g = await t.startGesture(t.getCenter(find.byType(IconBtn)));
      await run(t, .7);
      expect(find.byType(CartoonTooltip), findsOneWidget);
      expect(find.text('Bookmark this page'), findsOneWidget);
      await g.up();
      await run(t, 3);
      expect(find.byType(CartoonTooltip), findsNothing);
      await rest(t);
    });
  });

  testWidgets('with less motion each shows its end at once, throws nothing and stands still', (t) async {
    final toy = Toy();
    app.settings.set('motionPlaces', {'note': 'cartoon.toast'});
    await t.pumpWidget(frame(
      less: true,
      SizedBox(
        width: 320,
        child: play(toy, (toy) => ListView(children: [
          CartoonToggle(ToggleData(toy.on, onChanged: (v) => toy.on = v, label: 'Lamp')),
          CartoonCheckbox(CheckData(toy.on, onChanged: (v) => toy.on = v)),
          CartoonRadio(ChoiceData(const [Option('One'), Option('Two')], toy.on ? 1 : 0, (_) {})),
          CartoonTabs(ChoiceData(const [Option('A'), Option('B')], toy.on ? 1 : 0, (_) {})),
          CartoonProgress(ProgressData(toy.on ? 1 : .4, height: 26)),
          const CartoonProgress(ProgressData(null)),
          CartoonRating(RateData(toy.on ? 5 : 1, (_) {})),
          CartoonSlider(AmountData(toy.on ? 1 : 0, min: 0, max: 1, onChanged: (_) {})),
          CartoonButton(ButtonData('Go', () {})),
        ])),
      ),
    ));
    await ready(t);
    expect(stage.running, isFalse);
    await t.tap(find.byType(CartoonToggle));
    expect(toy.on, isTrue);
    showNote('Saved');
    await t.pump();
    await t.pump(const Duration(milliseconds: 16));
    expect(find.text('Saved'), findsOneWidget);
    expect(stage.pieces, 0);
    await t.runAsync(ArtBook.settled);
    await t.pump();
    await t.pump();
    expect(stage.running, isFalse);
    await t.pump(const Duration(seconds: 12));
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
  });

  testWidgets('a mouse is looked at, and then they rest', (t) async {
    await t.pumpWidget(frame(SizedBox(width: 200, child: CartoonCheckbox(CheckData(false, onChanged: (_) {})))));
    await ready(t);
    await rest(t);
    final m = await t.createGesture(kind: ui.PointerDeviceKind.mouse);
    await m.addPointer(location: Offset.zero);
    await m.moveTo(t.getCenter(find.byType(CartoonCheckbox)));
    await t.pump();
    expect(stage.running, isTrue);
    await rest(t);
  });
}
