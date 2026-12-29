import 'words.dart';

/// The short words that stand on painted signs, by the key of their slot. They follow the app's language.
abstract final class Signs {
  /// Null: the language of the sound words.
  static String? code;

  static String of(String key) {
    final all = _all[key], at = Words.codes.indexOf(code ?? Words.code);
    return all == null ? '' : all.split('|')[at < 0 ? 0 : at];
  }

  static Iterable<String> get keys => _all.keys;

  // In the order of Words.codes: en, pcm, yo, ig, ha, sw, fr, es, pt, de, id, ja.
  static const _all = {
    'on': 'On|On|Tàn|Gbanye|Kunna|Washa|Allumé|Sí|Sim|An|Nyala|オン',
    'off': 'Off|Off|Pa|Gbanyụọ|Kashe|Zima|Éteint|No|Não|Aus|Mati|オフ',
    'launch': 'Launch|Launch|Gbéra|Malite|Tashi|Rusha|Lancement|Lanzar|Lançar|Start|Luncurkan|発進',
    'dial': 'Power|Power|Agbára|Ike|Ƙarfi|Nguvu|Puissance|Potencia|Potência|Leistung|Daya|出力',
    'checklist': 'Checks|Check am|Àyẹ̀wò|Nlele|Dubawa|Ukaguzi|Contrôles|Revisión|Verificação|Prüfung|Periksa|点検',
    'lock': 'Lock|Lock|Tì|Mkpọchi|Kulle|Kufuli|Verrou|Cierre|Trava|Sperre|Kunci|安全',
    'mode': 'Mode|Mode|Ipò|Ọnọdụ|Yanayi|Hali|Mode|Modo|Modo|Modus|Mode|モード',
    'alert': 'Alert|Alert|Ìkìlọ̀|Ọkwa|Gargaɗi|Tahadhari|Alerte|Alerta|Alerta|Alarm|Peringatan|警報',
    'tabs': 'Screens|Screens|Ìbòjú|Ihuenyo|Allo|Skrini|Écrans|Pantallas|Telas|Monitore|Layar|画面',
    'agent': 'Voice|Voice|Ohùn|Olu|Murya|Sauti|Voix|Voz|Voz|Stimme|Suara|音声',
    'loading': 'Loading|E dey load|Ń gbé wọlé|Na-ebu|Ana lodawa|Inapakia|Chargement|Cargando|Carregando|Lädt|Memuat|読込中',
    'stepper': 'Time|Time|Àkókò|Oge|Lokaci|Muda|Temps|Tiempo|Tempo|Zeit|Waktu|時間',
    'input': 'Name|Name|Orúkọ|Aha|Suna|Jina|Nom|Nombre|Nome|Name|Nama|名前',
    'caution': 'Caution|Shine eye|Ṣọ́ra|Kpachara anya|Hankali|Tahadhari|Attention|Atención|Atenção|Achtung|Awas|注意',
    'danger': 'Danger|Danger|Ewu|Ihe egwu|Haɗari|Hatari|Danger|Peligro|Perigo|Gefahr|Bahaya|危険',
    'least': 'Min|Min|Min|Min|Min|Min|Min|Mín|Mín|Min|Min|最小',
    'most': 'Max|Max|Max|Max|Max|Max|Max|Máx|Máx|Max|Maks|最大',
    'left': 'Lock|Lock|Tì|Mechie|Rufe|Funga|Fermé|Cerrado|Fechado|Zu|Kunci|施錠',
    'right': 'Open|Open|Ṣí|Mepee|Buɗe|Fungua|Ouvert|Abierto|Aberto|Auf|Buka|解錠',
    'safe': 'Safe|Safe|Ààbò|Nchekwa|Lafiya|Salama|Sûr|Seguro|Seguro|Sicher|Aman|安全',
    'hold': 'Hold|Hold am|Dì í mú|Jide ya|Riƙe|Shikilia|Maintenir|Mantén|Segure|Halten|Tahan|長押し',
    'stopped': 'Stopped. Nothing happened.|E don stop. Nothing happen.|Ó dúró. Ohunkóhun kò ṣẹlẹ̀.|Ọ kwụsịrị. Ọ nweghị ihe mere.|An tsaya. Babu abin da ya faru.|Imesimama. Hakuna kilichotokea.|Arrêté. Rien ne s’est passé.|Detenido. No ha pasado nada.|Parado. Nada aconteceu.|Angehalten. Nichts ist passiert.|Berhenti. Tidak ada yang terjadi.|中止しました。何も起きていません。',
    'ready': 'Ready|E don ready|Ó tán|Ọ dịla|A shirye|Tayari|Prêt|Listo|Pronto|Fertig|Siap|完了',
  };
}
