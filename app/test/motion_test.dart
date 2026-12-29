import 'dart:io';
import 'dart:ui' as ui;

import 'package:all4one/data/settings.dart';
import 'package:all4one/motion/controls.dart';
import 'package:all4one/motion/film.dart';
import 'package:all4one/motion/gallery.dart';
import 'package:all4one/motion/kit.dart';
import 'package:all4one/motion/manga/button.dart';
import 'package:all4one/motion/manga/toggle.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/motion_settings.dart';
import 'package:all4one/ui/widgets.dart' hide MenuItem, Look;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4motion');
    app = App.open(dir.path);
  });
  tearDown(() {
    app.store.close();
    dir.deleteSync(recursive: true);
  });

  /// The app's own frame round [child].
  Widget frame(Widget child, {bool less = false}) => A4Theme(
        colors: A4Colors.night,
        child: MaterialApp(
          navigatorKey: app.navigator,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: less),
            child: MotionScope(settings: app.settings, child: FxOverlay(child: NoteLayer(child: child!))),
          ),
          home: Material(child: Center(child: child)),
        ),
      );

  Future<void> words(WidgetTester t) => t.runAsync(() => Words.load('en'));

  Future<void> rest(WidgetTester t) async {
    for (var i = 0; i < 400 && (stage.running || i == 0); i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
  }

  group('settings', () {
    MotionLook look({bool device = false}) => MotionLook.from(app.settings, device: device);

    test('all is on at first, and each place wears what is built for it', () {
      expect(look(), const MotionLook());
      expect(look().at(Place.button)?.id, 'manga.button');
      expect(look().at(Place.toggle)?.id, 'manga.toggle');
      for (final p in Place.values) {
        final c = look().at(p);
        expect(c == null || p.fits.contains(c.id) && c.takes(p.data), isTrue, reason: p.name);
      }
    });

    test('the master switch, plain places and nonsense', () {
      app.settings.set('motionPlaces', {'button': 'plain', 'toggle': 'soap.nothing', 'moon': 'manga.button'});
      expect(look().at(Place.button), isNull);
      expect(look().at(Place.toggle)?.id, 'manga.toggle');
      app.settings.set('motion', false);
      expect(Place.values.every((p) => look().at(p) == null), isTrue);
      app.settings
        ..set('motionStrength', 'thunder')
        ..set('motionOff', ['manga', 'polka']);
      expect(look().strength, Strength.normal);
      expect(look().off, {Style.manga});
    });

    test('a family that is off wears Manga, and Plain when Manga is off too', () {
      final own = {for (final p in Place.values) p: p.fits.first.split('.').first};
      app.settings.set('motionOff', ['pixel', 'soap', 'cockpit', 'cartoon']);
      for (final p in Place.values) {
        final c = look().at(p);
        expect(c == null || c.style == Style.manga, isTrue, reason: '${p.name} ${own[p]}');
        if (c == null) expect(p.fits.any((id) => id.startsWith('manga.') && controls[id]!.takes(p.data)), isFalse, reason: p.name);
      }
      app.settings.set('motionOff', [for (final s in Style.families) s.name]);
      expect(Place.values.every((p) => look().at(p) == null), isTrue);
      expect(look().taps, isFalse);
    });

    test('less motion is followed, unless the reader says no', () {
      expect(look(device: true).reduced, isTrue);
      app.settings.set('motionReduce', false);
      expect(look(device: true).reduced, isFalse);
    });

    test('sound words follow the app, or their own language', () {
      app.settings.set('lang', 'yo');
      expect(look().words, 'yo');
      app.settings.set('soundWords', 'ja');
      expect(look().words, 'ja');
    });

    test('they are kept', () {
      app.settings
        ..set('motionPlaces', {'button': 'plain'})
        ..set('motionOff', ['soap']);
      final again = Settings(app.store);
      expect(again.motionPlaces, {Place.button: 'plain'});
      expect(again.motionOff, {Style.soap});
    });

    testWidgets('change what is on the screen at once', (t) async {
      await t.pumpWidget(frame(Row(mainAxisSize: MainAxisSize.min, children: [A4Button('Go', () {}), const A4Switch(true)])));
      expect(find.byType(MangaButton), findsOneWidget);
      app.settings.set('motionPlaces', {'button': 'plain'});
      await t.pump();
      expect(find.byType(MangaButton), findsNothing);
      expect(find.byType(MangaToggle), findsOneWidget);
      app.settings.set('motion', false);
      await t.pump();
      expect(find.byType(MangaToggle), findsNothing);
      expect(find.text('Go'), findsOneWidget);
      app.settings
        ..set('motion', null)
        ..set('motionPlaces', null)
        ..set('motionStrength', 'wild');
      await t.pump();
      expect(find.byType(MangaButton), findsOneWidget);
      expect(stage.strength, Strength.wild);
    });

    testWidgets('the page has it all and changes it', (t) async {
      t.view
        ..physicalSize = const Size(390, 2400)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(frame(const MotionSettings()));
      for (final s in ['Animations', 'Manga', 'Where each style shows up', 'Shuffle', 'Try them all', 'Sound words', 'Opening', 'Follow Reduce motion', 'Put animations back']) {
        expect(find.text(s), findsWidgets, reason: s);
      }
      await t.tap(find.text('Calm'));
      expect(app.settings.motionStrength, Strength.calm);
      await t.tap(find.text('Every button and switch reacts when you touch it'));
      await t.pump();
      expect(app.settings.motion, isFalse);
      expect(find.text('Calm'), findsNothing);
      await rest(t);
    });

    testWidgets('places and the gallery show every control that is built', (t) async {
      t.view
        ..physicalSize = const Size(390, 20000)
        ..devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(frame(const PlacesPage()));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('Buttons'), findsOneWidget);
      await t.tap(find.text('Plain').first);
      expect(app.settings.motionPlaces[Place.button], 'plain');
      for (final s in Style.families) {
        await t.pumpWidget(frame(Gallery(key: ValueKey(s), family: s)));
        await t.pump();
        expect(t.takeException(), isNull, reason: s.name);
        for (final c in controls.values.where((c) => c.style == s && c.film != null)) {
          expect(find.text(c.title), findsWidgets, reason: c.id);
        }
      }
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    });
  });

  group('the registry', () {
    test('knows all 66, and each fits where the table says', () {
      final own = controls.values.where((c) => c.name != 'reel');
      expect(own.length, 66);
      expect({for (final s in Style.families) s: own.where((c) => c.style == s).length}, {Style.manga: 30, Style.cartoon: 11, Style.pixel: 6, Style.cockpit: 11, Style.soap: 8});
      for (final p in Place.values) {
        for (final id in p.fits) {
          final c = controls[id];
          expect(c, isNotNull, reason: '${p.name} wants $id');
          if (c!.ready) expect(c.takes(p.data), isTrue, reason: '$id has no skin for ${p.data} at ${p.name}');
        }
      }
      for (final c in own.where((c) => c.ready)) {
        expect(c.film, isNotNull, reason: '${c.id} has no film');
        expect(c.film!.shots.length, greaterThanOrEqualTo(6), reason: c.id);
      }
    });

    testWidgets('has every word in twelve languages', (t) async {
      await t.runAsync(() => Future.wait(Words.codes.map(Words.load)));
      for (final code in Words.codes) {
        for (final w in {for (final c in controls.values) ...c.words}) {
          final word = Words.of(w, code);
          expect(word, isNotNull, reason: '$w in $code');
          expect(word!.path.getBounds().width, closeTo(word.size.width, word.size.width * .1), reason: '$w in $code');
        }
      }
    });
  });

  testWidgets('a word weighs as much as the Japanese one and stays on the screen', (t) async {
    await t.runAsync(() => Future.wait([Words.load('en'), Words.load('ja')]));
    stage
      ..size = const Size(360, 640)
      ..safe = const EdgeInsets.only(top: 24);
    addTearDown(() => stage.size = Size.zero);
    final ja = Words.of('don', 'ja')!, en = Words.of('don', 'en')!;
    expect(ja.fit(150, const Offset(180, 300), 0).$1, 150);
    // 297 against 228 high at the same width.
    expect(en.fit(150, const Offset(180, 300), 0).$1, closeTo(171.2, .3));
    for (final lang in ['en', 'ja']) {
      for (final name in ['don', 'gogo', 'doon']) {
        for (final at in const [Offset(0, 0), Offset(360, 640), Offset(350, 40), Offset(180, 630)]) {
          final w = Words.of(name, lang)!;
          final (width, mid) = w.fit(300, at, -.12);
          final box = Rect.fromCenter(center: mid, width: width, height: width * w.size.height / w.size.width);
          expect(const Rect.fromLTRB(0, 24, 360, 640).contains(box.topLeft) && const Rect.fromLTRB(0, 24, 360, 640).contains(box.bottomRight), isTrue, reason: '$name $lang at $at: $box');
        }
      }
    }
  });

  group('taps', () {
    testWidgets('run at once, all of them, also through what is flying', (t) async {
      await words(t);
      var a = 0, b = 0;
      await t.pumpWidget(frame(Column(mainAxisSize: MainAxisSize.min, children: [A4Button('One', () => a++), A4Button('Two', () => b++)])));
      for (var i = 1; i <= 12; i++) {
        await t.tap(find.text('One'));
        expect(a, i);
        await t.pump(const Duration(milliseconds: 40));
      }
      expect(stage.pieces, greaterThan(0));
      await t.tap(find.text('Two'));
      expect(b, 1);
      await rest(t);
    });

    testWidgets('work in lists, which still scroll', (t) async {
      final log = <int>[];
      await t.pumpWidget(frame(ListView(children: [for (var i = 0; i < 40; i++) A4Row('Row $i', onTap: () => log.add(i), on: i.isEven), A4Button('End', () {})])));
      await t.tap(find.text('Row 2'));
      expect(log, [2]);
      await t.pump(const Duration(milliseconds: 50));
      final from = t.getTopLeft(find.text('Row 5')).dy;
      await t.drag(find.text('Row 5'), const Offset(0, -200));
      await t.pump();
      expect(t.getTopLeft(find.text('Row 5')).dy, lessThan(from - 100));
      expect(log, [2]);
      await t.pumpAndSettle();
    });

    testWidgets('keep keyboard, focus and screen readers', (t) async {
      final handle = t.ensureSemantics();
      var n = 0;
      var on = false;
      await t.pumpWidget(frame(StatefulBuilder(builder: (context, set) => Column(mainAxisSize: MainAxisSize.min, children: [A4Button('Go on', () => n++), A4Switch(on, label: 'Wind', onChanged: (v) => set(() => on = v)), const A4Button('Closed', null)]))));
      expect(t.getSemantics(find.text('Go on')), isSemantics(label: 'Go on', isButton: true, isEnabled: true, hasTapAction: true, isFocusable: true));
      expect(t.getSemantics(find.text('Closed')), isSemantics(label: 'Closed', isButton: true, isEnabled: false, hasTapAction: false));
      expect(t.getSemantics(find.byType(MangaToggle)), isSemantics(label: 'Wind', hasToggledState: true, isToggled: false, hasTapAction: true));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(n, 1);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await t.pump();
      expect(on, isTrue);
      await rest(t);
      handle.dispose();
    });

    testWidgets('get smaller when they come fast, and the fourth is big', (t) async {
      await words(t);
      final key = GlobalKey<_ProbeState>();
      await t.pumpWidget(frame(_Probe(key: key)));
      final got = <double>[];
      for (var i = 0; i < 5; i++) {
        stage.presses++;
        got.add(key.currentState!.strike());
        key.currentState!.front.puff(Offset.zero, life: 1);
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(got[1], lessThan(got[0]));
      expect(got[2], lessThan(got[1]));
      expect(got[3], greaterThan(got[0]));
      expect(got[4], lessThan(got[0]));
      await rest(t);
      expect(key.currentState!.strike(), 1);
    });
  });

  testWidgets('with less motion states change at once and nothing flies', (t) async {
    await words(t);
    var on = false;
    await t.pumpWidget(frame(StatefulBuilder(builder: (context, set) => Row(mainAxisSize: MainAxisSize.min, children: [A4Button('Go', () => set(() => on = !on)), A4Switch(on)])), less: true));
    await t.tap(find.text('Go'));
    expect(on, isTrue);
    expect(stage.pieces, 0);
    await t.pump();
    await t.pump(const Duration(milliseconds: 16));
    expect(stage.pieces, 0);
    expect(stage.running, isFalse);
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
  });

  testWidgets('at rest the clock stands still and nothing is drawn', (t) async {
    await words(t);
    await t.pumpWidget(frame(Column(mainAxisSize: MainAxisSize.min, children: [A4Button('Go', () {}), const A4Switch(true), const Bar(.4, place: Place.progress)])));
    await rest(t);
    expect(stage.running, isFalse);
    await t.tap(find.text('Go'));
    await t.pump(const Duration(milliseconds: 16));
    expect(stage.running, isTrue);
    await t.pumpAndSettle();
    expect(stage.running, isFalse);
    expect(stage.pieces, 0);
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
    FxPainter.cost.reset();
    await t.pump(const Duration(seconds: 1));
    expect(FxPainter.cost.elapsedMicroseconds, 0);
  });

  testWidgets('never more than 400 pieces, and half on a slow device', (t) async {
    await t.pumpWidget(frame(const SizedBox()));
    final f = stage.fx(FxRole.read.colors(A4Colors.night));
    for (var i = 0; i < 1000; i++) {
      f.puff(Offset.zero);
    }
    expect(stage.pieces, 400);
    await t.pumpAndSettle();
    stage
      ..judge(14)
      ..judge(14)
      ..judge(3)
      ..judge(14)
      ..judge(14);
    expect(stage.half, isFalse);
    stage.judge(14);
    expect(stage.half, isTrue);
    expect(app.settings.raw('motionHalf'), isTrue);
    for (var i = 0; i < 1000; i++) {
      f.puff(Offset.zero);
    }
    expect(stage.pieces, 200);
    app.settings.reset();
    expect(app.settings.raw('motionHalf'), isTrue);
    app.settings.set('motionHalf', null);
    await t.pumpAndSettle();
    expect(stage.half, isFalse);
  });

  testWidgets('over a page being read only what is touched plays, inside its own box', (t) async {
    await words(t);
    final far = GlobalKey<_ProbeState>();
    var hidden = false;
    late StateSetter set;
    await t.pumpWidget(frame(StatefulBuilder(builder: (context, s) {
      set = s;
      return QuietPage(hidden: hidden, child: Column(mainAxisSize: MainAxisSize.min, children: [A4Button('Copy', () {}), const SizedBox(height: 200), _Probe(key: far)]));
    })));
    far.currentState!.front.puff(Offset.zero);
    expect(stage.pieces, 1);
    set(() => hidden = true);
    await t.pump();
    expect(stage.pieces, 0, reason: 'what was in the air goes when the bars go');
    far.currentState!.front.puff(Offset.zero);
    expect(stage.pieces, 0);
    await t.tap(find.text('Copy'));
    expect(stage.pieces, greaterThan(0));
    far.currentState!.front.puff(Offset.zero);
    final n = stage.pieces;
    far.currentState!.front.puff(Offset.zero);
    expect(stage.pieces, n);
    // Nothing is painted away from the button.
    await t.pump(const Duration(milliseconds: 150));
    final image = await _picture(t), box = t.getRect(find.byType(MangaButton)).inflate(12), data = await t.runAsync(() => image.toByteData()), paper = data!.getUint32(0);
    for (var y = 0; y < image.height; y += 3) {
      for (var x = 0; x < image.width; x += 3) {
        if (!box.contains(Offset(x.toDouble(), y.toDouble()))) expect(data.getUint32((y * image.width + x) * 4), paper, reason: 'at $x, $y');
      }
    }
    set(() => hidden = false);
    await t.pump();
    far.currentState!.front.puff(Offset.zero);
    expect(stage.pieces, greaterThan(n));
    await rest(t);
  });

  testWidgets('the same seed draws the same picture', (t) async {
    await words(t);
    t.view
      ..physicalSize = const Size(300, 320)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Future<List<int>> film(int seed) async {
      final key = GlobalKey<FilmPageState>();
      await t.pumpWidget(FilmPage(controls['manga.button']!, key: key, colors: A4Colors.night, look: const MotionLook(), seed: seed));
      await t.pump();
      while (key.currentState!.film.t < .4) {
        key.currentState!.film.step(1 / 60);
        await t.pump(const Duration(microseconds: 16667));
      }
      final image = await _picture(t), data = await t.runAsync(() => image.toByteData());
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 2));
      return data!.buffer.asUint8List();
    }

    final a = await film(3), b = await film(3), c = await film(4);
    expect(a, b);
    expect(a, isNot(c));
  });

  testWidgets('the loudest button costs under 4 ms a frame to paint', (t) async {
    await words(t);
    app.settings.set('motionStrength', 'wild');
    await t.pumpWidget(frame(A4Button('Go', () {})));
    await t.tap(find.text('Go'));
    await t.pump(const Duration(milliseconds: 16));
    final each = <int>[];
    for (var i = 0; i < 60; i++) {
      FxPainter.cost.reset();
      await t.pump(const Duration(milliseconds: 16));
      each.add(FxPainter.cost.elapsedMicroseconds);
    }
    each.sort();
    expect(each[30], lessThan(4000));
    await rest(t);
  });
}

Future<ui.Image> _picture(WidgetTester t) async {
  final layer = t.binding.renderViews.first.debugLayer! as OffsetLayer;
  return (await t.runAsync(() => layer.toImage(Offset.zero & (t.view.physicalSize / t.view.devicePixelRatio))))!;
}

class _Probe extends StatefulWidget {
  const _Probe({super.key});
  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> with FxControl {
  @override
  FxRole get role => FxRole.read;
  @override
  Widget build(BuildContext context) => const SizedBox(width: 40, height: 40);
}
