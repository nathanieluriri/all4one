import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../data/fmt.dart' as fmt;
import '../data/lang.dart';
import '../formats/unpack.dart';
import '../platform/work.dart';

/// A model that is downloaded once and then works offline.
class Pack {
  const Pack(this.id, this._name, this.url, this.bytes, this.sum, this.files, {this.others = const []});
  final String id, _name, url;
  final int bytes;

  /// The SHA-256 of the download.
  final String sum;

  /// What is kept of the archive. Without every one of these it doesn't work.
  final List<String> files;

  /// Where to get it when [url] doesn't have it. Each has its own size and sum, and
  /// may hold another build of the same voices.
  final List<Pack> others;

  String get name => _own('name') ?? _name;

  /// In the middle of a sentence.
  String get what => _own('mid') ?? _name;

  /// By itself, as in "Quick is ready".
  String get brief => _own('brief') ?? _name.replaceFirst(' voices', '');
  String? _own(String form) => _name.startsWith('voice.') ? t('$_name.$form') : null;

  static const _from = 'https://github.com/k2-fsa/sherpa-onnx/releases/download', _ours = 'https://github.com/nathanieluriri/one4all/releases/download/voices-1';

  /// Kitten nano 0.8. The copy upstream is the same model, not made smaller, and
  /// has no word list: the app brings one.
  static const quick = Pack('kitten', 'voice.pack.quick', '$_ours/quick.tar.bz2', 19305606, 'c44da086d67179c3e4fb3acc4a6cce3a9d0106a8fca093ed655ad83fdc0fa16b',
      ['model.onnx', 'voices.bin', 'tokens.txt', 'lexicon-us-en.txt', 'LICENSE', 'NOTICE.txt'],
      others: [
        Pack('kitten', 'voice.pack.quick', '$_from/tts-models/kitten-nano-en-v0_8-fp32.tar.bz2', 63815222, '16092117bfe591ddcd58d078e1454603b8e1caea46f85653b2c2efae76bd883e', ['model.fp32.onnx', 'voices.bin', 'tokens.txt', 'LICENSE']),
      ]);

  static const _kokoro = 'kokoro-int8-multi-lang-v1_0.tar.bz2', _kokoroSum = '986f8279096a8feeba7debbb229c9d878cb52caed46ad53279b2a0557bf121d7';
  static const _kokoroFiles = ['model.int8.onnx', 'voices.bin', 'tokens.txt', 'lexicon-us-en.txt', 'lexicon-gb-en.txt', 'LICENSE'];

  /// Kokoro 82M with every English voice, reduced to 8-bit numbers.
  static const naturalPhone = Pack('kokoro', 'voice.pack.natural', '$_from/tts-models/$_kokoro', 132371493, _kokoroSum, _kokoroFiles);

  /// The same, about twice as fast on a computer, for more memory.
  static const naturalComputer = Pack('kokoro', 'voice.pack.natural', '$_ours/natural.tar.bz2', 112089886, 'c86b1b689429433838c250543c0b84d6bcb37761d4bd39824bf6892df9e5f8c9',
      ['model.onnx', 'voices.bin', 'tokens.txt', 'lexicon-us-en.txt', 'lexicon-gb-en.txt', 'LICENSE', 'NOTICE.txt'],
      others: [naturalPhone]);
  static final voices = Platform.isAndroid ? naturalPhone : naturalComputer;

  /// Supertonic 3, which speaks 31 languages.
  static const world = Pack('supertonic', 'voice.pack.world', '$_from/tts-models/sherpa-onnx-supertonic-3-tts-int8-2026-05-11.tar.bz2', 128774318, '82fa96f91c4ef8abaae3a14a3f4153facf88bed821d1f7331cec2700f432c427',
      ['duration_predictor.int8.onnx', 'text_encoder.int8.onnx', 'vector_estimator.int8.onnx', 'vocoder.int8.onnx', 'tts.json', 'unicode_indexer.bin', 'voice.bin']);

  /// A small English speech recogniser that also says when each word was said.
  static const ears = Pack('zipformer-en', 'voice.pack.ears', '$_from/asr-models/sherpa-onnx-zipformer-small-en-2023-06-26.tar.bz2', 112232184, 'c8bff1091c26c49731cddbcd60ef18061142ea11523df1b73bf1b14451b9c15e',
      ['encoder-epoch-99-avg-1.int8.onnx', 'decoder-epoch-99-avg-1.int8.onnx', 'joiner-epoch-99-avg-1.int8.onnx', 'tokens.txt']);

