import 'dart:async';

/// One heavy model for the whole app. It is loaded at its first job, stays for
/// the next ones, and is freed when nobody used it for [idle].
class Kept<T extends Object> {
  Kept(this._start, this._stop, this.idle);
  final Future<T> Function() _start;
  final Future<void> Function(T) _stop;
  final Duration idle;

  Future<T>? _it;
  Future<void> _gone = Future.value();
  Timer? _timer;
  int _jobs = 0;

  bool get loaded => _it != null;
  bool get busy => _jobs > 0;

  Future<R> use<R>(Future<R> Function(T) job) async {
    _timer?.cancel();
    _jobs++;
    try {
      return await job(await (_it ??= _load()));
    } finally {
      if (--_jobs == 0 && _it != null) {
        _timer?.cancel();
        _timer = Timer(idle, relax);
      }
    }
  }

  Future<T> _load() async {
    // Two of them at once may be more than a phone can hold.
    await _gone;
    try {
      return await _start();
    } on Object {
      _it = null;
      rethrow;
    }
  }

  /// Frees it now, unless it is working.
  Future<void> relax() => busy ? Future.value() : free();

  /// Frees it, working or not. Unfinished jobs end with an error.
  Future<void> free() {
    _timer?.cancel();
    final it = _it;
    _it = null;
    if (it == null) return _gone;
    return _gone = it.then(_stop, onError: (_) {});
  }
}
