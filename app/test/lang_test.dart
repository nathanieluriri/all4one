import 'dart:convert';
import 'dart:io';

import 'package:all4one/data/lang.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => TestWidgetsFlutterBinding.ensureInitialized());
  tearDown(() => Lang.use('en'));

  test('one and many follow the language', () async {
    expect([0, 1, 2].map((n) => t('common.books', {'n': n})), ['0 books', '1 book', '2 books']);
    Lang.put('fr', jsonEncode({'common.books': {'one': '{n} livre', 'other': '{n} livres'}}));
    await Lang.use('fr');
    expect([0, 1, 2].map((n) => t('common.books', {'n': n})), ['0 livre', '1 livre', '2 livres']);
    expect(t('common.cancel'), 'Cancel', reason: 'what is missing falls back to English');
    Lang.put('ja', jsonEncode({'common.books': {'other': '{n}冊'}}));
    await Lang.use('ja');
    expect(t('common.books', {'n': 1}), '1冊');
  });

  test('the keys are sorted, so that two hands can add to them', () {
    final keys = (jsonDecode(File('assets/lang/en.json').readAsStringSync()) as Map).keys.toList();
    expect(keys, [...keys]..sort());
  });
}
