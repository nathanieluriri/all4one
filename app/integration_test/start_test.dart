import 'dart:io';
import 'dart:ui' as ui;

import 'package:all4one/data/lang.dart';
import 'package:all4one/main.dart' as a4;
import 'package:all4one/platform/files.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/ebook_reader.dart';
import 'package:all4one/ui/news_card.dart';
import 'package:all4one/ui/splash.dart';
import 'package:all4one/ui/welcome.dart';
import 'package:all4one/ui/welcome_pages.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;

const shots = String.fromEnvironment('SHOTS');

/// The first start on a real system: the opening, the four pages, turned and killed on the way, and into Alice.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('from the first tap to the first page', timeout: const Timeout(Duration(minutes: 10)), (t) async {
    final dir = Directory.systemTemp.createTempSync('a4start');

    Future<void> wait(int ms) async {
      for (var i = 0; i < ms ~/ 50; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> until(String what, bool Function() done, {int seconds = 60}) async {
      final end = DateTime.now().add(Duration(seconds: seconds));
      while (!done()) {
        if (DateTime.now().isAfter(end)) fail('Waited $seconds s for: $what');
        await wait(100);
      }
      debugPrint('ok: $what');
    }

    Future<void> shot(String name) async {
      await wait(1200);
      if (shots.isEmpty) return;
      final view = RendererBinding.instance.renderViews.first;
      final image = await (view.debugLayer! as OffsetLayer).toImage(Offset.zero & view.size * view.flutterView.devicePixelRatio);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File(p.join(shots, 'start-$name.png'))
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    }

    bool sees(Type type) => find.byType(type).evaluate().isNotEmpty;
    Future<void> press(Finder what) async {
      await t.ensureVisible(what.last);
      await wait(300);
      await t.tap(what.last);
      await wait(700);
    }

    final clock = Stopwatch()..start();
    await a4.main(['--data=${p.join(dir.path, 'data')}']);
    await until('the opening is over', () => !sees(Splash) && sees(LanguageStep), seconds: 30);
    debugPrint('the first page was there after ${clock.elapsedMilliseconds} ms');
    expect(app.settings.lang, Lang.device);
    expect(sees(NewsCard), isFalse, reason: 'the library is not to be seen yet');
    await shot('1-language');

    await press(find.text('Yorùbá'));
    await until('it speaks Yorùbá', () => Lang.code == 'yo');
    await shot('1-yoruba');
    await press(find.text('English'));
    await until('it speaks English', () => Lang.code == 'en');
    await press(find.text('Continue'));
    await until('the buddies', () => sees(BuddyStep));
    await wait(4000);
    await press(find.text('Lumen'));
    expect(app.settings.buddy, 'lumen');
    await shot('2-buddy');
    await press(find.text('Continue'));
    await until('how lively', () => sees(LivelyStep));
    await shot('3-lively');

    if (Platform.isAndroid) {
      await SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft]);
      await until('the phone is turned', () => MediaQuery.sizeOf(app.rootContext).aspectRatio > 1);
      await shot('3-turned');
      expect(sees(LivelyStep), isTrue);
      await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      await until('and back', () => MediaQuery.sizeOf(app.rootContext).aspectRatio < 1);
      await SystemChrome.setPreferredOrientations(const []);
    }

    // The app is killed here, and started again on the same data.
    await t.pumpWidget(const SizedBox());
    await wait(300);
    app.store.close();
    app = App.open(p.join(dir.path, 'data'));
    expect(welcomeDue(app.settings, books: app.lib.everything.isNotEmpty), isTrue);
    await t.pumpWidget(const a4.All4one(welcome: true));
    await wait(1000);
    expect(sees(LivelyStep), isTrue, reason: 'it goes on where it was');
    expect(app.settings.buddy, 'lumen');

    await t.binding.handlePopRoute();
    await until('back leads to the buddies', () => sees(BuddyStep) && !sees(LivelyStep));
    await press(find.text('Continue'));
    await until('how lively again', () => sees(LivelyStep) && !sees(BuddyStep));
    await press(find.text('Continue'));
    await until('the books', () => sees(BooksStep) && !sees(LivelyStep));
    await shot('4-books');
    clock.reset();
    await press(find.text('Try it with Alice'));
    await until('Alice is open', () => sees(EbookReader));
    debugPrint('Alice took ${clock.elapsedMilliseconds} ms');
    await until('the welcome is gone', () => !sees(Welcome));
    await shot('5-alice');
    expect(app.lib.everything, hasLength(1));
    expect(welcomeDue(app.settings, books: true), isFalse);

    await t.binding.handlePopRoute();
    await until('the book is closed', () => !sees(EbookReader));
    expect(find.text('What\'s new'), findsNothing, reason: 'nothing is news to a new reader');
    await shot('6-library');

    for (final audio in [true, false]) {
      final from = File(p.join(dir.path, audio ? 'x.flac' : 'x.epub'))..writeAsBytesSync(List.filled(300000, 7)), name = 'one4all test ${dir.path.hashCode}${p.extension(from.path)}';
      final folder = await Files.keep(from.path, name, audio: audio);
      debugPrint('ok: saved in $folder');
      if (Platform.isAndroid) {
        expect(folder, audio ? 'Audiobooks/one4all' : 'Documents/one4all');
        expect(File('/sdcard/$folder/$name').lengthSync(), 300000);
      } else {
        File(p.join(folder!, name)).deleteSync();
      }
    }
  });
}
