import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/lang.dart';
import '../data/models.dart';
import '../data/open_library.dart';
import '../formats/book.dart';
import '../motion/data.dart' show ButtonData;
import '../motion/haptics.dart';
import '../motion/routes.dart' show SkinMenuRoute;
import '../motion/style.dart' show Motion;
import '../reader/layout.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'marks_sheet.dart';
import 'soon.dart';
import 'widgets.dart';

/// The bar and the two handles around selected words.
class SelectionBar extends StatefulWidget {
  const SelectionBar({super.key, required this.boxes, this.open, required this.onHandle, this.onGrab, required this.onColor, required this.onNote, required this.onCopy, required this.onCopied, required this.onLook, required this.onTranslate, this.onSay, this.onDelete, this.colors = true, this.handles = true, this.floor = 0});
  final List<Rect> Function() boxes;
  final Saved? open;
  final ValueChanged<Offset> onHandle;
  final void Function({required bool end})? onGrab;
  final ValueChanged<int> onColor;
  final VoidCallback onNote, onCopy, onLook, onTranslate;

  /// The copy was made and shown, so the bar may go.
  final VoidCallback onCopied;

  /// Teaches the voice how to say it. There while a book is read out.
  final VoidCallback? onSay, onDelete;
  final bool colors, handles;

  /// Room to keep free at the bottom.
  final double floor;
  @override
  State<SelectionBar> createState() => _SelectionBarState();
}

class _SelectionBarState extends State<SelectionBar> {
  Offset _grab = Offset.zero;
  Timer? _gone;

  @override
  void dispose() {
    _gone?.cancel();
    super.dispose();
  }

  void _copy() {
    widget.onCopy();
    if (Motion.read(context).at(Place.copy) == null) {
      showNote(t('reader.copied'));
      return widget.onCopied();
    }
    // It says so itself, and then all of it goes.
    _gone ??= Timer(const Duration(milliseconds: 1300), widget.onCopied);
  }

  Widget _handle(Rect r, {required bool end}) {
    final color = context.c.accent;
    final p = end ? r.bottomRight : r.bottomLeft;
    return Positioned(
      left: p.dx - 20,
      top: p.dy - 6,
      child: RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          PanGestureRecognizer: GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
              PanGestureRecognizer.new,
              (g) => g
                ..onStart = ((d) {
                  _grab = p - d.globalPosition - Offset(0, r.height / 2);
                  widget.onGrab?.call(end: end);
                })
                ..onUpdate = ((d) {
                  final before = '${widget.boxes()}';
                  widget.onHandle(d.globalPosition + _grab);
                  if ('${widget.boxes()}' != before) Haptic.tick();
                })),
        },
        child: SizedBox(
          width: 40,
          height: 40,
          child: Align(
            alignment: end ? const Alignment(.36, -.5) : const Alignment(-.36, -.5),
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(end ? 0 : 9), topRight: Radius.circular(end ? 9 : 0), bottomLeft: const Radius.circular(9), bottomRight: const Radius.circular(9)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final boxes = widget.boxes();
    if (boxes.isEmpty) return const SizedBox();
    final c = context.c, size = MediaQuery.sizeOf(context), pad = MediaQuery.paddingOf(context);
    final top = boxes.map((b) => b.top).reduce(min), bottom = boxes.map((b) => b.bottom).reduce(max);
    final w = min(348.0, size.width - 16), note = widget.open?.note ?? '';
    final words = note.isEmpty ? null : (TextPainter(text: TextSpan(text: note, style: T.bodyM), textDirection: TextDirection.ltr, maxLines: 5, ellipsis: '…', textScaler: MediaQuery.textScalerOf(context))..layout(maxWidth: w - 32));
    final h = 108.0 + (words == null ? 0 : words.height + 17) + (widget.onSay == null ? 0 : 48);
    words?.dispose();
    final y = top - h - 12 > pad.top ? top - h - 12 : min(bottom + 40, size.height - h - max(pad.bottom, widget.floor) - 12);
    final x = ((boxes.first.left + boxes.last.right) / 2 - w / 2).clamp(8.0, size.width - w - 8);
    Widget act(String label, VoidCallback go, {Color? color}) => Expanded(
          child: Tap(
            radius: 8,
            onTap: go,
            child: SizedBox(height: 44, child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1, style: T.labelL.copyWith(color: color ?? c.text))))),
          ),
        );
    return Stack(children: [
      if (widget.open == null && widget.handles) ...[_handle(boxes.first, end: false), _handle(boxes.last, end: true)],
      Positioned(
        left: x,
        top: y,
        width: w,
        child: Container(
          decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 4))]),
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (note.isNotEmpty) ...[
              Tap(
                radius: 8,
                tip: t('marks.editNote'),
                onTap: widget.onNote,
                child: Padding(padding: const EdgeInsets.fromLTRB(8, 6, 8, 6), child: Text(note, maxLines: 5, overflow: TextOverflow.ellipsis, style: T.bodyM.copyWith(color: c.text))),
              ),
              Container(height: 1, margin: const EdgeInsets.fromLTRB(8, 0, 8, 4), color: c.lineStrong),
            ],
            Row(children: [
              if (widget.colors)
                for (var i = 0; i < 4; i++)
                  Tap(
                    circle: true,
                    tip: t(const ['marks.violet', 'marks.yellow', 'marks.green', 'marks.coral'][i]),
                    onTap: () => widget.onColor(i),
                    child: SizedBox(
                      width: 48,
                      height: 44,
                      child: Center(
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(color: markColors[i], shape: BoxShape.circle, border: widget.open?.color == i ? Border.all(color: c.text, width: 2.5) : null),
                        ),
                      ),
                    ),
                  ),
              const Spacer(),
              if (widget.onDelete != null) IconBtn(A4Icons.trash2, t('marks.deleteHighlight'), widget.onDelete, size: 20, box: 44, color: c.error),
              IconBtn(A4Icons.stickyNote, widget.open?.note.isNotEmpty ?? false ? t('marks.editNote') : t('marks.addNote'), widget.onNote, size: 20, box: 44),
            ]),
            Row(children: [
              Expanded(child: Placed(Place.copy, ButtonData(t('reader.copy'), _copy, look: Look.text, done: t('reader.copied')), plain: (context, d) => Row(children: [act(d.label, _copy)]))),
              act(t('reader.lookUp'), widget.onLook),
              act(t('reader.translate'), widget.onTranslate),
            ]),
            if (widget.onSay != null) Row(children: [act(t('say.title'), widget.onSay!, color: c.listenText)]),
          ]),
        ),
      ),
    ]);
  }
}

