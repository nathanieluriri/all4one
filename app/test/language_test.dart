import 'package:all4one/audio/language.dart';
import 'package:flutter_test/flutter_test.dart';

/// The first lines of books that belong to everybody, and of the declaration of
/// human rights.
const _texts = {
  'en': 'It was the best of times, it was the worst of times, it was the age of wisdom, it was the age of foolishness, it was the epoch of belief, it was the epoch of incredulity.',
  'fr': 'Longtemps, je me suis couché de bonne heure. Parfois, à peine ma bougie éteinte, mes yeux se fermaient si vite que je n\'avais pas le temps de me dire que je m\'endors.',
  'es': 'En un lugar de la Mancha, de cuyo nombre no quiero acordarme, no ha mucho tiempo que vivía un hidalgo de los de lanza en astillero, adarga antigua, rocín flaco y galgo corredor.',
  'pt': 'Algum tempo hesitei se devia abrir estas memórias pelo princípio ou pelo fim, isto é, se poria em primeiro lugar o meu nascimento ou a minha morte. O uso vulgar é que se comece pelo nascimento.',
  'it': 'Nel mezzo del cammin di nostra vita mi ritrovai per una selva oscura, che la diritta via era smarrita. Quel ramo del lago di Como, che volge a mezzogiorno, tra due catene non interrotte di monti.',
  'de': 'Als Gregor Samsa eines Morgens aus unruhigen Träumen erwachte, fand er sich in seinem Bett zu einem ungeheueren Ungeziefer verwandelt. Er lag auf dem Rücken und sah, wenn er den Kopf ein wenig hob, den Bauch.',
  'nl': 'Alle mensen worden vrij en gelijk in waardigheid en rechten geboren. Zij zijn begiftigd met verstand en geweten, en behoren zich jegens elkander in een geest van broederschap te gedragen. Het is niet voor een ander.',
  'sv': 'Alla människor är födda fria och lika i värde och rättigheter. De har utrustats med förnuft och samvete och bör handla gentemot varandra i en anda av broderskap. Det var en gång en man som inte hade något att göra.',
  'pl': 'Wszyscy ludzie rodzą się wolni i równi pod względem swej godności i swych praw. Są oni obdarzeni rozumem i sumieniem i powinni postępować wobec innych w duchu braterstwa. To nie jest tak, że się na to patrzy.',
  'id': 'Semua orang dilahirkan merdeka dan mempunyai martabat dan hak-hak yang sama. Mereka dikaruniai akal dan hati nurani dan hendaknya bergaul satu sama lain dalam persaudaraan. Ini tidak ada yang bisa untuk itu.',
  'sw': 'Watu wote wamezaliwa huru, hadhi na haki zao ni sawa. Wote wamejaliwa akili na dhamiri, hivyo yapasa watendeane kindugu. Mtu huyu alikuwa na watu wake katika nyumba ya baba yake kwa muda.',
  'tr': 'Bütün insanlar hür, haysiyet ve haklar bakımından eşit doğarlar. Akıl ve vicdana sahiptirler ve birbirlerine karşı kardeşlik zihniyeti ile hareket etmelidirler. Bu çok daha iyi bir şey ama ne var ki o da değil.',
  'vi': 'Tất cả mọi người sinh ra đều được tự do và bình đẳng về nhân phẩm và quyền lợi. Mọi con người đều được tạo hoá ban cho lý trí và lương tâm và cần phải đối xử với nhau trong tình anh em. Tôi không có một người.',
  'ru': 'Все счастливые семьи похожи друг на друга, каждая несчастливая семья несчастлива по-своему. Всё смешалось в доме Облонских. Жена узнала, что муж был в связи с бывшею в их доме француженкою.',
  'uk': 'Всі люди народжуються вільними і рівними у своїй гідності та правах. Вони наділені розумом і совістю і повинні діяти у відношенні один до одного в дусі братерства.',
  'el': 'Όλοι οι άνθρωποι γεννιούνται ελεύθεροι και ίσοι στην αξιοπρέπεια και τα δικαιώματα. Είναι προικισμένοι με λογική και συνείδηση.',
  'ja': '吾輩は猫である。名前はまだ無い。どこで生れたかとんと見当がつかぬ。何でも薄暗いじめじめした所でニャーニャー泣いていた事だけは記憶している。',
  'ar': 'يولد جميع الناس أحرارا متساوين في الكرامة والحقوق. وقد وهبوا عقلا وضميرا وعليهم أن يعامل بعضهم بعضا بروح الإخاء.',
};

void main() {
  test('what books say about their language is understood', () {
    for (final (said, code) in const [('en', 'en'), ('en-GB', 'en'), ('EN_us', 'en'), ('eng', 'en'), ('English', 'en'), ('fre', 'fr'), ('fra', 'fr'), ('German', 'de'), ('pt-BR', 'pt'), ('Nigerian Pidgin', 'pcm'), ('nb-NO', 'no'), ('gl', 'gl')]) {
      expect(languageCode(said), code, reason: said);
    }
    for (final said in const [null, '', ' ', 'und', 'unknown', 'mul']) {
      expect(languageCode(said), isNull, reason: said);
    }
  });

  for (final e in _texts.entries) {
    test('a few lines of ${languageName(e.key)} are recognised', () => expect(guessLanguage(e.value), e.key));
  }

  test('it says nothing when it can not know', () {
    for (final t in const ['', '1984', 'Chapter 1', 'Blah blub gromp frobnicate quux wibble zork plugh xyzzy grault garply waldo fred thud corge']) {
      expect(guessLanguage(t), isNull, reason: t);
    }
  });
}
