import 'dart:typed_data';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:xml/xml.dart';

import 'book.dart';
import 'zip.dart';

class _Item {
  _Item(this.id, this.href, this.type, this.props);
  final String id, href, type;
  final Set<String> props;
}

class EpubBook extends RawBook {
  EpubBook._(this._zip);
  final ZipReader _zip;
  @override
  final meta = BookMeta();
  @override
  final sections = <RawSection>[];
  @override
  final toc = <TocEntry>[];
  final _items = <String, _Item>{};
  final _sectionOf = <String, int>{};
  String? _coverHref;

  /// Clip files of EPUB 3 media overlays, by section: `(text id, audio, from, to)`.
  final overlays = <int, String>{};

  static Future<EpubBook> open(String path) async => _load(await ZipReader.open(path));
  static Future<EpubBook> memory(Uint8List bytes) async => _load(await ZipReader.memory(bytes));

  static Future<EpubBook> _load(ZipReader zip) async {
    try {
      final b = EpubBook._(zip);
      await b._read();
      return b;
    } catch (_) {
      await zip.close();
      rethrow;
    }
  }

  Future<void> _read() async {
    await _checkLock();
    var opfPath = zipFirst('.opf');
    final container = await _zip.text('META-INF/container.xml');
    if (container != null) {
      final root = _xml(container).descendantElements.where((e) => e.name.local == 'rootfile').firstOrNull;
      final full = root?.getAttribute('full-path');
      if (full != null && _zip.has(full)) opfPath = full;
    }
    if (opfPath == null) throw const FormatException('This EPUB has no contents');
    final opf = _xml((await _zip.text(opfPath))!);

    Iterable<XmlElement> all(String name) => opf.descendantElements.where((e) => e.name.local == name);
    String? dc(String name) {
      final e = opf.descendantElements
          .where((e) => e.name.local == name && (e.name.prefix == 'dc' || e.namespaceUri?.contains('purl') == true))
          .firstOrNull;
      final t = e?.innerText.replaceAll(RegExp(r'\s+'), ' ').trim();
      return t == null || t.isEmpty ? null : t;
    }

    meta
      ..title = dc('title')
      ..language = dc('language')
      ..description = dc('description')?.replaceAll(RegExp(r'<[^>]+>'), '')
      ..year = int.tryParse(RegExp(r'\d{4}').stringMatch(dc('date') ?? '') ?? '');
    final creators = [
      for (final e in opf.descendantElements)
        if (e.name.local == 'creator') e.innerText.trim(),
    ].where((s) => s.isNotEmpty).toList();
    if (creators.isNotEmpty) meta.author = creators.map(_tidyName).toSet().join(', ');
    meta.subjects = [
      for (final e in opf.descendantElements)
        if (e.name.local == 'subject') e.innerText.trim(),
    ];
    for (final m in all('meta')) {
      final name = m.getAttribute('name') ?? m.getAttribute('property');
      final value = m.getAttribute('content') ?? m.innerText.trim();
      if (name == 'calibre:series' || name == 'belongs-to-collection') meta.series ??= value;
      if (name == 'calibre:series_index' || name == 'group-position') meta.seriesNo ??= double.tryParse(value);
    }

    for (final e in all('item')) {
      final id = e.getAttribute('id'), href = e.getAttribute('href');
      if (id == null || href == null) continue;
      _items[id] = _Item(id, resolvePath(opfPath, href), e.getAttribute('media-type') ?? '',
          {...(e.getAttribute('properties') ?? '').split(' ')});
    }
    final styles = <String, Future<String>>{};
    for (final ref in all('itemref')) {
      final item = _items[ref.getAttribute('idref')];
      if (item == null || !_zip.has(item.href)) continue;
      if (_sectionOf.containsKey(item.href)) continue;
      _sectionOf[item.href] = sections.length;
      sections.add(RawSection(item.href, () => _html(item.href, styles)));
    }
    if (sections.isEmpty) throw const FormatException('This EPUB has no chapters');

    for (final e in all('item')) {
      final overlay = e.getAttribute('media-overlay');
      final section = _sectionOf[_items[e.getAttribute('id')]?.href];
      if (overlay != null && section != null && _items[overlay] != null) overlays[section] = _items[overlay]!.href;
    }

    final coverId = all('meta').where((m) => m.getAttribute('name') == 'cover').firstOrNull?.getAttribute('content');
    _coverHref = _items.values.where((i) => i.props.contains('cover-image')).firstOrNull?.href ??
        (_items[coverId]?.type.startsWith('image') ?? false ? _items[coverId]!.href : null) ??
        _items.values
            .where((i) => i.type.startsWith('image') && i.href.toLowerCase().contains('cover'))
            .firstOrNull
            ?.href;

    await _readToc(all('spine').firstOrNull?.getAttribute('toc'));
  }

  static String _tidyName(String s) {
    final p = s.split(',');
    return p.length == 2 && !p[1].contains(RegExp(r'\d|Jr|Sr')) ? '${p[1].trim()} ${p[0].trim()}' : s;
  }

  String? zipFirst(String ext) => _zip.entries.keys.where((k) => k.toLowerCase().endsWith(ext)).firstOrNull;

