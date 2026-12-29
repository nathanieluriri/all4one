import 'dart:async';
import 'dart:io';

import 'package:all4one/audio/packs.dart';
import 'package:all4one/theme/tokens.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/pack_sheet.dart';
import 'package:all4one/ui/settings_screen.dart';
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
    expect(find.text('15 MB of 29 MB'), findsOneWidget);
    expect(find.text('Close, it goes on by itself'), findsOneWidget);
    store.at(PackStep.downloading, .25, again: true);
    await t.pump();
    expect(find.text('It arrived damaged, getting it again · 7.3 MB of 29 MB'), findsOneWidget);
    store.at(PackStep.checking, .1);
    await t.pump();
    expect(find.text('Checking · 10%'), findsOneWidget);
    store.at(PackStep.unpacking, .7);
    await t.pump();
    expect(find.text('Unpacking · 70%'), findsOneWidget);
    store.end(ok: true);
    await t.pumpAndSettle();
    expect(find.text('Add punctuation'), findsNothing);
    expect(await got, isTrue);
  });

  testWidgets('says what went wrong and offers another try', (t) async {
    unawaited(await open(t));
    for (final why in ['The connection stopped. Try again and it goes on from there', 'The file arrived damaged, two times. Try again in a while', 'Not enough space. This needs 88 MB free, and there is 40 MB']) {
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
    expect(find.text('Text model · 29 MB'), findsOneWidget);
    await t.tap(find.text('Get').last);
    expect(store.asked, [Pack.points]);
    store.end(error: 'The connection stopped. Try again and it goes on from there');
    await t.pump();
    expect(find.text('Try again'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });
}

class _Store extends PackStore {
  _Store() : super('/nowhere');
  PackState? _now;
  String? _error;
  bool _ready = false;
  final asked = <Pack>[];

  void at(PackStep step, double part, {bool again = false}) {
    _now = (step: step, part: part, again: again);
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
  Future<bool> download(Pack k) async {
    asked.add(k);
    return false;
  }
}
