import '../data/lang.dart';
/// The languages that Worldwide speaks.
const worldLanguages = {
  'en', 'ko', 'ja', 'ar', 'bg', 'cs', 'da', 'de', 'el', 'es', 'et', 'fi', 'fr', 'hi', 'hr', 'hu', 'id', 'it', 'lt', 'lv', 'nl', 'pl', 'pt', 'ro', 'ru', 'sk', 'sl', 'sv', 'tr', 'uk', 'vi', //
};

/// Code, English name, the longer codes that books use.
const _names = {
  'en': ('English', 'eng'), 'ko': ('Korean', 'kor'), 'ja': ('Japanese', 'jpn'), 'ar': ('Arabic', 'ara'), 'bg': ('Bulgarian', 'bul'), 'cs': ('Czech', 'ces cze'), 'da': ('Danish', 'dan'), 'de': ('German', 'deu ger'), //
  'el': ('Greek', 'ell gre'), 'es': ('Spanish', 'spa'), 'et': ('Estonian', 'est'), 'fi': ('Finnish', 'fin'), 'fr': ('French', 'fra fre'), 'hi': ('Hindi', 'hin'), 'hr': ('Croatian', 'hrv'), 'hu': ('Hungarian', 'hun'), //
  'id': ('Indonesian', 'ind'), 'it': ('Italian', 'ita'), 'lt': ('Lithuanian', 'lit'), 'lv': ('Latvian', 'lav'), 'nl': ('Dutch', 'nld dut'), 'pl': ('Polish', 'pol'), 'pt': ('Portuguese', 'por'), 'ro': ('Romanian', 'ron rum'), //
  'ru': ('Russian', 'rus'), 'sk': ('Slovak', 'slk slo'), 'sl': ('Slovenian', 'slv'), 'sv': ('Swedish', 'swe'), 'tr': ('Turkish', 'tur'), 'uk': ('Ukrainian', 'ukr'), 'vi': ('Vietnamese', 'vie'), //
  'yo': ('Yoruba', 'yor'), 'ig': ('Igbo', 'ibo'), 'ha': ('Hausa', 'hau'), 'sw': ('Swahili', 'swa swh'), 'pcm': ('Nigerian Pidgin', 'pcm'), 'zh': ('Chinese', 'zho chi'), 'he': ('Hebrew', 'heb'), 'fa': ('Persian', 'fas per'), //
  'la': ('Latin', 'lat'), 'no': ('Norwegian', 'nor nob nno nb nn'), 'ca': ('Catalan', 'cat'), 'th': ('Thai', 'tha'), 'sr': ('Serbian', 'srp'), 'eo': ('Esperanto', 'epo'), 'ga': ('Irish', 'gle'), 'cy': ('Welsh', 'cym wel'), //
};

/// In the language of the app.
String languageName(String code) => _names.containsKey(code) ? t('voice.language.$code') : code;

/// The short code of what a book says its language is, like "en-GB", "fre" or
/// "German". Null when it says nothing useful.
String? languageCode(String? said) {
  final s = (said ?? '').trim().toLowerCase();
  if (s.isEmpty) return null;
  final first = s.split(RegExp('[-_ ,;]')).first;
  if (_names.containsKey(first)) return first;
  for (final e in _names.entries) {
    if (e.value.$2.split(' ').contains(first) || e.value.$1.toLowerCase() == s || e.value.$1.toLowerCase() == first) return e.key;
  }
  return RegExp(r'^[a-z]{2}$').hasMatch(first) && first != 'un' ? first : null;
}

