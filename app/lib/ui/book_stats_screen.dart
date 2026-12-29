import '../data/fmt.dart';
import '../data/lang.dart';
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
      final sessions = s.sessions == 0 ? t('stats.noneYet') : t('stats.book.sessions', {'n': s.sessions, 'time': span(s.average)});
      String at(double speed) => span((s.leftListenMs / 1000 / speed).round());
      final unit = t(paged ? 'stats.book.page' : 'stats.book.chapter');
      final here = i.status == Status.want ? t('common.notStarted') : t('stats.book.spot', {'n': i.unit + 1, 'all': i.units});
      final pace = s.leftReading == null ? t('stats.book.tooEarly') : span(s.leftReading!);
      final figures = both
          ? [Figure(pace, t('stats.book.leftReading')), Figure(at(1), t('stats.book.leftListening')), Figure(span(s.total), t('stats.book.timeSpent'))]
          : i.isAudio
          ? [Figure(at(s.speed), t('stats.book.leftAt', {'speed': speed(s.speed)})), Figure(here, t('stats.book.chapter')), Figure(span(s.listen), t('stats.book.listened'))]
          : [Figure(pace, t('stats.book.leftAtPace')), paged ? Figure('${s.pagesLeft}', t('stats.book.pagesLeft')) : Figure(here, t('stats.book.chapter')), Figure(span(s.read), t('stats.book.readSoFar'))];
      final faster = s.speed < 1.5 ? 1.5 : 2.0;
      final rows = <(String, String)>[
        if (both) ...[(t('stats.book.read'), span(s.read)), (t('stats.book.listened'), span(s.listen)), (unit, here)],
        if (!both && i.isAudio) (t('stats.book.timeLeftAt', {'speed': speed(faster)}), at(faster)),
        if (!both && paged) (unit, here),
        if (s.highlights > 0 || !i.isAudio) (t('common.highlights'), '${s.highlights}'),
        if (s.notes > 0 || !i.isAudio) (t('common.notes'), '${s.notes}'),
        if (i.isAudio || s.bookmarks > 0) (t('common.bookmarks'), '${s.bookmarks}'),
        if (!both) (t('stats.book.sessionsLabel'), sessions),
        if (i.isAudio) (t('stats.book.usualSpeed'), speed(s.speed)),
        (t('stats.book.started'), i.startedAt == null ? t('stats.book.notYet') : date(i.startedAt!, date$)),
        if (i.finishedAt != null) (t('stats.book.finished'), date(i.finishedAt!, date$)),
        if (s.last != null)
          (
            t(both
                ? 'stats.book.lastOpened'
                : i.isAudio
                ? 'stats.book.lastListened'
                : 'stats.book.lastRead'),
            when(s.last!.start, date$),
          ),
      ];
      final (read, listen) = s.split;
      return A4Page(
        width: 560,
        bar: TopBar(
          t('item.stats'),
          actions: [
            MoreBtn(
              () => [
                MenuItem(t('stats.book.openPage'), A4Icons.info, () => goToItem(i)),
                MenuItem(t('item.marks'), A4Icons.highlighter, () => openSheet<void>(context, (_) => MarksSheet(i), tall: true)),
                MenuItem(t('stats.book.save'), A4Icons.arrowDownToLine, () async {
                  String cell(String v) => '"${v.replaceAll('"', '""')}"';
                  final csv = [
                    [t('stats.file.date'), t('stats.file.kind'), t('stats.file.minutes'), t('stats.file.from'), t('stats.file.to')].join(','),
                    for (final x in app.lib.sessions.where((x) => x.item == i.id || x.item == i.pair))
                      '${date(x.start, 'y-MM-dd')},${cell(t(x.act == Act.read ? 'common.reading' : 'common.listening'))},${(x.seconds / 60).toStringAsFixed(1)},${(x.from * 100).toStringAsFixed(1)}%,${(x.to * 100).toStringAsFixed(1)}%',
                  ].join('\r\n');
                  if (await Files.saveText('${i.title} sessions.csv', 'text/csv', csv)) showNote(t('stats.book.saved'));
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
                  Wrap(spacing: 16, children: [Dot(c.accent, t('stats.book.read')), Dot(c.listen, t('stats.book.listened'))]),
                ],
              ],
            ),
          ),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Card$(figures, pad: 14)),
          const SizedBox(height: 6),
          for (final (n, (name, value)) in rows.indexed)
            MergeSemantics(
              child: Container(
                constraints: BoxConstraints(minHeight: 51 * grow(context)),
                margin: const EdgeInsets.symmetric(horizontal: 20),
                decoration: BoxDecoration(
                  border: n == rows.length - 1 ? null : Border(bottom: BorderSide(color: c.line)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(name, style: T.bodyL.copyWith(color: c.text2)),
                    ),
                    const SizedBox(width: 12),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 180),
                      child: Text(value, textAlign: TextAlign.end, style: T.bodyL.copyWith(color: c.text)),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}
