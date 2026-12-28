import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import 'book.dart';
import 'zip.dart';

final _escape = const HtmlEscape(HtmlEscapeMode.element).convert;
final _escapeAttr = const HtmlEscape(HtmlEscapeMode.attribute).convert;

/// A book whose sections are already in memory as HTML.
class MemoryBook extends RawBook {
  MemoryBook(this.meta, List<(String? title, String html)> parts, {this.images = const {}, this.coverKey, this.css = ''}) {
    for (var i = 0; i < parts.length; i++) {
      final (title, body) = parts[i];
      sections.add(RawSection('$i', () async => body, css: css, title: title));
      if (title != null) toc.add(TocEntry(title, i));
      for (final m in RegExp(r'id="([^"]+)"').allMatches(body)) {
        _anchors.putIfAbsent(m[1]!, () => i);
      }
    }
  }
  @override
  final BookMeta meta;
  final Map<String, Uint8List> images;
  final String? coverKey;
  final String css;
  @override
  final sections = <RawSection>[];
  @override
  final toc = <TocEntry>[];
  final _anchors = <String, int>{};

  @override
  Future<Uint8List?> cover() async => images[coverKey];
  @override
  Future<Uint8List?> resource(String href) async => images[href];
  @override
  (int, String?)? resolve(String fromSection, String href) {
    if (!href.startsWith('#')) return null;
    final id = href.substring(1);
    final at = _anchors[id];
    return at == null ? null : (at, id);
  }
}

final _chapterLine = RegExp(
    r'^\s*((chapter|book|part|letter|canto|act|volume)\s+([ivxlcdm]+|\d+|[a-z]+)\b.{0,60}|prologue|epilogue|preface|introduction|[ivxlcdm]{1,7}\.?)\s*$',
    caseSensitive: false);

MemoryBook parseTxt(Uint8List bytes, String fallbackTitle) {
  final text = decodeText(bytes).replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final meta = BookMeta()..title = fallbackTitle;
  final lines = text.split('\n');
  final full = lines.where((l) => l.trim().length > 40).length;
  final wrapped = full > 20 && lines.where((l) => l.length > 100).length < full * 0.1;
  final paras = <String>[];
  if (wrapped || RegExp(r'\n\s*\n').hasMatch(text)) {
    for (final p in text.split(RegExp(r'\n[ \t]*\n+'))) {
      final t = p.trim();
      if (t.isEmpty) continue;
      final own = t.split('\n').map((l) => l.trim()).toList();
      final verse = own.length > 1 && own.every((l) => l.length < 50);
      paras.add(own.map(_escape).join(verse ? '<br/>' : ' '));
    }
  } else {
    paras.addAll(lines.map((l) => l.trim()).where((l) => l.isNotEmpty).map(_escape));
  }
  final parts = <(String?, String)>[];
  String? title;
  var body = StringBuffer();
  var size = 0;
  void flush() {
    if (body.isNotEmpty) parts.add((title, body.toString()));
    body = StringBuffer();
    size = 0;
  }

  for (final p in paras) {
    final plain = p.replaceAll('<br/>', ' ');
    if (plain.length < 80 && _chapterLine.hasMatch(plain)) {
      flush();
      title = _titleCase(plain.trim());
      body.write('<h2>$plain</h2>');
    } else {
      if (size > 60000) {
        flush();
        title = null;
      }
      body.write('<p>$p</p>');
      size += p.length;
    }
  }
  flush();
  if (parts.isEmpty) parts.add((null, '<p></p>'));
  return MemoryBook(meta, parts);
}

String _titleCase(String s) {
  final roman = RegExp(r'^[IVXLCDM]+\W*$');
  String word(String w) => w.length > 1 && w == w.toUpperCase() && !roman.hasMatch(w)
      ? w[0] + w.substring(1).toLowerCase()
      : w;
  return s.split(' ').map(word).join(' ');
}

