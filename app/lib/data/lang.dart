import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The texts of the app, one file per language in assets/lang.
abstract final class Lang {
  /// Every language by its own name.
  static const names = {
    'en': 'English', 'pcm': 'Naijá', 'yo': 'Yorùbá', 'ig': 'Igbo', 'ha': 'Hausa', 'sw': 'Kiswahili', //
    'fr': 'Français', 'es': 'Español', 'pt': 'Português (Brasil)', 'de': 'Deutsch', 'id': 'Bahasa Indonesia', 'ja': '日本語',
  };
  static final _books = <String, Map<String, dynamic>>{};
  static String code = 'en', _next = 'en';

  /// The one this device speaks, or English.
  static String get device => WidgetsBinding.instance.platformDispatcher.locales.map((l) => l.languageCode).firstWhere(names.containsKey, orElse: () => 'en');

  static void put(String code, String json) => _books[code] = jsonDecode(json) as Map<String, dynamic>;

  /// Speaks [lang] from now on, on every page that is open.
  static Future<void> use(String lang) async {
    final to = _next = names.containsKey(lang) ? lang : 'en';
    for (final c in {'en', to}) {
      if (_books.containsKey(c)) continue;
      try {
        put(c, await rootBundle.loadString('assets/lang/$c.json', cache: false));
      } on FlutterError {
        // Not translated yet: all of it is English.
        put(c, '{}');
      }
    }
    // Another one was picked while this was read.
    if (code == to || _next != to) return;
    code = to;
    void visit(Element e) {
      e.markNeedsBuild();
      e.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  }

  /// Whether [n] things take the text for one.
  static bool _single(int n) => switch (code) { 'ja' || 'id' || 'yo' || 'ig' => false, 'fr' || 'pt' => n == 0 || n == 1, _ => n == 1 };
}

/// The text called [key]. {n} in it becomes with['n'], and a text with "one" and "other" goes by that number.
String t(String key, [Map<String, Object> fill = const {}]) {
  final x = Lang._books[Lang.code]?[key] ?? Lang._books['en']?[key];
  assert(x != null, 'No text called $key');
  var s = switch (x) {
    final String s => s,
    {'other': final String other} => fill['n'] is int && Lang._single(fill['n']! as int) ? x['one'] as String? ?? other : other,
    _ => key,
  };
  if (fill.isNotEmpty) s = s.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => '${fill[m[1]] ?? m[0]}');
  return s;
}
