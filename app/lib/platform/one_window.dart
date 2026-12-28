import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../data/library.dart' show newId;

/// Hands [files] to an all4one that is already open on [dir], so that two never
/// write to one library. Answers false when this is the only one, and from then
/// on [onFiles] gets the files of any that start later.
Future<bool> handedOver(String dir, List<String> files, void Function(List<String>) onFiles) async {
  final note = File(p.join(dir, 'open.json'));
  try {
    final {'port': int port, 'key': String key} = jsonDecode(note.readAsStringSync()) as Map;
    final s = await Socket.connect(InternetAddress.loopbackIPv4, port, timeout: const Duration(seconds: 1));
    s.writeln(jsonEncode({'key': key, 'files': [for (final f in files) p.absolute(f)]}));
    final said = await utf8.decodeStream(s).timeout(const Duration(seconds: 3));
    s.destroy();
    if (said == 'ok') return true;
  } on Object catch (_) {}

  try {
    final key = newId() + newId();
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    Directory(dir).createSync(recursive: true);
    note.writeAsStringSync(jsonEncode({'port': server.port, 'key': key}));
    server.listen((s) async {
      try {
        final line = await utf8.decoder.bind(s).transform(const LineSplitter()).first.timeout(const Duration(seconds: 2));
        if (jsonDecode(line) case {'key': final k, 'files': final List<dynamic> f} when k == key) {
          s.write('ok');
          onFiles(f.cast());
        }
      } on Object catch (_) {}
      await s.close();
    });
  } on Object catch (_) {}
  return false;
}
