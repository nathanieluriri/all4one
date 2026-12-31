import 'dart:async';
import 'dart:typed_data';

import 'package:media_kit/media_kit.dart' as mk;

import 'flac.dart';

/// Plays one sound file after the other.
abstract class Deck {
  /// Milliseconds into the file, every now and then.
  Stream<int> get position;

  /// Tells when a file was heard to its end. The one that was put in the queue plays already.
  Stream<void> get done;
  bool get ended;

  /// Plays [path], or goes on with it when it came from the queue by itself.
  Future<void> open(String path, {required double speed, required bool play});

  /// The file that follows, after a [breath] and without any other gap, or null for silence.
  Future<void> queue(String? path, {Duration breath = Duration.zero});
  Future<void> play();
  Future<void> pause();
  Future<void> rate(double speed);
  Future<void> stop();
  Future<void> dispose();
}

/// A deck that can be made quieter.
abstract interface class Fades {
  /// From 0 to 1.
  void volume(double v);
}

class MpvDeck implements Deck, Fades {
  MpvDeck() {
    _it.stream.completed.where((v) => v).listen((_) async {
      final at = _at, wait = _next;
      // It may say so a moment before it goes on with the next file.
      if (wait != null) await Future<void>.delayed(const Duration(milliseconds: 400));
      if (at == _at && wait == _next && ended) _done.add(null);
    });
    _it.stream.playlist.listen((l) {
      if (_next == null || l.index != _to) return;
      _at = _to;
      _now = _next!;
      _next = null;
      _passed = true;
      _arrive();
    });
  }

  final _it = mk.Player(configuration: const mk.PlayerConfiguration(title: 'one4all'));
  late final _mpv = _it.platform! as mk.NativePlayer;
  final _done = StreamController<void>.broadcast();
  String _now = '';
  String? _next;
  Duration _breath = Duration.zero;

  /// Where the player's list is, and where [_next] is in it.
  int _at = 0, _to = 0;
  double _speed = 1;
  bool _passed = false;

  /// There while the end of the file before is still on its way to the ear.
  Object? _turn;

  void _set(String name, String value) => unawaited(_mpv.setProperty(name, value));

  late final _ready = () async {
    await _mpv.setProperty('audio-client-name', 'one4all');
    await _mpv.setProperty('audio-fallback-to-null', 'yes');
    // With a file in the queue the player goes on before the device has played the last of the one before. Without
    // one it has to wait for that, or the end of the sentence is lost.
    await _mpv.setProperty('gapless-audio', 'no');
    await _mpv.setProperty('prefetch-playlist', 'yes');
  }();

  /// The player is in the next file about a third of a second before it can be heard.
  Future<void> _arrive() async {
    final turn = _turn = Object(), late = Stopwatch()..start();
    while (_turn == turn) {
      final at = double.tryParse(await _mpv.getProperty('audio-pts'));
      if (at != null && at >= 0 || at == null && late.elapsed.inSeconds >= 2) break;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    if (_turn != turn) return;
    _turn = null;
    if (_next == null) _set('gapless-audio', 'no');
    _done.add(null);
  }

  @override
  Stream<int> get position => _it.stream.position.where((_) => _turn == null && _it.state.playlist.index == _at).map((d) => d.inMilliseconds);
  @override
  Stream<void> get done => _done.stream;
  @override
  bool get ended => _it.state.completed;

  @override
  Future<void> open(String path, {required double speed, required bool play}) async {
    await _ready;
    final here = _passed && _now == path && !ended;
    _passed = false;
    _turn = null;
    _round++;
    if (here) {
      if (speed != _speed) await rate(speed);
      return play ? _it.play() : _it.pause();
    }
    _next = null;
    _at = 0;
    _now = path;
    _speed = speed;
    _set('gapless-audio', 'no');
    await _it.open(mk.Media(Uri.file(path).toString()), play: play);
    await _it.setRate(speed);
  }

  /// One change of the queue after the other. [open] makes the older ones void.
  Future<void> _order = Future.value();
  int _round = 0;

  @override
  Future<void> queue(String? path, {Duration breath = Duration.zero}) {
    final round = _round;
    return _order = _order.then((_) => round == _round ? _put(path, breath, round) : null);
  }

  Future<void> _put(String? path, Duration breath, int round) async {
    if (path == _next && (path == null || breath == _breath)) return;
    // Too late, it has gone on already and tells so in a moment.
    if (_next != null && (int.tryParse(await _mpv.getProperty('playlist-pos')) ?? _at) > _at || round != _round) return;
    final last = _next == null ? _at : _to;
    _next = path;
    _breath = breath;
    _to = _at + (breath == Duration.zero ? 1 : 2);
    _set('gapless-audio', path == null ? 'no' : 'yes');
    for (var i = last; i > _at && round == _round; i--) {
      await _it.remove(i);
    }
    if (path == null) return;
    if (breath != Duration.zero && round == _round) await _it.add(mk.Media(_silence(breath)));
    if (round == _round) await _it.add(mk.Media(Uri.file(path).toString()));
  }

  static final _still = <Duration, String>{};
  static String _silence(Duration d) => _still[d] ??= 'hex://${[for (final b in flacOf(Int16List(d.inMilliseconds * 24), 24000)) b.toRadixString(16).padLeft(2, '0')].join()}';

  @override
  Future<void> play() => _it.play();
  @override
  Future<void> pause() => _it.pause();
  @override
  Future<void> rate(double speed) => _it.setRate(_speed = speed);
  @override
  void volume(double v) => _set('volume', (100 * v).toStringAsFixed(1));
  @override
  Future<void> stop() {
    _round++;
    _next = null;
    _passed = false;
    _turn = null;
    return _it.stop();
  }

  @override
  Future<void> dispose() {
    _turn = null;
    return _it.dispose();
  }
}