/// Words that turn up in every few sentences.
const _common = {
  'en': 'the and of to a in that was he it his is with as for had you not be her on at by which have or from this him but',
  'fr': 'le la les de des et un une du en que qui est dans il elle ne pas pour sur se au avec ce son sa mais je vous nous',
  'es': 'el la los las de que y en un una por con no se su para como más pero al lo del era le había sus muy él',
  'pt': 'o a os as de que e do da em um uma não se com por para mais como mas ao dos das ele ela era seu sua foi à',
  'it': 'il la le di che e un una in non per con si da del della al è sono ma come lo gli era più nel dei anche suo',
  'de': 'der die das und in zu den mit von ist nicht ein eine er sie es ich auf für dem sich war im des auch als an',
  'nl': 'de het een en van in is dat op te zijn met voor niet hij was aan er ook maar als om zij haar bij had ik',
  'da': 'og i at det en den til er som på de med han af for ikke der var mig sig men et har jeg hun havde',
  'sv': 'och i att det en som på är av för med den till inte han ett var jag de om hon hade sig så men från',
  'no': 'og i det en at er som på de med han av for ikke var meg seg men et har jeg hun hadde til fra om',
  'fi': 'ja on ei se että hän oli mutta kun ne niin kuin joka tämä mitä olen minä sitä ollut sen hänen vain nyt',
  'et': 'ja on ei et see ta oli ma kui aga ka mis nii siis oma ning seda või olid tema minu nagu veel',
  'lv': 'un ir ka uz no ar par tas bet viņš viņa nav bija kas kā lai es arī pie tā to gan vai jau',
  'lt': 'ir yra kad į iš su tai bet jis ji ne buvo kaip o ant per savo jo aš taip dar apie tik jau',
  'pl': 'i w się na nie z że to do jest jak o ale po co za był go tak od przez już jego był była tylko',
  'cs': 'a se v na je že to s z do byl jako o ale by jsem jeho už k jen ve pro tak když nebo která',
  'sk': 'a sa v na je že to s z do bol ako o ale by som jeho už k len vo pre tak keď alebo ktorá',
  'sl': 'in je v na se da so za ne z ki pa bi s po kot tudi ali jo bil ga tako kaj sem še njegov',
  'hr': 'i je u se na da su za ne od s a kao što ali bio ga to iz sam nije bi koji samo još njegov',
  'hu': 'a az és hogy nem is egy volt de ez mint csak még azt ha már meg el van kell én ő vagy mert',
  'ro': 'și de la în a cu pe nu că o un din se care este mai să pentru dar ce lui era au fi sau',
  'tr': 've bir bu da de için ne o ile çok gibi daha ama var ben sen kadar değil olan sonra dedi onun her',
  'vi': 'và của là có không một cho được người những trong với đã này khi các anh tôi cũng như đó ông thì',
  'id': 'yang dan di itu dengan untuk tidak ini dari dalam akan pada juga ke karena saya ia ada mereka sudah aku bisa',
  'sw': 'na ya wa kwa ni katika la za kuwa hii huo yake alikuwa hiyo lakini sana kama cha watu wake yao mtu',
  'yo': 'ni ti ó sì àti wọn náà pé kí fún lati ṣe jẹ mo bá nínú rẹ̀ kò yìí sí láti àwọn',
  'ig': 'na nke ya ka ọ bụ ndị ha onye m gị n ma ihe ahụ mgbe maka site so nwere dị',
  'ha': 'da ya a na ta ne ba shi ce don wannan ga su mai yi kuma cewa in ko sai wani daga',
};
final _sets = {for (final e in _common.entries) e.key: e.value.split(' ').toSet()};

/// Guesses the language of a text from its letters and its commonest words. Null
/// when it can't tell.
String? guessLanguage(String text) {
  final t = text.toLowerCase();
  int count(String of) => RegExp('[$of]', unicode: true).allMatches(t).length;
  final letters = RegExp(r'\p{L}', unicode: true).allMatches(t).length;
  if (letters < 40) return null;
  bool most(String of) => count(of) > letters * .4;
  if (count('\u3040-\u30FF') > letters * .1) return 'ja';
  if (most('\uAC00-\uD7AF')) return 'ko';
  if (most('\u4E00-\u9FFF')) return 'zh';
  if (most('\u0370-\u03FF')) return 'el';
  if (most('\u0590-\u05FF')) return 'he';
  if (most('\u0600-\u06FF')) return count('پچژگ') > letters * .01 ? 'fa' : 'ar';
  if (most('\u0900-\u097F')) return 'hi';
  if (most('\u0E00-\u0E7F')) return 'th';
  if (most('\u0400-\u04FF')) return count('іїєґ') > letters * .01 ? 'uk' : count('ыэё') > letters * .005 ? 'ru' : 'bg';

  final words = [for (final m in RegExp(r'[\p{L}\p{M}]+', unicode: true).allMatches(t)) m[0]!];
  if (words.length < 12) return null;
  final hits = [for (final e in _sets.entries) (e.key, words.where(e.value.contains).length / words.length)]..sort((a, b) => b.$2.compareTo(a.$2));
  final (best, share) = hits.first;
  return share < .12 || share - hits[1].$2 < .02 ? null : best;
}
