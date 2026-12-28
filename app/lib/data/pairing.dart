import 'dart:math';

import '../reader/document.dart' show romanNumber;
import 'library.dart';
import 'models.dart';

/// Turns a moment in an audiobook into a place in its linked ebook and back.
class Pairing {
  Pairing(this.lib, this.text, this.audio)
    : lens = ((text.extra['lens'] as List?) ?? const []).cast<int>(),
      textChapters = lib.store.chapters(text.id).where((c) => c.depth >= 0).toList(),
      audioChapters = lib.store.chapters(audio.id) {
    var at = 0;
    for (final l in lens) {
      _starts.add(at);
      at += l;
    }
    total = at;
    _match();
  }

  final Library lib;
  final Item text, audio;
  final List<int> lens;
  final List<Chapter> textChapters, audioChapters;
  final _starts = <int>[];
  late final int total;

  /// For each audio chapter, the ebook chapter with the same words, if known.
  final chapterOf = <int, int>{};

  /// Audio chapter, then a flat list of ms and character pairs from matching.
  final _anchors = <int, List<(int, int)>>{};

  static int? _number(String t) {
    final m = RegExp(r'\b(?:chapter|letter|part|book)?\s*(\d{1,3}|[ivxlc]+)\b', caseSensitive: false).firstMatch(t);
    if (m == null) return null;
    final s = m[1]!;
    return int.tryParse(s) ?? romanNumber(s);
  }

  static String _kind(String t) => RegExp(r'chapter|letter|part|book|volume').firstMatch(t.toLowerCase())?[0] ?? '';
  static String _key(String t) => t.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();

  void _match() {
    if (audioChapters.length == textChapters.length) {
      for (var i = 0; i < audioChapters.length; i++) {
        chapterOf[i] = i;
      }
      return;
    }
    var from = 0;
    for (final (i, a) in audioChapters.indexed) {
      final key = _key(a.title), n = _number(a.title), kind = _kind(a.title);
      for (var j = from; j < textChapters.length; j++) {
        final t = textChapters[j].title;
        if (_key(t) == key || (n != null && _number(t) == n && (_kind(t) == kind || kind.isEmpty || _kind(t).isEmpty))) {
          chapterOf[i] = j;
          from = j + 1;
          break;
        }
      }
    }
  }

  int startOf(int textChapter) {
    final c = textChapters[textChapter];
    return _starts[c.a.clamp(0, _starts.length - 1)] + c.b;
  }

  int endOf(int textChapter) => textChapter + 1 < textChapters.length ? startOf(textChapter + 1) : total;

  /// Exact points inside an audio chapter, once its words have been matched.
  void setAnchors(int audioChapter, List<(int, int)> points) => _anchors[audioChapter] = points;

  int audioChapterAt(int ms) {
    for (var i = audioChapters.length - 1; i >= 0; i--) {
      if (audioChapters[i].a <= ms) return i;
    }
    return 0;
  }

  (int, int) _split(int global) {
    var s = 0;
    while (s + 1 < _starts.length && _starts[s + 1] <= global) {
      s++;
    }
    return (s, max(0, global - (_starts.isEmpty ? 0 : _starts[s])));
  }

  int globalOf(int section, int offset) => _starts.isEmpty ? 0 : _starts[section.clamp(0, _starts.length - 1)] + offset;

  /// Global character position for a moment in the audio.
  int textAt(int ms) {
    if (total == 0 || audio.durationMs == 0) return 0;
    if (audioChapters.isNotEmpty) {
      final i = audioChapterAt(ms), a = audioChapters[i];
      final points = _anchors[i];
      if (points != null && points.length > 1) {
        for (var k = 1; k < points.length; k++) {
          final (m1, c1) = points[k];
          final (m0, c0) = points[k - 1];
          if (ms <= m1) return c0 + ((c1 - c0) * (ms - m0) / max(1, m1 - m0)).round().clamp(0, max(0, c1 - c0));
        }
        return points.last.$2;
      }
      final j = chapterOf[i];
      if (j != null) {
        final part = ((ms - a.a) / max(1, a.b - a.a)).clamp(0.0, 1.0);
        return startOf(j) + ((endOf(j) - startOf(j) - 1) * part).round();
      }
    }
    return (total * ms / audio.durationMs).round().clamp(0, total - 1);
  }

  (int, int) placeAt(int ms) => _split(textAt(ms));

  int msAt(int section, int offset) {
    final g = globalOf(section, offset);
    if (total == 0) return 0;
    for (final points in _anchors.values) {
      if (points.length < 2 || g < points.first.$2 || g > points.last.$2) continue;
      return _between(points, g);
    }
    for (final e in chapterOf.entries) {
      final s = startOf(e.value), t = endOf(e.value);
      if (g < s || g >= t) continue;
      final a = audioChapters[e.key];
      return a.a + ((a.b - a.a) * (g - s) / max(1, t - s)).round();
    }
    return (audio.durationMs * g / total).round();
  }

  static int _between(List<(int, int)> points, int g) {
    var lo = 0, hi = points.length - 1;
    while (lo + 1 < hi) {
      final m = (lo + hi) ~/ 2;
      points[m].$2 <= g ? lo = m : hi = m;
    }
    final (m0, c0) = points[lo];
    final (m1, c1) = points[hi];
    return m0 + ((m1 - m0) * (g - c0) / max(1, c1 - c0)).round().clamp(0, max(0, m1 - m0));
  }

  /// The part of the text that a matched chapter covers.
  (int, int)? matchedRange(int audioChapter) {
    final p = _anchors[audioChapter];
    return p == null || p.length < 2 ? null : (p.first.$2, p.last.$2 + 1);
  }

  double progressOf(int section, int offset) => total == 0 ? 0 : globalOf(section, offset) / total;

  int textChapterAt(int section, int offset) {
    final g = globalOf(section, offset);
    var hit = 0;
    for (var i = 0; i < textChapters.length; i++) {
      if (startOf(i) <= g) hit = i;
    }
    return hit;
  }
}
