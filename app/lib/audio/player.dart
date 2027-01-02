import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:media_kit/media_kit.dart' as mk;

import '../data/fmt.dart' as fmt;
import '../data/lang.dart';
import '../data/library.dart';
import '../data/models.dart';
import '../data/pairing.dart';
import '../data/settings.dart';
import 'drowse.dart';
import 'sound.dart';

/// Minutes, or the end of the chapter.
class Sleep {
  const Sleep.minutes(this.minutes) : chapter = false;
  const Sleep.chapterEnd() : minutes = 0, chapter = true;
  final int minutes;
  final bool chapter;

  static Sleep? parse(String s) => switch (s) {
    'off' => null,
    'chapter' => const Sleep.chapterEnd(),
    _ => Sleep.minutes(int.parse(s)),
  };
}

class Player extends Sound {
  Player(this.lib, this.settings);
  final Library lib;
  final Settings settings;

  mk.Player? _mk;
  final _subs = <StreamSubscription<Object?>>[];
  @override
  Item? item;
  List<Chapter> chapters = const [];
  List<Track> _tracks = const [];
  int _track = 0;
  int ms = 0;
  @override
  bool playing = false;
  bool loading = false;
  String? _problem;

  /// What went wrong, for the reader.
  String? get problem => _problem == null ? null : t(_problem!);
  @override
  double speed = 1;
  double boost = 0;
  bool skipSilence = false;
  bool _silent = false;
  Pairing? pairing;

  Sleep? sleep;
  DateTime? _sleepAt;
  int? _sleepChapter;

  /// Where the voice began to fade. The next evening goes on from there.
  int? _dimmed;
  @override
  late final drowse = Drowse(
    () => !playing || sleep == null ? null : _sleepAt?.difference(DateTime.now()) ?? Duration(milliseconds: ((chapters[_sleepChapter ?? chapterIndex].b - ms) / speed).round()),
    (v) {
      _quiet = v;
      if (v < 1) _dimmed ??= ms;
      if (v == 1) _dimmed = null;
      unawaited(_applyBoost());
    },
  );
  double _quiet = 1;
  void _doze() => drowse.look(playing: playing, timed: sleep != null);

  /// The time is up.
  void _slept(int from) {
    setSleep(null);
    unawaited(pause().then((_) => seek(from)));
    drowse.sleep();
  }

  Sitting? _sitting;
  int _savedAt = 0;
  int? _pendingSeek;

  int get total => item?.durationMs ?? 0;
  int get chapterIndex {
    for (var i = chapters.length - 1; i >= 0; i--) {
      if (ms >= chapters[i].a) return i;
    }
    return 0;
  }

  Chapter get chapter => chapters.isEmpty ? Chapter(item?.title ?? '', 0, total) : chapters[chapterIndex];
  @override
  int get chapterMs => (ms - chapter.a).clamp(0, chapterLengthMs);
  @override
  int get chapterLengthMs => max(1, chapter.b - chapter.a);
  int get leftMs => max(0, total - ms);
  double get progress => total == 0 ? 0 : ms / total;
  Item? get text => lib[item?.pair];

  @override
  String get heading => (text ?? item)?.title ?? '';
  @override
  String get line => t('player.chapterLeft', {'n': chapterIndex + 1, 'time': fmt.timer(chapterLengthMs - chapterMs)});
  @override
  double get part => chapterMs / chapterLengthMs;

  /// Shown on the sleep button.
  String? get sleepLabel {
    if (sleep == null) return null;
    if (sleep!.chapter) return t('player.sleepChapterShort');
    final left = _sleepAt!.difference(DateTime.now());
    return left.inSeconds < 60 ? t('player.sleepSeconds', {'n': max(0, left.inSeconds)}) : t('player.sleepMinutes', {'n': (left.inSeconds / 60).ceil()});
  }

  Future<mk.Player> _engine() async {
    if (_mk case final p?) return p;
    final p = _mk = mk.Player(
      configuration: const mk.PlayerConfiguration(title: 'one4all', bufferSize: 8 << 20),
    );
    final native = p.platform! as mk.NativePlayer;
    await native.setProperty('volume-max', '200');
    await native.setProperty('audio-client-name', 'one4all');
    await native.setProperty('gapless-audio', 'weak');
    await native.setProperty('audio-fallback-to-null', 'yes');
    await native.observeProperty('af-metadata/hush', _hush);
    _subs.addAll([
      p.stream.playing.listen((v) {
        if (playing == v) return;
        playing = v;
        v ? _sitting?.go() : _sitting?.rest();
        _doze();
        if (!v) savePlace();
        notifyListeners();
      }),
      p.stream.position.listen(_moved),
      p.stream.completed.listen((v) {
        if (v) _ended();
      }),
      p.stream.error.listen((e) {
        debugPrint('player: $e');
        _problem = 'player.wontPlay';
        loading = false;
        notifyListeners();
      }),
    ]);
    return p;
  }

