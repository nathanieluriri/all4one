import 'dart:async';

import 'package:media_kit/media_kit.dart' as mk;

/// Plays one sound file after the other.
abstract class Deck {
  /// Milliseconds into the file, every now and then.
  Stream<int> get position;

  /// Tells when a file is over. The one that was put in the queue plays already.
  Stream<void> get done;
  bool get ended;

  /// Plays [path], or goes on with it when it came from the queue by itself.
  Future<void> open(String path, {required double speed, required bool play});

  /// The file that follows without any gap, or null for silence.
  Future<void> queue(String? path);
  Future<void> play();
  Future<void> pause();
  Future<void> rate(double speed);
  Future<void> stop();
  Future<void> dispose();
}

class MpvDeck implements Deck {
  MpvDeck() {
    _it.stream.completed.where((v) => v).listen((_) async {
      // It may say so a moment before it goes on with the next file.
      final wait = _next;
      if (wait != null) await Future<void>.delayed(const Duration(milliseconds: 400));
      if (wait == _next && ended) _done.add(null);
    });
    _it.stream.playlist.listen((l) {
      if (_next == null || l.index != _at + 1) return;
      _at++;
      _now = _next!;
      _next = null;
      _passed = true;
      _done.add(null);
    });
  }

  final _it = mk.Player(configuration: const mk.PlayerConfiguration(title: 'all4one'));
  final _done = StreamController<void>.broadcast();
  String _now = '';
  String? _next;
  int _at = 0;
  double _speed = 1;
  bool _passed = false;

  late final _set = () async {
    final n = _it.platform! as mk.NativePlayer;
    await n.setProperty('audio-client-name', 'all4one');
    await n.setProperty('audio-fallback-to-null', 'yes');
    // Keeps the device open between sentences.
    await n.setProperty('gapless-audio', 'yes');
    await n.setProperty('prefetch-playlist', 'yes');
    await n.setProperty('audio-stream-silence', 'yes');
  }();

  @override
  Stream<int> get position => _it.stream.position.map((d) => d.inMilliseconds);
  @override
  Stream<void> get done => _done.stream;
  @override
  bool get ended => _it.state.completed;

  @override
  Future<void> open(String path, {required double speed, required bool play}) async {
    await _set;
    final here = _passed && _now == path && !ended;
    _passed = false;
    if (here) {
      if (speed != _speed) await rate(speed);
      return play ? null : _it.pause();
    }
    _next = null;
    _at = 0;
    _now = path;
    _speed = speed;
    await _it.open(mk.Media(Uri.file(path).toString()), play: play);
    await _it.setRate(speed);
  }

  @override
  Future<void> queue(String? path) async {
    if (path == _next) return;
    final had = _next;
    _next = path;
    if (had != null && _it.state.playlist.medias.length > _at + 1) await _it.remove(_at + 1);
    if (path != null && _next == path) await _it.add(mk.Media(Uri.file(path).toString()));
  }

  @override
  Future<void> play() => _it.play();
  @override
  Future<void> pause() => _it.pause();
  @override
  Future<void> rate(double speed) => _it.setRate(_speed = speed);
  @override
  Future<void> stop() {
    _next = null;
    _passed = false;
    return _it.stop();
  }

  @override
  Future<void> dispose() => _it.dispose();
}