  /// Adds capital letters and punctuation to what the recogniser heard.
  static const points = Pack('punct-en', 'voice.pack.points', '$_from/punctuation-models/sherpa-onnx-online-punct-en-2024-08-06.tar.bz2', 30667839, '9f5e5a72c7d2829635bd074fce92b6bbd5b78da8a52e7ad8ed1be933f366b99d',
      ['model.int8.onnx', 'bpe.vocab']);

  static final all = [quick, voices, world, ears, points];
}

/// Where a download is.
enum PackStep { starting, waiting, downloading, checking, unpacking }

/// What a waiting download waits for. It goes on by itself in every case.
enum Hold { lost, off, busy, signIn }

/// The step and, from 0 to 1, how far it is. [again] when it is fetched once more because it arrived damaged.
class PackState {
  const PackState(this.step, this.part, {this.again = false, this.hold = Hold.lost});
  final PackStep step;
  final double part;
  final bool again;
  final Hold hold;

  /// How far all of it is, in one run.
  double get whole => switch (step) { PackStep.checking => .96 + part * .01, PackStep.unpacking => .97 + part * .03, _ => part * .96 };
}

class PackStore extends ChangeNotifier {
  PackStore(this.root, {List<Pack>? packs, this.from, this.free = freeSpace, this.pause = const Duration(seconds: 2), this.quiet = const Duration(seconds: 4)}) : packs = packs ?? Pack.all;
  final String root;
  final List<Pack> packs;

  /// Another place to download from, for tests.
  final Uri Function(Pack k)? from;
  final int? Function(String dir) free;

  /// How long it waits before it tries a lost connection again. This grows up to 15 times.
  final Duration pause;

  /// How long nothing may arrive before it says that it waits. After five times this it asks anew.
  final Duration quiet;

  /// Hears about each download that ended by itself, not by a Stop.
  void Function(Pack k, bool ok)? onEnd;

  final _state = <String, PackState>{};
  final _errors = <String, (String Function(), bool)>{};
  final _cancelled = <String>{}, _late = <String>{}, _nudged = <String>{};
  final _ready = <String>{};
  final _begun = <String, Stopwatch>{};

  /// Ends at once what a download is doing now.
  final _halts = <String, void Function()>{};

  /// How many of the places a pack can come from turned out not to have it.
  final _gone = <String, int>{};

  /// The pack as it would be downloaded now, with the size of that download.
  Pack offer(Pack k) => _places(k)[_place(k)];

  /// Where a download would go on, or begin.
  int _place(Pack k) {
    final at = _gone[k.id] ?? 0;
    if (k.others.isEmpty || _state.containsKey(k.id)) return at;
    return [for (var i = at; i <= k.others.length; i++) i].where((i) => _part(k, i).existsSync()).firstOrNull ?? at;
  }

  static List<Pack> _places(Pack k) => [k, ...k.others];

  String dir(Pack k) => p.join(root, k.id);
  File _part(Pack k, [int place = 0]) => File('${dir(k)}.part${place == 0 ? '' : place}');
  Directory _new(Pack k) => Directory('${dir(k)}.new');

  /// There while a download goes on, so one that was cut off by the end of the
  /// app is known at the next start. It holds a 0 once the reader stopped it.
  File _want(Pack k) => File('${dir(k)}.want');

  bool ready(Pack k) {
    // Somebody may have taken the folder away in the meantime.
    if (!_mark(k).existsSync()) {
      _ready.remove(k.id);
      return false;
    }
    if (_ready.contains(k.id)) return true;
    return _whole(k, dir(k)) && _ready.add(k.id);
  }

  /// Is written when a pack is in place, and holds the size and sum of each file.
  File _mark(Pack k) => File(p.join(dir(k), 'done'));

  /// Tells two builds of the same voices apart, by the sums of what makes the sound.
  String build(Pack k) {
    final m = _mark(k);
    return m.existsSync() ? [for (final l in m.readAsLinesSync()) if (l.endsWith('.onnx') || l.endsWith('.bin')) l].join(',') : '';
  }

