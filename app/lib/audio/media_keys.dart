import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/lang.dart';
import '../data/library.dart';
import '../data/models.dart';
import 'live.dart';
import 'narrator.dart';
import 'player.dart';
import 'sound.dart';

/// Shows what is playing on the lock screen and in the system's own controls,
/// and listens to headphone buttons and media keys.
class MediaKeys {
  MediaKeys(this.lib, this.sound, this.live);
  final Library lib;
  final Live live;
  final ValueListenable<Sound?> sound;
  _Handler? _handler;
  static const _windows = MethodChannel('all4one/media');
  Sound? _now;
  String _shown = '';
  int _at = 0;
  final _clock = Stopwatch()..start();
  bool _stopped = false, _ducked = false;

  Future<void> start() async {
    try {
      if (Platform.isWindows) {
        _windows.setMethodCallHandler(_key);
      } else if (Platform.isAndroid || _hasBus) {
        _handler = await AudioService.init(
          builder: () => _Handler(this),
          config: AudioServiceConfig(
            androidNotificationChannelId: 'com.nathanieluriri.all4one.listening',
            // Linux shows this as the name of the app.
            androidNotificationChannelName: Platform.isLinux ? 'all4one' : t('player.channel'),
            androidNotificationIcon: 'drawable/ic_logo',
            androidStopForegroundOnPause: true,
            notificationColor: const Color(0xFFF5A524),
          ),
        );
      }
      if (Platform.isAndroid) await _focus();
    } on Object catch (e) {
      debugPrint('media keys: $e');
    }
    sound.addListener(_swap);
    live.settings.addListener(_changed);
    _swap();
  }

  static bool get _hasBus {
    final set = Platform.environment['DBUS_SESSION_BUS_ADDRESS'] ?? '';
    if (set.isEmpty) return false;
    final path = RegExp('unix:path=([^,;]+)').firstMatch(set)?[1];
    return path == null || FileSystemEntity.typeSync(path) != FileSystemEntityType.notFound;
  }

  /// Pauses for calls and other apps, and when headphones come out.
  Future<void> _focus() async {
    final s = await AudioSession.instance;
    await s.configure(const AudioSessionConfiguration.speech());
    s.becomingNoisyEventStream.listen((_) => _now?.pause());
    s.interruptionEventStream.listen((e) {
      if (e.begin) {
        _ducked = _now?.playing ?? false;
        if (_ducked) _now?.pause();
      } else if (_ducked && e.type != AudioInterruptionType.unknown) {
        _ducked = false;
        _now?.play();
      }
    });
  }

  void _swap() {
    _now?.removeListener(_changed);
    _now = sound.value?..addListener(_changed);
    _shown = '';
    _changed();
  }

  bool _was = false;

  String? _art, _artOf, _artBook;

  /// Draws the artwork once for each book, then shows it.
  Future<void> _paint(Item book) async {
    final of = '${book.id}|${book.cover}|${book.title}|${live.settings.buddyOn ? live.settings.buddy : ''}';
    if (_artOf == of) return;
    if (_artBook != book.id) _art = null;
    _artBook = book.id;
    _artOf = of;
    String? art;
    try {
      art = await live.artwork(book);
    } on Object catch (e) {
      debugPrint('artwork: $e');
      art = lib.coverPath(book);
    }
    if (_artOf != of) return;
    _art = art;
    _shown = '';
    _changed();
  }

