import 'dart:async';
import 'dart:io';

import 'package:all4one/audio/packs.dart';
import 'package:all4one/motion/style.dart';
import 'package:all4one/theme/tokens.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/pack_sheet.dart';
import 'package:all4one/ui/settings_screen.dart';
import 'package:all4one/ui/widgets.dart' show A4Button, Tap;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The words on the screen while a download goes on, and when it ends badly.
void main() {
  late Directory dir;
  late _Store store;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4sheet');
    store = _Store();
    app = App.open(dir.path, packs: store);
  });
  tearDown(() {
    app.store.close();
    dir.deleteSync(recursive: true);
  });

  Widget frame(Widget child) => A4Theme(colors: A4Colors.night, child: MaterialApp(home: Material(child: child)));

  Future<Future<bool>> open(WidgetTester t) async {
    late Future<bool> got;
    await t.pumpWidget(frame(Builder(builder: (context) => Center(child: TextButton(onPressed: () => got = needPack(context, Pack.points, title: 'Add punctuation', body: 'What it does.'), child: const Text('open'))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    return got;
  }

  testWidgets('shows the steps, and closes by itself when the pack is there', (t) async {
    final got = await open(t);
    await t.tap(find.text('Download 29 MB'));
    store.at(PackStep.downloading, .5);
    await t.pump();
    expect(find.text('14.6 MB of 29.2 MB'), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);
    store.at(PackStep.downloading, .25, again: true);
    await t.pump();
    expect(find.text('It arrived damaged, getting it again · 7.3 MB of 29.2 MB'), findsOneWidget);
    store.at(PackStep.checking, .1);
    await t.pump();
    expect(find.text('Making sure it arrived whole · 96%'), findsOneWidget);
    store.at(PackStep.unpacking, .7);
    await t.pump();
    expect(find.text('Putting it in place · 99%'), findsOneWidget);
    store.end(ok: true);
    await t.pumpAndSettle();
    expect(find.text('Add punctuation'), findsNothing);
    expect(await got, isTrue);
  });

  testWidgets('nothing moves under the finger from the first tap to the end, at any size of text', (t) async {
    t.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final big in [1.0, 1.6]) {
      t.platformDispatcher.textScaleFactorTestValue = big;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      unawaited(await open(t));
      final button = t.getRect(find.widgetWithText(A4Button, 'Download 29 MB')), close = t.getRect(find.widgetWithText(A4Button, 'Not now'));
      for (final (step, hold) in [
        (PackStep.starting, Hold.lost), (PackStep.downloading, Hold.lost), for (final h in Hold.values) (PackStep.waiting, h), (PackStep.checking, Hold.lost), (PackStep.unpacking, Hold.lost), //
      ]) {
        store.at(step, .5, hold: hold);
        await t.pump();
        expect(t.getRect(find.widgetWithText(A4Button, 'Stop the download')), button, reason: '$step $hold at $big');
        expect(t.getRect(find.widgetWithText(A4Button, 'Close')), close);
      }
      expect(t.takeException(), isNull);
      await t.tap(find.text('Close'));
      await t.pumpAndSettle();
      store.end();
      await t.pump();
    }
  });

  testWidgets('a double tap on Download does not stop it', (t) async {
    unawaited(await open(t));
    final at = t.getCenter(find.text('Download 29 MB'));
    store.fresh = true;
    await t.tapAt(at);
    store.at(PackStep.starting, 0);
    await t.pump(const Duration(milliseconds: 80));
    await t.tapAt(at);
    expect(store.stopped, isEmpty);
    store.fresh = false;
    await t.tapAt(at);
    expect(store.stopped, [Pack.points]);
  });

  testWidgets('what was stopped goes on from there', (t) async {
    store.have = 10 << 20;
    unawaited(await open(t));
    expect(find.text('10 MB of 29 MB are here already'), findsOneWidget);
    expect(find.text('Go on · 19 MB left'), findsOneWidget);
  });

  testWidgets('several at once say how much all of it is', (t) async {
    await t.pumpWidget(frame(Builder(builder: (context) => Center(child: TextButton(onPressed: () => needPack(context, Pack.points, also: [Pack.ears], title: 'Both', body: 'Two.'), child: const Text('open'))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.text('Download 136 MB'));
    expect(store.asked, [Pack.points, Pack.ears]);
  });

  testWidgets('several that do not fit together are refused as one, and nothing starts', (t) async {
    store.room = 200 << 20;
    await t.pumpWidget(frame(Builder(builder: (context) => Center(child: TextButton(onPressed: () => needPack(context, Pack.ears, also: [Pack.points], title: 'Both', body: 'Two.'), child: const Text('open'))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.textContaining('It needs 409 MB free'), findsOneWidget);
    await t.tap(find.text('Download 136 MB'));
    await t.pump();
    expect(find.textContaining('It needs 409 MB free: the download is 136 MB'), findsOneWidget);
    expect(find.textContaining('There is 200 MB, so free 209 MB more'), findsOneWidget);
    expect(store.asked, isEmpty);
    store.room = 500 << 20;
    await t.tap(find.text('Try again'));
    expect(store.asked, [Pack.ears, Pack.points]);
  });

  testWidgets('Stop is there for whatever runs, and what runs is said', (t) async {
    await t.pumpWidget(frame(Builder(builder: (context) => Center(child: TextButton(onPressed: () => needPack(context, Pack.ears, also: [Pack.points], title: 'Both', body: 'Two.'), child: const Text('open'))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    store.at(PackStep.downloading, .5);
    await t.pump();
    expect(find.text('14.6 MB of 136.3 MB'), findsOneWidget);
    await t.tap(find.text('Stop the download'));
    expect(store.stopped, contains(Pack.points));
  });

  testWidgets('a Stop while it is put in place leaves only the finish', (t) async {
    store.have = Pack.points.bytes;
    unawaited(await open(t));
    expect(find.text('All of it is here. It only has to be put in place.'), findsOneWidget);
    expect(find.text('Finish'), findsOneWidget);
    expect(find.textContaining('KB'), findsNothing);
  });

  testWidgets('screen readers hear each step, the end, and what a button is about', (t) async {
    final sound = t.ensureSemantics();
    t.view
      ..physicalSize = const Size(700, 4000)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(frame(const ListeningSettings()));
    await t.pump();
    for (final what in ['Get Quick voices', 'Get Natural voices', 'Get Worldwide voices', 'Get word matching', 'Get punctuation']) {
      expect(find.bySemanticsLabel(what), findsOneWidget);
    }
    expect(find.bySemanticsLabel('Get'), findsNothing);
    store.at(PackStep.downloading, .5);
    await t.pump();
    expect(find.bySemanticsLabel('Stop getting punctuation'), findsOneWidget);
    Matcher live(String label) => matchesSemantics(label: label, isLiveRegion: true);
    expect(t.getSemantics(find.bySemanticsLabel('Getting punctuation').last), live('Getting punctuation'));
    expect(t.getSemantics(find.bySemanticsLabel('Getting punctuation').first), matchesSemantics(label: 'Getting punctuation', value: '45%'));
    store.at(PackStep.waiting, .5);
    await t.pump();
    expect(t.getSemantics(find.bySemanticsLabel('Waiting for the connection')), live('Waiting for the connection'));
    store.end(error: 'The file couldn\'t be saved on this device.');
    await t.pump();
    expect(t.getSemantics(find.bySemanticsLabel('The file couldn\'t be saved on this device.')), live('The file couldn\'t be saved on this device.'));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
    sound.dispose();
  });

  testWidgets('a button with a label of its own is read once', (t) async {
    final sound = t.ensureSemantics();
    for (final look in [MotionLook.plain, const MotionLook()]) {
      await t.pumpWidget(frame(Motion(look: look, child: Column(children: [Tap(label: 'Read along', onTap: () {}, child: const Text('Read along')), A4Button('Get', () {}), A4Button('Get', () {}, say: 'Get Quick')]))));
      await t.pump();
      for (final label in ['Read along', 'Get', 'Get Quick']) {
        expect(find.bySemanticsLabel(label), findsOneWidget, reason: '$label ${look.on}');
      }
    }
    sound.dispose();
  });

  testWidgets('says what went wrong and offers another try', (t) async {
    unawaited(await open(t));
    for (final why in ['The file arrived damaged, two times. Another network may help.', 'The file isn\'t there any more. A newer version of one4all may know where to find it.']) {
      store.at(PackStep.downloading, .5);
      await t.pump();
      expect(find.text('Try again'), findsNothing);
      store.end(error: why);
      await t.pump();
      expect(find.text(why), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    }
    await t.tap(find.text('Try again'));
    expect(store.asked, [Pack.points]);
  });

  testWidgets('punctuation has a card of its own next to word matching', (t) async {
    t.view
      ..physicalSize = const Size(700, 4000)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(frame(const ListeningSettings()));
    await t.pump();
    final words = t.getTopLeft(find.text('Word matching')), points = t.getTopLeft(find.text('Punctuation'));
    expect(points.dy, greaterThan(words.dy));
    expect(find.text('29\u00a0MB'), findsOneWidget);
    await t.tap(find.text('Get').last);
    expect(store.asked, [Pack.points]);
    store.end(error: 'The file couldn\'t be saved on this device.');
    await t.pump();
    expect(find.text('Try again'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });
}

class _Store extends PackStore {
  _Store() : super('/nowhere', free: (_) => null);
  int? room;
  @override
  int? Function(String dir) get free => (_) => room;
  PackState? _now;
  String? _error;
  bool _ready = false, fresh = false;
  int have = 0;
  final asked = <Pack>[], stopped = <Pack>[];

  void at(PackStep step, double part, {bool again = false, Hold hold = Hold.lost}) {
    _now = PackState(step, part, again: again, hold: hold);
    _error = null;
    notifyListeners();
  }

  void end({bool ok = false, String? error}) {
    _now = null;
    _ready = ok;
    _error = error;
    notifyListeners();
  }

  @override
  bool ready(Pack k) => k == Pack.points && _ready;
  @override
  PackState? progress(Pack k) => k == Pack.points ? _now : null;
  @override
  String? error(Pack k) => k == Pack.points ? _error : null;
  @override
  int kept(Pack k) => k == Pack.points && _now == null ? have : 0;
  @override
  bool young(Pack k) => fresh;
  @override
  void cancel(Pack k) => stopped.add(k);
  @override
  Future<bool> download(Pack k) async {
    asked.add(k);
    return false;
  }
}
