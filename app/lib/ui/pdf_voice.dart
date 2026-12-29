import 'dart:math';

import 'package:flutter/widgets.dart';

import '../audio/narrator.dart';
import '../audio/sentences.dart';
import '../buddy/buddy.dart';
import '../reader/pdf_script.dart';
import '../reader/reflow.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'buddies.dart';
import 'guide.dart';

typedef Letters = List<(int page, int from, int to)>;

/// Where the voice is in a PDF: which words to light up, and the buddy that
/// walks over them.
class PageVoice extends ChangeNotifier {
  PageVoice(this.narrator);
  final Narrator narrator;

  /// The sentence on the printed page, a box for each line.
  List<(int page, Rect box)> sentence = const [];
  Letters sentenceLetters = const [], wordLetters = const [];

  /// From the left to the right edge of the column on the page being read.
  (double, double) column = (0, 1);
  List<(int, Rect)?> _boxes = const [];
  List<Letters> _letters = const [];
  int _word = -1;
  Sentence? _of;
  Object? _words;
  int _job = 0;
  bool _stale = false;

  /// Changes when other words light up. This object itself also tells of every
  /// step of the buddy.
  final lit = ValueNotifier(0);

  Walker? walker;

  /// How solid the buddy is. On a page with tight lines it makes way while paused.
  double shade = 1;

  /// Null while the words of a new sentence are being looked up.
  (int, Rect)? get word => _stale ? null : _word < 0 || _word >= _boxes.length ? sentence.firstOrNull : _boxes[_word];

  /// How much of the word has been said.
  double get done {
    final n = narrator, i = _word;
    if (i < 0 || i >= n.words.length) return 0;
    final w = n.words[i];
    return ((n.sentenceMs + _ahead - w.start) / max(1, w.end - w.start)).clamp(0, 1);
  }

  static const _ahead = 150;

  void clear() {
    _job++;
    sentence = const [];
    sentenceLetters = wordLetters = const [];
    _boxes = const [];
    _letters = const [];
    _word = -1;
    _of = null;
    _words = null;
    _stale = false;
    walker = null;
    lit.value++;
    notifyListeners();
  }

  /// Looks up the words that are being said now.
  void look() {
    final n = narrator, x = n.sentence, d = n.doc;
    if (x == null || d is! PdfScript) return;
    if (x != _of || !identical(n.words, _words)) {
      final fresh = x != _of, words = _words = n.words, s = n.section, job = ++_job;
      _of = x;
      _word = -1;
      _stale = fresh;
      if (fresh) _boxes = const [];
      () async {
        final all = await d.boxes(s, x.start, x.end), letters = await d.letters(s, x.start, x.end);
        final boxes = [for (final w in words) (await d.boxes(s, x.from + w.from, x.from + w.to)).firstOrNull];
        final each = [for (final w in words) await d.letters(s, x.from + w.from, x.from + w.to)];
        final wide = all.isEmpty ? column : await d.column(all.first.$1, all.first.$2);
        if (job != _job) return;
        _stale = false;
        column = wide;
        sentence = all;
        sentenceLetters = letters;
        _boxes = boxes;
        _letters = each;
        if (fresh) wordLetters = const [];
        lit.value++;
      }();
      return;
    }
    final now = n.sentenceMs + _ahead;
    var i = -1;
    while (i + 1 < n.words.length && n.words[i + 1].start <= now) {
      i++;
    }
    if (i == _word || _boxes.length != n.words.length) return;
    _word = i;
    wordLetters = i < 0 ? const [] : _letters[i];
    lit.value++;
  }

