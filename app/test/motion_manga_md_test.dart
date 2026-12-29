import 'dart:io';
import 'dart:ui' as ui;

import 'package:all4one/motion/controls.dart';
import 'package:all4one/motion/kit.dart';
import 'package:all4one/motion/manga/copy.dart';
import 'package:all4one/motion/manga/dial.dart';
import 'package:all4one/motion/manga/hold_button.dart';
import 'package:all4one/motion/manga/sortable.dart';
import 'package:all4one/motion/manga/stepper.dart';
import 'package:all4one/motion/manga/swipe_deck.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/widgets.dart' hide MenuItem, Look;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stepper, copy, swipe-deck, hold-button, sortable and dial of the Manga family.
void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4mangaD');
    app = App.open(dir.path);
  });
  tearDown(() {
    app.store.close();
    dir.deleteSync(recursive: true);
  });

  Widget frame(Widget child, {bool less = false, double text = 1, A4Colors colors = A4Colors.night}) => A4Theme(
        colors: colors,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorKey: app.navigator,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: less, textScaler: TextScaler.linear(text)),
            child: MotionScope(settings: app.settings, child: FxOverlay(child: NoteLayer(child: child!))),
          ),
          home: Material(child: Center(child: child)),
        ),
      );

  Future<void> words(WidgetTester t) => t.runAsync(() => Words.load('en'));

  Future<void> rest(WidgetTester t) async {
    for (var i = 0; i < 600 && (stage.running || i == 0); i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(stage.running, isFalse);
    expect(stage.pieces, 0);
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
  }

  void phone(WidgetTester t, {double wide = 360, double high = 700}) {
    t.view
      ..physicalSize = Size(wide, high)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Future<void> run(WidgetTester t, double seconds) async {
    for (var i = 0; i < seconds * 1000 / 16; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
  }

  test('each place gives them what they take', () {
    for (final (name, places) in const [
      ('stepper', [Place.step]),
      ('copy', [Place.copy]),
      ('swipe-deck', [Place.next]),
      ('hold-button', [Place.delete, Place.holdReset, Place.bigReset]),
      ('sortable', [Place.sort]),
      ('dial', [Place.speed]),
    ]) {
      final c = controls['manga.$name']!;
      expect(c.places, places);
      for (final p in places) {
        expect(c.takes(p.data), isTrue, reason: '$name at ${p.name}');
      }
    }
  });

  group('stepper', () {
    Widget pages(List<double> log, {double from = 5, double min = 1, double max = 600, bool loop = false, VoidCallback? ask, List<double>? ends}) {
      var v = from;
      return StatefulBuilder(
        builder: (context, set) => MangaStepper(AmountData(v, min: min, max: max, steps: (max - min).round(), loop: loop, label: 'Page', say: (v) => 'Page ${v.round()}', onAsk: ask, onEnd: ends?.add, onChanged: (n) {
          log.add(n);
          set(() => v = n);
        })),
      );
    }

    Offset side(WidgetTester t, bool plus) => plus ? t.getCenter(find.byType(MangaStepper)) + Offset(t.getSize(find.byType(MangaStepper)).width / 2 - 26, 0) : t.getTopLeft(find.byType(MangaStepper)) + Offset(26, t.getSize(find.byType(MangaStepper)).height / 2);

    testWidgets('steps at once, ten times in a row, and stops at its ends', (t) async {
      await words(t);
      final log = <double>[], ends = <double>[];
      await t.pumpWidget(frame(pages(log, from: 3, ends: ends)));
      for (var i = 1; i <= 10; i++) {
        await t.tapAt(side(t, true));
        expect(log.last, 3.0 + i);
      }
      expect(ends, log);
      await t.pump(const Duration(milliseconds: 40));
      expect(find.text('Page 13'), findsOneWidget);
      for (var i = 0; i < 14; i++) {
        await t.tapAt(side(t, false));
        await t.pump(const Duration(milliseconds: 30));
      }
      expect(log.last, 1);
      expect(log.length, 22);
      await rest(t);
    });

    testWidgets('held, it runs on, faster, and stops when it is let go', (t) async {
      final log = <double>[], ends = <double>[];
      await t.pumpWidget(frame(pages(log, ends: ends)));
      final g = await t.startGesture(side(t, true));
      await run(t, .4);
      expect(log, isEmpty);
      await run(t, 1);
      final slow = log.length;
      expect(slow, greaterThan(4));
      await run(t, 2);
      expect(log.last - log[slow - 1], greaterThan(100));
      expect(ends, isEmpty);
      await g.up();
      final n = log.length;
      expect(ends, [log.last]);
      await run(t, .5);
      expect(log.length, n);
      await rest(t);
    });

    testWidgets('a clock goes round, and the number itself can be typed', (t) async {
      final log = <double>[];
      var asked = 0;
      await t.pumpWidget(frame(pages(log, from: 23, min: 0, max: 23, loop: true, ask: () => asked++)));
      await t.tapAt(side(t, true));
      expect(log, [0]);
      await t.pump();
      await t.tapAt(side(t, false));
      expect(log, [0, 23]);
      await t.tapAt(t.getCenter(find.byType(MangaStepper)));
      expect(asked, 1);
      await rest(t);
    });

    testWidgets('keyboard and screen reader', (t) async {
      final handle = t.ensureSemantics(), log = <double>[];
      await t.pumpWidget(frame(pages(log)));
      expect(t.getSemantics(find.byType(MangaStepper)), isSemantics(label: 'Page', value: 'Page 5', increasedValue: 'Page 6', decreasedValue: 'Page 4', isSlider: true, hasIncreaseAction: true, hasDecreaseAction: true));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await t.sendKeyEvent(LogicalKeyboardKey.pageUp);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      expect(log, [6, 16, 15]);
      await rest(t);
      handle.dispose();
    });
  });

  group('copy', () {
    testWidgets('copies at once, says so, and goes back', (t) async {
      await words(t);
      final handle = t.ensureSemantics();
      var n = 0;
      await t.pumpWidget(frame(MangaCopy(ButtonData('Copy', () => n++, done: 'Copied'))));
      final wide = t.getSize(find.byType(MangaCopy));
      expect(t.getSemantics(find.byType(MangaCopy)), isSemantics(label: 'Copy', isButton: true, hasTapAction: true));
      for (var i = 1; i <= 10; i++) {
        await t.tap(find.byType(MangaCopy));
        expect(n, i);
        await t.pump(const Duration(milliseconds: 30));
      }
      expect(t.getSemantics(find.byType(MangaCopy)), isSemantics(label: 'Copied', isLiveRegion: true));
      expect(t.getSize(find.byType(MangaCopy)), wide);
      await rest(t);
      expect(t.getSemantics(find.byType(MangaCopy)), isSemantics(label: 'Copy'));
      handle.dispose();
    });

    testWidgets('over a page being read it stays in its own box', (t) async {
      await words(t);
      phone(t, high: 400);
      await t.pumpWidget(frame(QuietPage(hidden: true, child: Center(child: MangaCopy(ButtonData('Copy', () {}, done: 'Copied'))))));
      await t.tap(find.byType(MangaCopy));
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(stage.pieces, greaterThan(0));
      final layer = t.binding.renderViews.first.debugLayer! as OffsetLayer, image = (await t.runAsync<ui.Image>(() => layer.toImage(const Offset(0, 0) & const Size(360, 400))))!;
      final data = (await t.runAsync(() => image.toByteData()))!, paper = data.getUint32(0), box = t.getRect(find.byType(MangaCopy)).inflate(12);
      for (var y = 0; y < 400; y += 3) {
        for (var x = 0; x < 360; x += 3) {
          if (!box.contains(Offset(x.toDouble(), y.toDouble()))) expect(data.getUint32((y * 360 + x) * 4), paper, reason: 'at $x, $y');
        }
      }
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 3));
    });
  });

  group('swipe-deck', () {
    Widget deck(List<(int, bool)> log, {int count = 12, int? top}) => MangaSwipeDeck(DeckData(count, (context, i) => ColoredBox(color: const Color(0xFF335577), child: Text('Book $i')), (i, right) => log.add((i, right)), left: 'Later', right: 'Open', size: const Size(140, 210), top: top));

    testWidgets('throws to both sides, comes back when it was not meant', (t) async {
      await words(t);
      final log = <(int, bool)>[];
      await t.pumpWidget(frame(deck(log)));
      await t.drag(find.text('Book 0'), const Offset(30, 0));
      await rest(t);
      expect(log, isEmpty);
      await t.drag(find.text('Book 0'), const Offset(110, 0));
      expect(log, [(0, true)]);
      await t.pump(const Duration(milliseconds: 16));
      await t.drag(find.text('Book 1'), const Offset(-110, 0));
      expect(log.last, (1, false));
      // Pulled out and flung back again.
      await t.pump(const Duration(milliseconds: 16));
      final g = await t.startGesture(t.getCenter(find.text('Book 2')));
      for (final x in const [30.0, 30.0, 30.0, -20.0, -20.0]) {
        await g.moveBy(Offset(x, 0), timeStamp: Duration(milliseconds: 16 * log.length));
      }
      await g.up();
      expect(log.length, 2);
      await rest(t);
    });

    testWidgets('ten quick throws, then the end', (t) async {
      final log = <(int, bool)>[];
      await t.pumpWidget(frame(deck(log, count: 10)));
      for (var i = 0; i < 10; i++) {
        await t.tap(find.text(i.isEven ? 'Later' : 'Open').last);
        expect(log.last, (i, i.isOdd));
        await t.pump(const Duration(milliseconds: 40));
      }
      await rest(t);
      expect(find.textContaining('Book'), findsNothing);
      await t.tap(find.text('Open').last);
      expect(log.length, 10);
    });

    testWidgets('keyboard, screen reader, and a page that still scrolls', (t) async {
      final handle = t.ensureSemantics(), log = <(int, bool)>[];
      phone(t, high: 500);
      await t.pumpWidget(frame(ListView(children: [Center(child: deck(log)), const SizedBox(height: 900)])));
      await t.drag(find.text('Book 0'), const Offset(4, -120));
      await t.pump();
      expect(log, isEmpty);
      expect(t.getTopLeft(find.text('Book 0')).dy, lessThan(-60));
      await t.drag(find.byType(ListView), const Offset(0, 300));
      await t.pumpAndSettle();
      final node = t.getSemantics(find.descendant(of: find.byType(MangaSwipeDeck), matching: find.byWidgetPredicate((w) => w is Semantics && (w.properties.customSemanticsActions?.isNotEmpty ?? false))));
      expect(node.getSemanticsData().value, '1 / 12');
      final later = CustomSemanticsAction.getIdentifier(const CustomSemanticsAction(label: 'Later'));
      node.owner!.performAction(node.id, SemanticsAction.customAction, later);
      expect(log.first, (0, false));
      final n = log.length;
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(log.length, n + 1);
      expect(log.last.$2, isTrue);
      await rest(t);
      handle.dispose();
    });

    testWidgets('the owner may say what lies on top', (t) async {
      await t.pumpWidget(frame(deck([], top: 3)));
      expect(find.text('Book 3'), findsOneWidget);
      await t.pumpWidget(frame(deck([], top: 1)));
      await rest(t);
      expect(find.text('Book 1'), findsOneWidget);
      expect(find.text('Book 0'), findsNothing);
    });
  });

  group('hold-button', () {
    Widget button(VoidCallback? done, {double seconds = 1.2}) => MangaHoldButton(HoldData('Hold to delete 12 books', done, seconds: seconds, icon: A4Icons.trash2, done: 'Deleted'));

    testWidgets('only a long hold does it, and only once', (t) async {
      await words(t);
      var n = 0;
      await t.pumpWidget(frame(button(() => n++)));
      final size = t.getSize(find.byType(MangaHoldButton));
      for (var i = 0; i < 10; i++) {
        await t.tap(find.byType(MangaHoldButton));
        await t.pump(const Duration(milliseconds: 40));
      }
      expect(n, 0);
      await rest(t);
      var g = await t.startGesture(t.getCenter(find.byType(MangaHoldButton)));
      await run(t, 1);
      await g.up();
      await rest(t);
      expect(n, 0);
      g = await t.startGesture(t.getCenter(find.byType(MangaHoldButton)));
      await run(t, 1.35);
      expect(n, 1);
      expect(t.getSize(find.byType(MangaHoldButton)), size);
      await run(t, 2);
      expect(n, 1);
      await g.up();
      await rest(t);
      expect(n, 1);
    });

    testWidgets('sliding off it or scrolling the page stops it', (t) async {
      var n = 0;
      phone(t);
      await t.pumpWidget(frame(ListView(children: [const SizedBox(height: 200), Center(child: button(() => n++)), const SizedBox(height: 900)])));
      var g = await t.startGesture(t.getCenter(find.byType(MangaHoldButton)));
      await run(t, .5);
      await g.moveBy(const Offset(0, 120));
      await run(t, 1.5);
      await g.up();
      expect(n, 0);
      final from = t.getTopLeft(find.byType(MangaHoldButton)).dy;
      g = await t.startGesture(t.getCenter(find.byType(MangaHoldButton)));
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 10));
        await g.moveBy(const Offset(0, -20));
      }
      expect(t.getTopLeft(find.byType(MangaHoldButton)).dy, lessThan(from - 40));
      await run(t, 1.6);
      expect(n, 0);
      await g.up();
      await t.pumpAndSettle();
    });

    testWidgets('keyboard holds it, a screen reader starts and stops it', (t) async {
      final handle = t.ensureSemantics();
      var n = 0;
      await t.pumpWidget(frame(button(() => n++)));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await run(t, .6);
      await t.sendKeyUpEvent(LogicalKeyboardKey.enter);
      await run(t, 1.5);
      expect(n, 0);
      await t.sendKeyDownEvent(LogicalKeyboardKey.space);
      await run(t, 1.4);
      expect(n, 1);
      await t.sendKeyUpEvent(LogicalKeyboardKey.space);
      await rest(t);
      expect(t.getSemantics(find.byType(MangaHoldButton)), isSemantics(label: 'Hold to delete 12 books', isButton: true, hasTapAction: true, hasLongPressAction: true));
      final own = find.semantics.byLabel('Hold to delete 12 books');
      t.semantics.tap(own);
      await run(t, .8);
      t.semantics.tap(own);
      await run(t, 2);
      expect(n, 1);
      t.semantics.tap(own);
      await run(t, 2.6);
      expect(n, 2);
      expect(find.semantics.byLabel('Deleted').evaluate(), isNotEmpty);
      await rest(t);
      handle.dispose();
    });

    testWidgets('without seconds a tap is enough, and null switches it off', (t) async {
      var n = 0;
      await t.pumpWidget(frame(button(() => n++, seconds: 0)));
      await t.tap(find.byType(MangaHoldButton));
      expect(n, 1);
      await rest(t);
      await t.pumpWidget(frame(button(null)));
      final g = await t.startGesture(t.getCenter(find.byType(MangaHoldButton)));
      await run(t, 1.5);
      await g.up();
      expect(n, 1);
      await rest(t);
    });
  });

  group('sortable', () {
    Widget list(List<String> names, List<(int, int)> log, {double height = 56}) => StatefulBuilder(
          builder: (context, set) => MangaSortable(SortData([for (final s in names) (id: s, label: s, child: Row(children: [Expanded(child: Text(s, overflow: TextOverflow.ellipsis)), IconBtn(A4Icons.trash2, 'Delete $s', () => set(() => names.remove(s)))]))], (from, to) {
            log.add((from, to));
            set(() => names.insert(to, names.removeAt(from)));
          }, height: height)),
        );

    Offset grip(WidgetTester t, String s) => Offset(t.getTopLeft(find.byType(MangaSortable)).dx + 28, t.getCenter(find.text(s)).dy);

    List<String> seen(WidgetTester t, List<String> names) => [...names]..sort((a, b) => t.getTopLeft(find.text(a)).dy.compareTo(t.getTopLeft(find.text(b)).dy));

    testWidgets('the grip moves a row, up and down, and its box never changes', (t) async {
      await words(t);
      final names = ['a', 'b', 'c', 'd'], log = <(int, int)>[];
      await t.pumpWidget(frame(SizedBox(width: 300, child: list(names, log))));
      final box = t.getRect(find.byType(MangaSortable));
      final g = await t.startGesture(grip(t, 'a'));
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(0, 11.5));
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(log, isEmpty);
      expect(t.getCenter(find.text('a')).dy, closeTo(box.top + 28 + 115, 3));
      expect(t.getRect(find.byType(MangaSortable)), box);
      await g.up();
      expect(log, [(0, 2)]);
      expect(names, ['b', 'c', 'a', 'd']);
      await rest(t);
      expect(seen(t, names), names);
      await t.dragFrom(grip(t, 'd'), const Offset(0, -160));
      expect(names, ['d', 'b', 'c', 'a']);
      await t.dragFrom(grip(t, 'b'), const Offset(0, 12));
      expect(log.length, 2);
      await rest(t);
      expect(seen(t, names), names);
    });

    testWidgets('twelve rows in a page: it scrolls, holding lifts, and the edge takes the page along', (t) async {
      phone(t, high: 480);
      final names = [for (var i = 0; i < 12; i++) 'tab $i'], log = <(int, int)>[];
      await t.pumpWidget(frame(ListView(children: [const SizedBox(height: 80), list(names, log), const SizedBox(height: 80)])));
      final pos = t.state<ScrollableState>(find.byType(Scrollable)).position;
      await t.dragFrom(t.getCenter(find.text('tab 4')), const Offset(0, -100));
      await t.pumpAndSettle();
      expect(pos.pixels, greaterThan(60));
      expect(log, isEmpty);
      pos.jumpTo(0);
      await t.pump();
      // By the grip, held at the lower edge until the page has gone all the way.
      var g = await t.startGesture(grip(t, 'tab 1'));
      for (var i = 0; i < 10; i++) {
        await g.moveBy(const Offset(0, 29));
        await t.pump(const Duration(milliseconds: 16));
      }
      await run(t, 2.5);
      expect(pos.pixels, pos.maxScrollExtent);
      await g.up();
      expect(names.indexOf('tab 1'), greaterThan(8));
      await rest(t);
      // Anywhere else, after a moment.
      final n = log.length, at = t.getCenter(find.text('tab 8'));
      g = await t.startGesture(at);
      await run(t, .4);
      await g.moveBy(const Offset(0, -60));
      await run(t, .05);
      await g.up();
      expect(log.length, n + 1);
      await rest(t);
      expect(seen(t, names), names);
    });

    testWidgets('its buttons still work, rows may go and come, escape puts it back', (t) async {
      final names = ['a', 'b', 'c'], log = <(int, int)>[];
      await t.pumpWidget(frame(SizedBox(width: 300, child: list(names, log))));
      await t.tap(find.byType(IconBtn).at(1));
      await rest(t);
      expect(names, ['a', 'c']);
      expect(t.getSize(find.byType(MangaSortable)).height, 112);
      final g = await t.startGesture(grip(t, 'a'));
      await g.moveBy(const Offset(0, 50));
      await t.pump(const Duration(milliseconds: 16));
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await g.up();
      expect(log, isEmpty);
      await rest(t);
      expect(seen(t, names), names);
    });

    testWidgets('keyboard and screen reader move a row, ten times too', (t) async {
      final handle = t.ensureSemantics(), names = [for (var i = 0; i < 11; i++) 'row $i'], log = <(int, int)>[];
      phone(t, high: 900);
      await t.pumpWidget(frame(SizedBox(width: 300, child: list(names, log))));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      for (var i = 1; i <= 10; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        expect(names.indexOf('row 0'), i);
        await t.pump(const Duration(milliseconds: 30));
      }
      await rest(t);
      expect(seen(t, names), names);
      final node = find.semantics.byLabel(RegExp('^row 5, 5 / 11')).evaluate().single;
      final first = CustomSemanticsAction.getIdentifier(const CustomSemanticsAction(label: 'Move to the start'));
      expect(node.getSemanticsData().customSemanticsActionIds, contains(first));
      node.owner!.performAction(node.id, SemanticsAction.customAction, first);
      expect(names.first, 'row 5');
      await rest(t);
      handle.dispose();
    });
  });

  group('dial', () {
    Widget speed(List<double> log, {double from = 1, List<double>? ends}) {
      var v = from;
      return StatefulBuilder(builder: (context, set) => MangaDial(AmountData(v, min: .5, max: 3, steps: 50, usual: 1, label: 'Speed', say: (v) => '${v.toStringAsFixed(2)}x', role: FxRole.listen, onEnd: ends?.add, onChanged: (n) {
            log.add(n);
            set(() => v = n);
          })));
    }

    Offset at(WidgetTester t, double part, [double r = 60]) {
      final box = t.getRect(find.byType(CustomPaint).last), all = t.getRect(find.byType(MangaDial)), k = all.width / 176;
      expect(box, isNotNull);
      return all.topLeft + const Offset(88, 88) * k + Offset.fromDirection((-124 + 248 * part - 90) * 3.14159265 / 180, r * k);
    }

    testWidgets('goes where it is touched, at once, and follows', (t) async {
      await words(t);
      final log = <double>[], ends = <double>[];
      await t.pumpWidget(frame(speed(log, ends: ends)));
      for (final (i, part) in const [.5, .1, .8, 0.0, 1.0, .4, .98, .3, .6, .2].indexed) {
        final g = await t.startGesture(at(t, part));
        expect(log.length, i + 1);
        expect(log.last, closeTo(.5 + part * 2.5, .03));
        await g.up();
        expect(ends.length, i + 1);
        await t.pump(const Duration(milliseconds: 50));
      }
      await rest(t);
      // Round the gap at the bottom it stays at its end.
      final g = await t.startGesture(at(t, .9));
      for (final part in const [.95, 1.0, 1.1, 1.2]) {
        await g.moveTo(at(t, part));
      }
      await g.moveTo(at(t, 1.38));
      expect(log.last, 3);
      await g.up();
      await t.pump();
      expect(find.text('3.00x'), findsOneWidget);
      await rest(t);
    });

    testWidgets('stands still a moment after the hand has gone, even at the end', (t) async {
      final log = <double>[];
      await t.pumpWidget(frame(speed(log)));
      final g = await t.startGesture(at(t, 1));
      await run(t, 3);
      expect(stage.running, isTrue);
      await g.up();
      await run(t, 2.6);
      expect(stage.running, isFalse);
    });

    testWidgets('keyboard, screen reader, and no page scrolls under it', (t) async {
      final handle = t.ensureSemantics(), log = <double>[];
      phone(t, high: 400);
      await t.pumpWidget(frame(ListView(children: [Center(child: speed(log)), const SizedBox(height: 900)])));
      final from = t.getTopLeft(find.byType(MangaDial));
      final g = await t.startGesture(at(t, .1));
      await g.moveTo(at(t, .3));
      await g.moveTo(at(t, .5));
      await g.up();
      await t.pump();
      expect(t.getTopLeft(find.byType(MangaDial)), from);
      expect(log.last, closeTo(1.75, .06));
      final v = log.last;
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      expect(log.last, closeTo(v + .05, 1e-6));
      await t.pump();
      expect(t.getSemantics(find.byType(MangaDial)), isSemantics(label: 'Speed', value: '${(v + .05).toStringAsFixed(2)}x', isSlider: true, hasIncreaseAction: true, hasDecreaseAction: true));
      await rest(t);
      handle.dispose();
    });
  });

  testWidgets('less motion: the end at once and nothing in the air', (t) async {
    await words(t);
    final log = <double>[], thrown = <(int, bool)>[], names = ['a', 'b', 'c'];
    var page = 5.0, copies = 0, gone = 0;
    phone(t, high: 1100);
    await t.pumpWidget(frame(
      less: true,
      StatefulBuilder(
        builder: (context, set) => Column(mainAxisSize: MainAxisSize.min, children: [
          MangaStepper(AmountData(page, min: 1, max: 9, steps: 8, say: (v) => 'p${v.round()}', onChanged: (v) => set(() => page = v))),
          MangaCopy(ButtonData('Copy', () => copies++, done: 'Copied')),
          MangaSwipeDeck(DeckData(5, (context, i) => Text('Book $i'), (i, right) => thrown.add((i, right)), left: 'Later', right: 'Open', size: const Size(100, 150))),
          MangaSortable(SortData([for (final s in names) (id: s, label: s, child: Text(s))], (a, b) => set(() => names.insert(b, names.removeAt(a))))),
          MangaDial(AmountData(1, min: 0, max: 2, onChanged: log.add)),
          MangaHoldButton(HoldData('Hold', () => gone++, seconds: 1)),
        ]),
      ),
    ));
    await t.pumpAndSettle();
    await t.tapAt(t.getRect(find.byType(MangaStepper)).centerRight - const Offset(26, 0));
    expect(page, 6);
    await t.tap(find.byType(MangaCopy));
    expect(copies, 1);
    await t.tap(find.text('Later').last);
    expect(thrown, [(0, false)]);
    await t.dragFrom(t.getTopLeft(find.byType(MangaSortable)) + const Offset(28, 32), const Offset(0, 70));
    expect(names, ['b', 'a', 'c']);
    await t.tapAt(t.getCenter(find.byType(MangaDial)) - const Offset(0, 50));
    await t.pump();
    await t.pump(const Duration(milliseconds: 16));
    expect(stage.pieces, 0);
    expect(find.text('p6'), findsOneWidget);
    expect(find.text('Book 1'), findsOneWidget);
    expect(t.getTopLeft(find.text('a')).dy, greaterThan(t.getTopLeft(find.text('b')).dy));
    final g = await t.startGesture(t.getCenter(find.byType(MangaHoldButton)));
    await run(t, .6);
    expect(gone, 0);
    await run(t, .6);
    expect(gone, 1);
    expect(stage.pieces, 0);
    await g.up();
    await rest(t);
  });

  testWidgets('long words and large text fit on a small phone, in every theme', (t) async {
    await words(t);
    phone(t, high: 1500);
    const long = 'Hintergrundbeleuchtungseinstellungen für unterwegs';
    for (final colors in [A4Colors.night, A4Colors.day, A4Colors.black]) {
      await t.pumpWidget(frame(
        text: 1.6,
        colors: colors,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            MangaStepper(AmountData(590, min: 1, max: 12000, steps: 11999, say: (v) => 'Seite ${v.round()}', onChanged: (_) {})),
            Row(children: [for (final s in ['Kopieren', 'Nachschlagen', 'Übersetzen']) Expanded(child: MangaCopy(ButtonData(s, () {}, done: 'Kopiert', look: Look.text)))]),
            MangaCopy(ButtonData(long, () {}, done: long)),
            MangaSwipeDeck(DeckData(5, (context, i) => const Text(long), (_, _) {}, left: long, right: long, size: const Size(150, 225))),
            MangaSortable(SortData([for (final s in ['a', 'b']) (id: s, label: s, child: const Text(long, maxLines: 2, overflow: TextOverflow.ellipsis))], (_, _) {}, height: 88)),
            MangaDial(AmountData(1, min: .5, max: 3, steps: 50, say: (v) => '$v mal so schnell', onChanged: (_) {})),
            MangaHoldButton(HoldData(long, () {}, done: long, icon: A4Icons.trash2)),
          ]),
        ),
      ));
      expect(t.takeException(), isNull);
      for (final w in [MangaStepper, MangaSwipeDeck, MangaSortable, MangaDial, MangaHoldButton]) {
        final box = t.getRect(find.byType(w));
        expect(box.left >= 0 && box.right <= 360, isTrue, reason: '$w $box');
      }
      await rest(t);
    }
  });

  testWidgets('the loudest moments cost under 4 ms a frame to paint', (t) async {
    await words(t);
    app.settings.set('motionStrength', 'wild');
    await t.pumpWidget(frame(Column(mainAxisSize: MainAxisSize.min, children: [MangaHoldButton(HoldData('Hold', () {}, seconds: .3)), const SizedBox(height: 100), MangaDial(AmountData(1, min: 0, max: 2, onChanged: (_) {}))])));
    for (final at in [t.getCenter(find.byType(MangaHoldButton)), t.getCenter(find.byType(MangaDial)) + const Offset(68, 48)]) {
      final g = await t.startGesture(at);
      await run(t, .32);
      final each = <int>[];
      for (var i = 0; i < 40; i++) {
        FxPainter.cost.reset();
        await t.pump(const Duration(milliseconds: 16));
        each.add(FxPainter.cost.elapsedMicroseconds);
      }
      each.sort();
      expect(each[20], lessThan(4000));
      await g.up();
      await rest(t);
    }
  });
}
