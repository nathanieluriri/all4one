import 'package:all4one/audio/phrases.dart';
import 'package:all4one/audio/read_along.dart';
import 'package:all4one/buddy/buddy.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Lyrics _lyrics(String text, {Map<int, int> pauses = const {}}) {
  final words = <SungWord>[];
  var at = 0;
  for (final (i, m) in RegExp(r'\S+').allMatches(text).indexed) {
    words.add(SungWord(0, m.start, m.end, at, at + 300));
    at += 300 + (pauses[i] ?? 40);
  }
  return Lyrics([text], words, exact: true, fromEbook: false);
}

void main() {
  test('walks to the word, jumps to the next line and rests when paused', () {
    for (final s in Species.values) {
      final w = Walker(s)..size = 48;
      w.place(const Offset(20, 100));
      for (var i = 0; i < 120; i++) {
        w.step(1 / 60, Offset(20 + i * 1.5, 100));
      }
      expect((w.at.dx - 200).abs(), lessThan(40));
      w.step(1 / 60, const Offset(20, 140));
      expect(w.hopping, isTrue);
      for (var i = 0; i < 90; i++) {
        w.step(1 / 60, const Offset(20, 140), awake: false);
      }
      expect(w.at, const Offset(20, 140));
      expect(w.resting, isTrue);
    }
  });

  testWidgets('every buddy has its pictures', (t) async {
    await t.runAsync(() async {
      for (final s in Species.values) {
        final b = await BuddySheet.load(s);
        for (final k in ['walk', 'idle', 'listen', 'air', 'sleep', 'turn']) {
          expect(b.count(k), greaterThan(3), reason: '$s $k');
        }
      }
    });
  });

  test('lines break where a reader breathes', () {
    List<String> cut(Lyrics l) => [for (final p in phrasesOf(l)) p.text];
    expect(cut(_lyrics('Call me Ishmael. Some years ago, never mind how long precisely, having little or no money in my purse, I thought I would sail about a little.')), [
      'Call me Ishmael.',
      'Some years ago, never mind how long precisely,',
      'having little or no money in my purse,',
      'I thought I would sail about a little.',
    ]);
    expect(cut(_lyrics('the wind was cold and nobody spoke', pauses: {3: 1200})), ['the wind was cold', 'and nobody spoke']);
    for (final p in phrasesOf(_lyrics('one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen'))) {
      expect(p.text.length, lessThan(73));
      expect(p.text.substring(p.spots.first.$1, p.spots.first.$2), isNot(contains(' ')));
    }
    final narrow = phrasesOf(_lyrics('However little known the feelings or views of such a man may be on his first entering a neighbourhood'), most: 260, wide: (t) => t.length * 10);
    expect([for (final p in narrow) p.text], everyElement(hasLength(lessThan(27))));
    expect(narrow.length, lessThan(7));
  });
}
