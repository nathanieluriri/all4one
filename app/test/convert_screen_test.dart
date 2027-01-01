import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:all4one/audio/conversions.dart';
import 'package:all4one/audio/tally.dart';
import 'package:all4one/audio/voices.dart';
import 'package:all4one/data/importer.dart';
import 'package:all4one/data/mates.dart';
import 'package:all4one/data/models.dart';
import 'package:all4one/motion/stage.dart';
import 'package:all4one/motion/style.dart';
import 'package:all4one/motion/words.dart';
import 'package:all4one/platform/work.dart';
import 'package:all4one/theme/tokens.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/convert_screen.dart';
import 'package:all4one/ui/item_screen.dart';
import 'package:all4one/ui/mates_screen.dart';
import 'package:all4one/ui/widgets.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// The pages about whole audiobooks and reading together, at the sizes of phones and with large text. With SHEETS=folder they are kept as pictures.
void main() {
  final sheets = Platform.environment['SHEETS'];
  late Directory dir;
  late Item book;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final f in jsonDecode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>) {
      final load = FontLoader(f['family'] as String);
      for (final a in f['fonts'] as List<dynamic>) {
        load.addFont(rootBundle.load(a['asset'] as String));
      }
      await load.load();
    }
  });

  Future<void> ready(WidgetTester t) => t.runAsync(() async {
        dir = Directory.systemTemp.createTempSync('a4cs');
        app = App.open(dir.path);
        await Words.use('en');
        final b = StringBuffer('<?xml version="1.0" encoding="utf-8"?><FictionBook xmlns="http://www.gribuser.ru/xml/fictionbook/2.0"><description><title-info><book-title>The long way home</book-title><lang>en</lang></title-info></description><body>');
        for (var c = 1; c <= 4; c++) {
          b.write('<section><title><p>Chapter $c</p></title>${[for (var i = 0; i < 20; i++) '<p>Sentence number $i of chapter $c goes on for a while here.</p>'].join()}</section>');
        }
        b.write('</body></FictionBook>');
        final f = File(p.join(dir.path, 'b.fb2'))..writeAsStringSync('$b');
        book = (await Importer(app.lib).add([f.path])).added.single;
        final lines = (await app.tally.lines(book, quickVoices.first, 'en'))!, to = Directory(p.join(dir.path, 'speech', book.id))..createSync(recursive: true);
        for (final Line(:name) in lines.all.take(30)) {
          File(p.join(to.path, '$name.flac')).writeAsStringSync('x' * 20000);
          File(p.join(to.path, '$name.flac.json')).writeAsStringSync('{"ms":4000}');
        }
        await app.tally.count(book);
        app.store
          ..putMate(Mate('ada', 'Ada’s phone', const [1], DateTime(2026), seenAt: DateTime.now()).toRow())
          ..setTheirs('ada', [
            {
              'mate': 'ada', 'book': 'x', 'hash': book.hash, 'title': '', 'name': book.title, 'author': '', 'progress': .62, 'unit': 2, 'units': 4, 'chapter': 'Chapter 3', 'status': 'reading', //
              'moved_at': DateTime.now().millisecondsSinceEpoch, 'marks': '[{"text":"words","note":"mine","at":0.2}]',
            },
          ]);
        app.conversions.list.add(Conversion(book, quickVoices.first, 'en', paused: true));
      });

  for (final (name, page) in <(String, Widget Function())>[('list', () => const ConvertScreen()), ('book', () => ItemScreen(id: book.id)), ('mates', () => const MatesScreen()), ('mate', () => const MateScreen('ada')), ('with', () => SingleChildScrollView(child: WithMates(book)))]) {
    testWidgets('$name fits every phone and says what it should', (t) async {
      await ready(t);
      for (final (w, h, text) in const [(390.0, 844.0, 1.0), (360.0, 640.0, 1.6), (1180.0, 780.0, 1.0)]) {
        t.view
          ..physicalSize = Size(w, h)
          ..devicePixelRatio = 1;
        final shot = GlobalKey();
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(RepaintBoundary(
          key: shot,
          child: A4Theme(
            colors: A4Colors.night,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: ThemeData(brightness: Brightness.dark, fontFamily: 'Reddit Sans', scaffoldBackgroundColor: A4Colors.night.canvas),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
                child: MotionScope(settings: app.settings, child: FxOverlay(child: NoteLayer(child: child!))),
              ),
              home: Material(color: A4Colors.night.canvas, child: page()),
            ),
          ),
        ));
        for (var i = 0; i < 10; i++) {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(t.takeException(), isNull, reason: '$name at $w x $h, text $text');
        for (var i = 0; i < 20 && name == 'book' && find.text('Go on').hitTestable().evaluate().isEmpty; i++) {
          await t.drag(find.byType(Scrollable).first, const Offset(0, -120));
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await t.pump(const Duration(milliseconds: 300));
        }
        if (name == 'list' || name == 'book') {
          expect(find.textContaining('30 of 84 sentences'), findsWidgets);
          expect(find.text('Go on'), findsOneWidget);
        } else {
          expect(find.textContaining('Ada’s phone'), findsWidgets);
        }
        if (name == 'with') expect(find.text('Ada’s phone is at Chapter 3, 62%'), findsOneWidget);
        if (sheets != null) {
          await t.runAsync(() async {
            final image = await (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
            File('$sheets/$name-${w.round()}.png').writeAsBytesSync((await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
          });
        }
      }
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 3));
      Work.reset();
    });
  }
}
