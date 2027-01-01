import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:all4one/audio/deck.dart';
import 'package:all4one/audio/packs.dart';
import 'package:all4one/audio/voices.dart';
import 'package:all4one/data/models.dart';
import 'package:all4one/data/open_library.dart';
import 'package:all4one/main.dart' as a4;
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/ebook_reader.dart';
import 'package:all4one/ui/item_screen.dart';
import 'package:all4one/ui/open.dart';
import 'package:all4one/ui/shell.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;

import 'fixtures.g.dart';

const shots = String.fromEnvironment('SHOTS');
const voices = bool.fromEnvironment('VOICES');

/// Runs the whole app on a real system and opens a file of every kind.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized()..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('opens every kind of file and remembers the places', timeout: const Timeout(Duration(minutes: 25)), (t) async {
    final dir = Directory.systemTemp.createTempSync('a4it');
    final from = Directory(p.join(dir.path, 'files'))..createSync();
    for (final f in fixtures.entries) {
      if (f.key.startsWith('v') || f.key == 'page.txt') continue;
      File(p.join(from.path, f.key)).writeAsBytesSync(base64Decode(f.value));
    }

    Future<void> wait(int ms) async {
      for (var i = 0; i < ms ~/ 50; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> until(String what, FutureOr<bool> Function() done, {int seconds = 60}) async {
      final end = DateTime.now().add(Duration(seconds: seconds));
      while (!await done()) {
        if (DateTime.now().isAfter(end)) fail('Waited $seconds s for: $what');
        await wait(100);
      }
      debugPrint('ok: $what');
    }

    Future<void> shot(String name) async {
      await wait(1500);
      if (shots.isEmpty) return;
      final view = RendererBinding.instance.renderViews.first;
      final layer = view.debugLayer! as OffsetLayer;
      final image = await layer.toImage(Offset.zero & view.size * view.flutterView.devicePixelRatio);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File(p.join(shots, '$name.png'))
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    }

    Future<void> leave() async {
      Navigator.of(app.rootContext).popUntil((r) => r.isFirst);
      await wait(700);
    }

    await a4.main(['--data=${p.join(dir.path, 'data')}', '--no-welcome']);
    await wait(3500);
    await shot('01-empty');

    await importPaths([for (final f in from.listSync()) f.path]);
    expect(app.lib.everything, hasLength(from.listSync().length), reason: 'every file is in the library');
    await shot('02-library');

    for (final i in app.lib.everything.toList()..sort((a, b) => a.fmt.compareTo(b.fmt))) {
      if (i.isAudio) continue;
      final before = jsonEncode(i.place);
      openBook(app.rootContext, i).ignore();
      await wait(1500);
      if (i.kind == Kind.ebook) await until('${i.fmt} shows its first page', () => find.byType(EbookReader).evaluate().isNotEmpty);
      if (i.units > 1 || i.kind != Kind.ebook) {
        await until('${i.fmt} turns its page', () async {
          await t.sendKeyEvent(i.kind == Kind.pdf ? LogicalKeyboardKey.end : LogicalKeyboardKey.pageDown);
          await wait(400);
          return i.place != null && jsonEncode(i.place) != before;
        });
      }
      await shot('03-${i.kind.name}-${i.fmt}');
      await leave();
      debugPrint('${i.fmt}: ${jsonEncode(app.lib[i.id]!.place)} ${(i.progress * 100).round()}%');
    }

    for (final i in app.lib.everything.where((i) => i.isAudio).toList()) {
      openBook(app.rootContext, i).ignore();
      await until('${i.fmt} plays', () => app.player.item?.id == i.id && app.player.playing && app.player.ms > 300, seconds: 30);
      await shot('04-audio-${i.fmt}');
      await app.player.pause();
      await leave();
      debugPrint('${i.fmt}: ${jsonEncode(app.lib[i.id]!.place)}');
    }
    await app.player.close();

    // Made speech is FLAC, and older versions left WAVs behind.
    for (final kind in const ['flac', 'wav']) {
      final out = p.join(dir.path, 'tone.$kind'), deck = MpvDeck();
      keepClip(out, Float32List.fromList([for (var i = 0; i < 36000; i++) .2 * sin(i / 20)]), 24000);
      var over = 0, last = 0;
      deck
        ..done.listen((_) => over++)
        ..position.listen((ms) => last = max(last, ms));
      await deck.open(out, speed: 1, play: true);
      await deck.queue(out);
      // A slow machine may look only after the second one is over as well.
      await until('$kind plays, and goes on into the next file', () => over >= 1, seconds: 20);
      await deck.open(out, speed: 1, play: true);
      await until('$kind plays to its end', () => over >= 2, seconds: 20);
      debugPrint('$kind: ${File(out).lengthSync()} bytes, heard up to $last ms of ${(await readClip(out)).ms}');
      expect(last, greaterThan(900));
      await deck.dispose();
    }

    final system = await SystemVoices.all();
    debugPrint('system voices: ${system.length} ${system.take(3).map((v) => '${v.name} ${v.accent}').join(', ')}');
    if (system.isNotEmpty) {
      final out = p.join(dir.path, 'said.wav');
      await SystemVoices.make('The lamp was lit before the rain began.', system.first.id, out);
      final clip = await readClip(out);
      debugPrint('system voice said ${clip.ms} ms');
      expect(clip.ms, greaterThan(800));
    }

    if (voices) {
      final whale = Item(id: 'x', kind: Kind.ebook, fmt: 'epub', title: 'Moby-Dick; or, The Whale', author: 'Herman Melville', addedAt: DateTime(2026));
      final found = await lookUp(whale).then((f) => '${f?.title}, ${f?.author}, ${f?.year}', onError: (Object e) => '$e');
      debugPrint('Open Library says: $found');

      app.packs.download(Pack.quick).ignore();
      await until('the quick voices are downloaded', () => app.packs.ready(Pack.quick), seconds: 600);
      await until('the voice is fitted', () => app.settings.raw('voiceSpeed.kitten.threads') != null, seconds: 300);
      debugPrint('Quick makes ${app.settings.raw('voiceSpeed.kitten')} s of speech in a second, with ${app.settings.raw('voiceSpeed.kitten.threads')} threads');
      app.settings
        ..set('voice', 'q_tobi')
        ..set('speechAhead', '2');
      final book = app.lib.everything.firstWhere((i) => i.fmt == 'epub');
      final clock = Stopwatch()..start();
      openBook(app.rootContext, book, narrate: true).ignore();
      await until('the page is read aloud', () => app.narrator.playing && app.narrator.sentenceMs > 400, seconds: 300);
      debugPrint('first words after ${clock.elapsedMilliseconds} ms');
      expect(app.narrator.voice!.engine, Engine.quick);
      expect(Directory(p.join(app.dir, 'speech')).listSync(recursive: true).where((f) => f.path.endsWith('.flac')), isNotEmpty);
      await shot('05-narration');
      await app.narrator.close();
      await leave();
    }

    goToItem(app.lib.everything.firstWhere((i) => i.fmt == 'epub'));
    await wait(500);
    expect(find.byType(ItemScreen), findsOneWidget);
    await shot('06-details');
    shellNav.currentState!.popUntil((r) => r.isFirst);
    for (final (n, name) in const ['library', 'history', 'stats', 'more'].indexed) {
      shellTab.value = n;
      await shot('07-$name');
    }

    final places = {for (final i in app.lib.everything) i.id: jsonEncode(i.place)};
    expect(places.values.where((x) => x == 'null'), isEmpty, reason: 'every file has a place');
    app.store.close();
    app = App.open(p.join(dir.path, 'data'));
    for (final MapEntry(:key, :value) in places.entries) {
      expect(jsonEncode(app.lib[key]!.place), value, reason: 'the place in ${app.lib[key]!.fmt} is still there after a restart');
    }
    debugPrint('ok: ${places.length} places survived a restart');
  });
  binding.reportData = {};
}
