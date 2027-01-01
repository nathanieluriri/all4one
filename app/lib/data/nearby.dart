import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

final _x = X25519(), _seal = Chacha20.poly1305Aead(), _mac = Hmac.sha256();

/// Two devices that were introduced know each other by a secret that only they have.
typedef Known = ({String id, List<int> secret});

/// The other side didn't prove what it had to.
class Refused implements Exception {
  const Refused(this.why);
  final String why;
  @override
  String toString() => 'Refused: $why';
}

Uint8List randomBytes(int n) {
  final r = Random.secure();
  return Uint8List.fromList([for (var i = 0; i < n; i++) r.nextInt(256)]);
}

Future<List<int>> _sign(List<int> key, List<List<int>> parts) async {
  // Each part with its length, so that two lists never read the same.
  final all = BytesBuilder();
  for (final p in parts) {
    all
      ..add((ByteData(4)..setUint32(0, p.length)).buffer.asUint8List())
      ..add(p);
  }
  return (await _mac.calculateMac(all.takeBytes(), secretKey: SecretKey(key))).bytes;
}

bool _same(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var d = 0;
  for (var i = 0; i < a.length; i++) {
    d |= a[i] ^ b[i];
  }
  return d == 0;
}

/// Takes a stream of bytes apart again. Nothing is read from the network before somebody asks for it.
class _Pipe {
  _Pipe(this.socket) : _in = StreamIterator(socket);
  final Socket socket;
  final StreamIterator<Uint8List> _in;
  Uint8List _rest = Uint8List(0);

  Future<Uint8List> take(int n) async {
    if (_rest.length >= n) {
      final out = Uint8List.sublistView(_rest, 0, n);
      _rest = Uint8List.sublistView(_rest, n);
      return out;
    }
    final all = BytesBuilder()..add(_rest);
    while (all.length < n) {
      if (!await _in.moveNext()) throw const SocketException('the other side is gone');
      all.add(_in.current);
    }
    _rest = all.takeBytes();
    return take(n);
  }

  Future<Uint8List> frame(int most) async {
    final n = ByteData.sublistView(await take(4)).getUint32(0);
    if (n > most) throw const Refused('too much at once');
    return take(n);
  }

  void add(List<int> body) => socket
    ..add((ByteData(4)..setUint32(0, body.length)).buffer.asUint8List())
    ..add(body);
}

/// A line between two devices that nobody else can read or change. What goes over it is a small map, and sometimes the
/// bytes of a file.
class Wire {
  Wire._(this._pipe, this._out, this._in);
  final _Pipe _pipe;
  final SecretKey _out, _in;
  int _sent = 0, _got = 0;
  Future<void> _tail = Future.value();
  bool closed = false;

  InternetAddress get address => _pipe.socket.remoteAddress;
  static const _most = 12 << 20;

  static List<int> _nonce(int n) => (ByteData(12)..setUint64(4, n)).buffer.asUint8List();

  /// Gives false when the line is broken.
  Future<bool> send(Map<String, Object?> what, [List<int> bytes = const []]) {
    final done = _tail.then((_) async {
      if (closed) return false;
      try {
        final head = utf8.encode(jsonEncode(what));
        final body = BytesBuilder()
          ..add((ByteData(4)..setUint32(0, head.length)).buffer.asUint8List())
          ..add(head)
          ..add(bytes);
        final box = await _seal.encrypt(body.takeBytes(), secretKey: _out, nonce: _nonce(_sent++));
        if (closed) return false;
        _pipe.add([...box.cipherText, ...box.mac.bytes]);
        await _pipe.socket.flush();
        return true;
      } on Object catch (e) {
        debugPrint('nearby: $e');
        close();
        return false;
      }
    });
    _tail = done;
    return done;
  }

  Future<(Map<String, Object?>, Uint8List)> next() async {
    final f = await _pipe.frame(_most);
    if (f.length < 20) throw const Refused('not a message');
    final body = Uint8List.fromList(await _seal.decrypt(SecretBox(Uint8List.sublistView(f, 0, f.length - 16), nonce: _nonce(_got++), mac: Mac(Uint8List.sublistView(f, f.length - 16))), secretKey: _in));
    final n = ByteData.sublistView(body).getUint32(0);
    if (n > body.length - 4) throw const Refused('not a message');
    return ((jsonDecode(utf8.decode(Uint8List.sublistView(body, 4, 4 + n))) as Map).cast<String, Object?>(), Uint8List.sublistView(body, 4 + n));
  }

