import '../data/fmt.dart';
import '../data/models.dart';
import '../data/stats.dart';
import '../platform/files.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'covers.dart';
import 'marks_sheet.dart';
import 'shell.dart';
import 'stats_screen.dart';
import 'widgets.dart';

class BookStatsScreen extends StatelessWidget {
  const BookStatsScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app.lib,
    builder: (context, _) {
      final i = app.lib[id];
      if (i == null) return const SizedBox();
      final c = context.c, s = BookStats(app.lib, i);
      final audio = app.lib.audioOf(i), both = audio != null && audio != i, date$ = app.settings.dateFormat;
      final paged = i.kind == Kind.pdf || i.kind == Kind.comic;
      final sessions = s.sessions == 0 ? 'None yet' : '${s.sessions} · avg ${span(s.average)}';
      String at(double speed) => span((s.leftListenMs / 1000 / speed).round());
      final unit = paged ? 'Page' : 'Chapter';
      final here = i.status == Status.want ? 'Not started' : '${i.unit + 1} of ${i.units}';
      final pace = s.leftReading == null ? 'Too early' : span(s.leftReading!);
      final figures = both
          ? [Figure(pace, 'Left reading'), Figure(at(1), 'Left listening'), Figure(span(s.total), 'Time spent')]
          : i.isAudio
          ? [Figure(at(s.speed), 'Left at ${speed(s.speed)}'), Figure(here, 'Chapter'), Figure(span(s.listen), 'Listened')]
          : [Figure(pace, 'Left at your pace'), paged ? Figure('${s.pagesLeft}', 'Pages left') : Figure(here, 'Chapter'), Figure(span(s.read), 'Read so far')];
      final faster = s.speed < 1.5 ? 1.5 : 2.0;
      final rows = <(String, String)>[
        if (both) ...[('Read', span(s.read)), ('Listened', span(s.listen)), (unit, here)],
        if (!both && i.isAudio) ('Time left at ${speed(faster)}', at(faster)),
        if (!both && paged) (unit, here),
        if (s.highlights > 0 || !i.isAudio) ('Highlights', '${s.highlights}'),
        if (s.notes > 0 || !i.isAudio) ('Notes', '${s.notes}'),
        if (i.isAudio || s.bookmarks > 0) ('Bookmarks', '${s.bookmarks}'),
        if (!both) ('Sessions', sessions),
        if (i.isAudio) ('Usual speed', speed(s.speed)),
        ('Started', i.startedAt == null ? 'Not yet' : date(i.startedAt!, date$)),
        if (i.finishedAt != null) ('Finished', date(i.finishedAt!, date$)),
        if (s.last != null)
          (
            both
                ? 'Last opened'
                : i.isAudio
                ? 'Last listened'
                : 'Last read',
            when(s.last!.start, date$),
          ),
      ];
      final (read, listen) = s.split;
      return A4Page(
        width: 560,
        bar: TopBar(
          'Book stats',
          actions: [
            MoreBtn(
              () => [
                MenuItem('Open the book page', A4Icons.info, () => goToItem(i)),
                MenuItem('Highlights and bookmarks', A4Icons.highlighter, () => openSheet<void>(context, (_) => MarksSheet(i), tall: true)),
                MenuItem('Save these stats as a file', A4Icons.arrowDownToLine, () async {
                  String cell(String v) => '"${v.replaceAll('"', '""')}"';
                  final csv = [
                    'Date,Kind,Minutes,From,To',
                    for (final x in app.lib.sessions.where((x) => x.item == i.id || x.item == i.pair))
                      '${date(x.start, 'y-MM-dd')},${cell(x.act == Act.read ? 'Reading' : 'Listening')},${(x.seconds / 60).toStringAsFixed(1)},${(x.from * 100).toStringAsFixed(1)}%,${(x.to * 100).toStringAsFixed(1)}%',
                  ].join('\r\n');
                  if (await Files.saveText('${i.title} sessions.csv', 'text/csv', csv)) showNote('Saved the sessions');
                }),
              ],
            ),
          ],
        ),
        children: [
          const SizedBox(height: 4),
          Center(child: Cover(i, width: 108.6)),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              i.title,
              textAlign: TextAlign.center,
              style: T.titleL.copyWith(color: c.text),
            ),
          ),
          Text(
            i.author,
            textAlign: TextAlign.center,
            style: T.bodyM.copyWith(color: c.text2),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FormatBadge(i.badge, over: false, audio: i.isAudio),
              if (both) ...[const SizedBox(width: 6), FormatBadge(audio.badge, over: false, audio: true)],
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Text(percent(i.progress), style: T.display.copyWith(color: c.text)),
                ),
                const SizedBox(height: 8),
                Bar(read, listen: listen),
                if (both) ...[
                  const SizedBox(height: 8),
                  Row(children: [Dot(c.accent, 'Read'), const SizedBox(width: 16), Dot(c.listen, 'Listened')]),
                ],
              ],
            ),
          ),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Card$(figures, pad: 14)),
          const SizedBox(height: 6),
          for (final (n, (name, value)) in rows.indexed)
            MergeSemantics(
              child: Container(
                height: 51 * grow(context),
                margin: const EdgeInsets.symmetric(horizontal: 20),
                decoration: BoxDecoration(
                  border: n == rows.length - 1 ? null : Border(bottom: BorderSide(color: c.line)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(name, style: T.bodyL.copyWith(color: c.text2)),
                    ),
                    Text(value, style: T.bodyL.copyWith(color: c.text)),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}
