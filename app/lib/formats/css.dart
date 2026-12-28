class CssRule {
  CssRule(this.parts, this.weight, this.order, this.props);
  final List<_Simple> parts;
  final int weight, order;
  final Map<String, String> props;
}

class _Simple {
  _Simple(this.tag, this.id, this.classes);
  final String? tag, id;
  final List<String> classes;

  bool matches(CssNode n) =>
      (tag == null || tag == n.tag) && (id == null || id == n.id) && classes.every(n.classes.contains);
}

class CssNode {
  CssNode(this.tag, this.id, this.classes, this.parent);
  final String tag;
  final String? id;
  final Set<String> classes;
  final CssNode? parent;
}

/// Reads the small part of CSS that matters for reflowed text. Colours, fonts
/// and fixed layout are left out on purpose: the reader's own theme decides.
class Css {
  Css(String source) {
    _parse(source.replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), ''));
  }
  final _byKey = <String, List<CssRule>>{};
  var _order = 0;

  static const _wanted = {
    'display', 'text-align', 'text-indent', 'font-style', 'font-weight', 'font-size', 'margin', 'margin-left',
    'margin-right', 'margin-top', 'margin-bottom', 'padding-left', 'font-variant', 'text-decoration',
    'page-break-before', 'break-before', 'text-transform', 'white-space', 'vertical-align', 'visibility', //
  };

  void _parse(String s) {
    var i = 0;
    while (i < s.length) {
      final open = s.indexOf('{', i);
      if (open < 0) return;
      final head = s.substring(i, open).trim();
      var depth = 1, j = open + 1;
      while (j < s.length && depth > 0) {
        if (s[j] == '{') depth++;
        if (s[j] == '}') depth--;
        j++;
      }
      final body = s.substring(open + 1, depth == 0 ? j - 1 : j);
      if (head.startsWith('@media') && !head.contains('print') && !head.contains('amzn-mobi')) {
        _parse(body);
      } else if (!head.contains('@')) {
        final props = declarations(body);
        if (props.isNotEmpty) {
          for (final sel in head.split(',')) {
            _add(sel.trim().toLowerCase(), props);
          }
        }
      }
      i = j;
    }
  }

  void _add(String sel, Map<String, String> props) {
    if (sel.isEmpty || RegExp(r'[>+~:\[*]').hasMatch(sel)) return;
    final parts = <_Simple>[];
    var weight = 0;
    for (final p in sel.split(RegExp(r'\s+'))) {
      final tag = RegExp(r'^[a-z][a-z0-9]*').stringMatch(p);
      final id = RegExp(r'#([\w-]+)').firstMatch(p)?[1];
      final classes = [for (final m in RegExp(r'\.([\w-]+)').allMatches(p)) m[1]!];
      parts.add(_Simple(tag, id, classes));
      weight += (id != null ? 100 : 0) + classes.length * 10 + (tag != null ? 1 : 0);
    }
    final last = parts.last;
    final key = last.id != null ? '#${last.id}' : (last.classes.isNotEmpty ? '.${last.classes.first}' : last.tag);
    if (key == null) return;
    (_byKey[key] ??= []).add(CssRule(parts, weight, _order++, props));
  }

  static Map<String, String> declarations(String body) {
    final out = <String, String>{};
    for (final d in body.split(';')) {
      final c = d.indexOf(':');
      if (c < 0) continue;
      final k = d.substring(0, c).trim().toLowerCase();
      if (_wanted.contains(k)) out[k] = d.substring(c + 1).replaceAll('!important', '').trim().toLowerCase();
    }
    return out;
  }

  Map<String, String> styleOf(CssNode node, String? inline) {
    final hits = <CssRule>[];
    void look(String key) {
      for (final r in _byKey[key] ?? const <CssRule>[]) {
        if (_matches(r, node)) hits.add(r);
      }
    }

    look(node.tag);
    for (final c in node.classes) {
      look('.$c');
    }
    if (node.id != null) look('#${node.id}');
    hits.sort((a, b) => a.weight != b.weight ? a.weight - b.weight : a.order - b.order);
    final out = <String, String>{};
    for (final r in hits) {
      out.addAll(r.props);
    }
    if (inline != null) out.addAll(declarations(inline));
    return out;
  }

  bool _matches(CssRule r, CssNode node) {
    if (!r.parts.last.matches(node)) return false;
    var up = node.parent;
    for (var i = r.parts.length - 2; i >= 0; i--) {
      while (up != null && !r.parts[i].matches(up)) {
        up = up.parent;
      }
      if (up == null) return false;
      up = up.parent;
    }
    return true;
  }

  static double? length(String? v, [double percentOf = 24]) {
    if (v == null) return null;
    final m = RegExp(r'^(-?[\d.]+)\s*(em|rem|px|pt|%|ex)?').firstMatch(v);
    if (m == null) return null;
    final n = double.tryParse(m[1]!);
    if (n == null) return null;
    return switch (m[2]) {
      'px' => n / 16,
      'pt' => n / 12,
      '%' => n / 100 * percentOf,
      'ex' => n / 2,
      null => n == 0 ? 0 : null,
      _ => n,
    };
  }
}