  void _changed() {
    final s = _now, i = s?.item;
    if (s == null || i == null) {
      if (_stopped) return;
      _stopped = true;
      _handler?.none();
      _art = _artOf = null;
      unawaited(live.hide());
      if (Platform.isWindows) unawaited(_windows.invokeMethod<void>('clear').catchError((_) {}));
      return;
    }
    _stopped = false;
    if (Platform.isAndroid && s.playing != _was) {
      _was = s.playing;
      if (_was) {
        unawaited(AudioSession.instance.then((x) => x.setActive(true)));
        unawaited(live.ask());
      }
    }
    unawaited(live.follow(s));
    final title = s.heading, chapter = s is Player ? t('player.chapter', {'n': s.chapterIndex + 1}) : (s as Narrator).chapterTitle;
    final look = live.settings.buddyOn ? live.settings.buddy : '';
    final wait = s is Narrator && s.waiting;
    final key = '${Lang.code}|${i.id}|$look|$chapter|${s.playing}|$wait|${s.speed}|${s.chapterLengthMs}';
    // Android and Windows count on by themselves, so they only hear about jumps.
    final passed = s.playing && !wait && !Platform.isLinux ? (_clock.elapsedMilliseconds * s.speed).round() : 0;
    if (key == _shown && (s.chapterMs - _at - passed).abs() < 1500) return;
    _shown = key;
    _at = s.chapterMs;
    _clock.reset();
    if (_artBook != lib.titleOf(i).id) _art = null;
    unawaited(_paint(lib.titleOf(i)));
    _handler?.show(s, title: title, author: i.author, chapter: chapter, cover: _art);
    if (Platform.isWindows) {
      unawaited(_windows.invokeMethod<void>('update', {
        'playing': s.playing, 'title': title, 'artist': i.author, 'album': chapter, 'position': s.chapterMs, 'length': s.chapterLengthMs, 'art': _art ?? '', //
      }).catchError((_) {}));
    }
  }

  Future<void> _key(MethodCall call) async {
    final s = _now;
    if (s == null) return;
    switch (call.method) {
      case 'play':
        await s.play();
      case 'pause' || 'stop':
        await s.pause();
      case 'next':
        await s.nextChapter();
      case 'previous':
        await s.previousChapter();
      case 'forward':
        await s.forward();
      case 'back':
        await s.back();
      case 'seek':
        await s.seekInChapter(call.arguments as int);
    }
  }
}

class _Handler extends BaseAudioHandler {
  _Handler(this.keys);
  final MediaKeys keys;
  Sound? get _s => keys._now;

  void show(Sound s, {required String title, required String author, required String chapter, String? cover}) {
    mediaItem.add(MediaItem(
      id: s.item!.id,
      title: chapter.isEmpty ? title : chapter,
      album: title,
      artist: chapter.isEmpty ? author : title,
      duration: Duration(milliseconds: s.chapterLengthMs),
      artUri: cover == null ? null : Uri.file(cover),
    ));
    playbackState.add(PlaybackState(
      // Newer Android versions place the two chapter buttons themselves and add
      // the other two beside them.
      controls: [
        _button(Platform.isAndroid ? 'drawable/ic_back' : MediaControl.rewind.androidIcon, 'player.back', MediaAction.rewind),
        _button(MediaControl.skipToPrevious.androidIcon, 'player.previous', MediaAction.skipToPrevious),
        s.playing ? _button(MediaControl.pause.androidIcon, 'common.pause', MediaAction.pause) : _button(MediaControl.play.androidIcon, 'common.play', MediaAction.play),
        _button(MediaControl.skipToNext.androidIcon, 'player.next', MediaAction.skipToNext),
        _button(Platform.isAndroid ? 'drawable/ic_forward' : MediaControl.fastForward.androidIcon, 'player.forward', MediaAction.fastForward),
      ],
      androidCompactActionIndices: const [0, 2, 4],
      systemActions: const {MediaAction.seek, MediaAction.skipToNext, MediaAction.skipToPrevious},
      // The place stands still while speech gets ready.
      processingState: s is Narrator && s.waiting ? AudioProcessingState.buffering : AudioProcessingState.ready,
      playing: s.playing,
      updatePosition: Duration(milliseconds: s.chapterMs),
      speed: s.speed,
    ));
  }

  static MediaControl _button(String icon, String say, MediaAction action) => MediaControl(androidIcon: icon, label: t(say), action: action);

  void none() {
    playbackState.add(PlaybackState());
    mediaItem.add(null);
  }

  @override
  Future<void> play() async => _s?.play();
  @override
  Future<void> pause() async => _s?.pause();
  @override
  Future<void> stop() async {
    await _s?.pause();
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) async => _s?.seekInChapter(position.inMilliseconds);
  @override
  Future<void> rewind() async => _s?.back();
  @override
  Future<void> fastForward() async => _s?.forward();
  @override
  Future<void> skipToNext() async => _s?.nextChapter();
  @override
  Future<void> skipToPrevious() async => _s?.previousChapter();

  @override
  Future<void> onTaskRemoved() async {
    if (!(_s?.playing ?? false)) await stop();
  }
}
