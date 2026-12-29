import '../data/fmt.dart';
import '../data/models.dart';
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

const markNames = ['Violet', 'Yellow', 'Green', 'Coral'];

Future<void> exportMarks(BuildContext context, Item i) async {
  final pick = await pickOne<String>(
    context,
    'Export highlights and notes',
    const {'md': 'Markdown', 'csv': 'CSV'},
    '',
    subs: const {'md': 'Easy to read, for notes apps', 'csv': 'A table, for spreadsheets'},
  );
  if (pick == null) return;
  final audio = app.lib.audioOf(i);
  var text = app.lib.exportMarks(i, csv: pick == 'csv');
  if (audio != null && audio != i && app.lib.savedIn(audio).isNotEmpty) text += '\n${app.lib.exportMarks(audio, csv: pick == 'csv')}';
  if (await Files.saveText('${i.title} notes.$pick', pick == 'csv' ? 'text/csv' : 'text/markdown', text)) showNote('Saved your notes');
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
            widget.only == MarkKind.bookmark ? 'Bookmarks' : 'Highlights and bookmarks',
            trailing: all.isEmpty ? null : A4Button('Export', () => exportMarks(context, i), look: Look.text),
          ),
          if (widget.only == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (k, name) in const [(null, 'All'), (MarkKind.highlight, 'Highlights'), (MarkKind.note, 'Notes'), (MarkKind.bookmark, 'Bookmarks')])
                    A4Chip(name, on: _show == k, onTap: () => setState(() => _show = k)),
                ],
              ),
            ),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
              child: Text(
                i.isAudio
                    ? widget.only == MarkKind.bookmark ? 'Nothing saved yet. The button above keeps this moment.' : 'Nothing saved yet. Tap Bookmarks in the player to keep a moment.'
                    : 'Nothing saved yet. Select words while you read to highlight them.',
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
    final where = switch (s.place) {
      {'ms': final int ms} => timer(ms),
      {'page': final int p} => 'Page ${p + 1}',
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
                  if (s.text.isNotEmpty)
                    Text(
                      s.text,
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
                MenuItem(s.note.isEmpty ? 'Add a note' : 'Edit the note', A4Icons.stickyNote, () async {
                  final t = await askText(context, 'Note', text: s.note, lines: 6);
                  if (t == null) return;
                  s
                    ..note = t
                    ..updatedAt = clock();
                  app.lib.putSaved(s);
                }),
                MenuItem('Delete', A4Icons.trash2, () {
                  app.lib.dropSaved(s);
                  showNote('Deleted', action: 'Undo', onAction: () => app.lib.putSaved(s..updatedAt = clock()));
                }, danger: true),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