MemoryBook parseMarkdown(Uint8List bytes, String fallbackTitle) {
  var text = decodeText(bytes).replaceAll('\r\n', '\n');
  final meta = BookMeta()..title = fallbackTitle;
  final front = RegExp(r'^---\n(.*?)\n---\n', dotAll: true).firstMatch(text);
  if (front != null) {
    for (final l in front[1]!.split('\n')) {
      final c = l.indexOf(':');
      if (c < 0) continue;
      final v = l.substring(c + 1).trim().replaceAll(RegExp('^["\']|["\']\$'), '');
      switch (l.substring(0, c).trim().toLowerCase()) {
        case 'title':
          meta.title = v;
        case 'author':
          meta.author = v;
      }
    }
    text = text.substring(front.end);
  }
  final parts = <(String?, String)>[];
  String? title;
  var body = StringBuffer();
  void flush() {
    if (body.toString().trim().isNotEmpty) parts.add((title, body.toString()));
    body = StringBuffer();
  }

  final lines = text.split('\n');
  var i = 0;
  var first = true;
  while (i < lines.length) {
    final l = lines[i];
    final h = RegExp(r'^(#{1,6})\s+(.*?)\s*#*$').firstMatch(l);
    if (h != null) {
      final level = h[1]!.length;
      if (level <= 2) {
        flush();
        title = _plain(h[2]!);
        if (first && front == null && level == 1) meta.title = title;
      }
      first = false;
      body.write('<h$level>${_mdInline(h[2]!)}</h$level>');
      i++;
    } else if (l.startsWith('```') || l.startsWith('~~~')) {
      final fence = l.substring(0, 3);
      final code = <String>[];
      i++;
      while (i < lines.length && !lines[i].startsWith(fence)) {
        code.add(lines[i++]);
      }
      i++;
      body.write('<pre>${_escape(code.join('\n'))}</pre>');
    } else if (RegExp(r'^\s*([-*_])(\s*\1){2,}\s*$').hasMatch(l)) {
      body.write('<hr/>');
      i++;
    } else if (RegExp(r'^\s*>').hasMatch(l)) {
      final q = <String>[];
      while (i < lines.length && lines[i].trim().isNotEmpty) {
        q.add(lines[i++].replaceFirst(RegExp(r'^\s*>\s?'), ''));
      }
      body.write('<blockquote><p>${_mdInline(q.join(' '))}</p></blockquote>');
    } else if (RegExp(r'^\s*([-*+]|\d+[.)])\s+').hasMatch(l)) {
      final ordered = RegExp(r'^\s*\d').hasMatch(l);
      body.write(ordered ? '<ol>' : '<ul>');
      while (i < lines.length && RegExp(r'^\s*([-*+]|\d+[.)])\s+').hasMatch(lines[i])) {
        final item = StringBuffer(lines[i++].replaceFirst(RegExp(r'^\s*([-*+]|\d+[.)])\s+'), ''));
        while (i < lines.length && RegExp(r'^\s{2,}\S').hasMatch(lines[i]) && !RegExp(r'^\s*([-*+]|\d+[.)])\s+').hasMatch(lines[i])) {
          item.write(' ${lines[i++].trim()}');
        }
        body.write('<li>${_mdInline('$item')}</li>');
      }
      body.write(ordered ? '</ol>' : '</ul>');
    } else if (l.trim().isEmpty) {
      i++;
    } else {
      final p = <String>[];
      while (i < lines.length && lines[i].trim().isNotEmpty && !RegExp(r'^(#{1,6}\s|```|~~~|\s*>)').hasMatch(lines[i])) {
        p.add(lines[i].endsWith('  ') ? '${lines[i].trim()}\u0000' : lines[i].trim());
        i++;
      }
      body.write('<p>${_mdInline(p.join(' ')).replaceAll('\u0000', '<br/>')}</p>');
      first = false;
    }
  }
  flush();
  if (parts.isEmpty) parts.add((null, '<p></p>'));
  return MemoryBook(meta, parts);
}

String _plain(String s) => s.replaceAll(RegExp(r'[*_`]|\[|\]\([^)]*\)'), '').trim();

String _mdInline(String s) {
  final code = <String>[];
  var t = s.replaceAllMapped(RegExp(r'`([^`]+)`'), (m) {
    code.add('<code>${_escape(m[1]!)}</code>');
    return '\u0001${code.length - 1}\u0001';
  });
  t = _escape(t)
      .replaceAllMapped(RegExp(r'!\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]\(([^)\s]+)[^)]*\)'), (m) => '<a href="${m[2]}">${m[1]}</a>')
      .replaceAllMapped(RegExp(r'(\*\*|__)(?=\S)(.+?)(?<=\S)\1'), (m) => '<b>${m[2]}</b>')
      .replaceAllMapped(RegExp(r'(?<![\w*])([*_])(?=\S)(.+?)(?<=\S)\1(?![\w*])'), (m) => '<i>${m[2]}</i>')
      .replaceAllMapped(RegExp(r'~~(.+?)~~'), (m) => '<s>${m[1]}</s>');
  return t.replaceAllMapped(RegExp('\u0001(\\d+)\u0001'), (m) => code[int.parse(m[1]!)]);
}

