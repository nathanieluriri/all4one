import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

import 'book.dart';
import 'css.dart';

const _blockTags = {
  'p', 'div', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'blockquote', 'ul', 'ol', 'li', 'dl', 'dt', 'dd', 'section',
  'article', 'aside', 'header', 'footer', 'figure', 'figcaption', 'table', 'tr', 'td', 'th', 'pre', 'hr', 'body',
  'center', 'nav', 'main', 'address', 'caption', 'thead', 'tbody', 'tfoot', 'form', 'fieldset', 'title', //
};
const _skip = {'script', 'style', 'head', 'template', 'noscript', 'rt', 'rp', 'audio', 'video', 'object', 'iframe'};

class _Style {
  const _Style({
    this.marks = 0,
    this.scale = 1,
    this.align,
    this.indent = 0,
    this.left = 0,
    this.right = 0,
    this.pre = false,
    this.upper = false,
    this.href,
    this.level = 0,
  });
  final int marks, level;
  final double scale, indent, left, right;
  final String? align, href;
  final bool pre, upper;

  _Style copy({int? marks, double? scale, String? align, double? indent, double? left, double? right, bool? pre, bool? upper, String? href, int? level}) =>
      _Style(
        marks: marks ?? this.marks,
        scale: scale ?? this.scale,
        align: align ?? this.align,
        indent: indent ?? this.indent,
        left: left ?? this.left,
        right: right ?? this.right,
        pre: pre ?? this.pre,
        upper: upper ?? this.upper,
        href: href ?? this.href,
        level: level ?? this.level,
      );
}

SectionDoc parseHtmlSection(String source, {String css = ''}) => _Builder(css).run(source);

class _Builder {
  _Builder(this._baseCss);
  final String _baseCss;
  late final Css _css;
  final _blocks = <Block>[];
  final _text = StringBuffer();
  final _spans = <Span>[];
  final _origins = <Origin>[];
  final _anchors = <(int, String)>[];
  final _pending = <String>[];
  Block? _open;
  double _gap = 0;
  bool _break = false;
  String? _marker;

  SectionDoc run(String source) {
    final doc = html.parse(source);
    final styles = [for (final s in doc.querySelectorAll('style')) s.text].join('\n');
    _css = Css('$_baseCss\n$styles');
    final body = doc.body;
    if (body != null) {
      final htmlIndex = 1 + doc.documentElement!.children.indexOf(body);
      _element(body, const _Style(), '/${htmlIndex * 2}', null);
    }
    _close();
    if (_blocks.isEmpty) _blocks.add(Block(BlockKind.text));
    if (_pending.isNotEmpty) {
      final last = _blocks.last;
      last.anchors = [...last.anchors, for (final a in _pending) (last.length, a)];
    }
    return SectionDoc(_blocks);
  }

  int get _at => _text.length;

  void _close({double after = 0}) {
    final b = _open;
    _open = null;
    if (b != null) {
      var text = _text.toString();
      if (b.kind != BlockKind.pre) text = text.trimRight();
      if (text.trim().isNotEmpty) {
        b.text = text;
        b.spans = [
          for (final s in _spans)
            if (s.start < text.length) Span(s.start, s.end.clamp(0, text.length), s.marks, s.scale, s.href),
        ];
        b.origins = List.of(_origins);
        b.anchors = [for (final (at, id) in _anchors) (at.clamp(0, text.length), id)];
        b.after = after;
        _blocks.add(b);
      } else {
        _pending.addAll(_anchors.map((a) => a.$2));
        if (b.pageBreak) _break = true;
        _marker ??= b.marker;
      }
    }
    _text.clear();
    _spans.clear();
    _origins.clear();
    _anchors.clear();
  }

  Block _begin(_Style st, [BlockKind kind = BlockKind.text]) {
    final open = _open;
    if (open != null) return open;
    final b = Block(st.level > 0 ? BlockKind.heading : (st.pre ? BlockKind.pre : kind))
      ..level = st.level
      ..align = st.align
      ..indent = st.indent
      ..left = st.left
      ..right = st.right
      ..before = _gap
      ..pageBreak = _break
      ..marker = _marker;
    _gap = 0;
    _break = false;
    _marker = null;
    _anchors.addAll(_pending.map((a) => (0, a)));
    _pending.clear();
    return _open = b;
  }

  void _single(BlockKind kind, _Style st, String? image) {
    _close();
    final b = _begin(st);
    _open = null;
    b
      ..kind = kind
      ..image = image
      ..anchors = List.of(_anchors);
    _anchors.clear();
    _blocks.add(b);
  }