  /// Takes the buddy to [box], counted from the start of all the pages.
  /// It stays between [left] and [right].
  void walk(double dt, Rect? box, {required bool still, required bool fresh, required double left, required double right}) {
    final s = app.settings;
    if (box == null || !s.buddyOn || !buddyOpen(s.buddy)) {
      if (walker?.shown ?? false) {
        walker!.hide();
        notifyListeners();
      }
      return;
    }
    final kind = speciesOf(s.buddy);
    if (walker?.species != kind) walker = Walker(kind, listens: true);
    final w = walker!
      ..sleepy = narrator.drowse.depth > .45
      ..size = (box.height * 2.2).clamp(22.0, 60.0) * Guide.sizeOf(s.buddySize);
    final x = box.left + box.width * (still ? .5 : done);
    final target = Offset(max(left + w.half + 4, min(right - w.half - 4, x)), box.top - w.sole);
    if (still || fresh && w.shown) {
      w.place(target);
    } else if (!w.shown) {
      w.appear(target);
    }
    w.step(dt, target, awake: narrator.playing, pull: 17);
    final to = narrator.playing ? 1.0 : .42;
    shade = (shade - to).abs() < .01 ? to : shade + (to - shade) * min(1, dt * 7);
    notifyListeners();
  }

  /// The part of a paragraph that is lit.
  static (int, int)? within(Letters all, int page, ReflowBlock b) {
    for (final (p, from, to) in all) {
      if (p != page) continue;
      var a = -1, z = -1;
      for (var i = 0; i < b.at.length; i++) {
        final k = b.at[i];
        if (k < from || k >= to) continue;
        if (a < 0) a = i;
        z = i + 1;
      }
      if (a >= 0) return (a, z);
    }
    return null;
  }

  @override
  void dispose() {
    _job++;
    lit.dispose();
    super.dispose();
  }
}

/// Lights up the words on the printed page.
class VoiceMarks extends CustomPainter {
  VoiceMarks(this.voice, this.place, {required this.dark, required Listenable moves}) : super(repaint: Listenable.merge([voice.lit, moves]));
  final PageVoice voice;
  final Rect? Function(int page, Rect box) place;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    void band((int, Rect)? x, Color color, double pad) {
      final r = x == null ? null : place(x.$1, x.$2);
      if (r == null || !r.overlaps(Offset.zero & size)) return;
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTRB(r.left - pad, r.top - r.height * .12, r.right + pad, r.bottom + r.height * .12), Radius.circular(min(6, r.height * .3))),
          Paint()
            ..color = color
            ..blendMode = dark ? BlendMode.srcOver : BlendMode.multiply);
    }

    for (final x in voice.sentence) {
      band(x, dark ? const Color(0x2EFFC15C) : const Color(0xFFFFF0D2), 3);
    }
    if (voice._word >= 0 && voice.word != null) band(voice.word, dark ? const Color(0x70FFC15C) : const Color(0xFFFFC766), 2.5);
  }

  @override
  bool shouldRepaint(VoiceMarks old) => old.dark != dark || old.voice != voice;
}

class VoiceBuddy extends CustomPainter {
  VoiceBuddy(this.voice, this.origin, {required this.day, required Listenable moves}) : super(repaint: Listenable.merge([voice, moves]));
  final PageVoice voice;

  /// Where the first page starts on the screen.
  final Offset Function() origin;
  final bool day;

  @override
  void paint(Canvas canvas, Size size) {
    final w = voice.walker;
    if (w == null || !w.shown) return;
    final o = origin();
    canvas
      ..clipRect(Offset.zero & size)
      ..translate(o.dx, o.dy);
    if (voice.shade < 1) canvas.saveLayer(w.bounds.inflate(w.size * .4), Paint()..color = Color.fromRGBO(0, 0, 0, voice.shade));
    w.paint(canvas, day: day);
    if (voice.shade < 1) canvas.restore();
  }

  @override
  bool shouldRepaint(VoiceBuddy old) => old.voice != voice || old.day != day;
}

/// Colours for lit words on a page of the reader's own.
(Color band, Color box, Color ink) voiceInk(bool dark) {
  final c = dark ? A4Colors.night : A4Colors.day;
  return (c.listenBand, c.listenBox, dark ? c.listenText : c.onListenBox);
}