  void close() {
    closed = true;
    _pipe.socket.destroy();
  }
}

Future<Wire> _wire(_Pipe p, List<int> shared, List<int> salt, List<List<int>> heard, {required bool caller}) async {
  final info = await _sign(salt, heard);
  Future<SecretKey> key(String way) => Hkdf(hmac: _mac, outputLength: 32).deriveKey(secretKey: SecretKey(shared), nonce: salt, info: [...utf8.encode('one4all $way'), ...info]);
  final there = await key('there'), back = await key('back');
  return Wire._(p, caller ? there : back, caller ? back : there);
}

Future<List<int>> _shared(SimpleKeyPair mine, List<int> theirs) async {
  final s = await (await _x.sharedSecretKey(keyPair: mine, remotePublicKey: SimplePublicKey(theirs, type: KeyPairType.x25519))).extractBytes();
  if (s.every((b) => b == 0)) throw const Refused('a bad key');
  return s;
}

/// One who was introduced calls another.
Future<Wire> callKnown(Socket socket, Known them) async {
  final p = _Pipe(socket), pair = await _x.newKeyPair(), mine = (await pair.extractPublicKey()).bytes, nonce = randomBytes(16);
  p.add([0, ...nonce, ...mine, ...await _sign(them.secret, [utf8.encode('call'), nonce, mine])]);
  final a = await p.frame(80);
  if (a.length != 80) throw const Refused('no answer');
  final n2 = a.sublist(0, 16), theirs = a.sublist(16, 48);
  if (!_same(a.sublist(48), await _sign(them.secret, [utf8.encode('answer'), nonce, mine, n2, theirs]))) throw const Refused('somebody else');
  return _wire(p, await _shared(pair, theirs), them.secret, [nonce, mine, n2, theirs], caller: true);
}

/// What came in over the network first: somebody known, or somebody who types a code.
Future<(Wire, Known?, List<int>?)> answer(Socket socket, List<Known> known, {String? Function()? code}) async {
  final p = _Pipe(socket), a = await p.frame(81);
  if (a.length == 81 && a[0] == 0) {
    final nonce = a.sublist(1, 17), theirs = a.sublist(17, 49), tag = a.sublist(49);
    for (final k in known) {
      if (!_same(tag, await _sign(k.secret, [utf8.encode('call'), nonce, theirs]))) continue;
      final pair = await _x.newKeyPair(), mine = (await pair.extractPublicKey()).bytes, n2 = randomBytes(16);
      p.add([...n2, ...mine, ...await _sign(k.secret, [utf8.encode('answer'), nonce, theirs, n2, mine])]);
      return (await _wire(p, await _shared(pair, theirs), k.secret, [nonce, theirs, n2, mine], caller: false), k, null);
    }
    throw const Refused('nobody known');
  }
  final number = a.length == 33 && a[0] == 1 ? code?.call() : null;
  if (number == null) throw const Refused('not now');
  final (wire, secret) = await _introduce(p, a.sublist(1), number, caller: false);
  return (wire, null, secret);
}

/// Introduces two devices. Gives the line and the secret they share from now on.
Future<(Wire, List<int>)> callWithCode(Socket socket, String code) => _introduce(_Pipe(socket), null, code, caller: true);

/// Both prove digit by digit, really bit by bit, that they know the code, and each bit is promised before it is shown.
/// Somebody in between has one try in a million, and a code is never used twice.
Future<(Wire, List<int>)> _introduce(_Pipe p, List<int>? heard, String code, {required bool caller}) async {
  final pair = await _x.newKeyPair(), mine = (await pair.extractPublicKey()).bytes;
  p.add([if (caller) 1, ...mine]);
  final theirs = heard ?? await p.frame(32);
  if (theirs.length != 32 || _same(mine, theirs)) throw const Refused('a bad key');
  final number = int.parse(code), a = caller ? mine : theirs, b = caller ? theirs : mine;
  Future<List<int>> promise(List<int> nonce, bool byCaller, int i) => _sign(nonce, [utf8.encode(byCaller ? 'caller' : 'answerer'), a, b, [i, number >> i & 1]]);
  final said = <List<int>>[];
  for (var i = 0; i < 20; i++) {
    final nonce = randomBytes(32);
    Future<List<int>> shown(List<int> promised) async {
      final n = await p.frame(32);
      if (!_same(promised, await promise(n, !caller, i))) throw const Refused('code');
      return n;
    }

    p.add(await promise(nonce, caller, i));
    final promised = await p.frame(32);
    final List<int> other;
    if (caller) {
      p.add(nonce);
      other = await shown(promised);
    } else {
      other = await shown(promised);
      p.add(nonce);
    }
    said.addAll(caller ? [nonce, other] : [other, nonce]);
  }
  final shared = await _shared(pair, theirs), salt = await _sign(shared, [a, b, ...said]);
  final secret = await (await Hkdf(hmac: _mac, outputLength: 32).deriveKey(secretKey: SecretKey(shared), nonce: salt, info: utf8.encode('one4all mates'))).extractBytes();
  return (await _wire(p, shared, salt, [a, b], caller: caller), secret);
}

