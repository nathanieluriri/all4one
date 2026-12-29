import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:all4one/data/models.dart';
import 'package:all4one/demo/demo.dart';
import 'package:all4one/main.dart' as a4;
import 'package:all4one/ui/about_screen.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/book_stats_screen.dart';
import 'package:all4one/ui/library_screen.dart';
import 'package:all4one/ui/listening_settings.dart';
import 'package:all4one/ui/open.dart';
import 'package:all4one/ui/more_screen.dart';
import 'package:all4one/ui/shell.dart';
import 'package:all4one/ui/sync_screen.dart';
import 'package:all4one/ui/tabs_screen.dart';
import 'package:all4one/ui/widgets.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'fixtures.g.dart';

class _NoFiles extends FileSelectorPlatform {
  @override
  Future<List<XFile>> openFiles({List<XTypeGroup>? acceptedTypeGroups, String? initialDirectory, String? confirmButtonText}) async => [];
  @override
  Future<XFile?> openFile({List<XTypeGroup>? acceptedTypeGroups, String? initialDirectory, String? confirmButtonText}) async => null;
  @override
  Future<FileSaveLocation?> getSaveLocation({List<XTypeGroup>? acceptedTypeGroups, SaveDialogOptions options = const SaveDialogOptions()}) async => null;
  @override
  Future<String?> getDirectoryPathWithOptions(FileDialogOptions options) async => null;
  @override
  Future<String?> getDirectoryPath({String? initialDirectory, String? confirmButtonText}) async => null;
}

class _NoLinks extends UrlLauncherPlatform {
  @override
  Null get linkDelegate => null;
  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async => true;
}

class _Offline extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => throw const SocketException('offline');
}

final _only = Platform.environment['ONLY'] ?? '';

/// Presses everything on every screen, then a few things after it, and reports
/// whatever throws. Needs --dart-define=DEMO=true.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized()..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  binding.reportData = {};

  testWidgets('nothing throws', timeout: const Timeout(Duration(minutes: 60)), (t) async {
    if (!demo) return;
    FileSelectorPlatform.instance = _NoFiles();
    UrlLauncherPlatform.instance = _NoLinks();
    HttpOverrides.global = _Offline();
    final dir = Directory.systemTemp.createTempSync('a4crawl');
    await a4.main(['--data=${dir.path}', '--no-welcome']);

    Future<void> wait(int ms) async {
      for (var i = 0; i < ms ~/ 50; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    await wait(2000);
    final files = [
      for (final n in const ['tiny.epub', 'pages.pdf', 'tiny.cbz', 'tiny.m4b']) File('${dir.path}/$n')..writeAsBytesSync(base64Decode(fixtures[n]!)),
    ];
    Item? real(String fmt) => app.lib.everything.where((i) => i.fmt == fmt && i.id.length > 8).firstOrNull;
    final screens = <String, void Function()>{
      for (final (i, n) in const ['library', 'history', 'stats', 'more'].indexed) n: () => shellTab.value = i,
      for (final id in const ['moby', 'frank', 'pride', 'nemo', 'time']) 'item $id': () => goToItem(app.lib[id]!),
      'book stats': () => goTo(const BookStatsScreen(id: 'frank')),
      'settings': () => goTo(const SettingsScreen()),
      'listening': () => goTo(const ListeningSettings()),
      'sync': () => goTo(const SyncScreen()),
      'tabs': () => goTo(const TabsScreen()),
      'about': () => goTo(const AboutScreen()),
      'player': () {
        app.player
          ..item = app.lib['pride']
          ..chapters = app.lib.store.chapters('pride')
          ..playing = true;
        app.sound.value = app.player;
        openSound(app.rootContext, app.player);
      },
      for (final fmt in const ['epub', 'pdf', 'cbz', 'm4b']) 'open $fmt': () => openBook(app.rootContext, real(fmt)!),
      'read aloud': () => openBook(app.rootContext, real('epub')!, narrate: true),
    };
    final bad = <String>{};

    Future<void> home() async {
      Navigator.of(app.rootContext).popUntil((r) => r.isFirst);
      shellNav.currentState?.popUntil((r) => r.isFirst);
      librarySearch.value = false;
      shellTab.value = 0;
      if (app.lib.everything.length < 17) {
        await app.lib.remove([for (final i in app.lib.everything) i.id]);
        await seedDemo(app);
        await app.importer.add([for (final f in files) f.path]);
      }
      await wait(350);
    }

    List<Tap> open() => [
          for (final e in find.byType(Tap).evaluate())
            if ((ModalRoute.of(e)?.isCurrent ?? true) && (e.widget as Tap).onTap != null) e.widget as Tap,
        ];
    String name(Tap w) {
      if ((w.label ?? w.tip) case final n?) return n;
      final text = find.descendant(of: find.byWidget(w), matching: find.byType(Text)).evaluate().map((e) => (e.widget as Text).data ?? '').where((s) => s.isNotEmpty);
      return text.isEmpty ? '?' : text.first;
    }

    Object? thrown;
    void press(Tap w) {
      try {
        w.onTap!();
      } on Object catch (e, s) {
        thrown = e;
        debugPrint('$e\n${'$s'.split('\n').take(4).join('\n')}');
      }
    }

    void check(String path) {
      final e = t.takeException() ?? thrown;
      thrown = null;
      if (e != null && bad.add('$e'.split('\n').first)) debugPrint('BAD $path: ${'$e'.split('\n').take(3).join(' ')}');
    }

    final dice = Random(7);
    for (final MapEntry(key: screen, value: go) in screens.entries) {
      if (_only.isNotEmpty && !_only.split(',').contains(screen)) continue;
      await home();
      go();
      await wait(700);
      check(screen);
      final count = open().length;
      debugPrint('$screen: $count');
      for (var i = 0; i < count; i++) {
        await home();
        go();
        await wait(500);
        final all = open();
        if (i >= all.length) break;
        var path = '$screen > ${name(all[i])}';
        press(all[i]);
        await wait(500);
        check(path);
        for (var step = 0; step < 4; step++) {
          final next = open();
          if (next.isEmpty) break;
          final w = next[dice.nextInt(next.length)];
          path += ' > ${name(w)}';
          press(w);
          await wait(300);
          check(path);
        }
      }
    }
    expect(bad, isEmpty);
  });
}