  /// Whether every file is what it was when the pack was put in place. A damaged one can end the whole app when it is
  /// loaded. Null for packs from older versions, which nobody has summed up yet.
  Future<bool?> sound(Pack k) async {
    try {
      final d = dir(k), said = [for (final l in await _mark(k).readAsLines()) if (l.split(' ') case [final sum, final size, ...final name]) (name.join(' '), size, sum)];
      if (said.isEmpty) return _whole(k, d) ? null : false;
      for (final (name, size, _) in said) {
        final f = File(p.join(d, name));
        if (!await f.exists() || '${await f.length()}' != size) return false;
      }
      final now = await sumsOf(d, [for (final x in said) x.$1]);
      return said.every((x) => now[x.$1] == '${x.$3} ${x.$2}');
    } on FileSystemException {
      return ready(k) ? null : false;
    }
  }

  /// The files of [k] did their work, so this is how they should stay.
  Future<void> vouch(Pack k) async {
    try {
      await _write(k, dir(k));
    } on FileSystemException catch (e) {
      debugPrint('pack ${k.id}: $e');
    }
  }

  Future<void> _write(Pack k, String d) async {
    final names = {for (final x in _places(k)) ...x.files}.where((n) => File(p.join(d, n)).existsSync()).toList(), sums = await sumsOf(d, names);
    final part = File(p.join(d, 'done.part'));
    await part.writeAsString([for (final n in names) '${sums[n]} $n'].join('\n'), flush: true);
    await part.rename(p.join(d, 'done'));
  }

  /// The files of [k] can't be used, so it has to be downloaded again.
  void spoil(Pack k) {
    _ready.remove(k.id);
    try {
      if (_mark(k).existsSync()) _mark(k).deleteSync();
    } on FileSystemException catch (e) {
      debugPrint('pack ${k.id}: $e');
    }
    notifyListeners();
  }

  bool _whole(Pack k, String dir) => _places(k).any((k) => k.files.every((n) {
        final f = File(p.join(dir, p.joinAll(n.split('/'))));
        return f.existsSync() && f.lengthSync() > 0;
      }));

