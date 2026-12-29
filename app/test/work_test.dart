import 'dart:async';
import 'dart:io';

import 'package:all4one/data/db.dart';
import 'package:all4one/data/importer.dart';
import 'package:all4one/data/library.dart';
import 'package:all4one/data/settings.dart';
import 'package:all4one/platform/battery.dart';
import 'package:all4one/platform/work.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

const _channel = MethodChannel('all4one/work');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  var allowed = true;
  setUp(() {
    calls.clear();
    allowed = true;
    Work.phone = true;
    Work.listen();
    messenger.setMockMethodCallHandler(_channel, (c) async {
      calls.add(c);
      return c.method == 'show' ? allowed : null;
    });
  });
  tearDown(() {
    Work.reset();
    Work.phone = null;
    Work.onTimeout = null;
  });

  Future<void> fromPhone(String name) => messenger.handlePlatformMessage('all4one/work', _channel.codec.encodeMethodCall(MethodCall(name)), (_) {});
  Iterable<Map<Object?, Object?>> shown() => calls.where((c) => c.method == 'show').map((c) => c.arguments as Map<Object?, Object?>);

  testWidgets('holds the service while a job runs, and lets go a moment later', (t) async {
    final end = Completer<int>();
    late Progress step;
    final job = Work.run('Getting punctuation', (p) {
      step = p;
      return end.future;
    });
    await t.pump(Duration.zero);
    expect(shown().single, containsPair('title', 'Getting punctuation'));
    expect(shown().single, containsPair('at', -1));
    expect(shown().single.values, everyElement(isNotNull));
    step(.42, '12 MB of 29 MB');
    await t.pump(const Duration(seconds: 1));
    expect(shown().last, containsPair('at', 420));
    expect(shown().last, containsPair('text', '12 MB of 29 MB'));
    end.complete(5);
    expect(await job, 5);
    await t.pump(const Duration(seconds: 2));
    expect(calls.where((c) => c.method == 'hide'), isEmpty, reason: 'the next chapter may follow');
    await t.pump(const Duration(seconds: 2));
    expect(calls.last.method, 'hide');
    expect(Work.jobs, isEmpty);
  });

  testWidgets('does not flood Android with steps', (t) async {
    final end = Completer<void>();
    late Progress step;
    final job = Work.run('x', (p) {
      step = p;
      return end.future;
    });
    for (var i = 0; i < 100; i++) {
      step(i / 100);
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(shown().length, lessThan(6));
    end.complete();
    await job;
    await t.pump(const Duration(seconds: 4));
  });

  testWidgets('one job after another keeps the same service', (t) async {
    await Work.run('one', (_) async {});
    await t.pump(const Duration(milliseconds: 1500));
    final end = Completer<void>(), job = Work.run('two', (_) => end.future);
    await t.pump(const Duration(seconds: 5));
    expect(calls.where((c) => c.method == 'hide'), isEmpty);
    end.complete();
    await job;
    await t.pump(const Duration(seconds: 4));
    expect(calls.where((c) => c.method == 'hide'), hasLength(1));
  });

  testWidgets('Stop reaches every job', (t) async {
    final a = Completer<void>(), b = Completer<void>();
    var late = true;
    final jobs = [
      Work.run('a', (_) => a.future, onStop: (l) {
        late = l;
        a.complete();
      }),
      Work.run('b', (p) async {
        while (!p.stopped) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        b.complete();
      }),
    ];
    await t.pump(const Duration(seconds: 1));
    expect(shown().last, containsPair('text', 'and 1 more'));
    unawaited(fromPhone('stop'));
    await t.pump(const Duration(milliseconds: 200));
    await Future.wait(jobs);
    expect(late, isFalse);
    final before = calls.length;
    await t.pump(const Duration(minutes: 1));
    expect(calls.length, before, reason: 'nothing brings the notification back');
  });

  testWidgets('the phone is only answered once the stopped jobs are over', (t) async {
    final job = Work.run('a', (p) async {
      while (!p.stopped) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      await Future<void>.delayed(const Duration(milliseconds: 700));
    });
    await t.pump(Duration.zero);
    var told = false;
    unawaited(messenger.handlePlatformMessage('all4one/work', _channel.codec.encodeMethodCall(const MethodCall('stop')), (_) => told = true));
    await t.pump(const Duration(milliseconds: 500));
    expect(told, isFalse, reason: 'the app may end right after the answer');
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 100));
    await job;
    expect(told, isTrue);
    await t.pump(const Duration(seconds: 4));
  });

  testWidgets('says so when Android runs out of patience', (t) async {
    String? said;
    bool? late;
    final end = Completer<void>();
    Work.onTimeout = (s) => said = s;
    final job = Work.run('a', (_) => end.future, onStop: (l) {
      late = l;
      end.complete();
    });
    await t.pump(Duration.zero);
    unawaited(fromPhone('timeout'));
    await t.pump(Duration.zero);
    await job;
    expect(late, isTrue);
    expect(said, startsWith('Android stopped the work'));
    expect(shown().first['lateText'], said);
    await t.pump(const Duration(seconds: 4));
  });

  testWidgets('promises to go on by itself only for what does', (t) async {
    final end = Completer<void>(), jobs = <Future<void>>[];
    jobs.add(Work.run('a', (_) => end.future, again: true));
    expect(Work.lateLine(), endsWith('It goes on when you open the app.'));
    jobs.add(Work.run('b', (_) => end.future));
    expect(Work.lateLine(), endsWith('What doesn\'t go on by itself has to be started again.'));
    end.complete();
    await Future.wait(jobs);
    final later = Completer<void>(), job = Work.run('b', (_) => later.future);
    expect(Work.lateLine(), endsWith('Open the app and start it again to go on.'));
    later.complete();
    await job;
    await t.pump(const Duration(seconds: 4));
  });

  testWidgets('a job that began in the background gets its service when the reader is back', (t) async {
    allowed = false;
    final end = Completer<void>(), job = Work.run('a', (_) => end.future);
    await t.pump(Duration.zero);
    expect(shown(), hasLength(1));
    allowed = true;
    Work.resumed();
    await t.pump(Duration.zero);
    expect(shown(), hasLength(2));
    end.complete();
    await job;
    await t.pump(const Duration(seconds: 4));
    expect(calls.last.method, 'hide');
  });

  testWidgets('a job that fails lets go too', (t) async {
    await expectLater(Work.run('a', (_) async => throw StateError('x')), throwsStateError);
    expect(Work.jobs, isEmpty);
    await t.pump(const Duration(seconds: 4));
  });

  test('a computer needs no service', () async {
    Work.phone = false;
    expect(await Work.run('a', (_) async => 3), 3);
    expect(calls, isEmpty);
  });

  test('only big imports become a job', () async {
    Work.phone = false;
    final dir = Directory.systemTemp.createTempSync('a4work'), store = Store(p.join(dir.path, 'a.db'));
    addTearDown(() {
      store.close();
      dir.deleteSync(recursive: true);
    });
    final names = <String>{};
    void look() => names.addAll(Work.jobs.map((j) => j.label));
    Work.steps.addListener(look);
    addTearDown(() => Work.steps.removeListener(look));
    final into = Importer(Library(store, p.join(dir.path, 'books'), Settings(store)));
    await into.add([p.absolute('test/fixtures/tiny.fb2')]);
    expect(names, isEmpty);
    final many = [
      for (var i = 0; i < 12; i++) (File(p.join(dir.path, '$i.txt'))..writeAsStringSync('Chapter $i\n\n${'Some words. ' * 40}')).path,
    ];
    final r = await into.add(many);
    expect(r.added, hasLength(12));
    expect(names, {'Adding books'});
  });

  test('a low battery only counts without a charger', () {
    expect(Battery.low((percent: 14, charging: false)), isTrue);
    expect(Battery.low((percent: 14, charging: true)), isFalse);
    expect(Battery.low((percent: 15, charging: false)), isFalse);
    expect(Battery.low(null), isFalse);
  });
}
