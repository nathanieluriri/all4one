import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/lang.dart';

/// One long job. It is called with how far it is, from 0 to 1, or null when that
/// can't be told.
class Progress {
  Progress._(this._label, this.about, this.again, this.pauses, this._onStop);

  /// A text, or what gives it in the language of the moment.
  final Object _label;
  String get label => switch (_label) { final String Function() of => of(), final said => '$said' };

  /// What it is for: a pack, a book, a voice. The app knows where that is shown.
  final Object? about;

  /// Whether it goes on by itself when the reader opens the app after Android stopped it.
  final bool again;

  /// Whether stopping only makes it rest, until the reader lets it go on.
  final bool pauses;
  final void Function(bool late)? _onStop;
  double? part;
  String text = '';
  bool stopped = false;

  void call(double? part, [String text = '']) {
    this.part = part;
    this.text = text;
    Work._changed();
  }

  /// [late] when Android ran out of patience, not the reader.
  void stop({bool late = false}) {
    if (stopped) return;
    stopped = true;
    _onStop?.call(late);
    Work._changed();
  }
}

/// Jobs that go on when the reader leaves the app. On Android they hold one
/// service with one notification; the desktops need nothing for that.
abstract final class Work {
  static const _channel = MethodChannel('all4one/work');
  static final jobs = <Progress>[];

  /// Goes up with every step of every job.
  static final steps = ValueNotifier(0);

  /// Says it inside the app when Android ended the work.
  static void Function(String text)? onTimeout;

  @visibleForTesting
  static bool? phone;
  static bool get _phone => phone ?? Platform.isAndroid;

  static bool _up = false, _more = false, _back = false;
  static Timer? _wait, _end, _beat;

  static Future<T> run<T>(Object label, Future<T> Function(Progress progress) job, {Object? about, bool again = false, bool pauses = false, void Function(bool late)? onStop}) async {
    final p = Progress._(label, about, again, pauses, onStop);
    jobs.add(p);
    _changed();
    try {
      return await job(p);
    } finally {
      jobs.remove(p);
      _changed();
    }
  }

  static void stopAll({bool late = false}) {
    for (final j in jobs.toList()) {
      j.stop(late: late);
    }
  }

  static Future<T?> _call<T>(String name, [Object? with$]) async {
    try {
      return await _channel.invokeMethod<T>(name, with$);
    } on PlatformException catch (e) {
      debugPrint('work: $e');
    } on MissingPluginException {
      return null;
    }
    return null;
  }

  static void listen() {
    if (!_phone) return;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'stop':
          _up = false;
          stopAll();
          // Android may take the app away after the answer, so each job writes down first that it was stopped.
          for (var i = 0; i < 30 && jobs.isNotEmpty; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
        case 'timeout':
          _up = false;
          final said = lateLine();
          stopAll(late: true);
          onTimeout?.call(said);
      }
    });
  }

  /// What Android's end means for the jobs of this moment.
  @visibleForTesting
  static String lateLine() {
    final on = jobs.where((j) => !j.stopped);
    return t(on.every((j) => j.again) ? 'library.work.late.all' : on.any((j) => j.again) ? 'library.work.late.some' : 'library.work.late.none');
  }

  /// Android only lets the service start while the app is in front, so a job that
  /// began in the background gets it as soon as the reader is back.
  static void resumed() {
    _back = true;
    _wait?.cancel();
    _wait = null;
    _changed();
  }

  static void _changed() {
    steps.value++;
    if (!_phone) return;
    if (jobs.every((j) => j.stopped)) {
      _wait?.cancel();
      _wait = null;
      _more = false;
      // The next chapter often follows at once, and may not start the service
      // again from the background.
      _end ??= Timer(const Duration(seconds: 3), _hide);
      return;
    }
    _end?.cancel();
    _end = null;
    // Android drops the updates of an app that sends too many.
    if (_wait != null) {
      _more = true;
      return;
    }
    _more = false;
    _wait = Timer(const Duration(seconds: 1), () {
      _wait = null;
      if (_more) _changed();
    });
    unawaited(_show());
  }

  static Future<void> _show() async {
    final on = jobs.where((j) => !j.stopped).toList();
    final j = on.last, more = on.length - 1, back = _back;
    _back = false;
    _up = await _call<bool>('show', {
          'title': j.label,
          'text': [if (j.text.isNotEmpty) j.text, if (more > 0) t('common.andMore', {'n': more})].join(' · '),
          'at': j.part == null ? -1 : (j.part!.clamp(0, 1) * 1000).round(),
          'stop': t(on.every((j) => j.pauses) ? 'common.pause' : 'common.stop'),
          'channel': t('library.work.channel'),
          'late': t('library.work.stopped'),
          'lateText': lateLine(),
          'back': back,
        }) ??
        false;
    // The service ends by itself when it hears nothing for a while.
    _beat ??= Timer.periodic(const Duration(seconds: 20), (_) => _changed());
  }

  /// What a notification says after the phone was restarted, while something waits to go on.
  static Future<void> later(({String title, String text})? what) async {
    if (_phone) await _call<void>('later', {'title': what?.title, 'text': what?.text, 'channel': t('library.work.channel')});
  }

  static Future<void> _hide() async {
    _end = null;
    _beat?.cancel();
    _beat = null;
    if (!_up) return;
    _up = false;
    await _call<void>('hide');
  }

  @visibleForTesting
  static void reset() {
    for (final t in [_wait, _end, _beat]) {
      t?.cancel();
    }
    _wait = _end = _beat = null;
    _up = _more = _back = false;
    jobs.clear();
  }
}
