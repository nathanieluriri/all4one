import 'dart:io';
import 'dart:math';

import '../data/lang.dart';
import '../data/models.dart';
import '../data/settings.dart';
import '../reader/document.dart';
import 'language.dart';
import 'packs.dart';
import 'voices.dart';

/// Who reads a book. [offerWorld] when Worldwide would read it properly and isn't
/// here, and [note] when the voice doesn't speak the language of the book.
typedef Choice = ({Voice? voice, String lang, bool offerWorld, String? note});

String wrongLanguage(Voice v, String lang) => t('voice.wrongLanguage', {'voice': v.name, 'language': languageName(lang)});

/// Decides which voice reads what.
class VoiceChoice {
  VoiceChoice(this.settings, this.packs, {Future<List<Voice>> Function()? system, Future<Voice?> Function(String lang)? speaking, bool? phone})
      : _system = system ?? SystemVoices.all,
        _speaking = speaking ?? SystemVoices.speaking,
        phone = phone ?? Platform.isAndroid;
  final Settings settings;
  final PackStore packs;
  final Future<List<Voice>> Function() _system;
  final Future<Voice?> Function(String lang) _speaking;
  final bool phone;

  bool ready(Engine e) => e.pack != null && packs.ready(e.pack!);

  /// The one that is offered first on this device.
  Engine get first => phone ? Engine.quick : Engine.natural;

  double? _rate(Engine e) => (settings.raw('voiceSpeed.${e.pack!.id}') as num?)?.toDouble();

  /// Even the lightest voice is slower than speech here.
  bool get tooSlow => (_rate(Engine.quick) ?? 9) < 1;

  /// The voice called [id], if it is here.
  Future<Voice?> byId(String? id) async => id == null ? null : madeVoices.where((v) => v.id == id && ready(v.engine)).firstOrNull ?? (id.startsWith('sys:') ? (await _system()).where((v) => v.id == id).firstOrNull : null);

  /// The voice for English, or null when nothing on this device can speak.
  Future<Voice?> english() async {
    final want = settings.voice, system = await _system();
    if (want != null && want.startsWith('sys:')) {
      if (system.where((v) => v.id == want).firstOrNull case final v?) return v;
    }
    if (tooSlow && settings.systemVoiceOnSlow && system.isNotEmpty) return _english(system);
    if (madeVoices.where((v) => v.id == want && ready(v.engine)).firstOrNull case final v?) return v;
    for (final e in {first, Engine.quick, Engine.natural, Engine.world}) {
      if (ready(e)) return voicesOf(e).first;
    }
    return system.isEmpty ? null : _english(system);
  }

  static Voice _english(List<Voice> all) => all.where((v) => v.speaks('en')).firstOrNull ?? all.first;

  Future<Choice> forLanguage(String? code) async {
    final lang = code ?? 'en', own = await english();
    if (lang == 'en') return (voice: own, lang: lang, offerWorld: false, note: null);
    final spoken = worldLanguages.contains(lang);
    if (spoken && ready(Engine.world)) {
      final want = own?.engine == Engine.world ? own!.id : settings.raw('worldVoice');
      return (voice: voicesOf(Engine.world).firstWhere((v) => v.id == want, orElse: () => voicesOf(Engine.world).first), lang: lang, offerWorld: false, note: null);
    }
    if (await _speaking(lang) case final v?) return (voice: v, lang: lang, offerWorld: false, note: null);
    return (
      voice: own,
      lang: lang,
      offerWorld: spoken,
      note: own == null || spoken ? null : wrongLanguage(own, lang),
    );
  }

  /// Readers of older versions who have Natural keep it. Called once at the start.
  void upgrade() {
    if (settings.raw('voicesFrom') != null) return;
    if (settings.voice == null && ready(Engine.natural)) settings.note('voice', naturalVoices.first.id);
    settings.note('voicesFrom', 3);
  }
}

/// The language of [book]: what it says, or else what its first pages look like.
Future<String?> languageOf(Item book, Document d) async {
  if (languageCode(book.language) case final code?) return code;
  if (book.extra['guessed'] case final String code) return code.isEmpty ? null : code;
  final text = StringBuffer();
  for (var s = 0; s < d.sections && s < 12 && text.length < 6000; s++) {
    for (final b in (await d.doc(s)).blocks) {
      text.write('${b.text}\n');
    }
  }
  final code = guessLanguage(text.toString().substring(0, min(12000, text.length)));
  book.extra['guessed'] = code ?? '';
  return code;
}
