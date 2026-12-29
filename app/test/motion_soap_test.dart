import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:all4one/motion/controls.dart';
import 'package:all4one/motion/film.dart';
import 'package:all4one/motion/kit.dart';
import 'package:all4one/motion/routes.dart';
import 'package:all4one/motion/soap/dial.dart';
import 'package:all4one/motion/soap/fab.dart';
import 'package:all4one/motion/soap/hold_button.dart';
import 'package:all4one/motion/soap/menu.dart';
import 'package:all4one/motion/soap/notifications.dart';
import 'package:all4one/motion/soap/paint.dart';
import 'package:all4one/motion/soap/pull_refresh.dart';
import 'package:all4one/motion/soap/slider.dart';
import 'package:all4one/motion/soap/tags.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/widgets.dart' hide MenuItem, Look;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4soap');
    app = App.open(dir.path);
  });
  tearDown(() {
    Soap.flat = false;
    app.store.close();
    dir.deleteSync(recursive: true);
  });

  Widget frame(Widget child, {bool less = false, double text = 1, A4Colors colors = A4Colors.night, Alignment at = Alignment.center}) => A4Theme(
        colors: colors,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorKey: app.navigator,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: less, textScaler: TextScaler.linear(text)),
            child: MotionScope(settings: app.settings, child: FxOverlay(child: NoteLayer(child: child!))),
          ),
          home: Material(child: Align(alignment: at, child: child)),
        ),
      );

  Future<void> run(WidgetTester t, double seconds) async {
    for (var i = 0; i < seconds * 1000 / 16; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
  }

  /// Until the clock stands, which has to be soon.
  Future<void> rest(WidgetTester t, {double within = 2.9}) async {
    await t.pump();
    var n = 0;
    for (; n < within * 1000 / 16 && stage.running; n++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(stage.running, isFalse, reason: 'still awake after $within s');
    expect(stage.pieces, 0);
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
  }

  void phone(WidgetTester t, {double wide = 360, double high = 700}) {
    t.view
      ..physicalSize = Size(wide, high)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Future<ui.Image> shot(WidgetTester t, Size size) async => (await t.runAsync<ui.Image>(() => (t.binding.renderViews.first.debugLayer! as OffsetLayer).toImage(Offset.zero & size)))!;

  test('each place gives them what they take', () {
    for (final (name, places) in const [
      ('slider', [Place.slide, Place.volume, Place.warmth]),
      ('hold-button', [Place.holdReset]),
      ('pull-refresh', [Place.pull]),
      ('menu', [Place.menu, Place.readerMenu]),
      ('fab', [Place.add]),
      ('notifications', [Place.notes]),
      ('tags', [Place.shelves]),
      ('dial', [Place.sleep]),
    ]) {
      final c = controls['soap.$name']!;
      expect(c.places, places);
      for (final p in places) {
        expect(c.takes(p.data), isTrue, reason: '$name at ${p.name}');
      }
    }
    const usual = MotionLook();
    for (final (p, id) in const [(Place.readerMenu, 'soap.menu'), (Place.add, 'soap.fab'), (Place.shelves, 'soap.tags'), (Place.sleep, 'soap.dial'), (Place.warmth, 'soap.slider'), (Place.holdReset, 'soap.hold-button'), (Place.pull, 'soap.pull-refresh')]) {
      expect(usual.at(p)?.id, id);
    }
  });

  group('film', () {
    testWidgets('the shader loads, and labels on it can always be read', (t) async {
      await t.runAsync(Soap.load);
      expect(Soap.ready, isTrue);
      stage.dpr = 1;
      double ratio(double a, double b) => (max(a, b) + .05) / (min(a, b) + .05);
      const pill = Rect.fromLTRB(28, 28, 172, 52), round = Rect.fromLTRB(60, 72, 140, 128);
      for (final c in [A4Colors.day, A4Colors.night, A4Colors.black]) {
        for (final role in FxRole.values) {
          final strong = c.dark ? role.colors(c).accent : role.colors(c).line, ink = SoapInk(c, role);
          for (final (name, bub, solid, zone, color) in [
            ('entry', Bub(const Offset(100, 40), const Size(90, 24), glow: .25), 1.0, pill, c.text),
            ('lit entry', Bub(const Offset(100, 40), const Size(90, 24), glow: 1, fill: 1), 1.0, pill, c.text),
            ('name', Bub(const Offset(100, 40), const Size(90, 19), glow: .12, calm: .97), .92, const Rect.fromLTRB(24, 31, 176, 49), c.text2),
            ('picked name', Bub(const Offset(100, 40), const Size(90, 19), glow: 1, fill: 1), .92, const Rect.fromLTRB(24, 31, 176, 49), role.onBox(c)),
            ('note', Bub(const Offset(100, 40), const Size(94, 27), glow: .4, corner: 24, calm: 1), 1.0, pill, c.accent),
            ('hold', Bub(const Offset(100, 40), const Size(90, 26), glow: .7, calm: .97), .9, pill, strong),
            ('dial', Bub(const Offset(100, 100), const Size(80, 80), glow: .8), .85, round, c.text),
            ('sheet', Bub(const Offset(140, 40), const Size(130, 34), glow: 1, corner: 12), .5, const Rect.fromLTRB(40, 28, 240, 52), c.text),
          ]) {
            var bad = 0, n = 0;
            for (final time in const [0.0, 17.0, 41.0]) {
              final record = ui.PictureRecorder(), canvas = Canvas(record)..drawColor(c.canvas, BlendMode.src);
              Soap.paint(canvas, Foam([bub], solid: solid), ink, time);
              await t.runAsync(() async {
                final image = await record.endRecording().toImage(300, 200), d = (await image.toByteData())!;
                for (var y = zone.top.toInt(); y < zone.bottom; y++) {
                  for (var x = zone.left.toInt(); x < zone.right; x++, n++) {
                    final o = (y * 300 + x) * 4;
                    if (ratio(Color.fromARGB(255, d.getUint8(o), d.getUint8(o + 1), d.getUint8(o + 2)).computeLuminance(), color.computeLuminance()) < 4.5) bad++;
                  }
                }
              });
            }
            expect(bad / n, lessThan(.005), reason: '$name, ${role.name}, ${c.dark ? 'dark' : 'light'}');
          }
        }
      }
    });

    testWidgets('is seen well on light, dark and black', (t) async {
      await t.runAsync(Soap.load);
      stage.dpr = 2;
      for (final c in [A4Colors.day, A4Colors.night, A4Colors.black]) {
        final record = ui.PictureRecorder(), canvas = Canvas(record)..drawColor(c.canvas, BlendMode.src);
        Soap.paint(canvas, Foam([Bub(const Offset(50, 50), const Size(30, 30))]), SoapInk(c, FxRole.read), 3);
        await t.runAsync(() async {
          final image = await record.endRecording().toImage(100, 100), d = (await image.toByteData())!, page = c.canvas.computeLuminance();
          var seen = 0;
          // All round its rim there is a line of at least 3 to 1.
          for (var i = 0; i < 72; i++) {
            var best = 1.0;
            for (var r = 26.0; r < 32; r += .5) {
              final p = const Offset(50, 50) + Offset.fromDirection(i * pi / 36, r), o = (p.dy.round() * 100 + p.dx.round()) * 4, l = Color.fromARGB(255, d.getUint8(o), d.getUint8(o + 1), d.getUint8(o + 2)).computeLuminance();
              best = max(best, (max(l, page) + .05) / (min(l, page) + .05));
            }
            if (best >= 3) seen++;
          }
          expect(seen, greaterThan(66), reason: c.dark ? 'dark' : 'light');
        });
      }
    });

    testWidgets('half the points where nobody sees it', (t) async {
      await t.runAsync(Soap.load);
      stage.dpr = 3;
      Future<ByteData> draw(bool moving) async {
        final record = ui.PictureRecorder(), canvas = Canvas(record)..scale(3);
        Soap.paint(canvas, Foam([Bub(const Offset(50, 50), const Size(30, 30), glow: 1)]), SoapInk(A4Colors.night, FxRole.read), 3, moving: moving);
        return (await t.runAsync(() async => (await record.endRecording().toImage(300, 300)).toByteData()))!;
      }

      final fine = await draw(false), coarse = await draw(true);
      var off = 0, n = 0;
      for (var i = 0; i < fine.lengthInBytes; i += 4, n++) {
        for (var k = 0; k < 3; k++) {
          off += (fine.getUint8(i + k) - coarse.getUint8(i + k)).abs();
        }
      }
      expect(off, greaterThan(0));
      expect(off / n / 3, lessThan(3));
    });

    for (final c in controls.values.where((c) => c.style == Style.soap)) {
      testWidgets('${c.name} works without the shader too', (t) async {
        Soap.flat = true;
        final film = c.film!, key = GlobalKey<FilmPageState>();
        t.view
          ..physicalSize = film.size
          ..devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(FilmPage(c, key: key, colors: A4Colors.day, look: MotionLook(places: {for (final p in c.places) p: c.id})));
        for (var i = 0; i < 260; i++) {
          key.currentState!.film.step(1 / 60);
          await t.pump(const Duration(microseconds: 16667));
          expect(t.takeException(), isNull);
        }
        final image = await shot(t, film.size), d = (await t.runAsync(image.toByteData))!;
        expect({for (var i = 0; i < d.lengthInBytes; i += 4) d.getUint32(i)}.length, greaterThan(6));
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 3));
      });
    }
  });

  group('slider', () {
    Widget slider(List<double> log, {List<double>? ends, double from = .3, bool on = true}) {
      var v = from;
      return StatefulBuilder(
        builder: (context, set) => SoapSlider(AmountData(v, min: 0, max: 1, steps: 20, label: 'Warmth', onEnd: ends?.add, onChanged: !on ? null : (n) {
          log.add(n);
          set(() => v = n);
        })),
      );
    }

    testWidgets('follows a finger at once, ten times, and sleeps', (t) async {
      phone(t);
      final log = <double>[], ends = <double>[];
      await t.pumpWidget(frame(slider(log, ends: ends)));
      await rest(t);
      final r = t.getRect(find.byType(SoapSlider));
      expect(r.height, 48);
      for (var i = 1; i <= 10; i++) {
        await t.tapAt(Offset(r.left + 21 + (r.width - 42) * i / 10, r.center.dy));
        expect(log.last, closeTo(i / 10, .03));
        expect(ends.length, i);
        await t.pump(const Duration(milliseconds: 20));
      }
      await rest(t);
      final g = await t.startGesture(r.center);
      await g.moveBy(const Offset(-40, 0));
      await g.moveBy(const Offset(-60, 0));
      expect(log.last, lessThan(.4));
      await run(t, .2);
      expect(find.text('${(log.last * 100).round()}%'), findsOneWidget);
      await g.up();
      expect(ends.last, log.last);
      await rest(t);
    });

    testWidgets('keyboard, screen reader, less motion, off', (t) async {
      final handle = t.ensureSemantics(), log = <double>[];
      await t.pumpWidget(frame(slider(log), less: true));
      expect(t.getSemantics(find.byType(SoapSlider)), isSemantics(label: 'Warmth', value: '30%', increasedValue: '35%', decreasedValue: '25%', isSlider: true, hasIncreaseAction: true, hasDecreaseAction: true));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      for (final (key, to) in const [(LogicalKeyboardKey.arrowRight, .35), (LogicalKeyboardKey.arrowRight, .4), (LogicalKeyboardKey.arrowLeft, .35)]) {
        await t.sendKeyEvent(key);
        expect(log.last, closeTo(to, 1e-9));
        await t.pump();
      }
      await t.pump();
      await t.pump();
      expect(stage.running, isFalse);
      await t.pumpWidget(frame(slider(log, on: false)));
      await t.tap(find.byType(SoapSlider), warnIfMissed: false);
      expect(log.length, 3);
      await rest(t);
      handle.dispose();
    });
  });

  group('hold-button', () {
    testWidgets('has to be held, and a short tap is refused', (t) async {
      final handle = t.ensureSemantics();
      var n = 0;
      await t.pumpWidget(frame(SoapHoldButton(HoldData('Hold to clear', () => n++, seconds: 1, done: 'Cleared'))));
      final wide = t.getSize(find.byType(SoapHoldButton)), mid = t.getCenter(find.byType(SoapHoldButton));
      expect(t.getSemantics(find.byType(SoapHoldButton)), isSemantics(label: 'Hold to clear', isButton: true, hasTapAction: true));
      for (var i = 0; i < 10; i++) {
        await t.tapAt(mid);
        await t.pump(const Duration(milliseconds: 30));
      }
      expect(n, 0);
      await run(t, .6);
      final g = await t.startGesture(mid);
      await run(t, .6);
      expect(n, 0);
      expect(t.getSize(find.byType(SoapHoldButton)), wide);
      await run(t, .5);
      expect(n, 1);
      await g.up();
      await t.pump();
      expect(t.getSemantics(find.byType(SoapHoldButton)), isSemantics(label: 'Cleared', isLiveRegion: true));
      expect(t.getSize(find.byType(SoapHoldButton)), wide);
      await rest(t, within: 6);
      expect(t.getSemantics(find.byType(SoapHoldButton)), isSemantics(label: 'Hold to clear'));
      handle.dispose();
    });

    testWidgets('with a key, a screen reader, less motion, and in one tap', (t) async {
      final handle = t.ensureSemantics();
      var n = 0;
      await t.pumpWidget(frame(SoapHoldButton(HoldData('Hold to clear', () => n++, seconds: .5)), less: true));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyDownEvent(LogicalKeyboardKey.space);
      await run(t, .3);
      expect(n, 0);
      await run(t, .3);
      expect(n, 1);
      await t.sendKeyUpEvent(LogicalKeyboardKey.space);
      await rest(t);
      t.semantics.tap(find.semantics.byLabel('Hold to clear'));
      await run(t, 1.2);
      expect(n, 2);
      await rest(t);
      await t.pumpWidget(frame(SoapHoldButton(HoldData('Clear', () => n++, seconds: 0))));
      await t.tap(find.byType(SoapHoldButton));
      expect(n, 3);
      await rest(t, within: 6);
      handle.dispose();
    });

    testWidgets('a long label at the top of a small screen', (t) async {
      phone(t);
      await t.pumpWidget(frame(Padding(padding: const EdgeInsets.all(20), child: SoapHoldButton(HoldData('Di i mu mọlẹ lati pa gbogbo itan kika rẹ rẹ patapata', () {}, seconds: .6, icon: A4Icons.history, done: 'O ti parẹ'))), text: 1.6, at: Alignment.topCenter));
      final g = await t.startGesture(t.getCenter(find.byType(SoapHoldButton)));
      await run(t, 1);
      await g.up();
      expect(t.takeException(), isNull);
      await rest(t, within: 6);
    });
  });

  group('pull-refresh', () {
    testWidgets('spans the gap, tears when all is there, and sleeps', (t) async {
      final handle = t.ensureSemantics();
      Future<void> show(double pull, {bool busy = false, bool done = false}) => t.pumpWidget(frame(SizedBox(width: 320, height: 200, child: Align(alignment: Alignment.topCenter, child: SoapPullRefresh(PullData(pull, busy: busy, done: done, label: 'Pull to look for changes'))))));
      await show(0);
      await rest(t);
      expect(find.text('Pull to look for changes'), findsNothing);
      for (var i = 1; i <= 12; i++) {
        await show(i / 10);
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(find.text('Pull to look for changes'), findsOneWidget);
      expect(find.semantics.byLabel('Pull to look for changes'), findsOne);
      await rest(t);
      await show(.7, busy: true);
      await run(t, 3);
      expect(stage.running, isTrue);
      await show(.7, done: true);
      await t.pump(const Duration(milliseconds: 60));
      expect(stage.pieces, greaterThan(0));
      await rest(t);
      await show(0, done: true);
      await rest(t);
      expect(t.getSize(find.byType(SoapPullRefresh)), const Size(320, 84));
      handle.dispose();
    });

    testWidgets('less motion, large text', (t) async {
      phone(t);
      await t.pumpWidget(frame(const SoapPullRefresh(PullData(.8, busy: true, label: 'Ana neman canje-canje a dukkan na\'urorinka')), less: true, text: 1.6));
      await t.pump();
      await t.pump();
      expect(stage.running, isFalse);
      expect(t.takeException(), isNull);
    });
  });

  group('menu', () {
    const names = ['Contents', 'Search', 'Appearance', 'Listen from here', 'Bookmark', 'Sleep timer', 'Go to page', 'About this book', 'Share', 'More'];
    Future<void> open(WidgetTester t, Offset at, int n, {List<int>? log, Size size = Size.zero, List<String> say = names, double text = 1, bool less = false, FxRole role = FxRole.read}) async {
      late BuildContext on;
      await t.pumpWidget(frame(Builder(builder: (context) {
        on = context;
        return const SizedBox.expand();
      }), text: text, less: less));
      Navigator.of(on, rootNavigator: true).push(SkinMenuRoute(context: on, skin: soapMenu, from: at & size, role: role, items: [for (var i = 0; i < n; i++) MenuItem(say[i % say.length], A4Icons.bookmark, () {}, danger: i == n - 1)])).then((m) => log?.add(m == null ? -1 : say.indexOf(m.label)));
      await t.pump();
      await t.pump();
    }

    testWidgets('stands beside the finger and stays on the screen, wherever that is', (t) async {
      for (final (wide, high) in const [(360.0, 700.0), (700.0, 360.0), (1200.0, 800.0)]) {
        phone(t, wide: wide, high: high);
        for (final n in const [3, 5, 8]) {
          for (final x in const [.02, .3, .5, .7, .98]) {
            for (final y in const [.02, .5, .98]) {
              final at = Offset(wide * x, high * y);
              await open(t, at, n);
              final spots = [for (var i = 0; i < n; i++) t.getRect(find.widgetWithText(Touch, names[i]))];
              if (high > 500) {
                for (final (i, r) in spots.indexed) {
                  expect(r.left >= 10 && r.right <= wide - 10 && r.top >= 10 && r.bottom <= high - 10, isTrue, reason: '$n at $at on $wide: $r');
                  expect(r.height, greaterThanOrEqualTo(48));
                  if (i > 0) expect(r.top, greaterThanOrEqualTo(spots[i - 1].bottom));
                }
                // The finger is not on any of them, unless there is no room for eight anywhere else.
                if (n < 8 || y != .5 || wide > 1000) expect(spots.where((r) => r.contains(at)), isEmpty, reason: '$n at $at on $wide');
              }
              expect(t.takeException(), isNull);
              await t.pumpWidget(const SizedBox());
            }
          }
        }
      }
    });

    testWidgets('answers in the first frame, and is open in a blink', (t) async {
      phone(t);
      final log = <int>[];
      await open(t, const Offset(60, 300), 5, log: log);
      // Nothing has moved yet.
      await t.tapAt(t.getCenter(find.widgetWithText(Touch, 'Listen from here')));
      await t.pump();
      expect(log, [3]);
      await rest(t);
      expect(find.byType(SoapMenu), findsNothing);
      await open(t, const Offset(60, 300), 5, log: log);
      await run(t, .16);
      for (var i = 0; i < 5; i++) {
        final text = t.renderObject<RenderBox>(find.text(names[i])), scale = text.getTransformTo(null).getMaxScaleOnAxis();
        expect(scale, greaterThan(.85), reason: names[i]);
      }
      await rest(t);
      await t.tapAt(const Offset(350, 690));
      await t.pump();
      expect(log, [3, -1]);
      await rest(t);
    });

    testWidgets('keyboard and screen reader', (t) async {
      phone(t);
      final handle = t.ensureSemantics(), log = <int>[];
      await open(t, const Offset(60, 300), 4, log: log);
      for (var i = 0; i < 4; i++) {
        expect(find.semantics.byLabel(names[i]), findsOne);
      }
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await run(t, .4);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      expect(log, [1]);
      await rest(t);
      await open(t, const Offset(60, 300), 4, log: log);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pump();
      expect(log, [1, -1]);
      await rest(t);
      handle.dispose();
    });

    testWidgets('long names, large text, many entries, any card', (t) async {
      phone(t);
      const long = ['Bẹ̀rẹ̀ láti ibi ojú ìwé yìí kí o sì máa gbọ́ ọ', 'Verschwindende Kapitelüberschriften einstellen', 'Bookmark', 'Nemo a cikin wannan littafin'];
      final log = <int>[];
      await open(t, const Offset(180, 350), 4, say: long, text: 1.6, log: log);
      for (final s in long) {
        final r = t.getRect(find.widgetWithText(Touch, s));
        expect(r.left >= 10 && r.right <= 350, isTrue);
      }
      expect(t.takeException(), isNull);
      await rest(t);
      await open(t, const Offset(300, 80), 10, text: 1.6, log: log);
      await rest(t);
      expect(t.takeException(), isNull);
      await t.tap(find.text('Search'));
      await t.pump();
      expect(log, [1]);
      await rest(t);
      await t.pumpWidget(frame(SoapMenu(MenuData(child: const Text('A meaning'), from: const Rect.fromLTWH(100, 100, 40, 20), leaving: ValueNotifier(false), onPick: (_) {}, close: () {}))));
      await rest(t);
      expect(find.text('A meaning'), findsOneWidget);
    });

    testWidgets('less motion shows it at once', (t) async {
      phone(t);
      final log = <int>[];
      await open(t, const Offset(60, 300), 5, less: true, log: log);
      await t.pump();
      expect(stage.running, isFalse);
      expect(t.renderObject<RenderBox>(find.text('Search')).getTransformTo(null).getMaxScaleOnAxis(), closeTo(1, .001));
      await t.tap(find.text('Search'));
      await t.pump();
      await t.pump();
      expect(log, [1]);
      expect(find.byType(SoapMenu), findsNothing);
    });
  });

  group('fab', () {
    const names = ['Files', 'Folder', 'New tab', 'Try it with Alice'];
    Widget add(List<String> log, {List<String> say = names}) => Padding(padding: const EdgeInsets.all(16), child: SoapFab(AddData('Add', [for (final s in say) MenuItem(s, A4Icons.folderPlus, () => log.add(s))])));

    testWidgets('buds into four, each of them works, and it is one again', (t) async {
      phone(t);
      final log = <String>[];
      for (final at in const [Alignment.bottomRight, Alignment.bottomLeft, Alignment.topRight]) {
        await t.pumpWidget(frame(add(log), at: at));
        for (final s in names) {
          log.clear();
          await t.tap(find.byType(SoapFab));
          await t.pump();
          await t.pump();
          final spots = [for (final s in names) t.getRect(find.widgetWithText(Touch, s))];
          for (final r in spots) {
            expect(r.left >= 10 && r.right <= 350 && r.top >= 10 && r.bottom <= 690, isTrue, reason: '$at $r');
            expect(r.height, greaterThanOrEqualTo(44));
            expect(r.overlaps(t.getRect(find.byType(SoapFab)).deflate(8)), isFalse);
          }
          // Tapped long before it has arrived.
          await t.tapAt(t.getCenter(find.widgetWithText(Touch, s)));
          await t.pump();
          expect(log, [s]);
          await rest(t);
          expect(find.text(s), findsNothing);
        }
      }
    });

    testWidgets('ten quick taps, a tap beside it, keyboard and labels', (t) async {
      phone(t);
      final handle = t.ensureSemantics(), log = <String>[];
      await t.pumpWidget(frame(add(log), at: Alignment.bottomRight));
      expect(t.getSemantics(find.byType(SoapFab)), isSemantics(label: 'Add', isButton: true, hasTapAction: true));
      final mid = t.getCenter(find.byType(SoapFab));
      for (var i = 0; i < 10; i++) {
        await t.tapAt(mid);
        await t.pump(const Duration(milliseconds: 40));
      }
      await rest(t);
      expect(log, isEmpty);
      if (find.text('Files').evaluate().isNotEmpty) {
        await t.tapAt(const Offset(20, 300));
        await rest(t);
      }
      expect(find.text('Files'), findsNothing);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await run(t, .6);
      for (final s in names) {
        expect(find.semantics.byLabel(s), findsOne);
      }
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      expect(log, hasLength(1));
      await rest(t);
      handle.dispose();
    });

    testWidgets('long names, less motion, many', (t) async {
      phone(t);
      final log = <String>[];
      await t.pumpWidget(frame(add(log, say: const ['Fáìlì', 'Àpò ìwé tó wà lórí ẹ̀rọ yìí', 'Neuen Reiter anlegen und benennen', 'Gbìyànjú rẹ̀ pẹ̀lú Alice nínú ayé ìyanu']), text: 1.6, less: true, at: Alignment.bottomRight));
      await t.tap(find.byType(SoapFab));
      await t.pump();
      await t.pump();
      expect(t.takeException(), isNull);
      expect(stage.running, isFalse);
      await t.tap(find.text('Fáìlì'));
      await t.pump();
      expect(log, ['Fáìlì']);
      await rest(t);
      await t.pumpWidget(frame(add(log, say: [for (var i = 0; i < 9; i++) 'Way $i']), at: Alignment.bottomRight));
      await t.tap(find.byType(SoapFab));
      await run(t, .5);
      await t.tap(find.text('Way 3'));
      await t.pump();
      expect(log.last, 'Way 3');
      await rest(t);
    });
  });

  group('notifications', () {
    final here = ValueNotifier(false);
    Widget notes(List<String> all, List<String> log) => StatefulBuilder(
          builder: (context, set) => SingleChildScrollView(
            child: SoapNotifications(NotesData([for (final s in all) NoteData(s, action: s == 'B' ? 'Show' : null, onAction: () => log.add('show $s'), leaving: here, close: () => set(() => all.remove(s)))], clear: 'Clear all', onClear: () => set(all.clear))),
          ),
        );

    testWidgets('come, go by a tap, a flick or all at once', (t) async {
      phone(t);
      final handle = t.ensureSemantics(), all = ['A', 'B', 'C', 'D'], log = <String>[];
      await t.pumpWidget(frame(notes(all, log)));
      await rest(t);
      expect(find.semantics.byLabel('Close'), findsNWidgets(4));
      await t.tap(find.text('Show'));
      expect(log, ['show B']);
      await t.tap(find.semantics.byLabel('Close').first.evaluate().isEmpty ? find.text('A') : find.byType(Touch).first);
      expect(all, ['B', 'C', 'D']);
      await t.pump();
      expect(find.text('A'), findsNothing);
      await rest(t);
      await t.drag(find.text('C'), const Offset(40, 0));
      expect(all, ['B', 'C', 'D']);
      await rest(t);
      await t.drag(find.text('C'), const Offset(200, 0));
      expect(all, ['B', 'D']);
      await rest(t);
      await t.tap(find.text('Clear all'));
      expect(all, isEmpty);
      await rest(t);
      expect(find.text('B'), findsNothing);
      handle.dispose();
    });

    testWidgets('what is drawn is where it is pressed, once they lie still', (t) async {
      phone(t);
      final all = ['A', 'C', 'D'];
      await t.pumpWidget(frame(notes(all, [])));
      await rest(t);
      final first = t.getRect(find.byType(Touch).first);
      await t.tapAt(first.center);
      await t.pump();
      expect(all, ['C', 'D']);
      await rest(t);
      expect(t.getSize(find.byType(SoapNotifications)).height, lessThan(200));
    });

    testWidgets('twenty long ones, large text, less motion', (t) async {
      phone(t);
      final all = [for (var i = 0; i < 20; i++) 'Akwụkwọ nke $i abanyeghị n\'ihi na faịlụ ahụ mebiri emebi'];
      await t.pumpWidget(frame(notes(all, []), text: 1.6, less: true));
      await t.pump();
      await t.pump();
      expect(stage.running, isFalse);
      expect(t.takeException(), isNull);
      await t.pumpWidget(frame(notes(all, []), text: 1.6));
      await run(t, .3);
      expect(t.takeException(), isNull);
      await rest(t);
    });
  });

  group('tags', () {
    Widget tags(List<String> all, Set<int> picked, {List<int>? log}) => StatefulBuilder(
          builder: (context, set) => SoapTags(TagsData([for (final s in all) Option(s, count: s.length)], picked, (i) {
            log?.add(i);
            set(() => picked.contains(i) ? picked.remove(i) : picked.add(i));
          })),
        );

    testWidgets('pick at once, ten times, keep their place, and sleep', (t) async {
      phone(t);
      final handle = t.ensureSemantics(), picked = {1}, log = <int>[];
      await t.pumpWidget(frame(tags(['To read', 'Crime', 'School'], picked, log: log)));
      final where = [for (final s in ['To read', 'Crime', 'School']) t.getRect(find.widgetWithText(Touch, s))];
      expect(where.every((r) => r.height >= 44), isTrue);
      expect(t.getSemantics(find.widgetWithText(Touch, 'Crime')), isSemantics(label: 'Crime, 5', isSelected: true, isButton: true));
      for (var i = 1; i <= 10; i++) {
        await t.tap(find.text('To read'));
        expect(log.length, i);
        await t.pump(const Duration(milliseconds: 25));
      }
      expect(picked, {1});
      await t.tap(find.text('To read'));
      expect(picked, {0, 1});
      await run(t, .5);
      expect([for (final s in ['To read', 'Crime', 'School']) t.getRect(find.widgetWithText(Touch, s))], where);
      expect(t.getSemantics(find.widgetWithText(Touch, 'To read')), isSemantics(isSelected: true));
      await rest(t);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      expect(picked, {1});
      await rest(t);
      handle.dispose();
    });

    testWidgets('two to twenty of them, long ones, large text, more and fewer', (t) async {
      phone(t);
      for (final n in const [2, 8, 9, 20, 5]) {
        for (final less in const [false, true]) {
          final picked = {0, 1};
          await t.pumpWidget(frame(SingleChildScrollView(child: tags([for (var i = 0; i < n; i++) i % 4 == 3 ? 'Àwọn ìwé tí mo fẹ́ kà fún àwọn ọmọ mi ní alẹ́' : 'Tab $i'], picked)), text: 1.6, less: less));
          await t.pump();
          expect(t.takeException(), isNull, reason: '$n');
          expect(find.byType(Touch), findsNWidgets(n));
          for (final e in find.byType(Touch).evaluate()) {
            expect((e.renderObject! as RenderBox).size.width, lessThanOrEqualTo(360));
          }
          await t.tap(find.text('Tab 1'));
          expect(picked, {0});
          await rest(t);
        }
      }
    });

    testWidgets('the shimmer of the touched ones leaves the others asleep', (t) async {
      phone(t);
      await t.pumpWidget(frame(tags([for (var i = 0; i < 16; i++) 'Tab $i'], {})));
      await rest(t);
      final far = t.getRect(find.widgetWithText(Touch, 'Tab 15')), box = Rect.fromLTRB(far.left, far.top, far.right, far.bottom);
      Future<List<int>> look() async {
        final image = await shot(t, const Size(360, 700)), d = (await t.runAsync(image.toByteData))!;
        return [for (var y = box.top.toInt(); y < box.bottom; y += 2) for (var x = box.left.toInt(); x < box.right; x += 2) d.getUint32((y * 360 + x) * 4)];
      }

      final before = await look();
      await t.tap(find.text('Tab 0'));
      await run(t, .3);
      expect(await look(), before);
      await rest(t);
    });
  });

  group('dial', () {
    Widget dial(List<double> log, {List<double>? ends, double from = 30, VoidCallback? ask, String Function(double)? say}) {
      var v = from;
      return StatefulBuilder(
        builder: (context, set) => SoapDial(AmountData(v, min: 5, max: 90, steps: 17, usual: 30, label: 'Sleep timer', say: say ?? (v) => '${v.round()} minutes', onAsk: ask, onEnd: ends?.add, role: FxRole.listen, onChanged: (n) {
          log.add(n);
          set(() => v = n);
        })),
      );
    }

    Offset on(WidgetTester t, double part, [double r = .4]) => t.getCenter(find.byType(SoapDial)) + Offset.fromDirection(pi * .75 + pi * 1.5 * part, t.getSize(find.byType(SoapDial)).width * r);

    testWidgets('goes where the rim is touched, at once, ten times', (t) async {
      phone(t);
      final log = <double>[], ends = <double>[];
      await t.pumpWidget(frame(dial(log, ends: ends)));
      expect(find.text('30'), findsOneWidget);
      expect(find.text('minutes'), findsOneWidget);
      for (var i = 0; i < 10; i++) {
        final to = (i * 7 % 17 + 1) / 17;
        await t.tapAt(on(t, to));
        expect(log.last, closeTo(5 + 85 * to, .01));
        expect(ends.last, log.last);
        await t.pump(const Duration(milliseconds: 20));
      }
      await rest(t);
    });

    testWidgets('is turned from the middle of the disc, stops at its ends and never runs on', (t) async {
      phone(t);
      final log = <double>[], ends = <double>[];
      await t.pumpWidget(frame(dial(log, ends: ends)));
      final g = await t.startGesture(on(t, .1, .15));
      await t.pump();
      expect(log, isEmpty);
      for (var i = 1; i <= 60; i++) {
        await g.moveTo(on(t, .1 + i * .02, .15));
        await t.pump(const Duration(milliseconds: 8));
      }
      expect(log.last, 90);
      expect([for (var i = 1; i < log.length; i++) log[i] > log[i - 1]].every((up) => up), isTrue);
      await g.up();
      expect(ends, [90]);
      final n = log.length;
      await rest(t);
      expect(log.length, n);
      // On the rim it does not jump over the gap either.
      final h = await t.startGesture(on(t, .98));
      for (var i = 0; i <= 20; i++) {
        await h.moveTo(on(t, .98 + i * .016));
        await t.pump(const Duration(milliseconds: 8));
      }
      expect(log.where((v) => v < 60), isNot(contains(5)));
      await h.up();
      await rest(t);
    });

    testWidgets('keyboard, screen reader, typing it, less motion', (t) async {
      final handle = t.ensureSemantics(), log = <double>[];
      var asked = 0;
      await t.pumpWidget(frame(dial(log, ask: () => asked++), less: true));
      expect(t.getSemantics(find.byType(SoapDial)), isSemantics(label: 'Sleep timer', value: '30 minutes', increasedValue: '35 minutes', decreasedValue: '25 minutes', isSlider: true, hasIncreaseAction: true, hasDecreaseAction: true));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      for (final (key, to) in const [(LogicalKeyboardKey.arrowUp, 35.0), (LogicalKeyboardKey.pageUp, 50.0), (LogicalKeyboardKey.arrowLeft, 45.0), (LogicalKeyboardKey.end, 90.0), (LogicalKeyboardKey.home, 5.0)]) {
        await t.sendKeyEvent(key);
        expect(log.last, to);
      }
      await t.tapAt(t.getCenter(find.byType(SoapDial)));
      expect(asked, 1);
      await t.pump();
      await t.pump();
      expect(stage.running, isFalse);
      handle.dispose();
    });

    testWidgets('small, large text, words before the number', (t) async {
      phone(t);
      await t.pumpWidget(frame(SizedBox(height: 120, child: dial([], say: (v) => 'Ìṣẹ́jú ${v.round()} tó kù kí ó tó dákẹ́')), text: 1.6));
      await rest(t);
      expect(find.text('30'), findsOneWidget);
      expect(find.text('Ìṣẹ́jú tó kù kí ó tó dákẹ́'), findsOneWidget);
      expect(t.takeException(), isNull);
      expect(t.getSize(find.byType(SoapDial)), const Size(120, 120));
    });
  });
}