Future<MemoryBook> parseFb2(Uint8List bytes) async {
  var data = bytes;
  if (data.length > 2 && data[0] == 0x50 && data[1] == 0x4b) {
    final zip = await ZipReader.memory(data);
    data = (await zip.read(zip.entries.keys.firstWhere((n) => n.toLowerCase().endsWith('.fb2'))))!;
  }
  final head = latin1.decode(data.sublist(0, data.length < 200 ? data.length : 200));
  final charset = RegExp('encoding=["\']([^"\']+)').firstMatch(head)?[1]?.toLowerCase();
  final text = charset == 'windows-1251' ? _cp1251(data) : decodeText(data);
  final doc = XmlDocument.parse(text.replaceFirst('\ufeff', ''));
  final root = doc.rootElement;
  XmlElement? at(XmlElement? e, String name) => e?.childElements.where((c) => c.name.local == name).firstOrNull;
  final info = at(at(root, 'description'), 'title-info');
  final meta = BookMeta()
    ..title = at(info, 'book-title')?.innerText.trim()
    ..language = at(info, 'lang')?.innerText.trim()
    ..description = at(info, 'annotation')?.innerText.replaceAll(RegExp(r'\s+'), ' ').trim()
    ..year = int.tryParse(RegExp(r'\d{4}').stringMatch(at(info, 'date')?.innerText ?? '') ?? '');
  final authors = [
    for (final a in info?.childElements.where((c) => c.name.local == 'author') ?? const <XmlElement>[])
      [for (final n in ['first-name', 'middle-name', 'last-name', 'nickname']) at(a, n)?.innerText.trim() ?? '']
          .where((s) => s.isNotEmpty)
          .join(' '),
  ].where((s) => s.isNotEmpty);
  if (authors.isNotEmpty) meta.author = authors.join(', ');
  final seq = at(info, 'sequence');
  meta
    ..series = seq?.getAttribute('name')
    ..seriesNo = double.tryParse(seq?.getAttribute('number') ?? '');
  meta.subjects = [
    for (final g in info?.childElements.where((c) => c.name.local == 'genre') ?? const <XmlElement>[])
      g.innerText.replaceAll('_', ' ').trim(),
  ];
  String ref(XmlElement e) =>
      e.attributes.where((a) => a.name.local == 'href').map((a) => a.value).firstOrNull ?? '';
  final cover = at(at(info, 'coverpage'), 'image');
  final images = {
    for (final b in root.childElements.where((c) => c.name.local == 'binary'))
      '#${b.getAttribute('id')}': base64.decode(b.innerText.replaceAll(RegExp(r'\s'), '')),
  };

  String render(XmlNode n, int depth) {
    if (n is XmlText || n is XmlCDATA) return _escape(n.value ?? '');
    if (n is! XmlElement) return '';
    final id = n.getAttribute('id');
    final idAttr = id == null ? '' : ' id="${_escapeAttr(id)}"';
    String kids([int? d]) => n.children.map((c) => render(c, d ?? depth)).join();
    return switch (n.name.local) {
      'title' => '<h${depth.clamp(1, 6)}$idAttr>${n.childElements.map((p) => p.children.map((c) => render(c, depth)).join()).join('<br/>')}</h${depth.clamp(1, 6)}>',
      'subtitle' => '<h5$idAttr>${kids()}</h5>',
      'section' => '<div$idAttr>${kids(depth + 1)}</div>',
      'p' => '<p$idAttr>${kids()}</p>',
      'v' => '${kids()}<br/>',
      'stanza' => '<p$idAttr>${kids()}</p>',
      'poem' || 'cite' || 'epigraph' => '<blockquote$idAttr>${kids()}</blockquote>',
      'text-author' => '<p style="text-align:right"><i>${kids()}</i></p>',
      'empty-line' => '<br/>',
      'image' => '<img src="${_escapeAttr(ref(n))}"/>',
      'a' => '<a href="${_escapeAttr(ref(n))}">${kids()}</a>',
      'strong' => '<b>${kids()}</b>',
      'emphasis' => '<i>${kids()}</i>',
      'strikethrough' => '<s>${kids()}</s>',
      'sup' || 'sub' || 'code' || 'table' || 'tr' || 'td' || 'th' => '<${n.name.local}>${kids()}</${n.name.local}>',
      _ => kids(),
    };
  }

  String? titleOf(XmlElement s) {
    final t = at(s, 'title');
    return t?.childElements.map((p) => p.innerText.replaceAll(RegExp(r'\s+'), ' ').trim()).where((x) => x.isNotEmpty).join(' \u00b7 ');
  }

  final parts = <(String?, String)>[];
  for (final body in root.childElements.where((c) => c.name.local == 'body')) {
    final lead = body.children.where((c) => c is! XmlElement || c.name.local != 'section').map((c) => render(c, 1)).join();
    if (lead.trim().isNotEmpty) parts.add((titleOf(body), lead));
    void add(XmlElement s, int depth) {
      final inner = s.childElements.where((c) => c.name.local == 'section').toList();
      if (inner.isNotEmpty && inner.any((c) => at(c, 'title') != null)) {
        final own = s.children.where((c) => c is! XmlElement || c.name.local != 'section').map((c) => render(c, depth)).join();
        if (own.trim().isNotEmpty) parts.add((titleOf(s), own));
        for (final c in inner) {
          add(c, depth + 1);
        }
      } else {
        parts.add((titleOf(s), render(s, depth - 1)));
      }
    }

    for (final s in body.childElements.where((c) => c.name.local == 'section')) {
      add(s, 2);
    }
  }
  if (parts.isEmpty) parts.add((null, '<p></p>'));
  return MemoryBook(meta, parts, images: images, coverKey: cover == null ? null : ref(cover));
}