  /// Opens a book at its saved place, or at [at].
  Future<void> open(Item audio, {bool play = true, int? at}) async {
    if (!audio.isAudio) audio = lib.audioOf(audio)!;
    if (item?.id == audio.id && _mk != null) {
      if (at != null) await seek(at);
      if (play) await this.play();
      return;
    }
    await _finishSitting();
    item = audio;
    chapters = lib.store.chapters(audio.id);
    _tracks = lib.store.tracks(audio.id);
    final t = lib[audio.pair];
    pairing = t == null ? null : Pairing(lib, t, audio);
    ms = at ?? (audio.place?['ms'] as int?) ?? 0;
    if (ms >= audio.durationMs - 1000) ms = 0;
    speed = (audio.extra['speed'] as num?)?.toDouble() ?? settings.speed;
    boost = (audio.extra['boost'] as num?)?.toDouble() ?? settings.boost;
    skipSilence = settings.skipSilence;
    _problem = null;
    _sitting = Sitting(lib, audio, Act.listen, () => progress);
    setSleep(Sleep.parse(settings.sleep));
    notifyListeners();
    final p = await _engine();
    await _load(play: play);
    await p.setRate(speed);
    await _applyBoost();
    await _applySilence();
  }

  void reloadPairing() {
    final a = item, t = lib[a?.pair];
    pairing = a == null || t == null ? null : Pairing(lib, t, a);
    notifyListeners();
  }

  int _trackAt(int at) {
    for (var i = _tracks.length - 1; i >= 0; i--) {
      if (at >= _tracks[i].startMs) return i;
    }
    return 0;
  }

  Future<void> _load({required bool play}) async {
    if (_tracks.isEmpty) {
      _problem = 'player.missing';
      notifyListeners();
      return;
    }
    final p = await _engine();
    _track = _trackAt(ms);
    final t = _tracks[_track];
    final path = lib.path(item!, t.file), far = await source?.call(item!, t.file);
    if (far == null && !File(path).existsSync()) {
      _problem = 'player.missing';
      notifyListeners();
      return;
    }
    loading = true;
    _pendingSeek = ms;
    await p.open(
      mk.Media('${far ?? Uri.file(path)}', start: Duration(milliseconds: ms - t.startMs)),
      play: play,
    );
    loading = false;
    notifyListeners();
  }

  void _moved(Duration d) {
    final i = item;
    if (i == null || _tracks.isEmpty) return;
    final now = _tracks[_track].startMs + d.inMilliseconds;
    final wait = _pendingSeek;
    if (wait != null) {
      if ((now - wait).abs() > 1500) return;
      _pendingSeek = null;
    }
    final before = chapterIndex;
    ms = min(now, total);
    if (sleep != null && playing) {
      if (sleep!.chapter && chapterIndex != (_sleepChapter ?? before)) {
        return _slept(max(0, chapters[_sleepChapter ?? before].b - 50));
      }
      if (_sleepAt != null && !DateTime.now().isBefore(_sleepAt!)) {
        return _slept(_dimmed ?? ms);
      }
    }
    _sitting?.tick();
    if ((ms - _savedAt).abs() > 5000) savePlace(quiet: true);
    notifyListeners();
  }

  Future<void> _ended() async {
    if (_track + 1 < _tracks.length) {
      ms = _tracks[_track + 1].startMs;
      if (sleep?.chapter ?? false) {
        setSleep(null);
        await _load(play: false);
      } else {
        await _load(play: true);
      }
      return;
    }
    ms = total;
    _sitting?.rest();
    savePlace();
    notifyListeners();
  }

  void savePlace({bool quiet = false}) {
    final a = item;
    if (a == null) return;
    _savedAt = ms;
    lib.moveTo(a, place: {'ms': ms}, progress: progress, unit: chapterIndex, quiet: quiet);
    final p = pairing;
    if (p != null && p.total > 0) {
      final (s, o) = p.placeAt(ms);
      lib.moveTo(p.text, place: {'s': s, 'o': o}, progress: ms >= total ? 1 : p.progressOf(s, o), unit: p.textChapterAt(s, o), quiet: quiet);
    }
  }

  Future<void> _finishSitting() async {
    if (item == null) return;
    savePlace();
    _sitting?.rest();
    _sitting = null;
  }

