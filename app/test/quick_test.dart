import 'dart:convert';
import 'dart:io';

import 'package:all4one/audio/say.dart';
import 'package:all4one/audio/sentences.dart';
import 'package:all4one/audio/voices.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Quick gets every sound the way espeak writes it', () {
    for (final (from, to) in const [
      ('slˈipi', 'slˈiːpi'), ('ʃˌi', 'ʃˌiː'), ('hɜɹ', 'hɜː'), ('sˈɪstəɹ', 'sˈɪstɚ'), ('dˈA', 'dˈeɪ'), ('tˈIəɹd', 'tˈaɪɚd'), ('ˈWt', 'ˈaʊt'), ('bˈY', 'bˈɔɪ'), ('nˈO', 'nˈoʊ'), ('nˈQ', 'nˈəʊ'), //
      ('ʤˈʌst', 'dʒˈʌst'), ('wˈɑʧ', 'wˈɑːtʃ'), ('lˈɪtᵊl', 'lˈɪtəl'), ('bˈɛTɚ', 'bˈɛɾɚ'), ('fɔɹ', 'fɔːɹ'), ('θˈɔt', 'θˈɔːt'), ('jˈuz', 'jˈuːz'), ('fˈud', 'fˈuːd'), //
    ]) {
      expect(quickSounds(from), to, reason: from);
    }
    expect(quickSounds('ˈi ɔɪ ɔː ˈuː ju'), 'ˈiː ɔɪ ɔː ˈuː ju');
  });

  test('the word list of the app says the first sentences of Alice as they were checked', () {
    final words = Lexicon.parse(utf8.decode(gzip.decode(File('assets/voices/words-us.txt.gz').readAsBytesSync())));
    final text = File('../docs/specs/tools/alice.txt').readAsLinesSync(), sounds = File('../docs/specs/tools/alice-sounds.txt').readAsLinesSync();
    expect(text, hasLength(sounds.length));
    for (final (i, t) in text.indexed) {
      expect(words.say(t).sounds, sounds[i]);
    }
  });

  test('signs and numbers are read the way people say them, with a length for every word', () {
    final words = Lexicon.parse(utf8.decode(gzip.decode(File('assets/voices/words-us.txt.gz').readAsBytesSync())));
    for (final (text, said) in const [
      ('2 + 2 = 4', 'two plus two equals four'), ('9 - 4 = 5', 'nine minus four equals five'), ('It is -5 °C now.', 'It is minus five degrees celsius now.'), ('An angle of 90° is right.', 'An angle of ninety degrees is right.'), //
      ('Tom & Ann', 'Tom and Ann'), ('Come at 7:05 today', 'Come at seven oh five today'), ('Come at 10:30 today', 'Come at ten thirty today'), ('Come at 10:00 today', "Come at ten o'clock today"), ('Pages 3–5 and 7-9', 'Pages three to five and seven to nine'), //
      (r'He paid $5 million.', 'He paid five million dollars.'), ('It cost ₦5,000.', 'It cost five thousand naira.'), ('Room #12', 'Room number twelve'), ('Half is ½ or 1/2.', 'Half is one half or one half.'), ('25% of them', 'twenty five percent of them'), //
      ('m² and well-known', 'm squared and well known'), ('She was 5 - no, 6.', 'She was five - no, six.'), //
    ]) {
      final s = words.say(text);
      expect(s.sounds, words.say(said).sounds, reason: text);
      expect(s.weights, hasLength(wordsOf(text).length), reason: text);
    }
  });

  test('Worldwide gets the signs as words, in English only', () {
    expect(worldText('It is -5 °C, 2 + 2 = 4 and mc² cost ₦5,000.', 'en'), 'It is minus 5 degrees Celsius, 2 plus 2 equals 4 and mc squared cost 5,000 naira.');
    expect(worldText('Well-known, pages 3–5, 90° - no.', 'en'), 'Well-known, pages 3 to 5, 90 degrees - no.');
    expect(worldText('Es sind -5 °C.', 'de'), 'Es sind -5 °C.');
  });

  test('Quick gets whole sentences only, and nothing before the first word', () {
    for (final (from, to) in const [
      ('tʃˈæptɚ wˈʌn', 'tʃˈæptɚ wˈʌn.'), ('wˈaɪ?', 'wˈaɪ?.'), ('“stˈɑːp!”', '“stˈɑːp!”.'), ('nˈoʊ.', 'nˈoʊ.'), ('“nˈoʊ.”', '“nˈoʊ.”'), ('—ˈoʊ, dˈɪɹ', 'ˈoʊ, dˈɪɹ.'), ('wˈɛl—ˈoʊ.', 'wˈɛl, ˈoʊ.'), ('…ænd', 'ænd.'), //
    ]) {
      expect(quickEnd(from), to, reason: from);
    }
    final part = 'ænd sˈoʊ ' * 12;
    expect(quickEnd('$part,'), '$part,', reason: 'a part of a long sentence goes on');
    expect(quickEnd('$part!'), '$part!.');
  });

  test('voices have names of their own, and even numbers of Quick are men', () {
    expect(madeVoices.map((v) => v.id).toSet(), hasLength(madeVoices.length));
    expect(madeVoices.map((v) => v.name).toSet(), hasLength(madeVoices.length));
    expect([for (final v in quickVoices) v.name], ['Tobi', 'Ada', 'Femi', 'Zuri', 'Musa', 'Amara', 'Leo', 'Nia']);
    expect([for (final v in quickVoices) v.sid], [0, 1, 2, 3, 4, 5, 6, 7]);
  });
}
