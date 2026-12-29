import 'dart:async';

import 'package:media_kit/media_kit.dart' as mk;

/// Plays one sound file after the other.
abstract class Deck {
  /// Milliseconds into the file, every now and then.
  Stream<int> get position;

  /// Tells when a file is over.
  Stream<void> get done;
  bool get ended;
  Future<void> open(String path, {required double speed, required bool play});
  Future<void> play();
  Future<void> pause();
  Future<void> rate(double speed);
  Future<void> stop();
  Future<void> dispose();
}

class MpvDeck implements Deck {
  final _it = mk.Player(configuration: const mk.PlayerConfiguration(title: 'all4one'));
  late final _set = () async {
    final n = _it.platform! as mk.NativePlayer;
    await n.setProperty('audio-client-name', 'all4one');
    await n.setProperty('audio-fallback-to-null', 'yes');
    // Keeps the device open between sentences.
    await n.setProperty('gapless-audio', 'yes');
    await n.setProperty('audio-stream-silence', 'yes');
  }();

  @override
  Stream<int> get position => _it.stream.position.map((d) => d.inMilliseconds);
  @override
  Stream<void> get done => _it.stream.completed.where((v) => v);
  @override
  bool get ended => _it.state.completed;

  @override
  Future<void> open(String path, {required double speed, required bool play}) async {
    await _set;
    await _it.open(mk.Media(Uri.file(path).toString()), play: play);
    await _it.setRate(speed);
  }

  @override
  Future<void> play() => _it.play();
  @override
  Future<void> pause() => _it.pause();
  @override
  Future<void> rate(double speed) => _it.setRate(speed);
  @override
  Future<void> stop() => _it.stop();
  @override
  Future<void> dispose() => _it.dispose();
}
