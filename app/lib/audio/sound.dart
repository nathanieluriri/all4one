import 'package:flutter/foundation.dart';

import '../data/library.dart';
import '../data/models.dart';
import 'drowse.dart';

/// What the mini player, the lock screen and the media keys control: either an
/// audiobook or a narrated ebook.
abstract class Sound extends ChangeNotifier {
  Item? get item;
  bool get playing;
  String get heading;

  /// "Chapter 28 · 5:12 left"
  String get line;
  double get part;

  /// Position and length of the current chapter, for the lock screen.
  int get chapterMs;
  int get chapterLengthMs;
  double get speed;

  /// How near the sleep timer is.
  Drowse get drowse;

  /// Lets the sleep timer run [minutes] longer.
  void addTime(int minutes);

  Future<void> play();
  Future<void> pause();
  Future<void> toggle() => playing ? pause() : play();
  Future<void> back();
  Future<void> forward();
  Future<void> nextChapter();
  Future<void> previousChapter();
  Future<void> seekInChapter(int ms);
  Future<void> close();
}

/// Counts the time somebody really spends in a book and saves it as it goes, so
/// nothing is lost when the app is closed.
class Sitting {
  Sitting(this.lib, this.item, this.act, this.at) : _from = at();
  final Library lib;
  final Item item;
  final Act act;
  final double Function() at;
  String _id = newId();
  final _watch = Stopwatch();
  DateTime? _start, _rested;
  double _from;
  int _saved = 0;

  bool get running => _watch.isRunning;
  void go() {
    if (_watch.isRunning) return;
    if (_rested != null && clock().difference(_rested!).inMinutes >= 10) {
      _id = newId();
      _start = null;
      _saved = 0;
      _watch.reset();
    }
    if (_start == null) {
      _start = clock();
      _from = at();
    }
    _watch.start();
  }

  void rest() {
    if (!_watch.isRunning) return;
    _watch.stop();
    _rested = clock();
    save();
  }

  void tick() {
    if (_watch.isRunning && _watch.elapsed.inSeconds - _saved >= 30) save();
  }

  void save() {
    final s = _watch.elapsed.inSeconds;
    if (_start == null || s == _saved) return;
    _saved = s;
    lib.addSession(Session(id: _id, item: item.id, fmt: item.fmt, act: act, start: _start!, seconds: s, from: _from, to: at(), device: lib.settings.deviceId));
  }
}
