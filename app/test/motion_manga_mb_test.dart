import 'dart:io';
import 'dart:ui' show SemanticsAction;

import 'package:all4one/motion/controls.dart';
import 'package:all4one/motion/kit.dart';
import 'package:all4one/motion/manga/beside.dart';
import 'package:all4one/motion/manga/dialog.dart';
import 'package:all4one/motion/manga/notify_stack.dart';
import 'package:all4one/motion/manga/popover.dart';
import 'package:all4one/motion/manga/rating.dart';
import 'package:all4one/motion/manga/select.dart';
import 'package:all4one/motion/manga/star_rating.dart';
import 'package:all4one/motion/manga/toast.dart';
import 'package:all4one/motion/routes.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/widgets.dart' hide MenuItem, Look;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Material, MaterialApp;

/// Stars, notes, dialogs and menus of the Manga family.
void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4open');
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

  Future<void> words(WidgetTester t) => t.runAsync(() => Words.load('en'));

  Future<void> rest(WidgetTester t) async {
    for (var i = 0; i < 400 && (stage.running || i == 0); i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(stage.running, isFalse);
    expect(stage.pieces, 0);
  }

  void phone(WidgetTester t, [Size size = const Size(360, 640)]) {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  for (final (name, id) in const [('rating', 'manga.rating'), ('star-rating', 'manga.star-rating')]) {
    group(name, () {
      late List<int> log;
      late int stars;
      setUp(() {
        log = [];
        stars = 0;
      });
      Widget row({bool closed = false}) => StatefulBuilder(builder: (context, set) => controls[id]!.wear(RateData(stars, closed ? null : (n) => set(() => log.add(stars = n)), label: 'Your stars'))!);
      Offset at(WidgetTester t, int n) => t.getCenter(find.bySemanticsLabel(n == 1 ? '1 star' : '$n stars'));

      testWidgets('gives the stars in the same frame, and takes them back', (t) async {
        final handle = t.ensureSemantics();
        await words(t);
        await t.pumpWidget(frame(row()));
        await t.tapAt(at(t, 4));
        expect(log, [4]);
        await t.pump();
        expect(t.getSemantics(find.bySemanticsLabel('4 stars')), isSemantics(label: '4 stars', isButton: true, isSelected: true, hasTapAction: true));
        expect(t.getSemantics(find.bySemanticsLabel('Your stars')), isSemantics(label: 'Your stars', value: '4 of 5'));
        await t.tapAt(at(t, 2));
        await t.pump();
        await t.tapAt(at(t, 2));
        expect(log, [4, 2, 0]);
        await rest(t);
        handle.dispose();
      });

      testWidgets('hears ten quick taps, a finger that slides and the arrow keys', (t) async {
        await words(t);
        await t.pumpWidget(frame(row()));
        for (var i = 0; i < 10; i++) {
          await t.tapAt(at(t, 1 + i % 5));
          await t.pump(const Duration(milliseconds: 40));
        }
        expect(log, [1, 2, 3, 4, 5, 1, 2, 3, 4, 5]);
        await rest(t);
        log.clear();
        final hand = await t.startGesture(at(t, 5));
        for (var n = 4; n >= 1; n--) {
          await hand.moveTo(at(t, n));
          await t.pump(const Duration(milliseconds: 30));
        }
        await hand.up();
        expect(log.last, 1);
        expect(log.length, greaterThanOrEqualTo(3));
        await rest(t);
        log.clear();
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await t.pump();
        await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await t.pump();
        await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        expect(log, [2, 3, 2]);
        await rest(t);
      });

      testWidgets('is still with less motion, and shows without being asked', (t) async {
        await t.pumpWidget(frame(row(), less: true));
        await t.tapAt(at(t, 5));
        await t.pump();
        expect(log, [5]);
        expect(stage.pieces, 0);
        await t.pump(const Duration(milliseconds: 16));
        expect(stage.running, isFalse);
        await t.pumpWidget(frame(row(closed: true)));
        await t.tapAt(at(t, 1));
        expect(log, [5]);
        expect(t.takeException(), isNull);
      });
    });
  }

  group('a note', () {
    testWidgets('is there to be answered from the first frame', (t) async {
      await words(t);
      phone(t);
      var undone = 0;
      await t.pumpWidget(frame(const SizedBox()));
      showNote('Deleted a mark', action: 'Undo', onAction: () => undone++);
      await t.pump();
      expect(find.byType(MangaToast), findsOneWidget);
      // It is still on its way, but its button is where it will be.
      final home = t.getRect(find.byType(MangaToast));
      await t.tapAt(home.centerRight - const Offset(30, 0));
      await t.pump();
      expect(undone, 1);
      await t.pumpAndSettle();
      expect(find.text('Deleted a mark'), findsNothing);
      await t.pump(const Duration(seconds: 8));
      await rest(t);
    });

    testWidgets('makes room for the next one, and a flick throws it out', (t) async {
      await words(t);
      phone(t);
      await t.pumpWidget(frame(const SizedBox()));
      showNote('One');
      await t.pump(const Duration(milliseconds: 300));
      await t.pump(const Duration(milliseconds: 300));
      showNote('Two');
      await t.pump();
      expect(find.text('One'), findsNothing);
      expect(find.text('Two'), findsOneWidget);
      for (var i = 0; i < 40; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      await t.fling(find.text('Two'), const Offset(120, 0), 900);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 16));
      expect(find.text('Two'), findsNothing);
      await t.pump(const Duration(seconds: 5));
      await rest(t);
    });

    testWidgets('shows all of a long text, with large print and less motion', (t) async {
      phone(t);
      const long = 'Notifications for all4one are off. You can turn them on in your phone\'s settings';
      for (final less in [false, true]) {
        await t.pumpWidget(frame(const SizedBox(), less: less, text: 1.6));
        showNote(long, action: 'Settings', onAction: () {});
        await t.pump();
        expect(t.takeException(), isNull);
        if (less) expect(t.getCenter(find.text(long)).dx, inInclusiveRange(0, 360));
        if (less) expect(stage.pieces, 0);
        await t.pump(const Duration(seconds: 8));
        await t.pump(const Duration(seconds: 1));
        await t.pumpAndSettle();
        expect(find.text(long), findsNothing);
      }
    });

    testWidgets('can be dismissed by a screen reader', (t) async {
      final handle = t.ensureSemantics();
      var closed = false;
      await t.pumpWidget(frame(MangaToast(NoteData('Saved', leaving: ValueNotifier(false), close: () => closed = true))));
      await rest(t);
      t.semantics.dismiss(find.semantics.byAction(SemanticsAction.dismiss));
      expect(closed, isTrue);
      handle.dispose();
    });
  });

  group('a dialog', () {
    const long = 'The copy in this app goes, with its highlights and bookmarks. Your original file stays where it was.';
    Future<List<bool?>> ask(WidgetTester t, {bool less = false, double text = 1, String body = long}) async {
      final got = <bool?>[];
      await t.pumpWidget(frame(Builder(builder: (context) => A4Button('Ask', () async => got.add(await confirm(context, title: 'Delete Frankenstein?', body: body, yes: 'Delete', danger: true)))), less: less, text: text));
      await t.tap(find.text('Ask'));
      await t.pump();
      return got;
    }

    testWidgets('has its words and hears its buttons while it still falls', (t) async {
      await words(t);
      phone(t);
      final got = await ask(t);
      expect(find.byType(MangaDialog), findsOneWidget);
      expect(find.text(long), findsOneWidget);
      // Where the button will be once it is down.
      final to = t.getRect(find.byType(MangaDialog)).center;
      await t.tapAt(to + Offset(180 - 24 - 40, t.getSize(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_Slab')).height / 2 - 34));
      await t.pump();
      expect(got, [true]);
      await t.pumpAndSettle();
      expect(find.text(long), findsNothing);
      await rest(t);
    });

    testWidgets('comes to rest, and nothing is thrown over its words', (t) async {
      await words(t);
      phone(t);
      final got = await ask(t);
      await rest(t);
      final card = t.getRect(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_Slab'));
      expect(card.left, greaterThanOrEqualTo(12));
      expect(card.right, lessThanOrEqualTo(348));
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(got, [false]);
      await rest(t);
    });

    testWidgets('stands at once with less motion', (t) async {
      final got = await ask(t, less: true);
      expect(stage.pieces, 0);
      expect(stage.running, isFalse);
      await t.tap(find.text('Cancel'));
      await t.pump();
      await t.pump();
      expect(got, [false]);
      expect(find.text(long), findsNothing);
    });

    testWidgets('with more than fits scrolls, down to its buttons', (t) async {
      phone(t);
      final got = await ask(t, text: 1.6, body: List.filled(6, long).join(' '));
      await t.pump(const Duration(milliseconds: 600));
      await t.pump(const Duration(milliseconds: 600));
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.text('Delete'));
      await t.pumpAndSettle();
      await t.tap(find.text('Delete'));
      await t.pumpAndSettle();
      expect(got, [true]);
    });
  });

  for (final (name, place) in [('a cut menu', Place.menu), ('a paper menu', Place.readerMenu)]) {
    group(name, () {
      late List<String> log;
      setUp(() {
        log = [];
        app.settings.set('motionPlaces', {'readerMenu': 'manga.popover'});
      });
      Widget button(int n, {Alignment where = Alignment.center, String more = ''}) => Align(
            alignment: where,
            child: Builder(builder: (context) => A4Button('Open', () => openMenu(context, [for (var i = 0; i < n; i++) MenuItem('Line $i$more', A4Icons.moon, () => log.add('$i'), danger: i == n - 1)], place: place))),
          );

      testWidgets('hears its lines from the first frame, also the last one', (t) async {
        await words(t);
        phone(t);
        await t.pumpWidget(frame(button(5, where: Alignment.topRight)));
        await t.tap(find.text('Open'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 1));
        final up = t.getRect(find.text('Open'));
        expect(find.byType(place == Place.menu ? MangaSelect : MangaPopover), findsOneWidget);
        final box = t.renderObject<RenderBox>(find.byType(MenuLine).last), over = t.renderObject<RenderBox>(find.byType(IntrinsicWidth)), y = over.localToGlobal(Offset.zero).dy;
        expect(y, greaterThan(up.bottom - 10));
        // The last line lies four and a half lines below the edge, wherever it is drawn just now.
        await t.tapAt(Offset(250, y / 1 + over.size.height - box.size.height / 2));
        await t.pump();
        expect(log, ['4']);
        await t.pumpAndSettle();
        expect(find.text('Line 0'), findsNothing);
        await rest(t);
      });

      testWidgets('stays on the screen at every corner, with many lines and large print', (t) async {
        phone(t);
        for (final where in [Alignment.topLeft, Alignment.topRight, Alignment.bottomLeft, Alignment.bottomRight, Alignment.center]) {
          for (final n in [3, 9]) {
            await t.pumpWidget(frame(button(n, where: where, more: ' with quite a lot to say'), text: 1.6));
            await t.tap(find.text('Open'));
            await t.pump();
            await t.pumpAndSettle();
            expect(t.takeException(), isNull);
            final all = t.getRect(find.ancestor(of: find.byType(IntrinsicWidth), matching: find.byType(ClipRRect)).first);
            expect(all.left >= 8 && all.right <= 352 && all.top >= 8 && all.bottom <= 632, isTrue, reason: '$where $n $all');
            await t.tapAt(all.center.dy > 320 ? const Offset(180, 2) : const Offset(180, 638));
            await t.pumpAndSettle();
            expect(find.byType(MenuLine), findsNothing);
          }
        }
        expect(log, isEmpty);
      });

      testWidgets('works from the keyboard', (t) async {
        await words(t);
        phone(t);
        await t.pumpWidget(frame(button(3)));
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        expect(find.byType(MenuLine), findsNWidgets(3));
        await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await t.pump();
        await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await t.pump();
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        expect(log, ['1']);
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        await t.sendKeyEvent(LogicalKeyboardKey.escape);
        await t.pumpAndSettle();
        expect(find.byType(MenuLine), findsNothing);
        await rest(t);
      });

      testWidgets('is whole at once with less motion, and says its lines', (t) async {
        final handle = t.ensureSemantics();
        await t.pumpWidget(frame(button(3), less: true));
        await t.tap(find.text('Open'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 2));
        expect(stage.pieces, 0);
        expect(stage.running, isFalse);
        expect(t.getSemantics(find.bySemanticsLabel('Line 1')), isSemantics(label: 'Line 1', isButton: true, hasTapAction: true));
        await t.tap(find.text('Line 1'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 2));
        await t.pump();
        expect(log, ['1']);
        expect(find.byType(MenuLine), findsNothing);
        handle.dispose();
      });
    });
  }

  testWidgets('paper can hold any card, like the meaning of a word', (t) async {
    phone(t);
    var heard = 0;
    await t.pumpWidget(frame(Align(
      alignment: Alignment.bottomCenter,
      child: Opener('whale', (context, from) => Navigator.of(context).push(SkinMenuRoute(context: context, skin: mangaPopover, from: from, role: FxRole.listen, child: Column(mainAxisSize: MainAxisSize.min, children: [Text('A very large animal that lives in the sea. ' * 6), A4Button('Hear it', () => heard++)])))),
    )));
    await t.tap(find.text('whale'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(t.getRect(find.text('Hear it')).bottom, lessThan(t.getRect(find.text('whale').first).top));
    await t.tap(find.text('Hear it'));
    expect(heard, 1);
    await t.pumpAndSettle();
    await rest(t);
  });

  group('a pile of notes', () {
    Widget pile(List<String> all, void Function(void Function()) set, {FxRole role = FxRole.read}) => SizedBox(
          width: 320,
          child: MangaNotifyStack(NotesData([
            for (final s in [...all]) NoteData(s, leaving: ValueNotifier(false), close: () => set(() => all.remove(s)), role: role),
          ], clear: 'Clear all', onClear: () => set(all.clear))),
        );

    testWidgets('takes notes away one by one and all at once, in the same frame', (t) async {
      await words(t);
      phone(t);
      final all = ['One', 'Two', 'Three', 'Four'];
      late StateSetter set;
      await t.pumpWidget(frame(StatefulBuilder(builder: (context, s) {
        set = s;
        return Align(alignment: Alignment.topCenter, child: pile(all, s));
      })));
      await t.pumpAndSettle();
      final second = t.getCenter(find.bySemanticsLabel('Close').at(1));
      await t.tapAt(second);
      expect(all, ['One', 'Three', 'Four']);
      await t.pump();
      expect(find.text('Two'), findsNothing);
      await t.pump(const Duration(milliseconds: 16));
      // The next one already lies in its new place and hears taps, though it is still drawn on its way there.
      await t.tapAt(second);
      expect(all, ['One', 'Four']);
      await t.pump(const Duration(milliseconds: 100));
      set(() => all.insert(0, 'New'));
      await t.pump();
      expect(find.text('New'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 60));
      await t.tap(find.text('Clear all'));
      expect(all, isEmpty);
      await t.pump();
      expect(find.text('One'), findsNothing);
      await rest(t);
    });

    testWidgets('keeps two that say the same apart', (t) async {
      await words(t);
      final all = ['Same', 'Same'];
      await t.pumpWidget(frame(StatefulBuilder(builder: (context, s) => pile(all, s))));
      await t.pumpAndSettle();
      expect(find.text('Same'), findsNWidgets(2));
      await t.tap(find.bySemanticsLabel('Close').first);
      await t.pump();
      expect(find.text('Same'), findsOneWidget);
      await rest(t);
    });

    testWidgets('stands still with less motion and holds long texts', (t) async {
      phone(t);
      final all = ['The Interesting Narrative of the Life of Olaudah Equiano was already in your library', 'Short'];
      await t.pumpWidget(frame(StatefulBuilder(builder: (context, s) => pile(all, s)), less: true, text: 1.6));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(stage.pieces, 0);
      expect(stage.running, isFalse);
      await t.tap(find.text('Clear all'));
      await t.pump();
      expect(find.text('Short'), findsNothing);
      expect(stage.pieces, 0);
    });
  });
}