  Future<void> _checkLock() async {
    if (_zip.has('META-INF/license.lcpl') || _zip.has('META-INF/sinf.xml')) throw const LockedFile();
    final enc = await _zip.text('META-INF/encryption.xml');
    if (enc == null) return;
    const fonts = ['http://www.idpf.org/2008/embedding', 'http://ns.adobe.com/pdf/enc#RC'];
    for (final e in _xml(enc).descendantElements) {
      final how = e.getAttribute('Algorithm');
      if (e.name.local == 'EncryptionMethod' && how != null && !fonts.contains(how)) throw const LockedFile();
    }
  }

  Future<String> _html(String href, Map<String, Future<String>> styles) async {
    final source = await _zip.text(href) ?? '';
    final css = StringBuffer();
    for (final m in RegExp(r'<link[^>]*>', caseSensitive: false).allMatches(source)) {
      final tag = m[0]!;
      final link = RegExp('href\\s*=\\s*["\']([^"\']+)').firstMatch(tag)?[1];
      if (link == null || !tag.toLowerCase().contains('stylesheet')) continue;
      final path = resolvePath(href, link);
      css.writeln(await (styles[path] ??= _zip.text(path).then((v) => v ?? '')));
    }
    if (css.isEmpty) return source;
    return source.replaceFirst(RegExp('</head>', caseSensitive: false),
        '<style>${css.toString().replaceAll('</style', '')}</style></head>');
  }

  Future<void> _readToc(String? ncxId) async {
    final nav = _items.values.where((i) => i.props.contains('nav')).firstOrNull;
    if (nav != null) {
      final doc = html.parse(await _zip.text(nav.href) ?? '');
      final el = doc.querySelectorAll('nav').where((n) => (n.attributes['epub:type'] ?? 'toc').contains('toc')).firstOrNull;
      final list = el?.querySelector('ol');
      if (list != null) _navList(list, nav.href, 0);
    }
    if (toc.isNotEmpty) return;
    final ncx = _items[ncxId] ?? _items.values.where((i) => i.type.contains('ncx')).firstOrNull;
    if (ncx == null) return;
    final text = await _zip.text(ncx.href);
    if (text == null) return;
    void walk(XmlElement parent, int depth) {
      for (final p in parent.childElements.where((e) => e.name.local == 'navPoint')) {
        final label = p.childElements.where((e) => e.name.local == 'navLabel').firstOrNull?.innerText ?? '';
        final src = p.childElements.where((e) => e.name.local == 'content').firstOrNull?.getAttribute('src');
        if (src != null) _addToc(label, ncx.href, src, depth);
        walk(p, depth + 1);
      }
    }

    final map = _xml(text).descendantElements.where((e) => e.name.local == 'navMap').firstOrNull;
    if (map != null) walk(map, 0);
  }

  void _navList(dom.Element ol, String base, int depth) {
    for (final li in ol.children.where((c) => c.localName == 'li')) {
      final a = li.children.where((c) => c.localName == 'a').firstOrNull ?? li.querySelector('a');
      final href = a?.attributes['href'];
      if (a != null && href != null) _addToc(a.text, base, href, depth);
      final sub = li.children.where((c) => c.localName == 'ol').firstOrNull;
      if (sub != null) _navList(sub, base, depth + 1);
    }
  }

  void _addToc(String label, String base, String href, int depth) {
    final to = resolve(base, href);
    final title = label.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (to == null || title.isEmpty) return;
    toc.add(TocEntry(title, to.$1, anchor: to.$2, depth: depth));
    sections[to.$1].title ??= title;
  }

  @override
  (int, String?)? resolve(String fromSection, String href) {
    if (RegExp(r'^[a-z]+:').hasMatch(href)) return null;
    final hash = href.indexOf('#');
    final path = hash == 0 ? fromSection : resolvePath(fromSection, href);
    final i = _sectionOf[path];
    return i == null ? null : (i, hash < 0 ? null : Uri.decodeComponent(href.substring(hash + 1)));
  }

  @override
  Future<Uint8List?> cover() async {
    if (_coverHref != null) return _zip.read(_coverHref!);
    final first = await _zip.text(sections.first.id) ?? '';
    final src = RegExp('<(?:img|image)[^>]+(?:src|href)\\s*=\\s*["\']([^"\']+)', caseSensitive: false).firstMatch(first)?[1];
    return src == null ? null : _zip.read(resolvePath(sections.first.id, src));
  }

  @override
  Future<Uint8List?> resource(String href) => _zip.read(href);

  Future<String?> text(String href) => _zip.text(href);

  /// Copies a media overlay's sound file out of the book so a player can open it.
  Future<Uint8List?> audio(String href) => _zip.read(href);

  @override
  Future<void> close() => _zip.close();
}

XmlDocument _xml(String s) {
  try {
    return XmlDocument.parse(s);
  } on XmlException {
    final clean = s
        .replaceAll(RegExp(r'<!DOCTYPE[^>\[]*(\[[^\]]*\])?[^>]*>'), '')
        .replaceAll(RegExp(r'&(?!#?\w+;)'), '&amp;')
        .replaceAllMapped(RegExp(r'&([a-zA-Z]+);'), (m) => const {'amp', 'lt', 'gt', 'quot', 'apos'}.contains(m[1]) ? m[0]! : ' ');
    return XmlDocument.parse(clean);
  }
}
