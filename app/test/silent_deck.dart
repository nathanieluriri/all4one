import 'dart:async';
import 'dart:math';

import 'package:all4one/audio/deck.dart';
import 'package:all4one/audio/voices.dart';

/// Plays without a sound, and writes down when.
class SilentDeck implements Deck {
  SilentDeck(this.now, this.scale);

  /// The clock of the book, and how many times faster than ours it goes.
  final int Function() now;
  final int scale;
  final log = <(int from, int to, String path)>[];
  final _done = StreamController<void>.broadcast(), _at = StreamController<int>.broadcast();
  Timer? _timer;
  int _left = 0, _from = 0;
  double _speed = 1;
  String _path = '';
  bool over = false;

  @override
  Stream<int> get position => _at.stream;
  @override
  Stream<void> get done => _done.stream;
  @override
  bool get ended => over;

  String? _next;
  bool _passed = false, _still = false;

  @override
  Future<void> queue(String? path, {Duration breath = Duration.zero}) async {
    _next = path;
    _breath = breath;
  }

  Duration _breath = Duration.zero;

  @override
  Future<void> open(String path, {required double speed, required bool play}) async {
    final here = _passed && path == _path;
    _passed = false;
    if (here) return play ? _still ? this.play() : null : pause();
    _next = _after = null;
    _timer?.cancel();
    _left = (await readClip(path)).ms;
    _speed = speed;
    _path = path;
    over = false;
    if (play) await this.play();
  }

  /// What follows the breath that is taken now.
  void Function()? _after;

  @override
  Future<void> play() async {
    _still = false;
    if (_after case final go?) {
      _timer?.cancel();
      _timer = Timer(_breath, go);
      return;
    }
    _from = now();
    _timer = Timer(Duration(microseconds: _left * 1000 ~/ _speed ~/ scale), () async {
      log.add((_from, now(), _path));
      if (_next case final next?) {
        _next = null;
        _path = next;
        _passed = true;
        final clip = readClip(next);
        void go() {
          _after = null;
          _done.add(null);
          unawaited(clip.then((c) {
            if (_path != next) return;
            _left = c.ms;
            if (!_still) play();
          }, onError: (_) {}));
        }

        _after = go;
        _timer = Timer(_breath, go);
      } else {
        over = true;
        _done.add(null);
      }
    });
  }

  @override
  Future<void> pause() async {
    _still = true;
    if (_after == null && (_timer?.isActive ?? false)) _left = max(0, _left - ((now() - _from) * _speed).round());
    _timer?.cancel();
  }

  @override
  Future<void> rate(double speed) async {
    await pause();
    _speed = speed;
    if (!over && _path.isNotEmpty) await play();
  }

  @override
  Future<void> stop() {
    _next = _after = null;
    _path = '';
    return pause();
  }

  @override
  Future<void> dispose() => pause();
}