/// The language of the app. Google has no Naijá.
String get _to => Lang.code == 'pcm' ? 'en' : Lang.code;

Future<void> translate(String text) => launchUrl(
      Uri.https('translate.google.com', '/', {'sl': 'auto', 'tl': _to, 'text': text, 'op': 'translate'}),
      mode: LaunchMode.externalApplication,
    );

class _Sense {
  _Sense(this.part, this.meanings);
  final String part;
  final List<String> meanings;
}

Future<List<_Sense>> _define(String word) async {
  final data = await getJson(Uri.https('en.wiktionary.org', '/api/rest_v1/page/definition/${Uri.encodeComponent(word)}')) as Map<String, dynamic>;
  final list = (data['en'] ?? data.values.firstOrNull) as List? ?? const [];
  String plain(String h) => h.replaceAll(RegExp(r'<[^>]+>'), '').replaceAll('&nbsp;', ' ').replaceAll('&amp;', '&').replaceAll('&quot;', '"').replaceAll('&#39;', '\'').trim();
  return [
    for (final e in list.cast<Map<String, dynamic>>())
      _Sense(e['partOfSpeech'] as String? ?? '', [
        for (final m in (e['definitions'] as List).cast<Map<String, dynamic>>())
          if (plain(m['definition'] as String? ?? '') case final t when t.isNotEmpty) t,
      ]),
  ];
}

/// Opens [body] beside what it is about, or as a sheet when there are no animations or no such place.
Future<void> openBeside(BuildContext context, Rect? from, WidgetBuilder body) {
  final skin = Motion.read(context).at(Place.lookup);
  if (skin != null && from != null) return Navigator.of(context, rootNavigator: true).push(SkinMenuRoute(context: context, skin: skin, from: from, child: Builder(builder: body)));
  return openSheet<void>(context, (context) => SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: body(context)));
}

