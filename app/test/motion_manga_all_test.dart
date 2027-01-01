import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:all4one/motion/art.dart';
import 'package:all4one/motion/controls.dart';
import 'package:all4one/motion/film.dart';
import 'package:all4one/motion/gallery.dart';
import 'package:all4one/motion/kit.dart';
import 'package:all4one/motion/manga/button.dart';
import 'package:all4one/motion/manga/command.dart';
import 'package:all4one/motion/manga/dial.dart';
import 'package:all4one/motion/manga/dropzone.dart';
import 'package:all4one/motion/manga/progress.dart';
import 'package:all4one/motion/manga/pull_refresh.dart';
import 'package:all4one/motion/manga/segmented.dart';
import 'package:all4one/motion/manga/small.dart';
import 'package:all4one/motion/manga/tabs.dart';
import 'package:all4one/motion/manga/toggle.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/motion_settings.dart';
import 'package:all4one/ui/widgets.dart' hide MenuItem, Look;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// What all controls have to keep: nothing is left lying about, one word at a time, silence where nobody sees it, and
/// the pages where they are chosen.
void main() {
  late Directory dir;
  setUpAll(() async {
    for (final f in jsonDecode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>) {
      final load = FontLoader(f['family'] as String);
      for (final a in f['fonts'] as List<dynamic>) {
        load.addFont(rootBundle.load(a['asset'] as String));
      }
      await load.load();
    }
  });
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4mangaAll');
    app = App.open(dir.path);
  });
  tearDown(() {
    app.store.close();
    dir.deleteSync(recursive: true);
  });

  /// As the app has it: no Material round the page.
  Widget frame(Widget child, {bool less = false, double text = 1, bool bare = false}) => A4Theme(
        colors: A4Colors.night,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          navigatorKey: app.navigator,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: less, textScaler: TextScaler.linear(text)),
            child: MotionScope(settings: app.settings, child: FxOverlay(child: NoteLayer(child: child!))),
          ),
          home: bare ? child : Material(child: Center(child: child)),
        ),
      );

  Future<void> words(WidgetTester t) => t.runAsync(() => Words.load('en'));
  Future<void> run(WidgetTester t, double seconds) async {
    for (var i = 0; i < seconds * 60; i++) {
      await t.pump(const Duration(microseconds: 16667));
    }
  }

  /// Gives the painted pictures time to arrive. They need real time and a frame in turns.
  Future<void> paint(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await t.pump();
    }
  }

  Future<void> end(WidgetTester t) async {
    await paint(t);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  }

  void phone(WidgetTester t, {double wide = 390, double high = 800}) {
    t.view
      ..physicalSize = Size(wide, high)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Future<ByteData> picture(WidgetTester t) async {
    final layer = t.binding.renderViews.first.debugLayer! as OffsetLayer;
    final image = await t.runAsync(() => layer.toImage(Offset.zero & (t.view.physicalSize / t.view.devicePixelRatio)));
    return (await t.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.rawRgba)))!;
  }

  Color at(ByteData d, int wide, double x, double y) {
    final i = (y.round() * wide + x.round()) * 4;
    return Color.fromARGB(255, d.getUint8(i), d.getUint8(i + 1), d.getUint8(i + 2));
  }

  /// Plays the film of [c] up to [to].
  Future<GlobalKey<FilmPageState>> film(WidgetTester t, Control c, {int seed = 7, double? to, Strength strength = Strength.normal, void Function()? each}) async {
    phone(t, wide: c.film!.size.width, high: c.film!.size.height);
    final key = GlobalKey<FilmPageState>();
    await t.pumpWidget(FilmPage(c, key: key, colors: A4Colors.night, seed: seed, look: MotionLook(strength: strength, places: {for (final p in c.places) p: c.id})));
    await paint(t);
    await t.pump();
    final run = key.currentState!.film;
    while (to == null ? !run.over : run.t < to - 1e-6) {
      run.step(1 / 60);
      await t.pump(const Duration(microseconds: 16667));
      if (ArtBook.busy) await t.runAsync(ArtBook.settled);
      each?.call();
    }
    return key;
  }

  group('when a film is over', () {
    for (final c in controls.values.where((c) => c.ready && c.film != null && c.id != 'manga.reel')) {
      testWidgets('${c.id} leaves nothing on the page', (t) async {
        await words(t);
        for (final (seed, strength) in const [(3, Strength.normal), (7, Strength.wild), (11, Strength.calm)]) {
          await film(t, c, seed: seed, strength: strength);
          for (var i = 0; i < 1200 && stage.running; i++) {
            await t.pump(const Duration(microseconds: 16667));
          }
          expect(stage.running, isFalse);
          expect(stage.pieces, 0);
          FocusManager.instance.primaryFocus?.unfocus();
          await t.pump();
          await t.pump(const Duration(seconds: 1));
          final now = await picture(t);
          void again(RenderObject o) {
            o
              ..markNeedsPaint()
              ..visitChildren(again);
          }

          again(t.binding.renderViews.first);
          await t.pump();
          final clean = await picture(t);
          var other = 0;
          for (var i = 0; i < now.lengthInBytes; i += 4) {
            if (now.getUint32(i) != clean.getUint32(i)) other++;
          }
          expect(other, 0, reason: 'points that belong to nobody, seed $seed, ${strength.name}');
          await end(t);
        }
      });
    }
  });

  group('in quick repeats', () {
    testWidgets('a new word takes the place of the old one', (t) async {
      await words(t);
      await t.pumpWidget(frame(A4Button('Go', () {})));
      for (var i = 0; i < 5; i++) {
        await t.tap(find.text('Go'));
        await run(t, .1);
        expect(stage.words, 1, reason: 'press $i');
        await run(t, .05);
      }
      await end(t);
    });

    testWidgets('notes that a hand calls up in a row are as quiet as presses in a row', (t) async {
      await words(t);
      phone(t);
      await t.pumpWidget(frame(const SizedBox.expand()));
      for (var i = 0; i < 4; i++) {
        stage.presses++;
        showNote('Note $i');
        await run(t, .35);
        expect(stage.words, lessThanOrEqualTo(1), reason: 'note $i');
      }
      final all = [for (final e in find.byWidgetPredicate((w) => w.runtimeType.toString() == 'MangaToast').evaluate()) (e as StatefulElement).state as FxControl];
      expect(all.single.front.power, isNot(1));
      await end(t);
    });

    testWidgets('arrow keys in a search shout now and then, not on every step', (t) async {
      await words(t);
      final text = TextEditingController();
      addTearDown(text.dispose);
      phone(t);
      await t.pumpWidget(frame(MangaCommand(FindData(FieldData(text), [for (var i = 0; i < 4; i++) Option('Book $i')], 0, (_) {}))));
      await t.tap(find.byType(TextField));
      await run(t, .8);
      stage.reset(3);
      final heard = <int>[];
      for (var i = 0; i < 4; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await run(t, .2);
        heard.add(stage.words);
      }
      expect(heard, [1, 1, 0, 0], reason: 'the first word stands into the second step');
      await end(t);
    });

    for (final id in const ['manga.select', 'manga.otp', 'manga.popover', 'manga.segmented', 'manga.dialog', 'manga.dial', 'manga.command']) {
      testWidgets('$id never says two things at once', (t) async {
        await words(t);
        var both = 0, most = 0;
        // For a moment the old word is still shrinking.
        await film(t, controls[id]!, each: () => most = max(most, both = stage.words > 1 ? both + 1 : 0));
        expect(most, lessThanOrEqualTo(6));
        await end(t);
      });
    }
  });

  testWidgets('a menu can be read from its first line on, and the red one is never the only one', (t) async {
    await words(t);
    Rect line(String s) => t.getRect(find.text(s));
    final seen = <String>[];
    await film(t, controls['manga.select']!, to: .5, each: () {
      if (find.text('Delete').evaluate().isEmpty) return;
      final high = [for (final s in const ['Last opened', 'Title', 'Delete']) line(s).height];
      if (high[2] > 6) {
        expect(high[0], greaterThan(high[2] * .8));
        expect(high[1], greaterThan(high[2] * .5));
        final card = t.getRect(find.ancestor(of: find.text('Delete'), matching: find.byType(ClipRRect)).first);
        expect(line('Last opened').top, greaterThan(card.top), reason: 'the first line was still above the card');
      }
      for (final (i, s) in const ['Last opened', 'Title', 'Delete'].indexed) {
        if (high[i] > 12 && !seen.contains(s)) seen.add(s);
      }
    });
    expect(seen, ['Last opened', 'Title', 'Delete']);
    final from = [for (final s in const ['Last opened', 'Title', 'Delete']) line(s).top];
    expect(from[0] < from[1] && from[1] < from[2], isTrue);
    await end(t);
  });

  group('what is not seen', () {
    testWidgets('throws and shouts nothing', (t) async {
      await words(t);
      phone(t);
      final key = GlobalKey<_ProbeState>(), scroll = ScrollController();
      addTearDown(scroll.dispose);
      var away = false;
      late StateSetter set;
      await t.pumpWidget(frame(
          bare: true,
          StatefulBuilder(builder: (context, s) {
            set = s;
            return Column(children: [
              const SizedBox(height: 100),
              Expanded(child: SingleChildScrollView(controller: scroll, child: Column(children: [const SizedBox(height: 900), Offstage(offstage: away, child: _Probe(key: key)), const SizedBox(height: 900)]))),
            ]);
          })));
      await t.pump();
      void quiet(bool on) {
        final p = key.currentState!;
        expect(p.strike() == 0, on);
        p.front.sfx('don', Offset.zero);
        p.rear.puff(Offset.zero);
        expect(stage.pieces, on ? 0 : 2);
        stage.clear();
      }

      quiet(true);
      scroll.jumpTo(500);
      await t.pump();
      quiet(false);
      scroll.jumpTo(990);
      await t.pump();
      quiet(true);
      scroll.jumpTo(500);
      set(() => away = true);
      await t.pump();
      quiet(true);
      await end(t);
    });

    testWidgets('a bar below the fold does not rumble over the page', (t) async {
      await words(t);
      phone(t);
      var part = .1;
      late StateSetter set;
      await t.pumpWidget(frame(
          bare: true,
          ListView(children: [
            const SizedBox(height: 830),
            StatefulBuilder(builder: (context, s) {
              set = s;
              return MangaProgress(ProgressData(part, height: 30));
            }),
          ])));
      for (var i = 0; i < 30; i++) {
        set(() => part += .02);
        await run(t, .05);
        expect(stage.words, 0);
      }
      await end(t);
    });
  });

  testWidgets('the tabs of the library roll to the one that was picked', (t) async {
    phone(t, wide: 320);
    var at = 0;
    await t.pumpWidget(frame(StatefulBuilder(builder: (context, set) => MangaTabs(ChoiceData([for (var i = 0; i < 9; i++) Option('Shelf number $i')], at, (i) => set(() => at = i))))));
    await run(t, .3);
    await t.tap(find.text('Shelf number 2'), warnIfMissed: false);
    await run(t, 1);
    expect(at, 2);
    expect(t.getCenter(find.text('Shelf number 2')).dx, closeTo(160, 3));
    await end(t);
  });

  testWidgets('files that come back before the last ones went do not stay for ever', (t) async {
    await words(t);
    phone(t);
    var data = const DropData(over: false);
    var told = 0;
    late StateSetter set;
    void now(bool over, List<String> names) => set(() => data = DropData(
        over: over,
        names: names,
        label: 'Drop',
        onGone: () {
          told++;
          set(() => data = DropData(over: data.over, label: 'Drop'));
        }));
    await t.pumpWidget(frame(
        bare: true,
        StatefulBuilder(builder: (context, s) {
          set = s;
          return MangaDropzone(data);
        })));
    now(true, const []);
    await run(t, .5);
    now(false, const ['a.epub']);
    await run(t, .8);
    now(true, data.names);
    await run(t, .4);
    expect(told, 1, reason: 'the first files were named and may be forgotten');
    now(false, data.names);
    await run(t, 3);
    expect(find.text('Drop'), findsNothing);
    expect(find.text('a.epub'), findsNothing);
    expect(stage.running, isFalse);
    now(true, const []);
    await run(t, .4);
    now(false, const ['a.epub']);
    await run(t, 1);
    expect(find.text('a.epub'), findsOneWidget, reason: 'the same file once more');
    await end(t);
  });

  group('calm', () {
    testWidgets('keeps the rod that opens and shuts the paper', (t) async {
      final key = await film(t, controls['manga.popover']!, to: .2, strength: Strength.calm);
      final open = stage.pieces;
      await end(t);
      expect(key.currentState, isNull);
      await film(t, controls['manga.popover']!, to: .2, strength: Strength.normal);
      // Loud, there are only the words more.
      expect(open, stage.pieces - stage.words);
      await end(t);
    });

    testWidgets('a card shrinks all the way before it is gone', (t) async {
      var least = 999.0;
      await film(t, controls['manga.dialog']!, to: 2, strength: Strength.calm, each: () {
        final card = find.text('Delete Frankenstein?');
        if (stage.now > 1.6 && card.evaluate().isNotEmpty) least = min(least, t.getRect(card).width);
      });
      expect(least, lessThan(12));
      await end(t);
    });

    testWidgets('the button that sends is away for less than a quarter of a second', (t) async {
      final empty = <double>[];
      await film(t, controls['manga.composer']!, to: 2.4, strength: Strength.calm, each: () {
        final send = find.byWidgetPredicate((w) => w is Touch && w.label == 'Send');
        final state = t.state(find.byWidgetPredicate((w) => w.runtimeType.toString() == 'MangaComposer')) as dynamic;
        expect(send, findsOneWidget);
        if (state.away as bool) empty.add(stage.now);
      });
      expect(empty, isNotEmpty);
      expect(empty.last - empty.first, lessThan(.25));
      await end(t);
    });
  });

  testWidgets('a switch is plainly on a quarter of a second after the finger has gone', (t) async {
    final c = controls['manga.toggle']!;
    // Its film presses at .05 and lets go at .12.
    await film(t, c, to: .37);
    final d = await picture(t), touch = t.getRect(find.byType(MangaToggle)), box = Rect.fromCenter(center: touch.center, width: 56, height: 32), wide = t.view.physicalSize.width.round();
    var full = 0, all = 0;
    for (var x = box.left + 8; x < box.left + 26; x++) {
      for (var y = box.top + 6; y < box.bottom - 6; y++) {
        all++;
        if ((at(d, wide, x, y).computeLuminance() - A4Colors.night.surface2.computeLuminance()).abs() > .1) full++;
      }
    }
    expect(full / all, greaterThan(.7));
    await end(t);
  });

  testWidgets('switches do not click every time', (t) async {
    await words(t);
    stage.reset(5);
    final on = [false, false];
    await t.pumpWidget(frame(StatefulBuilder(builder: (context, set) => Column(mainAxisSize: MainAxisSize.min, children: [for (final i in const [0, 1]) A4Switch(on[i], label: 'Switch $i', onChanged: (v) => set(() => on[i] = v))]))));
    final heard = <int>[];
    for (final i in const [0, 1]) {
      await t.tap(find.bySemanticsLabel('Switch $i'));
      await run(t, .6);
      heard.add(stage.words);
      await run(t, 1);
    }
    expect(heard, [1, 0]);
    await end(t);
  });

  testWidgets('a long way over the choices has a word at both ends', (t) async {
    await words(t);
    stage.reset(5);
    var at = 0;
    await t.pumpWidget(frame(SizedBox(width: 300, child: StatefulBuilder(builder: (context, set) => MangaSegmented(ChoiceData(const [Option('A'), Option('B'), Option('C')], at, (i) => set(() => at = i)))))));
    stage.reset(5);
    freshWord();
    stage.reset(6);
    await t.tap(find.text('C'));
    await run(t, .08);
    expect(stage.words, 1);
    await run(t, .5);
    expect(stage.words, 1);
    await end(t);
  });

  testWidgets('the ring of a tab in the library is not cut off', (t) async {
    phone(t, wide: 320);
    await t.pumpWidget(frame(SizedBox(width: 300, child: MangaTabs(ChoiceData(const [Option('All'), Option('Comics')], 0, (_) {})))));
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await run(t, .5);
    final tab = t.getRect(find.byWidgetPredicate((w) => w is Touch && w.label == 'All')), d = await picture(t);
    bool ring(double y) => at(d, 320, tab.center.dx, y).toARGB32() == A4Colors.night.accent.toARGB32();
    expect([for (var y = tab.top; y < tab.top + 6; y++) if (ring(y)) y], isNotEmpty);
    expect([for (var y = tab.bottom - 6; y < tab.bottom; y++) if (ring(y)) y], isNotEmpty);
    await end(t);
  });

  testWidgets('water that is pulled down has the colour of its page', (t) async {
    await words(t);
    phone(t, wide: 330, high: 380);
    final amber = GlobalKey<FilmPageState>();
    await t.pumpWidget(FilmPage(controls['manga.pull-refresh']!, key: amber, colors: A4Colors.night, role: FxRole.listen, look: const MotionLook()));
    await t.pump();
    while (amber.currentState!.film.t < .4) {
      amber.currentState!.film.step(1 / 60);
      await t.pump(const Duration(microseconds: 16667));
    }
    final d = await picture(t), seen = {for (var i = 0; i < d.lengthInBytes; i += 4) d.getUint32(i)};
    final read = FxRole.read.box(A4Colors.night), listen = FxRole.listen.box(A4Colors.night);
    int code(Color c) => (c.toARGB32() << 8 & 0xFFFFFFFF) | 0xFF;
    expect(seen, contains(code(listen)));
    expect(seen, isNot(contains(code(read))));
    await end(t);
  });

  testWidgets('the word of a note is gone again soon', (t) async {
    await words(t);
    phone(t);
    await t.pumpWidget(frame(const SizedBox.expand()));
    showNote('Saved');
    var said = 0;
    for (var i = 0; i < 90; i++) {
      await run(t, 1 / 60);
      said += stage.words;
    }
    expect(said, inInclusiveRange(6, 33));
    await end(t);
  });

  test('the numbers of the dial step out of the way of the needle', () {
    for (var needle = -124.0; needle <= 124; needle += .5) {
      for (final n in const [-124.0, -74.4, 24.8, 124.0]) {
        final by = dodge(n, needle);
        expect((n + by - needle).abs(), greaterThanOrEqualTo(16.9));
        expect((n + by).abs(), lessThanOrEqualTo(124.1), reason: '$n at $needle');
        if ((n - needle).abs() > 17) expect(by, 0);
      }
    }
  });

  testWidgets('the outline of a flying number lies round the number', (t) async {
    phone(t, wide: 400, high: 200);
    await t.pumpWidget(frame(const SizedBox()));
    final p = FxRole.read.colors(A4Colors.night);
    stage.fx(p).afterimageRoll(const Offset(200, 160), 'xxxx', 'xxxx', const TextStyle(fontFamily: 'Reddit Sans', fontSize: 30, letterSpacing: 14, height: 1), life: 1);
    await run(t, .5);
    final d = await picture(t);
    // Where the light outline and the dark filling begin and end, over all lines that have both.
    double? l0, r0, l1, r1;
    for (var y = 0; y < 200; y++) {
      for (var x = 0; x < 400; x++) {
        final c = at(d, 400, x.toDouble(), y.toDouble());
        if (c == p.fill) {
          l0 = min(l0 ?? 999, x.toDouble());
          r0 = max(r0 ?? 0, x.toDouble());
        } else if (c == p.ink) {
          l1 = min(l1 ?? 999, x.toDouble());
          r1 = max(r1 ?? 0, x.toDouble());
        }
      }
    }
    expect(l1! - l0!, closeTo(r0! - r1!, 2));
    expect(l1 - l0, inInclusiveRange(1, 6));
    await end(t);
  });

  testWidgets('the gap over a page that is pulled down has no seam', (t) async {
    phone(t, wide: 300, high: 200);
    // Between two points of the screen, where two edges that only touch let something through.
    await t.pumpWidget(frame(bare: true, const Align(alignment: Alignment.topCenter, child: Padding(padding: EdgeInsets.fromLTRB(.5, 40, 0, 0), child: MangaPullRefresh(PullData(.7))))));
    await run(t, .5);
    final d = await picture(t), tone = at(d, 300, 20, 40 + 30);
    for (var x = 2.0; x < 40; x++) {
      expect(at(d, 300, x, 40 + 30), tone, reason: 'at $x');
    }
    await end(t);
  });

  testWidgets('arrow keys in a search leave the page round it where it is', (t) async {
    phone(t);
    final text = TextEditingController(), page = ScrollController();
    addTearDown(text.dispose);
    addTearDown(page.dispose);
    await t.pumpWidget(frame(
        bare: true,
        Material(
          child: ListView(controller: page, children: [
            const SizedBox(height: 300),
            SizedBox(height: 240, child: MangaCommand(FindData(FieldData(text), [for (var i = 0; i < 12; i++) Option('Book $i')], 0, (_) {}))),
            const SizedBox(height: 900),
          ]),
        )));
    await t.tap(find.byType(TextField));
    await run(t, .6);
    final was = page.offset;
    for (var i = 0; i < 5; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await run(t, .3);
    }
    expect(page.offset, was);
    expect(t.getRect(find.text('Book 5')).top, greaterThan(300));
    await end(t);
  });

  group('the gallery', () {
    Future<void> open(WidgetTester t, {bool less = false, double text = 1, double wide = 390}) async {
      phone(t, wide: wide, high: 14000);
      await t.pumpWidget(frame(bare: true, less: less, text: text, const Gallery()));
      await paint(t);
      await t.pump();
    }

    Finder play(String s) => find.byWidgetPredicate((w) => w is IconBtn && w.tip == 'Play $s');

    testWidgets('has all it needs round its controls, and what is typed there is looked for', (t) async {
      await open(t);
      expect(t.takeException(), isNull);
      expect(find.text('Dracula'), findsNothing);
      await t.enterText(find.descendant(of: find.byType(MangaCommand), matching: find.byType(TextField)), 'treas');
      await t.pump();
      expect(find.text('Alice in Wonderland').evaluate().where((e) => e.findAncestorWidgetOfExactType<MangaCommand>() != null), isEmpty);
      expect(find.text('Treasure Island'), findsOneWidget);
      await end(t);
    });

    testWidgets('plays as often as it is asked, with one finger each', (t) async {
      await open(t);
      for (final wait in const [0.0, .08, .02, .3, 0.0]) {
        await t.tap(play('Button'));
        await run(t, wait);
        await t.tap(play('Slider'));
        await run(t, wait);
        expect(t.takeException(), isNull);
      }
      await run(t, 3);
      final live = t.state<ControlLiveState>(find.byWidgetPredicate((w) => w is ControlLive && w.control.id == 'manga.button'));
      expect(live.toy.count, 1, reason: 'the last film begins from nothing and is played to its end');
      final slide = t.state<ControlLiveState>(find.byWidgetPredicate((w) => w is ControlLive && w.control.id == 'manga.slider'));
      expect(slide.toy.value, closeTo(.9, .05));
      final button = find.descendant(of: find.byType(MangaButton).first, matching: find.text('Keep reading'));
      await t.tap(button);
      expect(live.toy.count, 2);
      await end(t);
    });

    testWidgets('may be left in the middle of a film', (t) async {
      await open(t);
      await t.tap(play('Slider'));
      await run(t, .3);
      await t.pumpWidget(frame(const SizedBox()));
      await run(t, 1);
      expect(t.takeException(), isNull);
      await end(t);
    });

    testWidgets('keeps the strength and the words that are tried when something is worn', (t) async {
      await t.runAsync(() => Words.load('ja'));
      await open(t);
      await t.tap(find.text('Normal'));
      await t.pump();
      expect(stage.strength, Strength.wild);
      expect(find.text('Wild'), findsOneWidget);
      trial.value = (strength: trial.value.strength, words: 'ja');
      await t.pump();
      expect(Words.code, 'ja');
      await t.tap(find.text('Use here').first);
      await t.pump();
      await t.pump();
      expect(app.settings.motionPlaces, isNotEmpty);
      expect(stage.strength, Strength.wild);
      expect(Words.code, 'ja');
      expect(app.settings.motionStrength, Strength.normal);
      await t.pumpWidget(frame(const SizedBox()));
      await t.pump();
      await t.pump();
      expect(stage.strength, Strength.normal);
      expect(Words.code, 'en');
      await end(t);
    });

    testWidgets('says why nothing flies when the device asks for less motion', (t) async {
      await open(t, less: true);
      expect(find.text(lessMotion), findsOneWidget);
      await t.tap(play('Button'));
      await t.pump();
      expect(find.text(lessMotion), findsNWidgets(2));
      await end(t);
    });

    testWidgets('knows that a family is off, and picking from it switches it on', (t) async {
      app.settings.set('motionOff', ['manga']);
      await open(t);
      expect(find.text('In use'), findsNothing);
      await t.tap(find.text('Use here').first);
      await t.pump();
      expect(app.settings.motionOff, isEmpty);
      expect(find.text('In use'), findsWidgets);
      expect(find.textContaining('Manga was off'), findsOneWidget);
      await run(t, 1);
      await t.tap(find.text('Undo'));
      await t.pump();
      expect(app.settings.motionOff, {Style.manga});
      expect(app.settings.motionPlaces, isEmpty);
      await end(t);
    });

    testWidgets('fits with large words on a narrow phone', (t) async {
      await open(t, text: 1.6, wide: 360);
      expect(t.takeException(), isNull);
      await end(t);
    });
  });

  group('the places', () {
    testWidgets('stand clear of their words, small and large', (t) async {
      for (final (wide, text) in const [(390.0, 1.0), (360.0, 1.6)]) {
        phone(t, wide: wide, high: 14000);
        await t.pumpWidget(frame(bare: true, text: text, const PlacesPage()));
        await paint(t);
        await t.pump();
        expect(t.takeException(), isNull);
        for (final p in Place.values) {
          final card = find.byKey(ValueKey(p)), under = find.descendant(of: card, matching: find.text(p.where));
          if (card.evaluate().isEmpty) continue;
          final live = find.descendant(of: card, matching: find.byType(ControlLive));
          if (live.evaluate().isEmpty) continue;
          expect(t.getRect(live).top - t.getRect(under).bottom, greaterThanOrEqualTo(12), reason: '${p.name} at $text');
          expect(t.getRect(find.descendant(of: card, matching: find.text('Plain'))).top - t.getRect(live).bottom, greaterThanOrEqualTo(12), reason: '${p.name} at $text');
        }
        await end(t);
      }
    });

    testWidgets('switch a family on that was off', (t) async {
      app.settings.set('motionOff', ['manga']);
      phone(t, high: 14000);
      await t.pumpWidget(frame(bare: true, const PlacesPage()));
      await paint(t);
      await t.tap(find.text('Manga').first);
      await t.pump();
      expect(app.settings.motionOff, isEmpty);
      expect(find.textContaining('Manga was off'), findsOneWidget);
      await end(t);
    });
  });

  testWidgets('shuffling mixes what is there, writes down no usual choice, and can be put back', (t) async {
    phone(t, high: 1600);
    app.settings.set('motionPlaces', {'button': 'plain'});
    await t.pumpWidget(frame(bare: true, const MotionSettings()));
    final usual = {for (final p in Place.values) p: p.usual};
    for (var i = 0; i < 12; i++) {
      await t.tap(find.text('Shuffle'));
      await t.pump();
      final all = app.settings.motionPlaces;
      expect(all, isNotEmpty);
      for (final MapEntry(key: p, value: id) in all.entries) {
        expect(id, isNot(usual[p]), reason: p.name);
        expect(MotionLook.from(app.settings).at(p)?.id, id);
      }
      expect(find.textContaining(all.length == 1 ? '1 place wears' : '${all.length} places wear'), findsWidgets);
    }
    app.settings.set('motionPlaces', {'button': 'plain', 'menu': 'soap.menu'});
    await t.pump();
    if (!controls['soap.menu']!.ready) expect(find.text('1 place wears something else'), findsOneWidget, reason: 'the other one is not there yet');
    await t.tap(find.text('Shuffle'));
    await t.pump();
    await run(t, 1);
    await t.tap(find.text('Put back'));
    await t.pump();
    expect(app.settings.motionPlaces[Place.button], 'plain');
    await end(t);
  });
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
