import 'package:all4one/audio/sentences.dart';
import 'package:all4one/formats/html_doc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('splits sentences and keeps their places', () {
    final doc = parseHtmlSection('<h2>Chapter I</h2><p>Mr. Bennet was away. “Is it so?” she asked. “It is!” It cost 3.50 then… and more. J. R. Hale left.</p><p>One; two.</p>');
    final s = sentencesOf(doc);
    expect(s.map((x) => x.text), ['Chapter I', 'Mr. Bennet was away.', '“Is it so?” she asked.', '“It is!”', 'It cost 3.50 then… and more.', 'J. R. Hale left.', 'One; two.']);
    for (final x in s) {
      expect(doc.textBetween(x.from, x.to), x.text);
    }
  });

  test('pauses heard in the recording pull the words into place', () {
    const t = 'Whenever I wake, I listen.';
    final w = timeWords(t, 3000, const [(0, 200), (1200, 1900), (2800, 3000)]);
    expect(w.length, 5);
    expect(w.first.start, 200);
    expect(w[2].end, 1200);
    expect(w[3].start, 1900);
    expect(w.last.end, 2800);
  });
}
