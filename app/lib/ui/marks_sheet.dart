import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/models.dart';
import '../motion/style.dart' show Motion;
import '../platform/files.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'open.dart';
import 'widgets.dart';

const markColors = [Color(0xFFA98BFF), Color(0xFFE8C547), Color(0xFF5BD69B), Color(0xFFFF8A7A)];

/// Where a highlight in a PDF is, in parts of its page.
List<Rect> markBoxes(Saved s) => [
      for (final b in (s.place['boxes'] as List? ?? const []).cast<List<dynamic>>())
        Rect.fromLTRB((b[0] as num).toDouble(), (b[1] as num).toDouble(), (b[2] as num).toDouble(), (b[3] as num).toDouble()),
    ];

Future<void> exportMarks(BuildContext context, Item i) async {
  final pick = await pickOne<String>(
    context,
    t('marks.exportTitle'),
    const {'md': 'Markdown', 'csv': 'CSV'},
    '',
    subs: {'md': t('marks.markdownSub'), 'csv': t('marks.csvSub')},
  );
  if (pick == null) return;
  final audio = app.lib.audioOf(i);
  var text = app.lib.exportMarks(i, csv: pick == 'csv');
  if (audio != null && audio != i && app.lib.savedIn(audio).isNotEmpty) text += '\n${app.lib.exportMarks(audio, csv: pick == 'csv')}';
  if (await Files.saveText('${i.title} notes.$pick', pick == 'csv' ? 'text/csv' : 'text/markdown', text)) showNote(t('marks.exported'));
}

/// Writes or changes a note. Null when the reader thought better of it.
Future<String?> writeNote(BuildContext context, {String text = '', String quote = '', int color = 0, bool listen = false}) {
  if (Motion.read(context).at(Place.write) == null) return askText(context, t('marks.note'), text: text, lines: 6);
  return openSheet<String>(context, (_) => _NoteSheet(text, quote, listen ? null : markColors[color % 4]), tall: true);
}

class _NoteSheet extends StatefulWidget {
  const _NoteSheet(this.text, this.quote, this.color);
  final String text, quote;
  final Color? color;
  @override
  State<_NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<_NoteSheet> {
  late final _field = TextEditingController(text: widget.text)..addListener(() => setState(() {}));
  bool _stuck = false;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, clean = _field.text == widget.text;
    return PopScope(
      // A tap beside it doesn't throw away what was written.
      canPop: clean,
      onPopInvokedWithResult: (did, _) => did ? null : setState(() => _stuck = true),
      child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 6), children: [
        Text(t(widget.text.isEmpty ? 'marks.addNote' : 'marks.editNote'), style: T.titleL.copyWith(color: c.text)),
        const SizedBox(height: 12),
        if (widget.quote.isNotEmpty) ...[
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(width: 4, decoration: BoxDecoration(color: widget.color ?? c.listen, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 12),
              Expanded(child: Text(widget.quote, maxLines: 3, overflow: TextOverflow.ellipsis, style: T.bodyM.copyWith(color: c.text2))),
            ]),
          ),
          const SizedBox(height: 16),
        ],
        Field(controller: _field, hint: t('marks.noteHint'), lines: 6, auto: true, place: Place.write, onSubmit: (v) => Navigator.pop(context, v.trim())),
        if (_stuck && !clean)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(children: [
              Expanded(child: Text(t('marks.notKept'), style: T.bodyS.copyWith(color: c.text2))),
              A4Button(t('marks.throwAway'), () => Navigator.pop(context), look: Look.text),
            ]),
          ),
        const SizedBox(height: 8),
      ]),
    );
  }
}

/// Highlights, notes and bookmarks of one book.
class MarksSheet extends StatefulWidget {
  const MarksSheet(this.item, {super.key, this.onGo, this.only, this.bare = false});
  final Item item;

  /// Inside a reader, jumps there instead of opening the book again.
  final void Function(Saved)? onGo;
  final MarkKind? only;

