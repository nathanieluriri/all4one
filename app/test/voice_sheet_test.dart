import 'dart:async';
import 'dart:io';

import 'package:all4one/audio/narrator.dart';
import 'package:all4one/audio/packs.dart';
import 'package:all4one/audio/speech.dart';
import 'package:all4one/audio/voice_choice.dart';
import 'package:all4one/audio/voices.dart';
import 'package:all4one/data/models.dart';
import 'package:all4one/reader/document.dart';
import 'package:all4one/theme/tokens.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/listening_settings.dart';
import 'package:all4one/ui/narration_bar.dart';
import 'package:all4one/ui/speech_wait.dart';
import 'package:all4one/ui/voice_sheet.dart';
import 'package:all4one/ui/widgets.dart' show A4Chip, IconBtn;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _espeak = Voice('sys:en-us', 'espeak US', 'Built in');

void main() {
  late Directory dir;
  late _Packs packs;
  late _Speech speech;
  var system = <Voice>[];

  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4voice');
    packs = _Packs();
    system = [];
    waitFolded.value = false;
    app = App.open(dir.path, packs: packs, narrator: (a) => Narrator(a.lib, a.settings, a.packs, '${dir.path}/speech',
        speech: speech = _Speech(a), choice: VoiceChoice(a.settings, a.packs, phone: true, system: () async => system, speaking: (_) async => null)));
    app.narrator;
  });
  tearDown(() {
    app.store.close();
    dir.deleteSync(recursive: true);
  });

  Widget frame(Widget child, {double text = 1, A4Colors colors = A4Colors.night}) => A4Theme(
        colors: colors,
        child: MaterialApp(
          home: Builder(builder: (context) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)), child: Material(color: colors.canvas, child: child))),
        ),
      );

  void size(WidgetTester t, double w, double h) {
    t.view
      ..physicalSize = Size(w, h)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  Item book({String? language}) => Item(id: 'b', kind: Kind.ebook, fmt: 'epub', title: 'Book', addedAt: DateTime(2026))..language = language;

  Future<Future<bool>> ask(WidgetTester t, Item b) async {
    size(t, 390, 844);
    late Future<bool> got;
    await t.pumpWidget(frame(Builder(builder: (context) => Center(child: TextButton(onPressed: () => got = readyVoice(context, b, Document.bare(b, const [], const [])), child: const Text('listen'))))));
    await t.tap(find.text('listen'));
    await t.pumpAndSettle();
    return got;
  }

  test('readers of the last version who have Natural open this one with the same voice', () async {
    app.store.close();
    packs.here.add('kokoro');
    app = App.open(dir.path, packs: packs, narrator: (a) => Narrator(a.lib, a.settings, a.packs, '${dir.path}/speech', speech: speech = _Speech(a), choice: VoiceChoice(a.settings, a.packs, phone: true)));
    expect(app.settings.voice, isNull, reason: 'the first opening of this test had no pack, so it counts as a new reader');
    app.settings.note('voicesFrom', null);
    app.store.close();
    app = App.open(dir.path, packs: packs, narrator: (a) => Narrator(a.lib, a.settings, a.packs, '${dir.path}/speech', speech: speech = _Speech(a), choice: VoiceChoice(a.settings, a.packs, phone: true)));
    expect(app.settings.voice, 'af_heart');
    packs.here.add('kitten');
    expect((await app.narrator.pickVoice())!.name, 'Heart');
    expect(speech.fits, isEmpty, reason: 'nothing is tried out for a voice that was there');
  });

  testWidgets('a new reader on a phone is offered Quick first, and it reads as soon as it is there', (t) async {
    system = [_espeak];
    final got = await ask(t, book(language: 'en'));
    final quick = t.getTopLeft(find.text('Quick voices')).dy, natural = t.getTopLeft(find.text('Natural voices')).dy;
    expect(quick, lessThan(natural));
    expect(find.textContaining('espeak US'), findsOneWidget);
    await t.tap(find.text('Quick voices'));
    await t.pumpAndSettle();
    await t.tap(find.text('Download 18 MB'));
    await t.pumpAndSettle();
    expect(await got, isTrue);
    expect(packs.asked, [Pack.quick]);
    expect((await app.narrator.pickVoice())!.name, 'Tobi');
    expect(speech.fits, [Engine.quick], reason: 'it is tried out right away');
  });

  testWidgets('a book in another language offers Worldwide, with its rules before the download', (t) async {
    packs.here.add('kitten');
    app.settings.set('voice', 'q_ada');
    final b = book(language: 'French');
    var got = await ask(t, b);
    expect(find.text('This book is in French'), findsOneWidget);
    await t.tap(find.textContaining('Get Worldwide'));
    await t.pumpAndSettle();
    expect(find.text('Rules for Worldwide'), findsOneWidget);
    expect(packs.asked, isEmpty);
    await t.tap(find.text('Agree and go on'));
    await t.pumpAndSettle();
    await t.tap(find.text('Download 123 MB'));
    await t.pumpAndSettle();
    expect(await got, isTrue);
    expect(packs.asked, [Pack.world]);
    got = await ask(t, b);
    expect(await got, isTrue);
  });

  testWidgets('a reader who wants the own voice for it is asked only once', (t) async {
    packs.here.add('kitten');
    final b = book(language: 'fr');
    await ask(t, b).then((got) async {
      await t.tap(find.text('Let Tobi read it'));
      await t.pumpAndSettle();
      expect(await got, isTrue);
    });
    final again = await ask(t, b);
    expect(find.text('This book is in French'), findsNothing);
    expect(await again, isTrue);
  });

  testWidgets('Natural that is slow here brings one friendly offer of Quick', (t) async {
    packs.here.add('kokoro');
    app.settings.set('voice', 'af_heart');
    speech.speeds[Engine.natural] = .6;
    var got = await ask(t, book(language: 'en'));
    expect(find.text('Natural is slow on this computer'), findsOneWidget);
    await t.tap(find.text('Keep Natural'));
    await t.pumpAndSettle();
    expect(await got, isTrue);
    expect(app.settings.voice, 'af_heart');
    got = await ask(t, book(language: 'en'));
    expect(find.text('Natural is slow on this computer'), findsNothing);
    expect(await got, isTrue);
  });

  group('the waiting panel', () {
    Future<void> bar(WidgetTester t, {double w = 390, double h = 844, double text = 1, A4Colors colors = A4Colors.night}) async {
      size(t, w, h);
      await t.pumpWidget(frame(Align(alignment: Alignment.bottomCenter, child: NarrationBar(marked: false, onMark: () {}, onStop: () {})), text: text, colors: colors));
      await t.pump();
    }

    testWidgets('tells how far it is and lets the reader start early', (t) async {
      speech.at(ready: 12000, goal: 600000, rate: 8);
      await bar(t);
      expect(find.text('0:12 of 10 min ready'), findsOneWidget);
      expect(find.text('about a minute left'), findsOneWidget);
      await t.tap(find.text('Start now'));
      expect(speech.started, 0);
      speech.at(ready: 400000, goal: 600000, rate: 8);
      await t.pump();
      expect(find.text('6:40 of 10 min ready'), findsOneWidget);
      expect(find.text('about 25 s left'), findsOneWidget);
      await t.tap(find.text('Start now'));
      expect(speech.started, 1);
      expect(find.textContaining('slower than'), findsNothing);
    });

    testWidgets('says before the wait what a slow voice means, and offers Quick', (t) async {
      speech
        ..voice = naturalVoices.first
        ..at(ready: 60000, goal: 600000, rate: .55);
      await bar(t);
      expect(find.text('Heart gets ready slower than it reads. After this wait you can listen for about 22 min, then it has to wait again. Quick never stops.'), findsOneWidget);
      expect(find.text('Use Quick'), findsOneWidget);
      speech.speeds[Engine.quick] = .8;
      speech.at(ready: 60000, goal: 600000, rate: .55);
      await t.pump();
      expect(find.textContaining('Quick never stops'), findsNothing);
      expect(find.text('Use Quick'), findsNothing);
    });

    testWidgets('folds to the bar, which goes on telling', (t) async {
      speech.at(ready: 120000, goal: 600000, rate: 4);
      await bar(t);
      await t.tap(find.byWidgetPredicate((w) => w is IconBtn && w.tip == 'Make this small'));
      await t.pump();
      expect(find.byType(SpeechWait), findsNothing);
      expect(find.text('GETTING READY · 2:00 OF 10 MIN READY'), findsOneWidget);
      await t.tap(find.widgetWithText(A4Chip, 'Start now'));
      expect(speech.started, 1);
      await t.tap(find.byWidgetPredicate((w) => w is IconBtn && w.tip == 'Show how far it is'));
      await t.pump();
      expect(find.text('Start now'), findsOneWidget);
    });

    testWidgets('screen readers hear it, but not with every sentence', (t) async {
      final h = t.ensureSemantics();
      speech.at(ready: 60000, goal: 600000, rate: 4);
      await bar(t);
      expect(find.bySemanticsLabel('1 of 10 minutes ready'), findsOneWidget);
      speech.at(ready: 180000, goal: 600000, rate: 4);
      await t.pump(const Duration(seconds: 5));
      expect(find.bySemanticsLabel('1 of 10 minutes ready'), findsOneWidget);
      await t.pump(const Duration(seconds: 16));
      expect(find.bySemanticsLabel('3 of 10 minutes ready'), findsOneWidget);
      h.dispose();
    });

    for (final (w, h) in const [(360.0, 640.0), (320.0, 568.0), (844.0, 390.0), (1180.0, 780.0)]) {
      testWidgets('fits ${w.round()} x ${h.round()} with large text', (t) async {
        speech
          ..voice = naturalVoices.first
          ..at(ready: 60000, goal: 600000, rate: .55);
        await bar(t, w: w, h: h, text: 1.6, colors: A4Colors.day);
        expect(t.takeException(), isNull);
        expect(t.getSize(find.byType(NarrationBar)).height, lessThan(h * .92));
      });
    }
  });

  testWidgets('a damaged voice is told in the panel, with a button that gets it again', (t) async {
    size(t, 390, 844);
    speech.voice = quickVoices.first;
    speech.hurt = Pack.quick;
    app.narrator.problem = 'The files of the Quick voices are damaged. Get them again, and the reading goes on.';
    await t.pumpWidget(frame(const Align(alignment: Alignment.bottomCenter, child: SpeechWait())));
    await t.pump();
    expect(find.text(app.narrator.problem!), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
    await t.tap(find.text('Get it again'));
    await t.pumpAndSettle();
    await t.tap(find.text('Download 18 MB'));
    await t.pumpAndSettle();
    expect(packs.asked, [Pack.quick]);
    expect(t.takeException(), isNull);
  });

  for (final (name, w) in const [('Listening settings', ListeningSettings()), ('the voice sheet', VoiceSheet())]) {
    testWidgets('$name fits a small phone with large text, and tells the truth about speed', (t) async {
      packs.here.addAll(['kitten', 'kokoro']);
      speech.speeds.addAll({Engine.quick: 5.2, Engine.natural: .45});
      size(t, 360, 640);
      await t.pumpWidget(frame(w, text: 1.6));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.scrollUntilVisible(find.textContaining('10 minutes gets ready in about 2 min on this computer.'), 200, scrollable: find.byType(Scrollable).first);
      await t.scrollUntilVisible(find.textContaining('Slower than it reads: 10 minutes gets ready in about 22 min on this computer.'), 200, scrollable: find.byType(Scrollable).first);
      await t.scrollUntilVisible(find.text('Mateo'), 200, scrollable: find.byType(Scrollable).first);
      expect(t.takeException(), isNull);
    });
  }
}

class _Packs extends PackStore {
  _Packs() : super('/nowhere');
  final here = <String>{}, asked = <Pack>[];
  @override
  bool ready(Pack k) => here.contains(k.id);
  @override
  Future<void> look(Pack k) async {}
  @override
  Future<bool> download(Pack k) async {
    asked.add(k);
    here.add(k.id);
    notifyListeners();
    return true;
  }
}

class _Speech extends Speech {
  _Speech(App a) : super(a.lib, a.settings, a.packs, '/nowhere');
  final speeds = <Engine, double>{}, fits = <Engine>[];
  int _ready = 0, _goal = 1, started = 0;
  double? _rate;
  bool _on = false;
  Pack? hurt;
  @override
  Pack? get broken => hurt;

  void at({required int ready, required int goal, required double rate}) {
    voice ??= quickVoices.first;
    _ready = ready;
    _goal = goal;
    _rate = rate;
    _on = true;
    notifyListeners();
  }

  @override
  bool get waiting => _on;
  @override
  int get readyMs => _ready;
  @override
  int get goalMs => _goal;
  @override
  double? get rate => _rate;
  @override
  double? rateOf(Engine e) => speeds[e];
  @override
  bool get canStartNow => _on && _ready >= soonest;
  @override
  void startNow() => started++;
  @override
  Future<void> fit(Engine e) async => fits.add(e);
}