String _cp1251(Uint8List b) {
  const high = '\u0402\u0403\u201a\u0453\u201e\u2026\u2020\u2021\u20ac\u2030\u0409\u2039\u040a\u040c\u040b\u040f'
      '\u0452\u2018\u2019\u201c\u201d\u2022\u2013\u2014\u0098\u2122\u0459\u203a\u045a\u045c\u045b\u045f'
      '\u00a0\u040e\u045e\u0408\u00a4\u0490\u00a6\u00a7\u0401\u00a9\u0404\u00ab\u00ac\u00ad\u00ae\u0407'
      '\u00b0\u00b1\u0406\u0456\u0491\u00b5\u00b6\u00b7\u0451\u2116\u0454\u00bb\u0458\u0405\u0455\u0457';
  return String.fromCharCodes(
      b.map((c) => c < 0x80 ? c : (c >= 0xc0 ? 0x410 + c - 0xc0 : high.codeUnitAt(c - 0x80))));
}

Future<MemoryBook> parseDocx(Uint8List bytes, String fallbackTitle) async {
  final zip = await ZipReader.memory(bytes);
  final source = await zip.text('word/document.xml');
  if (source == null) throw const FormatException('This Word file has no text');
  final meta = BookMeta()..title = fallbackTitle;
  final core = await zip.text('docProps/core.xml');
  if (core != null) {
    for (final e in XmlDocument.parse(core).rootElement.childElements) {
      final v = e.innerText.trim();
      if (v.isEmpty) continue;
      if (e.name.local == 'title') meta.title = v;
      if (e.name.local == 'creator') meta.author = v;
      if (e.name.local == 'description') meta.description = v;
    }
  }
  final links = <String, String>{};
  final rels = await zip.text('word/_rels/document.xml.rels');
  if (rels != null) {
    for (final r in XmlDocument.parse(rels).rootElement.childElements) {
      links[r.getAttribute('Id') ?? ''] = r.getAttribute('Target') ?? '';
    }
  }
  final headings = <String, int>{};
  final styles = await zip.text('word/styles.xml');
  if (styles != null) {
    for (final s in XmlDocument.parse(styles).rootElement.childElements.where((e) => e.name.local == 'style')) {
      final id = s.getAttribute('w:styleId') ?? '';
      final name = s.childElements.where((e) => e.name.local == 'name').firstOrNull?.getAttribute('w:val')?.toLowerCase() ?? '';
      final m = RegExp(r'^heading (\d)').firstMatch(name);
      if (m != null) headings[id] = int.parse(m[1]!);
      if (name == 'title') headings[id] = 1;
    }
  }
  final images = <String, Uint8List>{};
  XmlElement? at(XmlElement? e, String n) => e?.childElements.where((c) => c.name.local == n).firstOrNull;
  bool on(XmlElement? props, String n) {
    final e = at(props, n);
    return e != null && !const {'0', 'false', 'none'}.contains(e.getAttribute('w:val'));
  }

  Future<String> run(XmlElement r) async {
    final p = at(r, 'rPr');
    final out = StringBuffer();
    for (final c in r.childElements) {
      switch (c.name.local) {
        case 't':
          out.write(_escape(c.innerText));
        case 'tab':
          out.write(' ');
        case 'br' || 'cr':
          out.write('<br/>');
        case 'drawing' || 'pict':
          for (final b in c.descendantElements) {
            final id = b.getAttribute('r:embed') ?? (b.name.local == 'imagedata' ? b.getAttribute('r:id') : null);
            final target = links[id];
            if (target == null) continue;
            final path = resolvePath('word/document.xml', target);
            final data = images[path] ?? await zip.read(path);
            if (data == null) continue;
            images[path] = data;
            out.write('<img src="${_escapeAttr(path)}"/>');
          }
      }
    }
    var s = out.toString();
    if (s.isEmpty) return s;
    if (on(p, 'b')) s = '<b>$s</b>';
    if (on(p, 'i')) s = '<i>$s</i>';
    if (on(p, 'u')) s = '<u>$s</u>';
    if (on(p, 'strike')) s = '<s>$s</s>';
    final v = at(p, 'vertAlign')?.getAttribute('w:val');
    if (v == 'superscript') s = '<sup>$s</sup>';
    if (v == 'subscript') s = '<sub>$s</sub>';
    return s;
  }

  Future<String> inline(XmlElement p) async {
    final out = StringBuffer();
    for (final c in p.childElements) {
      switch (c.name.local) {
        case 'r':
          out.write(await run(c));
        case 'hyperlink':
          final href = links[c.getAttribute('r:id')] ?? '#${c.getAttribute('w:anchor') ?? ''}';
          out.write('<a href="${_escapeAttr(href)}">${await inline(c)}</a>');
        case 'bookmarkStart':
          out.write('<a id="${_escapeAttr(c.getAttribute('w:name') ?? '')}"></a>');
        case 'ins' || 'smartTag' || 'sdt' || 'sdtContent':
          out.write(await inline(c));
      }
    }
    return out.toString();
  }

  final parts = <(String?, String)>[];
  String? title;
  var body = StringBuffer();
  void flush() {
    if (body.toString().trim().isNotEmpty) parts.add((title, body.toString()));
    body = StringBuffer();
  }

  Future<void> walk(XmlElement parent) async {
    for (final e in parent.childElements) {
      switch (e.name.local) {
        case 'p':
          final props = at(e, 'pPr');
          final style = at(props, 'pStyle')?.getAttribute('w:val') ?? '';
          final level = headings[style];
          final text = await inline(e);
          final align = switch (at(props, 'jc')?.getAttribute('w:val')) {
            'center' => ' style="text-align:center"',
            'right' || 'end' => ' style="text-align:right"',
            _ => '',
          };
          if (level != null) {
            final plain = text.replaceAll(RegExp(r'<[^>]+>'), '').trim();
            if (level == 1 && plain.isNotEmpty) {
              flush();
              title = plain.replaceAll('&amp;', '&').replaceAll('&lt;', '<').replaceAll('&gt;', '>');
            }
            body.write('<h$level$align>$text</h$level>');
          } else if (at(props, 'numPr') != null) {
            body.write('<ul><li>$text</li></ul>');
          } else {
            body.write('<p$align>$text</p>');
          }
        case 'tbl':
          for (final row in e.childElements.where((c) => c.name.local == 'tr')) {
            final cells = [
              for (final cell in row.childElements.where((c) => c.name.local == 'tc'))
                [for (final p in cell.childElements.where((c) => c.name.local == 'p')) await inline(p)].join(' '),
            ];
            body.write('<p>${cells.join(' \u00b7 ')}</p>');
          }
        case 'sdt' || 'sdtContent':
          await walk(e);
      }
    }
  }

  await walk(at(XmlDocument.parse(source).rootElement, 'body')!);
  flush();
  if (parts.isEmpty) parts.add((null, '<p></p>'));
  return MemoryBook(meta, parts, images: images);
}

Future<Uint8List> readFile(String path) => File(path).readAsBytes();
