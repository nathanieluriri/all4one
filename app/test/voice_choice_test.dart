import 'dart:io';

import 'package:all4one/audio/packs.dart';
import 'package:all4one/audio/voice_choice.dart';
import 'package:all4one/audio/voices.dart';
import 'package:all4one/data/db.dart';
import 'package:all4one/data/settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory dir;
  late Settings set;
  late PackStore packs;
  const espeak = Voice('sys:en-us', 'espeak US', 'Built in', lang: 'en-US'), marie = Voice('sys:fr', 'Marie', 'Built in', lang: 'fr-FR');

  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4choice');
    set = Settings(Store(':memory:'));
    packs = PackStore(dir.path);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  void install(Engine e) {
    for (final f in [...e.pack!.files, 'done']) {
      File(p.join(packs.dir(e.pack!), f))
        ..createSync(recursive: true)
        ..writeAsStringSync('x');
    }
  }

  VoiceChoice choice({bool phone = true, List<Voice> system = const [espeak], bool french = false}) =>
      VoiceChoice(set, packs, phone: phone, system: () async => system, speaking: (lang) async => french && lang == 'fr' ? marie : null);

  test('Quick is first on phones, Natural on computers', () async {
    expect((choice().first, choice(phone: false).first), (Engine.quick, Engine.natural));
    install(Engine.quick);
    install(Engine.natural);
    expect((await choice().english())!.name, 'Tobi');
    expect((await choice(phone: false).english())!.name, 'Heart');
  });

  test('without any pack the system speaks, or nobody', () async {
    expect((await choice(system: const [marie, espeak]).english())!.id, espeak.id);
    expect(await choice(system: const []).english(), isNull);
  });

  test('readers who have Natural keep it, on their first start of this version only', () async {
    install(Engine.natural);
    choice().upgrade();
    expect(set.voice, 'af_heart');
    install(Engine.quick);
    expect((await choice().english())!.name, 'Heart');
  });

  test('a voice that was picked stays, also a built-in one', () async {
    install(Engine.natural);
    set.set('voice', 'bm_george');
    choice().upgrade();
    expect((await choice().english())!.name, 'George');
    set.set('voice', 'sys:en-us');
    expect((await choice().english())!.name, 'espeak US');
  });

  test('a new reader who gets Natural later is not moved to it', () async {
    choice().upgrade();
    install(Engine.quick);
    install(Engine.natural);
    choice().upgrade();
    expect(set.voice, isNull);
    expect((await choice().english())!.name, 'Tobi');
  });

  test('a slow phone never changes the voice by itself', () async {
    install(Engine.quick);
    set.note('voiceSpeed.kitten', .7);
    expect((await choice().english())!.name, 'Tobi');
    expect(choice().tooSlow, isTrue);
    set.set('systemVoiceOnSlow', true);
    expect((await choice().english())!.name, 'espeak US');
    set.note('voiceSpeed.kitten', 1.4);
    expect((await choice().english())!.name, 'Tobi');
  });

  test('other languages: Worldwide, then a system voice, then an offer, then a note', () async {
    install(Engine.quick);
    var c = await choice().forLanguage('fr');
    expect((c.voice!.name, c.offerWorld, c.note), ('Tobi', true, null));
    c = await choice(french: true).forLanguage('fr');
    expect((c.voice!.name, c.offerWorld), ('Marie', false));
    install(Engine.world);
    c = await choice(french: true).forLanguage('fr');
    expect((c.voice!.name, c.lang, c.offerWorld), ('Lina', 'fr', false));
    set.set('worldVoice', 'w_luca');
    expect((await choice().forLanguage('de')).voice!.name, 'Luca');
    c = await choice().forLanguage('yo');
    expect((c.voice!.name, c.offerWorld, c.note), ('Tobi', false, 'Tobi doesn\'t speak Yoruba, so some words will sound wrong.'));
    c = await choice().forLanguage(null);
    expect((c.voice!.name, c.lang, c.note), ('Tobi', 'en', null));
    set.set('voice', 'w_kofi');
    expect((await choice().forLanguage('en')).voice!.name, 'Kofi');
    expect((await choice().forLanguage('it')).voice!.name, 'Kofi');
  });
}
