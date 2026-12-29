import 'dart:convert';
import 'dart:io';

import 'package:all4one/audio/say.dart';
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

  test('voices have names of their own, and even numbers of Quick are men', () {
    expect(madeVoices.map((v) => v.id).toSet(), hasLength(madeVoices.length));
    expect(madeVoices.map((v) => v.name).toSet(), hasLength(madeVoices.length));
    expect([for (final v in quickVoices) v.name], ['Tobi', 'Ada', 'Femi', 'Zuri', 'Musa', 'Amara', 'Leo', 'Nia']);
    expect([for (final v in quickVoices) v.sid], [0, 1, 2, 3, 4, 5, 6, 7]);
  });
}
