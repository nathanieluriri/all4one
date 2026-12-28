import 'dart:io';

import 'package:all4one/audio/say.dart';
import 'package:flutter_test/flutter_test.dart';

const words = {
  'triangle': 'tɹˈIˌæŋɡᵊl', 'hat': 'hˈæt', 'box': 'bˈɑks', 'dog': 'dˈɔɡ', 'wait': 'wˈAt', 'want': 'wˈɑnt', 'carry': 'kˈæɹi', 'stop': 'stˈɑp', 'whale': 'wˈAl', 'boat': 'bˈOt', //
  'methodically': 'məθˈɑdəkᵊli', 'the': 'ði', 'old': 'ˈOld', 'man': 'mˈæn', 'chapter': 'ʧˈæptəɹ', 'eighteen': 'AtˈIn', 'fifty': 'fˈɪfti', 'one': 'wˈʌn', 'four': 'fˈɔɹ', 'twenty': 'twˈɛnti', //
  'first': 'fˈɜɹst', 'dollars': 'dˈɑləɹz', 'five': 'fˈIv', 'i': 'ˈI',
};

void main() {
  final lex = Lexicon(words);

  test('Endings are built from the word they belong to', () {
    expect(lex.word('triangles'), 'tɹˈIˌæŋɡᵊlz');
    expect(lex.word('hats'), 'hˈæts');
    expect(lex.word('boxes'), 'bˈɑksᵻz');
    expect(lex.word('waited'), 'wˈAɾᵻd');
    expect(lex.word('stopped'), 'stˈɑpt');
    expect(lex.word('stopping'), 'stˈɑpɪŋ');
    expect(lex.word('carried'), 'kˈæɹid');
    expect(lex.word('whale\'s'), 'wˈAlz');
    expect(lex.word('unmethodically'), 'ˌʌnməθˈɑdəkᵊli');
    expect(lex.word('whaleboat'), 'wˈAlbˌOt');
  });

  test('Names that no list holds are still said', () {
    expect(lex.word('Queequeg'), 'kwˈikwɛɡ');
    expect(lex.word('Pequod'), 'pˈikwɑd');
    expect(lex.word('Moby'), 'mˈObi');
    expect(lex.word('Ahab'), 'ˈAhæb');
  });

  test('Numbers, years and chapter numerals become words', () {
    expect(lex.say('Chapter IV').sounds, 'ʧˈæptəɹ fˈɔɹ');
    expect(lex.say('1851').sounds, 'AtˈIn fˈɪfti wˈʌn');
    expect(lex.say('21st').sounds, 'twˈɛnti fˈɜɹst');
    expect(lex.say(r'$5').sounds, 'fˈIv dˈɑləɹz');
  });

  test('Every word gets a length, and stops stay in place', () {
    final s = lex.say('The old man; the whale—boat, "stop!"');
    expect(s.weights, hasLength(7));
    expect(s.sounds, 'ði ˈOld mˈæn; ðə wˈAl—bˈOt, “stˈɑp!”');
  });

  test('With the real word list, no word of a page goes unsaid', () {
    final list = Platform.environment['A4_LEXICON'];
    if (list == null) return markTestSkipped('needs the downloaded voice pack');
    final lex = Lexicon.read(list), tokens = File('${File(list).parent.path}/tokens.txt').readAsLinesSync().map((l) => l.startsWith('  ') || l.startsWith(' ') ? ' ' : l.split(' ').first).toSet();
    final text = File('test/fixtures/page.txt').readAsStringSync();
    final s = lex.say(text);
    expect(s.weights.every((w) => w > .5), isTrue);
    expect(s.sounds.split('').where((c) => !tokens.contains(c)).toSet(), isEmpty);
    stdout.writeln(s.sounds);
  });
}
