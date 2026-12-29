import 'dart:io';

import 'package:all4one/formats/unpack.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4tar');
    File('${dir.path}/one.txt').writeAsStringSync('hello' * 5000);
    File('${dir.path}/two.md').writeAsStringSync('not this' * 5000);
    Process.runSync('tar', ['cjf', '${dir.path}/x.tar.bz2', '-C', dir.path, 'one.txt', 'two.md']);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('opens a tar.bz2', () async {
    final names = await unpackArchive('${dir.path}/x.tar.bz2', '${dir.path}/out', ends: '');
    expect(names, ['one.txt', 'two.md']);
    expect(File('${dir.path}/out/0').readAsStringSync(), 'hello' * 5000);
  });

  test('writes only the files that are wanted', () async {
    expect(await unpackArchive('${dir.path}/x.tar.bz2', '${dir.path}/out', ends: '.txt|.bin'), ['one.txt']);
    expect(Directory('${dir.path}/out').listSync(), hasLength(2), reason: 'the file and the list of names');
  });

  test('notices a full disk', () async {
    Directory('${dir.path}/out').createSync();
    Link('${dir.path}/out/0').createSync('/dev/full');
    await expectLater(
      unpackArchive('${dir.path}/x.tar.bz2', '${dir.path}/out', ends: '.txt'),
      throwsA(isA<FileSystemException>().having((e) => e.osError?.errorCode, 'code', 28)),
    );
  });
}
