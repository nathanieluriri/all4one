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
import '../reader/layout.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'marks_sheet.dart';
import 'widgets.dart';

/// The bar and the two handles around selected words.
class SelectionBar extends StatefulWidget {
  const SelectionBar({super.key, required this.boxes, this.open, required this.onHandle, this.onGrab, required this.onColor, required this.onNote, required this.onCopy, required this.onLook, required this.onTranslate, this.onDelete, this.colors = true, this.handles = true, this.floor = 0});
  final List<Rect> Function() boxes;
  final Saved? open;
  final ValueChanged<Offset> onHandle;
  final void Function({required bool end})? onGrab;
  final ValueChanged<int> onColor;
  final VoidCallback onNote, onCopy, onLook, onTranslate;
  final VoidCallback? onDelete;
  final bool colors, handles;

  /// Room to keep free at the bottom.
  final double floor;
  @override
  State<SelectionBar> createState() => _SelectionBarState();
}

class _SelectionBarState extends State<SelectionBar> {
  Offset _grab = Offset.zero;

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
                ..onUpdate = ((d) => widget.onHandle(d.globalPosition + _grab))),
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
    final h = 104.0 + (words == null ? 0 : words.height + 17);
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
              act(t('reader.copy'), widget.onCopy),
              act(t('reader.lookUp'), widget.onLook),
              act(t('reader.translate'), widget.onTranslate),
            ]),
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

Future<void> lookUpWord(BuildContext context, String text, String? language) async {
  final word = text.trim().split(RegExp(r'\s+')).take(3).join(' ').replaceAll(RegExp(r'^[^\p{L}]+|[^\p{L}]+$', unicode: true), '');
  if (word.isEmpty) return;
  Future<List<_Sense>> find() async {
    for (final w in {word, word.toLowerCase(), if (word.toLowerCase().endsWith("'s") || word.toLowerCase().endsWith('’s')) word.toLowerCase().substring(0, word.length - 2)}) {
      try {
        final r = await _define(w);
        if (r.isNotEmpty) return r;
      } on HttpException {
        continue;
      }
    }
    return const [];
  }

  final result = find();
  await openSheet<void>(
    context,
    (context) => FutureBuilder(
      future: result,
      builder: (context, f) {
        final c = context.c;
        return ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), children: [
          Text(word, style: T.headline.copyWith(color: c.text)),
          const SizedBox(height: 8),
          if (f.connectionState != ConnectionState.done)
            Text(t('reader.lookingUp'), style: T.bodyM.copyWith(color: c.text2))
          else if (f.hasError)
            Text(t('reader.noDictionary'), style: T.bodyM.copyWith(color: c.text2))
          else if (f.data!.isEmpty)
            Text(t('reader.noEntry'), style: T.bodyM.copyWith(color: c.text2)),
          for (final s in f.data ?? const <_Sense>[]) ...[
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
          const SizedBox(height: 12),
          Text(t('reader.fromWiktionary'), style: T.bodyS.copyWith(color: c.text3)),
        ]);
      },
    ),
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
              builder: (context, f) => f.data == null ? const SizedBox() : InteractiveViewer(maxScale: 8, child: Center(child: Image.memory(f.data!, fit: BoxFit.contain, width: double.infinity, height: double.infinity))),
            ),
          ),
          SafeArea(child: Padding(padding: const EdgeInsets.all(8), child: IconBtn(A4Icons.x, t('common.close'), () => Navigator.pop(context), color: A4Colors.night.text, back: A4Colors.scrim))),
        ]),
      )));
}