  /// Leaves out the title and doesn't close anything itself.
  final bool bare;
  @override
  State<MarksSheet> createState() => _MarksSheetState();
}

class _MarksSheetState extends State<MarksSheet> {
  late MarkKind? _show = widget.only;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app.lib,
    builder: (context, _) {
      final c = context.c, i = widget.item;
      final audio = app.lib.audioOf(i);
      final all = [...app.lib.savedIn(i), if (widget.onGo == null && audio != null && audio != i) ...app.lib.savedIn(audio)]
        ..sort((a, b) => a.at.compareTo(b.at));
      final list = all.where((s) => _show == null || (_show == MarkKind.note ? s.note.isNotEmpty : s.kind == _show)).toList();
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitle(
            widget.only == MarkKind.bookmark ? t('marks.bookmarks') : t('marks.title'),
            trailing: all.isEmpty ? null : A4Button(t('marks.export'), () => exportMarks(context, i), look: Look.text),
          ),
          if (widget.only == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (k, name) in [(null, t('marks.all')), (MarkKind.highlight, t('marks.highlights')), (MarkKind.note, t('marks.notes')), (MarkKind.bookmark, t('marks.bookmarks'))])
                    A4Chip(name, on: _show == k, onTap: () => setState(() => _show = k)),
                ],
              ),
            ),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
              child: Text(
                i.isAudio
                    ? widget.only == MarkKind.bookmark ? t('marks.noneListening') : t('marks.noneAudio')
                    : t('marks.noneReading'),
                textAlign: TextAlign.center,
                style: T.bodyM.copyWith(color: c.text2),
              ),
            ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: list.length,
              itemBuilder: (context, n) => _MarkRow(
                list[n],
                onTap: () {
                  final s = list[n];
                  if (!widget.bare) Navigator.pop(context);
                  if (widget.onGo != null) {
                    widget.onGo!(s);
                  } else {
                    openBook(context, app.lib[s.item]!, place: s.place);
                  }
                },
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _MarkRow extends StatelessWidget {
  const _MarkRow(this.s, {required this.onTap});
  final Saved s;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    // A page has no words to keep, so its bookmark holds its name as it was then.
    final words = s.kind == MarkKind.bookmark && s.place['page'] is int ? t('common.page', {'n': (s.place['page'] as int) + 1}) : s.text;
    final where = switch (s.place) {
      {'ms': final int ms} => timer(ms),
      {'page': final int p} => t('common.page', {'n': p + 1}),
      _ => percent(s.at),
    };
    return Tap(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 4, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (s.kind == MarkKind.bookmark)
              A4Icon(A4Icons.bookmark, size: 20, color: s.place.containsKey('ms') ? c.listenText : c.accent)
            else
              Container(
                width: 4,
                height: 40,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(color: markColors[s.color % 4], borderRadius: BorderRadius.circular(2)),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (words.isNotEmpty)
                    Text(
                      words,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: T.bodyM.copyWith(color: c.text),
                    ),
                  if (s.note.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      s.note,
                      style: T.bodyM.copyWith(color: c.text2, fontStyle: FontStyle.italic),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text('$where · ${when(s.createdAt)}', style: T.bodyS.copyWith(color: c.text3)),
                ],
              ),
            ),
            MoreBtn(
              () => [
                MenuItem(s.note.isEmpty ? t('marks.addNote') : t('marks.editNote'), A4Icons.stickyNote, () async {
                  final note = await writeNote(context, text: s.note, quote: s.text, color: s.color, listen: s.place.containsKey('ms'));
                  if (note == null) return;
                  s
                    ..note = note
                    ..updatedAt = clock();
                  app.lib.putSaved(s);
                }),
                MenuItem(t('common.delete'), A4Icons.trash2, () {
                  app.lib.dropSaved(s);
                  showNote(t('common.deleted'), action: t('common.undo'), onAction: () => app.lib.putSaved(s..updatedAt = clock()));
                }, danger: true),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
