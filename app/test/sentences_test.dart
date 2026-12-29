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

  List<String> of(String text, [String? lang]) {
    final doc = parseHtmlSection('<p>$text</p>'), all = sentencesOf(doc, lang);
    for (final x in all) {
      expect(doc.textBetween(x.from, x.to).trim(), x.text);
    }
    return [for (final x in all) x.text];
  }

  test('ends a sentence where the language does', () {
    expect(of('吾輩は猫である。名前はまだ無い。どこで生れた？　とんと見当がつかぬ！'), ['吾輩は猫である。', '名前はまだ無い。', 'どこで生れた？', 'とんと見当がつかぬ！']);
    expect(of('「行くよ！」と彼は言った。「はい。」「いいえ。」'), ['「行くよ！」と彼は言った。', '「はい。」', '「いいえ。」']);
    expect(of('सूरज निकला। हवा ठंडी थी।वह चला गया॥'), ['सूरज निकला।', 'हवा ठंडी थी।', 'वह चला गया॥']);
    expect(of('أين تذهب؟ إلى البيت. حسنا!'), ['أين تذهب؟', 'إلى البيت.', 'حسنا!']);
    expect(of('Er kam am 3. Mai nach Berlin. Im 19. Jahrhundert war Ludwig XIV. König, z. B. Dr. Faust. Ende.', 'de'),
        ['Er kam am 3. Mai nach Berlin.', 'Im 19. Jahrhundert war Ludwig XIV. König, z. B. Dr. Faust.', 'Ende.']);
    expect(of('She was 3. Mary was 4. Oh no. He said No. 7 was free.', 'en'), ['She was 3.', 'Mary was 4.', 'Oh no.', 'He said No. 7 was free.']);
    expect(of('« Où vas-tu ? » demanda sa mère. « Ici ! »'), ['« Où vas-tu ? » demanda sa mère.', '« Ici ! »']);
    expect(of('»Ja.« Er ging. »Nein!« „Doch.“ Gut.', 'de'), ['»Ja.«', 'Er ging.', '»Nein!«', '„Doch.“', 'Gut.']);
  });

  test('long text without spaces is cut between words, and nothing takes half a minute to say', () {
    const long = 'この書生というのは時々我々を捕えて煮て食うという話であるしかしその当時は何という考もなかったから別段恐しいとも思わなかったただ彼の掌に載せられてスーと持ち上げられた時何だかフワフワした感じがあったばかりである掌の上で少し落ちついて書生の顔を見たのがいわゆる人間というものの見始であろう。';
    final parts = of(long);
    expect(parts.join(), long);
    expect(parts.every((x) => x.length <= 106), isTrue, reason: '${parts.map((x) => x.length)}');
    for (final x in parts.take(parts.length - 1)) {
      expect(x, matches(RegExp(r'[\u3040-\u309f]$')), reason: 'a word ends there');
    }
    final word = 'supercalifragilistic' * 20;
    expect(of('A long $word and the rest.').where((x) => x.contains(word)), hasLength(1));
    expect(of('See https://example.com/${'one-more-part/' * 40} here.').every((x) => x.length <= 260), isTrue);
  });
}
