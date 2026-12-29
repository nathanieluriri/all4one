import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:all4one/audio/voices.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Makes the short samples of every voice that the app plays before a download:
///   A4_PACKS=folder flutter test tool/voices/samples_test.dart
/// It needs all voice packs in that folder, and ffmpeg.
void main() {
  test('samples', () async {
    final list = (jsonDecode(File('.dart_tool/package_config.json').readAsStringSync()) as Map)['packages'] as List;
    final at = Uri.parse(list.firstWhere((x) => (x as Map)['name'] == 'sherpa_onnx_linux')['rootUri'] as String).toFilePath();
    DynamicLibrary.open(p.join(at, 'linux', Abi.current() == Abi.linuxArm64 ? 'aarch64' : 'x64', 'libsherpa-onnx-c-api.so'));
    final packs = Platform.environment['A4_PACKS']!, dir = Directory.systemTemp.createTempSync('a4samples');
    var all = 0;
    for (final e in [Engine.quick, Engine.natural, Engine.world]) {
      final s = await NaturalSpeaker.start(p.join(packs, e.pack!.id));
      for (final [id, lang, text] in File('tool/voices/samples.txt').readAsLinesSync().map((l) => l.split('\t'))) {
        final v = madeVoices.firstWhere((v) => v.id == id);
        if (v.engine != e) continue;
        final wav = p.join(dir.path, '$id.wav'), out = 'assets/voices/$id.opus';
        await s.make(text, v.sid, wav, lang: lang);
        final r = Process.runSync('ffmpeg', ['-v', 'error', '-y', '-i', wav, '-af', 'loudnorm=I=-19:TP=-2', '-ar', '24000', '-c:a', 'libopus', '-b:a', '17k', '-application', 'voip', '-map_metadata', '-1', '-fflags', '+bitexact', '-flags:a', '+bitexact', out]);
        expect((r.exitCode, '${r.stderr}'), (0, ''));
        all += File(out).lengthSync();
      }
      await s.stop();
    }
    dir.deleteSync(recursive: true);
    // ignore: avoid_print
    print('$all bytes');
    expect(all, lessThan(300000));
  }, timeout: const Timeout(Duration(minutes: 10)));
}