  @override
  Future<void> play() async {
    if (item == null) return;
    if (ms >= total) {
      ms = 0;
      return _load(play: true);
    }
    await _mk?.play();
  }

  @override
  Future<void> pause() async => _mk?.pause();

  Future<void> seek(int to) async {
    if (item == null || _tracks.isEmpty) return;
    ms = to.clamp(0, max(0, total - 1));
    final t = _trackAt(ms);
    notifyListeners();
    if (t != _track || (_mk?.state.completed ?? false)) {
      await _load(play: playing);
    } else {
      _pendingSeek = ms;
      await _mk?.seek(Duration(milliseconds: ms - _tracks[t].startMs));
    }
    savePlace(quiet: playing);
  }

  @override
  Future<void> seekInChapter(int to) => seek(chapter.a + to.clamp(0, chapterLengthMs - 1));
  @override
  Future<void> back() => seek(ms - settings.skipBack * 1000);
  @override
  Future<void> forward() => seek(ms + settings.skipForward * 1000);
  @override
  Future<void> nextChapter() async {
    if (chapterIndex + 1 < chapters.length) await seek(chapters[chapterIndex + 1].a);
  }

  @override
  Future<void> previousChapter() async {
    final i = chapterIndex;
    await seek(chapterMs > 4000 || i == 0 ? chapter.a : chapters[i - 1].a);
  }

  Future<void> setSpeed(double v) async {
    speed = double.parse(v.clamp(.5, 3).toStringAsFixed(2));
    item?.extra['speed'] = speed;
    if (item != null) lib.store.putItem(item!);
    await _mk?.setRate(_silent ? speed * 3 : speed);
    notifyListeners();
  }

  Future<void> setBoost(double db) async {
    boost = db;
    item?.extra['boost'] = db;
    if (item != null) lib.store.putItem(item!);
    await _applyBoost();
    notifyListeners();
  }

  Future<void> _applyBoost() async => (_mk?.platform as mk.NativePlayer?)?.setProperty('volume', (100 * pow(10, boost / 60) * _quiet).toStringAsFixed(1));

  Future<void> setSkipSilence(bool on) async {
    skipSilence = on;
    settings.set('skipSilence', on);
    await _applySilence();
    notifyListeners();
  }

  /// Quiet gaps are played three times faster, so the place stays exact.
  Future<void> _applySilence() async {
    final n = _mk?.platform as mk.NativePlayer?;
    await n?.setProperty('af', skipSilence ? '@hush:lavfi=[silencedetect=n=-38dB:d=0.45]' : '');
    if (!skipSilence && _silent) {
      _silent = false;
      await _mk?.setRate(speed);
    }
  }

  Future<void> _hush(String meta) async {
    if (!skipSilence) return;
    double at(String k) => double.tryParse(RegExp('silence_$k"?[:=]"?([\\d.]+)').firstMatch(meta)?[1] ?? '') ?? -1;
    final quiet = at('start') > at('end') || (at('start') >= 0 && at('end') < 0);
    if (quiet == _silent) return;
    _silent = quiet;
    await _mk?.setRate(quiet ? speed * 3 : speed);
  }

  void setSleep(Sleep? s) {
    sleep = s;
    _sleepAt = s == null || s.chapter ? null : DateTime.now().add(Duration(minutes: s.minutes));
    _sleepChapter = s?.chapter ?? false ? chapterIndex : null;
    _doze();
    notifyListeners();
  }

  @override
  void addTime(int minutes) {
    if (_sleepAt == null) return setSleep(Sleep.minutes(minutes));
    _sleepAt = _sleepAt!.add(Duration(minutes: minutes));
    _doze();
    notifyListeners();
  }

  @override
  Future<void> close() async {
    await _mk?.stop();
    await _finishSitting();
    item = null;
    playing = false;
    notifyListeners();
  }

  /// Where a file is that hasn't all come over from another device yet.
  Future<Uri?> Function(Item item, String file)? source;

  /// Asks the engine for the length of a file whose header doesn't give it.
  static Future<int> measure(String path) async {
    final p = mk.Player();
    try {
      await p.open(mk.Media(Uri.file(path).toString()), play: false);
      final d = await p.stream.duration.firstWhere((d) => d > Duration.zero).timeout(const Duration(seconds: 6), onTimeout: () => Duration.zero);
      return d.inMilliseconds;
    } finally {
      await p.dispose();
    }
  }

  Future<void> shutDown() async {
    await _finishSitting();
    for (final s in _subs) {
      await s.cancel();
    }
    await _mk?.dispose();
    _mk = null;
  }
}