  /// Finds out which place has the pack, so its real size shows before the tap.
  Future<void> look(Pack k) async {
    if (ready(k) || k.others.every((o) => o.bytes == k.bytes) || _gone.containsKey(k.id) || _state.containsKey(k.id) || _there.contains(k.id) || !_asking.add(k.id)) return;
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final res = await http.headUrl(from?.call(k) ?? Uri.parse(k.url)).then((r) => r.close()).timeout(const Duration(seconds: 5));
      if (res.statusCode < 300) _there.add(k.id);
      if (_lacks(res.statusCode) && !_state.containsKey(k.id)) _gone[k.id] = 1;
    } on Object catch (e) {
      debugPrint('pack ${k.id}: $e');
    } finally {
      _asking.remove(k.id);
      http.close(force: true);
      notifyListeners();
    }
  }

  /// The first place has it, and those where that is being found out.
  final _there = <String>{}, _asking = <String>{};

  /// Whether the size of the download is not known yet.
  bool unsure(Pack k) => _asking.contains(k.id) && !_state.containsKey(k.id);

  static bool _lacks(int status) => status == HttpStatus.notFound || status == HttpStatus.gone;

  PackState? progress(Pack k) => _state[k.id];
  String? error(Pack k) => _errors[k.id]?.$1();

  /// Whether another try may well end better than the last one.
  bool worthRetry(Pack k) => _errors[k.id]?.$2 ?? false;

  /// The bytes that are here from a download that was stopped.
  int kept(Pack k) {
    if (_state.containsKey(k.id)) return 0;
    final f = _part(k, _place(k));
    return f.existsSync() ? f.lengthSync() : 0;
  }

  /// Whether it was started so short a time ago that a tap on Stop is the second half of a double tap.
  bool young(Pack k) => (_begun[k.id]?.elapsedMilliseconds ?? 1 << 20) < 600;

  void cancel(Pack k) {
    if (!_state.containsKey(k.id)) return;
    _cancelled.add(k.id);
    _halts[k.id]?.call();
  }

  /// The reader is back: what waits tries again at once, and what Android stopped goes on.
  void nudge() {
    for (final k in packs) {
      if (_state[k.id]?.step == PackStep.waiting) {
        _nudged.add(k.id);
        _halts[k.id]?.call();
      } else if (_late.contains(k.id) && !_state.containsKey(k.id)) {
        unawaited(download(k));
      }
    }
  }

  Future<void> remove(Pack k) async {
    _ready.remove(k.id);
    final d = Directory(dir(k));
    if (d.existsSync()) await d.delete(recursive: true);
    notifyListeners();
  }

  /// What removing it frees.
  Future<int> size(Pack k) async {
    final d = Directory(dir(k));
    if (!d.existsSync()) return 0;
    var n = 0;
    await for (final f in d.list(recursive: true)) {
      if (f is File) n += await f.length();
    }
    return n;
  }

  void _at(Pack k, PackStep step, double part, {Hold hold = Hold.lost}) {
    final was = _state[k.id];
    if (was == null) return;
    _state[k.id] = PackState(step, part.clamp(0, 1), again: was.again, hold: hold);
    notifyListeners();
  }

  /// Puts away what an earlier run left behind, and ends what it had begun.
  Future<void> tidy() async {
    for (final k in packs) {
      if (_state.containsKey(k.id)) continue;
      try {
        await _drop(_new(k));
        final d = Directory(dir(k)), said = _want(k).existsSync() ? await _want(k).readAsString() : null;
        final parts = [for (final (i, x) in _places(k).indexed) if (_part(k, i).existsSync()) (_part(k, i), x)];
        if (ready(k)) {
          for (final (f, _) in parts) {
            await _drop(f);
          }
          await _drop(_want(k));
          continue;
        }
        await _drop(d);
        if (said != null && said != '0' || said == null && parts.any((x) => x.$1.lengthSync() >= x.$2.bytes)) {
          unawaited(download(k));
          continue;
        }
        var left = 0;
        for (final (f, _) in parts) {
          DateTime.now().difference(await f.lastModified()).inDays >= 14 ? await _drop(f) : left++;
        }
        if (left == 0) await _drop(_want(k));
      } on FileSystemException catch (e) {
        debugPrint('pack ${k.id}: $e');
      }
    }
  }

  Future<bool> download(Pack k) async {
    if (ready(k)) return true;
    if (_state.containsKey(k.id)) return false;
    _errors.remove(k.id);
    for (final s in [_cancelled, _late, _nudged]) {
      s.remove(k.id);
    }
    // A download that was cut off goes on where it was.
    if (_place(k) case final at when at > 0) _gone[k.id] = at;
    _begun[k.id] = Stopwatch()..start();
    _state[k.id] = const PackState(PackStep.starting, 0);
    notifyListeners();
    var ok = false;
    try {
      return ok = await Work.run(() => t('voice.pack.getting', {'pack': k.what}), (progress) async {
        void tell() {
          if (_state[k.id] case final s?) progress(s.whole, packLine(offer(k), s));
        }

        addListener(tell);
        try {
          return await _get(k);
        } finally {
          removeListener(tell);
        }
      }, about: k, again: true, onStop: (late) {
        if (late) _late.add(k.id);
        cancel(k);
      });
    } finally {
      final stopped = _cancelled.remove(k.id);
      _state.remove(k.id);
      _halts.remove(k.id);
      notifyListeners();
      if (!stopped) onEnd?.call(k, ok);
    }
  }

  Future<bool> _get(Pack k) async {
    final want = _want(k), places = _places(k);
    var place = _gone[k.id] ?? 0;
    (String Function(), bool) Function()? say;
    String? left;
    try {
      await Directory(root).create(recursive: true);
      await want.writeAsString('1');
      for (var again = false; ;) {
        final from = places[place], part = _part(k, place), have = part.existsSync() ? await part.length() : 0;
        _state[k.id] = PackState(PackStep.starting, have / from.bytes, again: again);
        notifyListeners();
        await _room(k, from.bytes * 3 - have, from.bytes);
        try {
          await _fetch(from, part);
          await _check(from, part);
          await _unpack(from, part);
          break;
        } on _Damaged catch (e) {
          debugPrint('pack ${k.id}: damaged, $e');
          await _drop(part);
          if (!again) {
            again = true;
            continue;
          }
          if (place + 1 == places.length) rethrow;
        } on _Missing catch (e) {
          debugPrint('pack ${k.id}: ${from.url} is not there, $e');
          if (place + 1 == places.length) rethrow;
        }
        _gone[k.id] = ++place;
        again = false;
      }
      for (final (i, _) in places.indexed) {
        await _drop(_part(k, i));
      }
      return true;
    } on Cancelled {
      left = '0';
      if (_late.contains(k.id)) {
        left = '1';
        say = () => (() => t('voice.pack.late'), true);
      }
    } on _Damaged {
      _gone.remove(k.id);
      say = () => (() => t('voice.pack.damaged'), true);
    } on _Missing {
      _gone.remove(k.id);
      say = () => (() => t('voice.pack.missing'), false);
    } on _Full catch (e) {
      say = () => (_full(e.need, e.size), false);
    } on FileSystemException catch (e) {
      debugPrint('pack ${k.id}: $e');
      final full = const {28, 112, 122}.contains(e.osError?.errorCode), size = offer(k).bytes;
      say = () => full ? (_full(size * 3, size), false) : (() => t('voice.pack.notSaved'), true);
    } finally {
      await _drop(_new(k));
      try {
        left == null || left == '0' && !_part(k, place).existsSync() ? await _drop(want) : await want.writeAsString(left);
      } on FileSystemException {
        await _drop(want);
      }
      if (say != null) _errors[k.id] = say();
    }
    return false;
  }

  static Future<void> _drop(FileSystemEntity e) async {
    try {
      if (e.existsSync()) await e.delete(recursive: true);
    } on FileSystemException catch (e) {
      debugPrint('pack: $e');
    }
  }

  /// What was kept of downloads other than [ids], which goes when the room is needed.
  List<File> _spare(Set<String> ids) => [for (final o in packs) if (!ids.contains(o.id) && !_state.containsKey(o.id)) for (final (i, _) in _places(o).indexed) if (_part(o, i).existsSync()) _part(o, i)];
  static int _sum(List<File> files) => files.fold(0, (n, f) => n + f.lengthSync());

  /// How many bytes have to be free to get [all] of them, with what is here already.
  int needs(List<Pack> all) => [
        for (final k in all)
          if (!ready(k)) offer(k).bytes * 3 - (_state[k.id] == null ? kept(k) : (offer(k).bytes * _state[k.id]!.part).round()),
      ].fold(0, (a, b) => a + b);

  /// Why [all] of them together don't fit, or null. One answer before anything starts, so that no part of it runs alone.
  String? refuse(List<Pack> all) {
    final need = needs(all), room = free(root);
    if (room == null || room + _sum(_spare({for (final k in all) k.id})) >= need) return null;
    return _full(need, [for (final k in all) if (!ready(k)) offer(k).bytes].fold(0, (a, b) => a + b))();
  }

  /// Sees to it that [need] bytes fit. What was kept of other downloads goes first.
  Future<void> _room(Pack k, int need, int size) async {
    final room = free(root) ?? need;
    if (room >= need) return;
    final kept = _spare({k.id});
    if (room + _sum(kept) < need) throw _Full(need, size);
    for (final f in kept) {
      await _drop(f);
    }
  }

  String Function() _full(int need, int size) {
    final room = free(root), short = room == null || room >= need ? null : need - room;
    return () => t(short == null ? 'voice.pack.full' : 'voice.pack.fullBy', {'need': fmt.bytes(need), 'size': fmt.bytes(size), 'room': fmt.bytes(room ?? 0), 'more': fmt.bytes(short ?? 0)});
  }

  void _stopped(Pack k) {
    if (_cancelled.contains(k.id)) throw const Cancelled();
  }

  /// Gets the file, however often the connection goes away. Only a Stop ends the waiting.
  Future<void> _fetch(Pack k, File file) async {
    for (var tries = 0; ;) {
      _stopped(k);
      final before = file.existsSync() ? await file.length() : 0;
      if (before == k.bytes) return;
      if (before > k.bytes) throw _Damaged('$before bytes');
      try {
        return await _ask(k, file, before);
      } on Cancelled {
        rethrow;
      } on _Damaged {
        rethrow;
      } on _Missing {
        rethrow;
      } on FileSystemException {
        rethrow;
      } on Object catch (e) {
        _stopped(k);
        debugPrint('pack ${k.id}: $e');
        final now = file.existsSync() ? await file.length() : 0;
        tries = now > before ? 1 : tries + 1;
        _at(k, PackStep.waiting, now / k.bytes, hold: _why(e));
        if (_nudged.remove(k.id) || await _rest(k, pause * min(15, 1 << min(4, tries - 1)))) tries = 0;
      }
    }
  }

  static Hold _why(Object e) => switch (e) {
        _Held(:final why) => why,
        // A network with a sign-in page of its own can't prove to be the server.
        TlsException() when '$e'.contains('CERTIFICATE') => Hold.signIn,
        SocketException(:final osError) when '$e'.contains('host lookup') || const {100, 101, 113, 10051, 10065}.contains(osError?.errorCode) => Hold.off,
        _ => Hold.lost,
      };

  /// True when it was woken early.
  Future<bool> _rest(Pack k, Duration time) async {
    final up = Completer<void>(), end = Timer(time, up.complete);
    _halts[k.id] = () => up.isCompleted ? null : up.complete();
    await up.future;
    end.cancel();
    return _nudged.remove(k.id);
  }

  Future<void> _ask(Pack k, File file, int have) async {
    final http = HttpClient()..connectionTimeout = quiet * 5, still = Stopwatch()..start();
    var got = have;
    _halts[k.id] = () => http.close(force: true);
    final watch = Timer.periodic(quiet ~/ 4, (_) {
      if (still.elapsed >= quiet && _state[k.id]?.step != PackStep.waiting) _at(k, PackStep.waiting, got / k.bytes);
      if (still.elapsed >= quiet * 5) http.close(force: true);
    });
    try {
      final req = await http.getUrl(from?.call(k) ?? Uri.parse(k.url));
      if (have > 0) req.headers.set(HttpHeaders.rangeHeader, 'bytes=$have-');
      // The sizes below are those of the file, not of a squeezed copy.
      req.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      final res = await req.close(), all = res.statusCode == 200, size = res.contentLength;
      _stopped(k);
      if (const {407, 511}.contains(res.statusCode) || res.headers.contentType?.subType == 'html' && res.statusCode < 400) throw _Held(Hold.signIn);
      if (const {403, 408, 429}.contains(res.statusCode) || res.statusCode >= 500) throw _Held(Hold.busy);
      if (!all && res.statusCode != 206) throw _Missing('status ${res.statusCode}');
      if (size >= 0 && size != (all ? k.bytes : k.bytes - have)) {
        if (all && size > 0 && (await res.first)[0] == 0x3c) throw _Held(Hold.signIn);
        throw _Missing('$size bytes offered');
      }
      // A server that starts from the front again sends what is here already first.
      var skip = all ? have : 0, first = all;
      final out = await file.open(mode: FileMode.append), shown = Stopwatch()..start();
      _at(k, PackStep.downloading, got / k.bytes);
      var whole = false, undo = false;
      try {
        await for (var bytes in res) {
          _stopped(k);
          still.reset();
          if (first && bytes.isNotEmpty) {
            if (bytes[0] == 0x3c) throw _Held(Hold.signIn);
            first = false;
          }
          if (skip > 0) {
            final n = min(skip, bytes.length);
            skip -= n;
            bytes = bytes.sublist(n);
          }
          await out.writeFrom(bytes);
          got += bytes.length;
          if (got > k.bytes) throw _Missing('it is longer');
          if (shown.elapsedMilliseconds > 100 || _state[k.id]?.step == PackStep.waiting) {
            shown.reset();
            _at(k, PackStep.downloading, got / k.bytes);
          }
        }
        whole = got == k.bytes;
        // Nobody knows what an answer without a size was, unless all of it came.
        undo = size < 0 && !whole;
      } on _Missing {
        undo = true;
        rethrow;
      } finally {
        if (undo) await out.truncate(have);
        await out.close();
      }
      if (!whole) throw HttpException('ended after $got bytes');
    } finally {
      watch.cancel();
      http.close(force: true);
    }
  }

  Future<void> _check(Pack k, File file) async {
    _at(k, PackStep.checking, 0);
    _stopped(k);
    final port = ReceivePort(), sum = Completer<String>();
    port.listen((v) => switch (v) {
          final double part => _at(k, PackStep.checking, part),
          final String s when !sum.isCompleted => sum.complete(s),
          _ when !sum.isCompleted => sum.completeError(FileSystemException('$v', file.path)),
          _ => null,
        });
    final away = await Isolate.spawn(_sumOf, (file.path, port.sendPort), onExit: port.sendPort, onError: port.sendPort);
    _halts[k.id] = () {
      away.kill(priority: Isolate.immediate);
      if (!sum.isCompleted) sum.completeError(const Cancelled());
    };
    try {
      if (_cancelled.contains(k.id)) _halts[k.id]!();
      if (await sum.future != k.sum) throw _Damaged('wrong sum');
    } finally {
      port.close();
    }
    _stopped(k);
  }

  static void _sumOf((String, SendPort) job) {
    final (path, to) = job;
    final f = File(path).openSync(), size = f.lengthSync();
    late Digest sum;
    final into = sha256.startChunkedConversion(ChunkedConversionSink.withCallback((all) => sum = all.single));
    try {
      for (var at = 0; at < size;) {
        final some = f.readSync(1 << 20);
        if (some.isEmpty) break;
        into.add(some);
        to.send((at += some.length) / size);
      }
    } finally {
      f.closeSync();
    }
    into.close();
    to.send('$sum');
  }

  Future<void> _unpack(Pack k, File file) async {
    _at(k, PackStep.unpacking, 0);
    final work = _new(k), out = Directory(dir(k));
    final List<String> names;
    try {
      if (work.existsSync()) await work.delete(recursive: true);
      names = await unpackArchive(file.path, p.join(work.path, 'all'),
          ends: {for (final f in k.files) f.toLowerCase()}.join('|'), onPart: (v) => _at(k, PackStep.unpacking, v), stop: () => _cancelled.contains(k.id));
    } on FormatException catch (e) {
      throw _Damaged(e.message);
    }
    final to = p.join(work.path, 'out');
    for (final (i, full) in names.indexed) {
      // Some archives start each name with "./", and some have no top folder.
      final name = full.split('/').where((x) => x.isNotEmpty && x != '.').toList();
      final f = [name.join('/'), name.skip(1).join('/')].where(k.files.contains).firstOrNull;
      if (f == null) continue;
      final at = File(p.join(to, p.joinAll(f.split('/'))));
      await at.parent.create(recursive: true);
      await File(p.join(work.path, 'all', '$i')).rename(at.path);
    }
    if (!_whole(k, to)) throw _Damaged('files are missing');
    await _write(k, to);
    if (out.existsSync()) await out.delete(recursive: true);
    // Everything appears at once, so there is never half a pack.
    await Directory(to).rename(out.path);
  }
}

