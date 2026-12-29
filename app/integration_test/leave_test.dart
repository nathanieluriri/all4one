import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:all4one/audio/packs.dart';
import 'package:all4one/main.dart' as a4;
import 'package:all4one/platform/work.dart';
import 'package:all4one/ui/app.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;

/// With END the reader presses Stop after swiping the app away. Then nothing holds it any more, and the test ends with
/// the app, so somebody outside has to look at what is left.
const _end = bool.fromEnvironment('END');

/// Downloads something slowly while somebody outside leaves the app with Back, comes back, and swipes it away. Each line
/// that starts with LEAVE says what to do next.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized()..framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('goes on after Back and after a swipe', timeout: const Timeout(Duration(minutes: 15)), (t) async {
    final dir = Directory.systemTemp.createTempSync('a4leave');
    // No frames come while the app is gone.
    Future<void> until(String what, bool Function() done, {int seconds = 120}) async {
      final end = DateTime.now().add(Duration(seconds: seconds));
      while (!done()) {
        if (DateTime.now().isAfter(end)) fail('Waited $seconds s for: $what');
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      debugPrint('ok: $what');
    }

    AppLifecycleState? now() => WidgetsBinding.instance.lifecycleState;
    // A computer has nobody outside, so there the test plays that part.
    void play(List<AppLifecycleState> all) => Platform.isAndroid ? null : all.forEach(binding.handleAppLifecycleStateChanged);
    const out = [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused], back = [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed];

    final big = Uint8List(12 << 20), http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    http.listen((r) async {
      r.response
        ..contentLength = big.length
        ..bufferOutput = false;
      try {
        for (var i = 0; i < big.length; i += 16 << 10) {
          r.response.add(Uint8List.sublistView(big, i, i + (16 << 10)));
          await Future<void>.delayed(const Duration(milliseconds: 1000));
        }
        await r.response.close();
      } on Object {
        // Stop closes the connection.
      }
    });
    final slow = Pack('slow', 'Something slow', 'http://127.0.0.1:${http.port}/slow', big.length, '0' * 64, const ['words.txt']);

    await a4.main(['--data=${p.join(dir.path, 'data')}', '--no-welcome']);
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    double at() => app.packs.progress(slow)?.part ?? -1;
    final job = app.packs.download(slow);
    await until('the download runs', () => at() > 0);

    Future<void> goesOn(String when) async {
      final from = at();
      await Future<void>.delayed(const Duration(seconds: 25));
      debugPrint('$when it went from $from to ${at()}');
      expect(at() - from, greaterThan(15 * (16 << 10) / big.length), reason: 'it goes on $when');
    }

    if (!_end) {
      debugPrint('LEAVE BACK');
      play(out);
      await until('the app was left', () => now() == AppLifecycleState.paused || now() == AppLifecycleState.detached);
      await goesOn('after Back');
      debugPrint('LEAVE OPEN 1');
      play(back);
      await until('the app is back', () => now() == AppLifecycleState.resumed);
    }

    debugPrint('LEAVE SWIPE');
    play([...out, AppLifecycleState.detached]);
    await until('the task is gone', () => now() == AppLifecycleState.detached);
    await goesOn('after the swipe');
    if (_end) {
      debugPrint('LEAVE STOP ${p.join(dir.path, 'data', 'models', 'slow.want')}');
      if (!Platform.isAndroid) Work.stopAll();
      await until('Stop reached it', () => at() < 0, seconds: 400);
    } else {
      debugPrint('LEAVE OPEN 2');
      play([AppLifecycleState.resumed]);
      await until('the app is open again', () => now() == AppLifecycleState.resumed);
      expect(at(), greaterThan(0), reason: 'it still knows the download');
      // Somebody outside takes a picture of it.
      for (var i = 0; Platform.isAndroid && i < 200; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      Work.stopAll();
    }
    expect(await job, isFalse);
    expect(app.packs.kept(slow), greaterThan(0));
    await http.close(force: true);
    debugPrint('LEAVE DONE');
  });
}
