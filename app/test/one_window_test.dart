import 'dart:io';

import 'package:all4one/platform/one_window.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a second start hands its files to the first', () async {
    final dir = Directory.systemTemp.createTempSync('a4one');
    addTearDown(() => dir.deleteSync(recursive: true));
    final got = <String>[];
    expect(await handedOver('${dir.path}/main', [], got.addAll), isFalse);
    expect(await handedOver('${dir.path}/main', ['/books/a b.epub', '/books/é.pdf'], (_) => fail('wrong one')), isTrue);
    expect(got, ['/books/a b.epub', '/books/é.pdf']);
  });

  test('a note left by a crash does not block the next start', () async {
    final dir = Directory.systemTemp.createTempSync('a4one');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/open.json').writeAsStringSync('{"port": 1, "key": "old"}');
    expect(await handedOver(dir.path, ['/x.epub'], (_) {}), isFalse);
  });
}