/// A device that shows a code.
typedef Showing = ({String name, InternetAddress address, int port});

/// Calls out into the network that this device is there, and hears others do so. Who listens without knowing us learns
/// nothing but random numbers.
class Finder {
  Finder({this.port = 41474, this.alone = false});
  final int port;

  /// Keeps to this device, for tests.
  final bool alone;
  void Function(String id, InternetAddress address, int port)? onKnown;
  void Function(Showing s)? onShowing;
  List<Known> known = const [];

  RawDatagramSocket? _ear;
  final _mouths = <RawDatagramSocket>[];
  static final _group = InternetAddress('239.255.41.74'), _everybody = InternetAddress('255.255.255.255');
  bool get open => _ear != null;

  Future<void> start() async {
    if (_ear != null) return;
    final ear = _ear = await RawDatagramSocket.bind(InternetAddress.anyIPv4, port, reusePort: !Platform.isWindows && !Platform.isAndroid);
    ear
      ..broadcastEnabled = true
      ..listen((e) {
        if (e != RawSocketEvent.read) return;
        for (var d = ear.receive(); d != null; d = ear.receive()) {
          unawaited(_heard(d));
        }
      }, onError: (Object e) => debugPrint('nearby: $e'));
    await look();
  }

  /// Looks at which networks there are. They change while the app is open.
  Future<void> look() async {
    for (final m in _mouths) {
      m.close();
    }
    _mouths.clear();
    final nets = [for (final n in await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: alone)) if (!alone || n.addresses.any((a) => a.isLoopback)) n];
    if (_ear == null) return;
    for (final n in nets) {
      try {
        _ear!.joinMulticast(_group, n);
      } on Object {
        // It has joined already, or can't.
      }
      for (final a in n.addresses) {
        try {
          final m = await RawDatagramSocket.bind(a, 0);
          m.broadcastEnabled = true;
          if (_ear == null) return m.close();
          _mouths.add(m);
        } on SocketException catch (e) {
          debugPrint('nearby: $e');
        }
      }
    }
  }

  Future<List<int>> _tag(Known k, String id, String nonce, int port) async => (await _sign(k.secret, [utf8.encode('here'), utf8.encode(id), utf8.encode(nonce), utf8.encode('$port')])).sublist(0, 12);

  /// Says that [me] can be reached at [at], and under which [name] while it shows a code.
  Future<void> call(String me, int at, {String? name}) async {
    final nonce = base64Encode(randomBytes(12));
    final what = utf8.encode(jsonEncode({'one4all': 1, 'n': nonce, 'p': at, 't': [for (final k in known.take(40)) base64Encode(await _tag(k, me, nonce, at))], 'show': ?name}));
    for (final m in _mouths.toList()) {
      for (final to in alone ? [InternetAddress('127.255.255.255')] : [_everybody, _group]) {
        try {
          m.send(what, to, port);
        } on SocketException catch (e) {
          debugPrint('nearby: $e');
        }
      }
    }
  }

  Future<void> _heard(Datagram d) async {
    try {
      if (d.data.length > 4096) return;
      final x = jsonDecode(utf8.decode(d.data));
      if (x is! Map || x['one4all'] != 1) return;
      final nonce = x['n'] as String, at = x['p'] as int, tags = [for (final t in (x['t'] as List).take(40)) base64Decode(t as String)];
      if (at < 1 || at > 65535) return;
      for (final k in known) {
        final mine = await _tag(k, k.id, nonce, at);
        if (tags.any((t) => _same(t, mine))) onKnown?.call(k.id, d.address, at);
      }
      if (x['show'] case final String name when name.isNotEmpty) onShowing?.call((name: name.length > 40 ? name.substring(0, 40) : name, address: d.address, port: at));
    } on Object {
      // Anybody can send anything here.
    }
  }

  void stop() {
    _ear?.close();
    _ear = null;
    for (final m in _mouths) {
      m.close();
    }
    _mouths.clear();
  }
}