/// What a small number in the text leads to.
Future<void> openFootnote(BuildContext context, Rect? from, String text, VoidCallback onGo) => openBeside(
      context,
      from,
      (context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(header: true, child: Text(t('marks.note'), style: T.labelM.copyWith(color: context.c.accent))),
        const SizedBox(height: 6),
        Text(text, style: T.bodyM.copyWith(color: context.c.text)),
        const SizedBox(height: 8),
        A4Button(t('reader.goThere'), () {
          Navigator.pop(context);
          onGo();
        }, look: Look.text),
      ]),
    );

/// Asks Wiktionary for a word. [from] is where it stands on the screen.
Future<void> lookUpWord(BuildContext context, String text, String? language, {Rect? from}) async {
  final word = text.trim().split(RegExp(r'\s+')).take(3).join(' ').replaceAll(RegExp(r'^[^\p{L}]+|[^\p{L}]+$', unicode: true), '');
  if (word.isEmpty) return;
  Future<List<_Sense>> find() async {
    for (final w in {word, word.toLowerCase(), if (word.toLowerCase().endsWith("'s") || word.toLowerCase().endsWith('’s')) word.toLowerCase().substring(0, word.length - 2)}) {
      try {
        final r = await _define(w);
        if (r.isNotEmpty) return r;
      } on HttpException catch (e) {
        if (e.message != 'status 404') rethrow;
      }
    }
    return const [];
  }

  await openBeside(context, from, (_) => _Meaning(word, find));
}

class _Meaning extends StatefulWidget {
  const _Meaning(this.word, this.find);
  final String word;
  final Future<List<_Sense>> Function() find;
  @override
  State<_Meaning> createState() => _MeaningState();
}

class _MeaningState extends State<_Meaning> {
  late Future<List<_Sense>> _found = widget.find();

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _found,
        builder: (context, f) {
          final c = context.c, busy = f.connectionState != ConnectionState.done, said = f.hasError ? t('reader.noDictionary') : !busy && f.data!.isEmpty ? t('reader.noEntry') : null;
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Semantics(header: true, child: Text(widget.word, style: T.titleL.copyWith(color: c.text)))),
              if (busy) Moment(t('reader.lookingUp'), size: 48),
            ]),
            if (said != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(said, style: T.bodyM.copyWith(color: c.text2))),
            if (f.hasError && !busy) Align(alignment: Alignment.centerLeft, child: A4Button(t('common.tryAgain'), () => setState(() => _found = widget.find()), look: Look.text)),
            for (final s in busy ? const <_Sense>[] : f.data ?? const <_Sense>[]) ...[
              Padding(padding: const EdgeInsets.only(top: 12, bottom: 4), child: Text(s.part, style: T.labelM.copyWith(color: c.accent))),
              for (final (i, m) in s.meanings.take(6).indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: 24, child: Text('${i + 1}.', style: T.bodyM.copyWith(color: c.text3))),
                    Expanded(child: Text(m, style: T.bodyM.copyWith(color: c.text))),
                  ]),
                ),
            ],
            const SizedBox(height: 10),
            Text(t('reader.fromWiktionary'), style: T.bodyS.copyWith(color: c.text3)),
          ]);
        },
      );
}

/// A picture from a book, on its own, to look at closely.
class PictureView extends StatefulWidget {
  const PictureView(this.book, this.section, this.src, {super.key});
  final RawBook book;
  final int section;
  final String src;
  @override
  State<PictureView> createState() => _PictureViewState();
}

class _PictureViewState extends State<PictureView> {
  late final Future<Uint8List?> _bytes = pictureBytes(widget.book, widget.section, widget.src);
  @override
  Widget build(BuildContext context) => CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.maybePop(context)},
      child: Focus(autofocus: true, child: ColoredBox(
        color: const Color(0xFF000000),
        child: Stack(children: [
          Positioned.fill(
            child: FutureBuilder(
              future: _bytes,
              builder: (context, f) => f.data == null ? Moment(t('reader.opening')) : InteractiveViewer(maxScale: 8, child: Center(child: Image.memory(f.data!, fit: BoxFit.contain, width: double.infinity, height: double.infinity))),
            ),
          ),
          SafeArea(child: Padding(padding: const EdgeInsets.all(8), child: IconBtn(A4Icons.x, t('common.close'), () => Navigator.pop(context), color: A4Colors.night.text, back: A4Colors.scrim))),
        ]),
      )));
}