  void _element(dom.Element e, _Style parent, String path, CssNode? up) {
    final tag = e.localName ?? '';
    if (_skip.contains(tag)) return;
    final node = CssNode(tag, e.id.isEmpty ? null : e.id.toLowerCase(), {...e.classes.map((c) => c.toLowerCase())}, up);
    final css = _css.styleOf(node, e.attributes['style']);
    if (css['display'] == 'none' || css['visibility'] == 'hidden') return;

    final display = css['display'];
    final isBlock = (_blockTags.contains(tag) && display != 'inline') || display == 'block';
    var st = parent;
    var before = 0.0, after = 0.0;

    if (isBlock) {
      _close();
      final margin = (css['margin'] ?? '').split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
      String? side(int i) => margin.isEmpty
          ? null
          : switch (margin.length) {
              1 => margin[0],
              2 => margin[i % 2],
              3 => margin[i == 3 ? 1 : i],
              _ => margin[i],
            };
      double? em(String key, int i) => Css.length(css[key] ?? side(i));
      final heading = tag.length == 2 && tag[0] == 'h' ? int.tryParse(tag[1]) ?? 0 : 0;
      before =
          em('margin-top', 0) ??
          (heading > 0
              ? 1.2
              : {'p', 'blockquote', 'ul', 'ol', 'pre', 'figure', 'dl', 'table'}.contains(tag)
              ? 0.6
              : 0);
      after =
          em('margin-bottom', 2) ??
          (heading > 0
              ? 0.7
              : {'p', 'blockquote', 'ul', 'ol', 'pre', 'figure', 'dl', 'table'}.contains(tag)
              ? 0.6
              : 0);
      final left =
          em('margin-left', 3) ??
          switch (tag) {
            'blockquote' || 'dd' => 1.6,
            'ul' || 'ol' => 1.6,
            'figure' => 0,
            _ => 0,
          };
      final right = em('margin-right', 1) ?? (tag == 'blockquote' ? 1.2 : 0);
      final pad = tag == 'ul' || tag == 'ol' ? 0 : (Css.length(css['padding-left']) ?? 0);
      st = _Style(
        marks: st.marks,
        scale: st.scale,
        align: css['text-align'] ?? (tag == 'center' ? 'center' : e.attributes['align'] ?? st.align),
        indent: Css.length(css['text-indent']) ?? st.indent,
        left: (st.left + left + pad).clamp(0, 8),
        right: (st.right + right).clamp(0, 6),
        pre: st.pre || tag == 'pre' || (css['white-space'] ?? '').startsWith('pre'),
        upper: st.upper,
        href: st.href,
        level: heading > 0 ? heading : st.level,
      );
      if ((css['page-break-before'] ?? css['break-before'] ?? '').contains(RegExp('always|page|left|right'))) {
        _break = true;
      }
      if (before > _gap) _gap = before.clamp(0, 6);
      if (tag == 'li') {
        final list = e.parent;
        if (list?.localName == 'ol') {
          final items = list!.children.where((c) => c.localName == 'li').toList();
          final from = int.tryParse(list.attributes['start'] ?? '') ?? 1;
          _marker = '${items.indexOf(e) + from}.';
        } else {
          _marker = '\u2022';
        }
      }
    }

    st = _inline(tag, css, st, e);
    if (e.id.isNotEmpty) _anchor(e.id);
    final name = e.attributes['name'];
    if (tag == 'a' && name != null && name.isNotEmpty) _anchor(name);

    switch (tag) {
      case 'hr':
        _single(BlockKind.rule, st, null);
      case 'br':
        if (_open != null && _at > 0) _append('\n', st, null, 0);
      case 'img' || 'image':
        final src =
            e.attributes['src'] ?? e.attributes['href'] ?? e.attributes.entries.where((a) => '${a.key}'.endsWith('href')).map((a) => a.value).firstOrNull;
        if (src != null) {
          if (_text.toString().trim().isEmpty) {
            _single(BlockKind.image, st, src);
          } else {
            final open = _open!;
            _close();
            _single(BlockKind.image, st, src);
            _gap = 0;
            _marker = null;
            _begin(st.copy(indent: 0)).left = open.left;
          }
        }
      default:
        if (tag == 'td' || tag == 'th') {
          if (_marker == null && e.previousElementSibling != null) st = st.copy(left: (st.left + 1).clamp(0, 8));
        }
        var element = 0;
        for (final child in e.nodes) {
          if (child is dom.Element) {
            element++;
            _element(child, st, '$path/${element * 2}', node);
          } else if (child is dom.Text) {
            _append(child.data, st, '$path/${element * 2 + 1}', 0);
          }
        }
    }

    if (isBlock) {
      _close(after: after.clamp(0, 6));
      if (after > _gap) _gap = after.clamp(0, 6);
    }
  }

