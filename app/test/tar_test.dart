import 'dart:io';

import 'package:all4one/formats/unpack.dart';
import 'package:flutter_test/flutter_test.dart';

void main() => test('opens a tar.bz2', () async {
      final dir = Directory.systemTemp.createTempSync('a4tar');
      File('${dir.path}/one.txt').writeAsStringSync('hello' * 5000);
      Process.runSync('tar', ['cjf', '${dir.path}/x.tar.bz2', '-C', dir.path, 'one.txt']);
      final names = await unpackArchive('${dir.path}/x.tar.bz2', '${dir.path}/out', ends: '');
      expect(names, ['one.txt']);
      expect(File('${dir.path}/out/0').readAsStringSync(), 'hello' * 5000);
      dir.deleteSync(recursive: true);
    });
