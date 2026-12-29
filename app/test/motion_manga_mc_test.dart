import 'dart:io';

import 'package:all4one/motion/kit.dart';
import 'package:all4one/motion/manga/accordion.dart';
import 'package:all4one/motion/manga/agent_status.dart';
import 'package:all4one/motion/manga/command.dart';
import 'package:all4one/motion/manga/composer.dart';
import 'package:all4one/motion/manga/dropzone.dart';
import 'package:all4one/motion/manga/otp.dart';
import 'package:all4one/motion/manga/pull_refresh.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/widgets.dart' hide MenuItem, Look;
import 'package:flutter/services.dart' show LogicalKeyboardKey, TextInputAction;
import 'package:flutter_test/flutter_test.dart';

/// The narrator's state, the search, the PIN, the note, the folding list, dropped files and the pull.
void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4mc');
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

  /// Builds [make] again whenever the toy changes, like a screen does.
  Widget play(Toy toy, Widget Function(Toy toy) make) => ListenableBuilder(listenable: toy, builder: (context, _) => make(toy));

  Future<void> words(WidgetTester t) => t.runAsync(() => Words.load('en'));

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

  group('the state of the narrator', () {
    testWidgets('shows its new words in the same frame, throws, and comes to rest while it still works', (t) async {
      await words(t);
      final toy = Toy();
      await t.pumpWidget(frame(play(toy, (toy) => MangaAgentStatus(WorkData(Work.values[toy.index], 'State ${toy.index}')))));
      for (final w in Work.values.skip(1)) {
        toy.index = w.index;
        await t.pump();
        expect(find.text('State ${w.index}'), findsOneWidget);
        await t.pump(const Duration(milliseconds: 16));
        expect(stage.pieces, greaterThan(0), reason: w.name);
        await rest(t);
        expect(t.takeException(), isNull);
      }
    });

    testWidgets('is read aloud with its part, and can be pressed when it asks', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(frame(const MangaAgentStatus(WorkData(Work.reading, 'Chapter 4', part: .42))));
      expect(t.getSemantics(find.byType(MangaAgentStatus)), isSemantics(label: 'Chapter 4', value: '42%', isLiveRegion: true));
      var n = 0;
      await t.pumpWidget(frame(MangaAgentStatus(WorkData(Work.failed, 'Try again', onTap: () => n++))));
      await t.tap(find.text('Try again'));
      expect(n, 1);
      await rest(t);
      handle.dispose();
    });

    testWidgets('fits long words and big text on a small phone', (t) async {
      phone(t);
      await t.pumpWidget(frame(const MangaAgentStatus(WorkData(Work.writing, 'Writing down what is said in the twelfth chapter of a very long book', part: .3)), text: 1.6));
      expect(t.takeException(), isNull);
      expect(t.getSize(find.byType(MangaAgentStatus)).width, lessThanOrEqualTo(360));
      await rest(t);
    });
  });

  group('the search', () {
    final found = [for (var i = 0; i < 12; i++) Option('Book $i', sub: 'Somebody')];
    Widget find_(Toy toy, List<int> log, {List<String>? sent, bool busy = false}) => play(toy, (toy) => MangaCommand(FindData(FieldData(toy.text, hint: 'Search', onSubmit: sent?.add), [for (final o in found) if (o.label.contains(toy.text.text)) o], 0, log.add, busy: busy, note: '12 books')));

    testWidgets('opens a row at once, every time', (t) async {
      await words(t);
      final log = <int>[];
      await t.pumpWidget(frame(SizedBox(width: 300, height: 400, child: find_(Toy(), log))));
      for (var i = 1; i <= 10; i++) {
        await t.tap(find.text('Book ${i % 3}'));
        expect(log.length, i);
        expect(log.last, i % 3);
        await t.pump(const Duration(milliseconds: 40));
      }
      expect(stage.pieces, greaterThan(0));
      await rest(t);
    });

    testWidgets('is steered with the arrow keys and Enter, and keeps the row in view', (t) async {
      final log = <int>[], handle = t.ensureSemantics();
      await t.pumpWidget(frame(SizedBox(width: 300, height: 240, child: find_(Toy(), log))));
      await t.tap(find.byType(TextField));
      await t.pump();
      for (var i = 0; i < 7; i++) {
        await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        for (var k = 0; k < 10; k++) {
          await t.pump(const Duration(milliseconds: 16));
        }
      }
      expect(t.getRect(find.byType(MangaCommand)).contains(t.getCenter(find.text('Book 7'))), isTrue);
      expect(t.getSemantics(find.text('Book 7')), isSemantics(label: 'Book 7, Somebody', isButton: true, hasSelectedState: true, isSelected: true));
      await t.testTextInput.receiveAction(TextInputAction.search);
      expect(log, [7]);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await t.testTextInput.receiveAction(TextInputAction.search);
      expect(log, [7, 6]);
      await rest(t);
      handle.dispose();
    });

    testWidgets('hands Enter on while it is still looking, clears itself, and rests when it has found', (t) async {
      final toy = Toy(), sent = <String>[];
      toy.text.text = 'Book';
      await t.pumpWidget(frame(SizedBox(width: 300, child: find_(toy, [], sent: sent, busy: true))));
      await t.tap(find.byType(TextField));
      await t.testTextInput.receiveAction(TextInputAction.search);
      expect(sent, ['Book']);
      await t.pump(const Duration(milliseconds: 100));
      expect(stage.running, isTrue);
      await t.tap(find.bySemanticsLabel('Clear'));
      expect(toy.text.text, '');
      await t.pumpWidget(frame(SizedBox(width: 300, child: find_(toy, []))));
      await rest(t);
    });

    testWidgets('has room for hundreds of places and for something else than a list', (t) async {
      phone(t);
      final field = TextEditingController();
      addTearDown(field.dispose);
      await t.pumpWidget(frame(MangaCommand(FindData(FieldData(field), [for (var i = 0; i < 500; i++) Option('…and the rabbit number $i ran on', mark: (9, 15))], 0, (_) {}, note: 'First 500 places')), text: 1.6));
      expect(t.takeException(), isNull);
      expect(find.textContaining('number 400'), findsNothing);
      await t.pumpWidget(frame(MangaCommand(FindData(FieldData(field), const [], -1, (_) {}, child: const SizedBox(height: 90, child: Text('Look for a title'))))));
      expect(find.text('Look for a title'), findsOneWidget);
      expect(t.takeException(), isNull);
      await rest(t);
    });
  });

  group('the PIN', () {
    Widget pin(Toy toy, {bool secret = true}) => SizedBox(
          width: 280,
          child: play(toy, (toy) => MangaOtp(PinData(toy.text.text, label: 'Your PIN', auto: true, secret: secret, state: PinState.values[toy.index], onSubmit: () => toy.count += 100, onChanged: (v) {
                toy.text.text = v;
                toy
                  ..index = v == '4720' ? PinState.right.index : (v.isEmpty ? toy.index : 0)
                  ..count += 1;
              }))),
        );

    testWidgets('takes each digit at once and goes off when it is right', (t) async {
      await words(t);
      final toy = Toy();
      await t.pumpWidget(frame(pin(toy)));
      await t.pump();
      for (final s in ['4', '47', '472']) {
        await t.enterText(find.byType(TextField), s);
        expect(toy.text.text, s);
        await t.pump(const Duration(milliseconds: 60));
      }
      final before = stage.pieces;
      await t.enterText(find.byType(TextField), '4720');
      expect(toy.index, PinState.right.index);
      await t.pump();
      expect(stage.pieces, greaterThan(before));
      await rest(t);
    });

    testWidgets('empties itself after a wrong one, and the next digit counts straight away', (t) async {
      await words(t);
      final toy = Toy();
      await t.pumpWidget(frame(pin(toy)));
      await t.pump();
      await t.enterText(find.byType(TextField), '1111');
      await t.pump(const Duration(milliseconds: 60));
      toy.index = PinState.wrong.index;
      await t.pump();
      await t.pump();
      expect(toy.text.text, '');
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, '');
      await t.pump(const Duration(milliseconds: 40));
      await t.enterText(find.byType(TextField), '9');
      await t.pump();
      expect(toy.text.text, '9');
      expect(toy.index, 0);
      await rest(t);
    });

    testWidgets('takes only digits, is hidden and says its name, and Enter sends it', (t) async {
      final handle = t.ensureSemantics(), toy = Toy();
      await t.pumpWidget(frame(pin(toy)));
      await t.pump();
      await t.enterText(find.byType(TextField), '1a2');
      expect(toy.text.text, '12');
      await t.pump();
      expect(t.getSemantics(find.byType(EditableText)), isSemantics(label: 'Your PIN', isTextField: true, isObscured: true));
      toy.count = 0;
      await t.testTextInput.receiveAction(TextInputAction.done);
      expect(toy.count, 100);
      await rest(t);
      handle.dispose();
    });

    testWidgets('makes room for a long one and never changes its own size', (t) async {
      phone(t);
      final toy = Toy();
      await t.pumpWidget(frame(pin(toy), text: 1.6));
      await t.pump();
      final size = t.getSize(find.byType(MangaOtp));
      for (var i = 1; i <= 12; i++) {
        await t.enterText(find.byType(TextField), '1' * i);
        await t.pump(const Duration(milliseconds: 40));
        expect(t.getSize(find.byType(MangaOtp)), size);
      }
      expect(t.takeException(), isNull);
      await rest(t);
    });
  });

  group('the note', () {
    testWidgets('is sent at once, ten times out of ten, by its button', (t) async {
      await words(t);
      final toy = Toy(), sent = <String>[];
      await t.pumpWidget(frame(SizedBox(width: 280, child: MangaComposer(FieldData(toy.text, lines: 4, onSubmit: sent.add)))));
      for (var i = 1; i <= 10; i++) {
        toy.text.text = 'Note $i';
        await t.tap(find.bySemanticsLabel('Send'));
        expect(sent.length, i);
        expect(sent.last, 'Note $i');
        await t.pump(const Duration(milliseconds: 40));
      }
      expect(stage.pieces, greaterThan(0));
      await rest(t);
    });

    testWidgets('the beam flies on when the field is closed by sending', (t) async {
      await words(t);
      final toy = Toy();
      await t.pumpWidget(frame(play(toy, (toy) => toy.on ? const SizedBox(width: 10, height: 10) : SizedBox(width: 280, child: MangaComposer(FieldData(toy.text, onSubmit: (_) => toy.on = true))))));
      await t.tap(find.bySemanticsLabel('Send'));
      await t.pump();
      expect(find.byType(MangaComposer), findsNothing);
      await t.pump(const Duration(milliseconds: 16));
      var most = 0;
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 16));
        most = most > stage.pieces ? most : stage.pieces;
      }
      expect(most, greaterThan(3));
      expect(t.takeException(), isNull);
      await rest(t);
    });

    testWidgets('one line goes with Enter, several with Control and Enter', (t) async {
      final toy = Toy(), sent = <String>[];
      Widget field(int lines) => frame(SizedBox(width: 280, child: MangaComposer(FieldData(toy.text, lines: lines, onSubmit: sent.add, auto: true))));
      await t.pumpWidget(field(1));
      await t.pump();
      await t.enterText(find.byType(TextField), 'Short');
      await t.testTextInput.receiveAction(TextInputAction.send);
      expect(sent, ['Short']);
      await rest(t);
      await t.pumpWidget(field(5));
      await t.pump();
      await t.sendKeyDownEvent(LogicalKeyboardKey.control);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.sendKeyUpEvent(LogicalKeyboardKey.control);
      expect(sent.length, 2);
      await rest(t);
    });

    testWidgets('grows with long text and stays on a small phone', (t) async {
      phone(t);
      final toy = Toy();
      await t.pumpWidget(frame(Padding(padding: const EdgeInsets.all(16), child: MangaComposer(FieldData(toy.text, label: 'Your note', hint: 'What do you think of this part?', lines: 6, onSubmit: (_) {}))), text: 1.6));
      final low = t.getSize(find.byType(MangaComposer)).height;
      toy.text.text = 'A long thought about this part of the book. ' * 5;
      await t.pump();
      expect(t.getSize(find.byType(MangaComposer)).height, greaterThan(low));
      expect(t.takeException(), isNull);
      await rest(t);
    });
  });

  group('the folding list', () {
    Widget fold(Toy toy, {int rows = 3}) => SizedBox(
          width: 300,
          child: play(toy, (toy) => MangaAccordion(FoldData('Part one', sub: '$rows chapters', open: toy.on, onTap: () => toy
                ..on = !toy.on
                ..count += 1, child: Column(children: [for (var i = 0; i < rows; i++) SizedBox(height: 40, child: Text('Chapter $i'))])))),
        );

    testWidgets('opens and shuts with every tap', (t) async {
      await words(t);
      final toy = Toy();
      await t.pumpWidget(frame(fold(toy)));
      final shut = t.getSize(find.byType(MangaAccordion)).height;
      for (var i = 1; i <= 10; i++) {
        await t.tap(find.text('Part one'));
        expect(toy.count, i);
        expect(toy.on, i.isOdd);
        await t.pump(const Duration(milliseconds: 50));
      }
      await rest(t);
      expect(t.getSize(find.byType(MangaAccordion)).height, shut);
      expect(find.text('Chapter 0'), findsNothing);
      await t.tap(find.text('Part one'));
      await rest(t);
      expect(t.getSize(find.byType(MangaAccordion)).height, shut + 120);
      expect(find.text('Chapter 2').hitTestable(), findsOneWidget);
    });

    testWidgets('tells whether it is open, and works from the keyboard', (t) async {
      final handle = t.ensureSemantics(), toy = Toy();
      await t.pumpWidget(frame(fold(toy)));
      expect(t.getSemantics(find.text('Part one')), isSemantics(label: 'Part one, 3 chapters', isButton: true, hasExpandedState: true, isExpanded: false));
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      expect(t.getSemantics(find.text('Part one')), isSemantics(hasExpandedState: true, isExpanded: true));
      await rest(t);
      handle.dispose();
    });

    testWidgets('lets the rows in it be pressed as soon as they are seen', (t) async {
      var n = 0;
      await t.pumpWidget(frame(SizedBox(width: 300, child: MangaAccordion(FoldData('Part', open: true, onTap: () {}, child: Tap(onTap: () => n++, child: const Text('Row')))))));
      await t.tap(find.text('Row'));
      expect(n, 1);
      await rest(t);
    });
  });

  group('dropped files', () {
    testWidgets('are named, and it goes by itself and says so', (t) async {
      await words(t);
      final toy = Toy();
      await t.pumpWidget(frame(play(toy, (toy) => MangaDropzone(DropData(over: toy.on, names: [if (toy.count == 1) 'Alice.epub'], label: 'Drop here', onGone: () => toy.count = 2)))));
      expect(find.text('Drop here'), findsNothing);
      toy.on = true;
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      expect(find.text('Drop here'), findsOneWidget);
      toy
        ..on = false
        ..count = 1;
      await t.pump();
      for (var i = 0; i < 40; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(find.text('Alice.epub'), findsOneWidget);
      await rest(t);
      expect(toy.count, 2);
      expect(find.text('Alice.epub'), findsNothing);
    });

    testWidgets('leaves when they are carried away again, and never takes a touch', (t) async {
      final toy = Toy();
      var n = 0;
      await t.pumpWidget(frame(Stack(children: [
        Center(child: Tap(onTap: () => n++, child: const Text('Under it'))),
        Positioned.fill(child: play(toy, (toy) => MangaDropzone(DropData(over: toy.on, label: 'Drop here')))),
      ])));
      toy.on = true;
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.text('Under it'), warnIfMissed: false);
      expect(n, 1);
      toy.on = false;
      await t.pump();
      await rest(t);
      expect(find.text('Drop here'), findsNothing);
    });
  });

  testWidgets('the pull draws only over its gap, tears when it is let go, and rests', (t) async {
    await words(t);
    final handle = t.ensureSemantics(), toy = Toy();
    await t.pumpWidget(frame(play(toy, (toy) => MangaPullRefresh(PullData(toy.value, busy: toy.on, done: toy.count > 0, label: toy.on ? 'Looking' : 'Pull down')))));
    final size = t.getSize(find.byType(MangaPullRefresh));
    expect(find.bySemanticsLabel('Pull down'), findsNothing);
    for (var i = 0; i <= 12; i++) {
      toy.value = i / 11;
      await t.pump(const Duration(milliseconds: 16));
      expect(t.getSize(find.byType(MangaPullRefresh)), size);
    }
    expect(find.bySemanticsLabel('Pull down'), findsOneWidget);
    final before = stage.pieces;
    toy
      ..on = true
      ..value = .6;
    await t.pump();
    expect(stage.pieces, greaterThan(before));
    expect(find.bySemanticsLabel('Looking'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 1200));
    expect(stage.running, isTrue, reason: 'the drop hops while it is busy');
    toy
      ..on = false
      ..count = 1
      ..value = 0;
    await rest(t);
    handle.dispose();
  });

  testWidgets('with less motion every state is there at once and nothing flies', (t) async {
    await words(t);
    Future<void> still() async {
      expect(stage.pieces, 0);
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      await t.pump(const Duration(milliseconds: 16));
      expect(stage.pieces, 0);
      expect(stage.running, isFalse);
    }

    final a = Toy();
    await t.pumpWidget(frame(SizedBox(width: 300, child: play(a, (a) => MangaAccordion(FoldData('Part', open: a.on, onTap: () => a.on = !a.on, child: const SizedBox(height: 100, child: Text('Row')))))), less: true));
    await t.tap(find.text('Part'));
    await still();
    expect(find.text('Row').hitTestable(), findsOneWidget);

    final p = Toy();
    await t.pumpWidget(frame(SizedBox(width: 280, child: play(p, (p) => MangaOtp(PinData(p.text.text, state: PinState.values[p.index], onChanged: (v) {
          p.text.text = v;
          p.count++;
        })))), less: true));
    await t.enterText(find.byType(TextField), '1234');
    await still();
    p.index = 1;
    await t.pump();
    await still();
    expect(p.text.text, '');

    final s = Toy();
    await t.pumpWidget(frame(play(s, (s) => MangaAgentStatus(WorkData(Work.values[s.index], 'State ${s.index}'))), less: true));
    for (var i = 1; i < 8; i++) {
      s.index = i;
      await still();
      expect(find.text('State $i'), findsOneWidget);
    }

    final n = Toy(), sent = <String>[];
    await t.pumpWidget(frame(SizedBox(width: 280, child: MangaComposer(FieldData(n.text, onSubmit: sent.add))), less: true));
    n.text.text = 'Hi';
    await t.tap(find.bySemanticsLabel('Send'));
    expect(sent, ['Hi']);
    await still();

    final f = Toy();
    await t.pumpWidget(frame(play(f, (f) => MangaDropzone(DropData(over: f.on, names: [if (f.count == 1) 'A'], label: 'Drop here', onGone: () => f.count = 2))), less: true));
    f.on = true;
    await still();
    expect(find.text('Drop here'), findsOneWidget);
    f
      ..on = false
      ..count = 1;
    await still();
    expect(f.count, 2);
    expect(find.text('Drop here'), findsNothing);

    final r = Toy();
    await t.pumpWidget(frame(play(r, (r) => MangaPullRefresh(PullData(r.value, busy: r.on, label: 'Pull'))), less: true));
    r.value = 1;
    await still();
    r.on = true;
    await still();

    final c = Toy(), log = <int>[];
    await t.pumpWidget(frame(SizedBox(width: 280, child: MangaCommand(FindData(FieldData(c.text), const [Option('One'), Option('Two')], 0, log.add))), less: true));
    await t.tap(find.text('Two'));
    expect(log, [1]);
    await still();
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('they paint in under 4 ms a frame when they are loudest', (t) async {
    await words(t);
    app.settings.set('motionStrength', 'wild');
    Future<void> cost(String name, Widget child, void Function() start) async {
      await t.pumpWidget(frame(child));
      await t.pump();
      start();
      await t.pump();
      final each = <int>[];
      for (var i = 0; i < 40; i++) {
        FxPainter.cost.reset();
        await t.pump(const Duration(milliseconds: 16));
        each.add(FxPainter.cost.elapsedMicroseconds);
      }
      each.sort();
      expect(each[20], lessThan(4000), reason: name);
      await rest(t);
    }

    final drop = Toy(), pin = Toy(), fold = Toy();
    await cost('dropzone', play(drop, (d) => MangaDropzone(DropData(over: false, names: [if (d.count == 1) 'A'], onGone: () => d.count = 2))), () => drop.count = 1);
    await cost('otp', SizedBox(width: 280, child: play(pin, (p) => MangaOtp(PinData(p.text.text, state: PinState.values[p.index], onChanged: (_) {})))), () {
      pin.text.text = '1234';
      pin.index = 2;
    });
    await cost('accordion', SizedBox(width: 280, child: play(fold, (f) => MangaAccordion(FoldData('Part', open: f.on, onTap: () {}, child: const SizedBox(height: 200))))), () => fold.on = true);
  });
}