/// A quick sum and the size of each file in [dir].
Future<Map<String, String>> sumsOf(String dir, List<String> names) => Isolate.run(() {
      final out = <String, String>{}, some = Uint8List(1 << 20), words = Uint32List.sublistView(some);
      for (final n in names) {
        final f = File(p.join(dir, n)).openSync();
        var sum = 0;
        try {
          for (var got = f.readIntoSync(some); got > 0; got = f.readIntoSync(some)) {
            some.fillRange(got, min(some.length, (got + 3) & ~3), 0);
            for (var i = 0; i < (got + 3) ~/ 4; i++) {
              sum = (sum * 31 + words[i]) & 0xffffffffffff;
            }
          }
          out[n] = '${sum.toRadixString(16)} ${f.lengthSync()}';
        } finally {
          f.closeSync();
        }
      }
      return out;
    });

/// "14.6 MB of 29.2 MB"
String gotOf(int got, int all) => t('voice.pack.gotOf', {'got': fmt.bytes(got, fine: true), 'all': fmt.bytes(all, fine: true)});

/// What a download is doing, in a few words.
String packLine(Pack k, PackState s) {
  final got = gotOf((k.bytes * s.part).round(), k.bytes), all = '${(s.whole * 100).floor()}%';
  return switch (s.step) {
    PackStep.starting => t(s.again ? 'voice.pack.again' : 'voice.pack.starting'),
    PackStep.waiting => '${holdLines[s.hold]!}${s.part > 0 && s.hold != Hold.signIn ? ' · $got' : ''}',
    PackStep.downloading => [if (s.again) t('voice.pack.again'), got].join(' · '),
    PackStep.checking => '${t('voice.pack.checking')} · $all',
    PackStep.unpacking => '${t('voice.pack.placing')} · $all',
  };
}

Map<Hold, String> get holdLines => {for (final h in Hold.values) h: t('voice.pack.hold.${h.name}')};

class _Damaged implements Exception {
  _Damaged(this.why);
  final String why;
  @override
  String toString() => why;
}

/// The server is there, but not the file.
class _Missing implements Exception {
  _Missing(this.why);
  final String why;
  @override
  String toString() => why;
}

/// No file yet, for a reason that passes.
class _Held implements Exception {
  _Held(this.why);
  final Hold why;
  @override
  String toString() => why.name;
}

class _Full implements Exception {
  _Full(this.need, this.size);
  final int need, size;
}