  void _anchor(String id) => _open == null ? _pending.add(id) : _anchors.add((_at, id));

  _Style _inline(String tag, Map<String, String> css, _Style st, dom.Element e) {
    var marks = st.marks;
    var scale = st.scale;
    switch (tag) {
      case 'b' || 'strong' || 'th' || 'dt':
        marks |= Mark.bold;
      case 'i' || 'em' || 'cite' || 'dfn' || 'var':
        marks |= Mark.italic;
      case 'u' || 'ins':
        marks |= Mark.underline;
      case 's' || 'del' || 'strike':
        marks |= Mark.strike;
      case 'sup':
        marks |= Mark.sup;
      case 'sub':
        marks |= Mark.sub;
      case 'code' || 'tt' || 'kbd' || 'samp' || 'pre':
        marks |= Mark.mono;
      case 'small':
        scale *= 0.85;
      case 'big':
        scale *= 1.2;
    }
    switch (css['font-weight']) {
      case 'bold' || 'bolder' || '600' || '700' || '800' || '900':
        marks |= Mark.bold;
      case 'normal' || '400':
        marks &= ~Mark.bold;
    }
    switch (css['font-style']) {
      case 'italic' || 'oblique':
        marks |= Mark.italic;
      case 'normal':
        marks &= ~Mark.italic;
    }
    if (css['font-variant']?.contains('small-caps') ?? false) marks |= Mark.smallCaps;
    if (css['text-decoration']?.contains('underline') ?? false) marks |= Mark.underline;
    if (css['text-decoration']?.contains('line-through') ?? false) marks |= Mark.strike;
    if (css['vertical-align'] == 'super') marks |= Mark.sup;
    if (css['vertical-align'] == 'sub') marks |= Mark.sub;
    final size = css['font-size'];
    if (size != null && tag != 'body' && tag != 'html') {
      final named = const {'smaller': 0.85, 'larger': 1.2, 'small': 0.85, 'x-small': 0.75, 'large': 1.2, 'x-large': 1.5}[size];
      final by = named ?? Css.length(size, 1);
      if (by != null && by > 0) scale = ((size.endsWith('rem') || size.endsWith('px') ? 1 : scale) * by).clamp(0.7, 2.2);
    }
    final href = tag == 'a' ? e.attributes['href'] : null;
    return st.copy(marks: marks, scale: scale, href: href, upper: css['text-transform'] == 'uppercase' ? true : null);
  }

  void _append(String raw, _Style st, String? path, int from) {
    var s = raw;
    if (st.pre) {
      if (_open == null && s.trim().isEmpty) return;
      _begin(st);
      _push(st.upper ? s.toUpperCase() : s, st, path, 0);
      return;
    }
    final out = StringBuffer();
    var lead = 0;
    var counting = true;
    final tail = _text.isEmpty ? ' ' : _lastChar;
    var space = _open == null || tail == ' ' || tail == '\n';
    for (final unit in s.codeUnits) {
      final white = unit == 32 || unit == 10 || unit == 13 || unit == 9 || unit == 12;
      if (white) {
        if (space) {
          if (counting) lead++;
          continue;
        }
        out.write(raw == '\n' && path == null ? '\n' : ' ');
        space = true;
      } else {
        out.writeCharCode(unit);
        space = false;
      }
      counting = false;
    }
    if (raw == '\n' && path == null && out.isEmpty && _open != null) out.write('\n');
    s = out.toString();
    if (s.isEmpty) return;
    if (_open == null && s.trim().isEmpty) return;
    _begin(st);
    _push(st.upper ? s.toUpperCase() : s, st, path, lead);
  }

  String get _lastChar {
    final t = _text.toString();
    return t[t.length - 1];
  }

  void _push(String s, _Style st, String? path, int sourceOffset) {
    final from = _at;
    if (path != null) _origins.add(Origin(from, path, sourceOffset));
    _text.write(s);
    if (st.marks != 0 || st.scale != 1 || st.href != null) {
      _spans.add(Span(from, from + s.length, st.marks, st.scale, st.href));
    }
  }
}
