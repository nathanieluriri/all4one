import 'dart:io';
import 'dart:ui' as ui;

import 'package:all4one/audio/sound.dart';
import 'package:all4one/data/lend.dart';
import 'package:all4one/data/mates.dart';
import 'package:all4one/data/models.dart';
import 'package:all4one/platform/work.dart';
import 'package:all4one/theme/tokens.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/devices.dart';
import 'package:all4one/ui/hold_bar.dart';
import 'package:all4one/ui/library_screen.dart';
import 'package:all4one/ui/player_screen.dart';
import 'package:all4one/ui/shell.dart';
import 'package:all4one/ui/side_menu.dart';
import 'package:all4one/ui/widgets.dart' show NoteLayer;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// The library with its menu, the bar that can be held, and the libraries of other devices.
void main() {
  late Directory dir;
  final shot = GlobalKey(), touches = <String>[];
  final shots = Platform.environment['SHOTS'];
  setUpAll(() async {
    final font = FontLoader('Reddit Sans');
    for (final f in Directory('assets/fonts').listSync().whereType<File>().where((f) => p.basename(f.path).startsWith('RedditSans-') && f.path.endsWith('.ttf'))) {
      font.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await font.load();
  });
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4home');
    app = App.open(dir.path);
    app.settings.set('motion', false);
    shellTab.value = 0;
    barPeek.value = null;
    shownDevice.value = null;
    libraryShelf.value = '';
    touches.clear();
    meetShelves();
    for (final (n, (title, author)) in const [('Moby Dick', 'Herman Melville'), ('Emma', 'Jane Austen'), ('Dracula', 'Bram Stoker'), ('Walden', 'Henry Thoreau')].indexed) {
      app.lib.add(Item(id: 'b$n', kind: Kind.ebook, fmt: 'epub', title: title, author: author, addedAt: DateTime(2026, 1, 1 + n))..openedAt = DateTime(2026, 2, 1 + n));
    }
    app.lib.tabs.firstWhere((t) => t.id == 'reading').items.add('b1');
    app.lib.saveTabs();
  });
  tearDown(() {
    Work.reset();
    app.store.close();
    dir.deleteSync(recursive: true);
  });

  Future<void> show(WidgetTester t, {Size size = const Size(390, 844), double text = 1}) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'HapticFeedback.vibrate') touches.add('${c.arguments}'.split('.').last);
      return null;
    });
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(RepaintBoundary(
      key: shot,
      child: A4Theme(
        colors: A4Colors.night,
        child: MaterialApp(debugShowCheckedModeBanner: false, navigatorKey: app.navigator, theme: ThemeData(fontFamily: 'Reddit Sans'), builder: (_, child) => NoteLayer(child: child!), home: const Shell()),
      ),
    ));
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 12));
    debugDefaultTargetPlatformOverride = null;
  }

  Future<void> picture(WidgetTester t, String name) async {
    if (shots == null) return;
    await t.runAsync(() async {
      final image = await (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1);
      File(p.join(shots, '$name.png')).writeAsBytesSync((await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
    });
  }

  // What a finger feels may come at most every 30 real milliseconds.
  Future<void> wait(WidgetTester t, int ms) async {
    for (var n = 0; n < ms; n += 16) {
      await t.pump(const Duration(milliseconds: 16));
    }
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 35)));
  }

  Offset at(int place) => Offset(12 + (390 - 24) / 4 * (place + .5), 844 - 38);

  testWidgets('the menu has every shelf with its count, and a shelf is open in two taps', (t) async {
    await show(t);
    expect(find.byType(TabBar), findsNothing);
    await picture(t, 'library');
    await t.tap(find.bySemanticsLabel('Menu'));
    await t.pumpAndSettle();
    await picture(t, 'menu');
    for (final name in ['All', 'Unsorted', 'Reading', 'Listening', 'Edit tabs', 'Settings']) {
      expect(find.text(name).hitTestable(), findsOneWidget, reason: name);
    }
    await t.tap(find.text('Reading'));
    await t.pumpAndSettle();
    expect(sideMenu.currentState!.shown, isFalse);
    expect(find.text('Emma'), findsWidgets);
    expect(find.text('Dracula'), findsNothing);
    expect(app.settings.raw('lastTab'), 'reading');
    await picture(t, 'shelf');
    await end(t);
  });

  testWidgets('the menu follows the finger, and back or a tap beside it closes it', (t) async {
    await show(t);
    final g = await t.startGesture(const Offset(60, 500));
    await g.moveBy(const Offset(40, 0));
    await g.moveBy(const Offset(120, 0));
    await t.pump();
    expect(sideMenu.currentState!.shown, isTrue);
    await picture(t, 'menu-half');
    await g.moveBy(const Offset(60, 0));
    await g.up();
    await t.pumpAndSettle();
    expect(find.text('Unsorted').hitTestable(), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(sideMenu.currentState!.shown, isFalse);
    sideMenu.currentState!.open();
    await t.pumpAndSettle();
    await t.tapAt(const Offset(380, 400));
    await t.pumpAndSettle();
    expect(sideMenu.currentState!.shown, isFalse);
    await end(t);
  });

  testWidgets('held and moved, the bar shows each place and lands where it is let go', (t) async {
    await show(t);
    final g = await t.startGesture(at(0));
    await wait(t, 240);
    expect(touches, ['lightImpact']);
    await g.moveTo(at(0) + const Offset(60, 0));
    await wait(t, 60);
    await picture(t, 'hold-between');
    await g.moveTo(at(2));
    await wait(t, 200);
    expect(barPeek.value, 2);
    expect(shellTab.value, 0, reason: 'nothing is decided yet');
    expect(touches.where((x) => x == 'selectionClick'), isNotEmpty);
    await picture(t, 'hold-stats');
    await g.up();
    await t.pumpAndSettle();
    expect(shellTab.value, 2);
    expect(barPeek.value, isNull);
    expect(touches.last, 'lightImpact');

    // Far above the bar it is taken back.
    final h = await t.startGesture(at(2));
    await wait(t, 240);
    await h.moveTo(at(0) - const Offset(0, 300));
    await wait(t, 60);
    await h.up();
    await t.pumpAndSettle();
    expect(shellTab.value, 2);
    await t.tap(find.text('Library').last);
    await t.pumpAndSettle();
    expect(shellTab.value, 0, reason: 'a tap is still a tap');
    await end(t);
  });

  testWidgets('held still, a list opens, and the finger can go straight to a line of it', (t) async {
    await show(t);
    final g = await t.startGesture(at(3));
    await wait(t, 640);
    expect(find.text('Incognito mode'), findsWidgets);
    await picture(t, 'hold-list');
    final line = t.getCenter(find.text('Incognito mode').last);
    await g.moveTo(line);
    await wait(t, 30);
    await g.up();
    await t.pumpAndSettle();
    expect(app.settings.incognito, isTrue);
    expect(shellTab.value, 0);

    final h = await t.startGesture(at(0));
    await wait(t, 640);
    expect(find.text('Walden'), findsWidgets);
    await h.up();
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('Close'), findsOneWidget, reason: 'it waits for a touch');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('Close'), findsNothing);
    await end(t);
  });

  testWidgets('the small player goes through the chapter when it is held and moved', (t) async {
    final s = _Sound(app.lib['b0']!);
    app.sound.value = s;
    await show(t);
    final c = t.getCenter(find.byType(HoldPlayer)) - const Offset(80, 0), g = await t.startGesture(c);
    await wait(t, 320);
    await g.moveBy(const Offset(40, 0));
    await wait(t, 40);
    await g.moveBy(const Offset(60, 0));
    await wait(t, 40);
    await picture(t, 'hold-player');
    await g.up();
    await t.pumpAndSettle();
    expect(s.at, closeTo(60000 * (.25 + 100 / 374 * 1.2), 1500));
    expect(touches, contains('selectionClick'));
    await t.longPressAt(c);
    await t.pumpAndSettle();
    await t.tap(find.text('Sleep in 15 minutes'));
    await t.pumpAndSettle();
    expect(s.more, 15);
    await t.longPressAt(c);
    await t.pumpAndSettle();
    await t.tap(find.text('Speed'));
    await t.pumpAndSettle();
    expect(find.byType(SoundSheet), findsOneWidget);
    Navigator.pop(t.element(find.byType(SoundSheet)));
    await t.pumpAndSettle();
    app.sound.value = null;
    await end(t);
  });

  testWidgets('another device shows its own library, and a book of it can be opened or copied', (t) async {
    final m = Mate('lap', 'Laptop', const [1], DateTime(2026));
    app.mates.all.add(m);
    final far = [
      Item(id: 'x1', kind: Kind.ebook, fmt: 'epub', title: 'Middlemarch', author: 'George Eliot', addedAt: DateTime(2026))
        ..hash = 'x1'
        ..size = 1 << 20
        ..pair = 'x2'
        ..extra = {'spoken': .5},
      Item(id: 'x2', kind: Kind.audio, fmt: 'm4b', title: 'Middlemarch', author: 'George Eliot', addedAt: DateTime(2026))
        ..hash = 'x2'
        ..size = 300 << 20
        ..pair = 'x1',
    ];
    await show(t);
    expect(find.text('This device'), findsOneWidget);
    await picture(t, 'devices');
    await t.tap(find.text('Laptop'));
    await wait(t, 200);
    await picture(t, 'switch-1');
    await wait(t, 130);
    await picture(t, 'switch-2');
    await t.pumpAndSettle();
    expect(find.textContaining("Laptop isn't here"), findsOneWidget);
    app.lend.pretend('lap', far, Reach.refused);
    await t.pump();
    app.lend.pretend('lap', far);
    await t.pumpAndSettle();
    expect(find.text('Middlemarch'), findsWidgets);
    expect(find.text('Walden'), findsNothing);
    await picture(t, 'far');
    await t.tap(find.text('Middlemarch').last);
    await t.pumpAndSettle();
    await picture(t, 'far-book');
    for (final x in ['Read now', 'Listen now', 'Copy to this device']) {
      expect(find.text(x), findsOneWidget);
    }
    Navigator.pop(t.element(find.text('Read now')));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(shownDevice.value, isNull, reason: 'back leads to this device');
    await end(t);
  });

  testWidgets('everything fits with large text and on a wide window', (t) async {
    app.mates.all.add(Mate('lap', 'A laptop with quite a long name', const [1], DateTime(2026)));
    await show(t, size: const Size(320, 640), text: 1.6);
    sideMenu.currentState!.open();
    await t.pumpAndSettle();
    await picture(t, 'large');
    await end(t);
    await show(t, size: const Size(1200, 800));
    sideMenu.currentState!.open();
    await t.pumpAndSettle();
    await picture(t, 'wide');
    await end(t);
  });
}

class _Sound extends ChangeNotifier implements Sound {
  _Sound(this.item);
  @override
  final Item item;
  int? at, more;
  @override
  bool get playing => false;
  @override
  String get heading => item.title;
  @override
  String get line => 'Chapter 2 · 5:12 left';
  @override
  double get part => .25;
  @override
  int get chapterLengthMs => 60000;
  @override
  Future<void> seekInChapter(int ms) async => at = ms;
  @override
  void addTime(int minutes) => more = minutes;
  @override
  Object? noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
