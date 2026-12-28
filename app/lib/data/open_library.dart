import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'models.dart';

class Found {
  Found({this.title, this.author, this.year, this.series, this.language, this.description, this.tags = const [], this.coverId});
  final String? title, author, series, language, description;
  final int? year, coverId;
  final List<String> tags;
}

const languages = {
  'eng': 'English', 'fre': 'French', 'ger': 'German', 'spa': 'Spanish', 'ita': 'Italian', 'por': 'Portuguese', 'rus': 'Russian',
  'jpn': 'Japanese', 'chi': 'Chinese', 'dut': 'Dutch', 'pol': 'Polish', 'swe': 'Swedish', 'ara': 'Arabic', 'kor': 'Korean',
  'yor': 'Yoruba', 'ibo': 'Igbo', 'hau': 'Hausa', 'swa': 'Swahili', 'lat': 'Latin', 'grc': 'Ancient Greek', 'heb': 'Hebrew',
  'hin': 'Hindi', 'tur': 'Turkish', 'dan': 'Danish', 'nor': 'Norwegian', 'fin': 'Finnish', 'cze': 'Czech', 'hun': 'Hungarian', //
};
const _short = {
  'en': 'English', 'fr': 'French', 'de': 'German', 'es': 'Spanish', 'it': 'Italian', 'pt': 'Portuguese', 'ru': 'Russian', 'ja': 'Japanese',
  'zh': 'Chinese', 'nl': 'Dutch', 'pl': 'Polish', 'sv': 'Swedish', 'ar': 'Arabic', 'ko': 'Korean', 'yo': 'Yoruba', 'ig': 'Igbo',
  'ha': 'Hausa', 'sw': 'Swahili', 'la': 'Latin', 'he': 'Hebrew', 'hi': 'Hindi', 'tr': 'Turkish', 'da': 'Danish', 'no': 'Norwegian',
  'fi': 'Finnish', 'cs': 'Czech', 'hu': 'Hungarian', //
};
String? languageName(String? code) {
  if (code == null || code.isEmpty) return null;
  final k = code.toLowerCase().split(RegExp('[-_]')).first;
  return _short[k] ?? languages[k] ?? code;
}

Future<Object?> getJson(Uri uri) async => jsonDecode(utf8.decode(await getBytes(uri)));

Future<Uint8List> getBytes(Uri uri) async {
  final http = HttpClient()..connectionTimeout = const Duration(seconds: 12);
  try {
    final req = await http.getUrl(uri);
    req.headers.set(HttpHeaders.userAgentHeader, 'all4one-reader');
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
  final mine = languageName(item.language);
  final clean = RegExp(r'^[A-Z][a-z]+( [a-z]+)?$');
  return Found(
    title: d['title'] as String?,
    author: (d['author_name'] as List?)?.cast<String>().firstOrNull,
    year: d['first_publish_year'] as int?,
    language: mine ?? (langs.contains('eng') ? 'English' : languages[langs.firstOrNull]),
    description: about?.split(RegExp(r'\n-{3,}|\(\[source')).first.trim(),
    series: (d['series'] as List?)?.cast<String>().firstOrNull,
    tags: ((d['subject'] as List?)?.cast<String>() ?? const []).where((s) => clean.hasMatch(s) && s.length < 22).take(4).toList(),
    coverId: d['cover_i'] as int?,
  );
}

Future<Uint8List> fetchCover(int id) => getBytes(Uri.https('covers.openlibrary.org', '/b/id/$id-L.jpg'));
