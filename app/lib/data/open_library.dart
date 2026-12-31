import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../audio/language.dart' show languageCode;
import 'lang.dart';
import 'models.dart';

class Found {
  Found({this.title, this.author, this.year, this.series, this.language, this.description, this.tags = const [], this.coverId});
  final String? title, author, series, language, description;
  final int? year, coverId;
  final List<String> tags;
}

/// The languages whose names are in the texts of the app.
const _named = {
  'en', 'ko', 'ja', 'ar', 'bg', 'cs', 'da', 'de', 'el', 'es', 'et', 'fi', 'fr', 'hi', 'hr', 'hu', 'id', 'it', 'lt', 'lv', 'nl', 'pl', 'pt', 'ro', //
  'ru', 'sk', 'sl', 'sv', 'tr', 'uk', 'vi', 'yo', 'ig', 'ha', 'sw', 'pcm', 'zh', 'he', 'fa', 'la', 'no', 'ca', 'th', 'sr', 'eo', 'ga', 'cy', 'grc', //
};

String? _code(String said) {
  final code = const {'grc', 'ancient greek'}.contains(said.trim().toLowerCase()) ? 'grc' : languageCode(said);
  return _named.contains(code) ? code : null;
}

/// What a book says its language is, like "en-GB", "fre" or "German", in the words of the reader.
String? languageName(String? said) {
  if (said == null || said.isEmpty) return null;
  final code = _code(said);
  return code == null ? said : t('fmt.language.$code');
}

/// The code of a language that the reader typed, or the words as they are.
String languageId(String typed) => _named.where((c) => t('fmt.language.$c').toLowerCase() == typed.toLowerCase()).firstOrNull ?? _code(typed) ?? typed;

Future<Object?> getJson(Uri uri) async => jsonDecode(utf8.decode(await getBytes(uri)));

Future<Uint8List> getBytes(Uri uri) async {
  final http = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  try {
    final req = await http.getUrl(uri);
    req.headers.set(HttpHeaders.userAgentHeader, 'one4all-reader');
    final res = await req.close().timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw HttpException('status ${res.statusCode}', uri: uri);
    final out = BytesBuilder();
    await for (final part in res) {
      out.add(part);
    }
    return out.takeBytes();
  } finally {
    http.close();
  }
}

/// Asks openlibrary.org about a title and its author. Nothing else is sent.
Future<Found?> lookUp(Item item) async {
  final title = item.title.split(RegExp(r'[;:(]')).first.trim();
  final data = await getJson(
    Uri.https('openlibrary.org', '/search.json', {
      'title': title,
      if (item.author.isNotEmpty) 'author': item.author.split(',').first,
      'limit': '5',
      'fields': 'key,title,author_name,first_publish_year,language,subject,cover_i,edition_count,series',
    }),
  );
  final docs = ((data! as Map)['docs'] as List).cast<Map<String, dynamic>>();
  if (docs.isEmpty) return null;
  docs.sort((a, b) => ((b['edition_count'] as int?) ?? 0) - ((a['edition_count'] as int?) ?? 0));
  final d = docs.first;
  String? about;
  try {
    final work = await getJson(Uri.https('openlibrary.org', '${d['key']}.json')) as Map<String, dynamic>?;
    final v = work?['description'];
    about = (v is Map ? v['value'] : v) as String?;
  } on Object {
    about = null;
  }
  final langs = (d['language'] as List?)?.cast<String>() ?? const [];
  final lang = langs.contains('eng') ? 'eng' : langs.firstOrNull;
  final clean = RegExp(r'^[A-Z][a-z]+( [a-z]+)?$');
  return Found(
    title: d['title'] as String?,
    author: (d['author_name'] as List?)?.cast<String>().firstOrNull,
    year: d['first_publish_year'] as int?,
    language: lang == null || _code(lang) == null ? null : lang,
    description: about?.split(RegExp(r'\n-{3,}|\(\[source')).first.trim(),
    series: (d['series'] as List?)?.cast<String>().firstOrNull,
    tags: ((d['subject'] as List?)?.cast<String>() ?? const []).where((s) => clean.hasMatch(s) && s.length < 22).take(4).toList(),
    coverId: d['cover_i'] as int?,
  );
}

Future<Uint8List> fetchCover(int id) => getBytes(Uri.https('covers.openlibrary.org', '/b/id/$id-L.jpg'));
