import '../data/fmt.dart';
import '../data/models.dart';
import '../data/stats.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'book_stats_screen.dart';
import 'covers.dart';
import 'shell.dart';
import 'widgets.dart';

class Figure extends StatelessWidget {
  const Figure(this.value, this.label, {super.key, this.icon, this.big = false});
  final String value, label;
  final Widget? icon;
  final bool big;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return MergeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Text(value, maxLines: 1, style: (big ? T.headline : T.titleM).copyWith(color: c.text)),
            ),
          ),
          SizedBox(height: big ? 4 : 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: T.bodyS.copyWith(color: c.text2),
          ),
          if (icon != null) ...[const SizedBox(height: 4), icon!],
        ],
      ),
    );
  }
}

class Card$ extends StatelessWidget {
  const Card$(this.children, {super.key, this.pad = 18});
  final List<Widget> children;
  final double pad;
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: 12, vertical: pad),
    decoration: BoxDecoration(color: context.c.surface2, borderRadius: BorderRadius.circular(16)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final w in children) Expanded(child: w)],
    ),
  );
}

class Dot extends StatelessWidget {
  const Dot(this.color, this.label, {super.key});
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(label, style: T.labelM.copyWith(color: context.c.text2)),
    ],
  );
}

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app.lib,
    builder: (context, _) {
      final s = Stats(app.lib);
      final wide = MediaQuery.sizeOf(context).width >= 1000;
      final left = [_overview(context, s), _week(context, s), _today(context, s)];
      final right = [
        if (s.total > 0) ...[_formats(context, s), _books(context, s)],
        _library(context, s),
        _saved(context),
      ];
      Widget column(List<Widget> w) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final x in w) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 28), child: x)],
      );
      return A4Page(
        width: wide ? 1080 : 640,
        bar: const TopBar('Stats', root: true),
        padding: const EdgeInsets.only(top: 12, bottom: 90),
        children: [
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: column(left)),
                Expanded(child: column(right)),
              ],
            )
          else
            column([...left, ...right]),
        ],
      );
    },
  );

  Widget _section(String name, List<Widget> children) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [SectionRule(name), const SizedBox(height: 14), ...children]);

  Widget _overview(BuildContext context, Stats s) {
    final c = context.c;
    return _section('Overview', [
      Card$([
        Figure(
          '${app.lib.titles.length}',
          'In library',
          big: true,
          icon: A4Icon(A4Icons.libraryBig, size: 22, color: c.accent, rest: c.icon),
        ),
        Figure(span(s.total), 'All time', big: true, icon: A4Icon(A4Icons.clock, size: 22, color: c.icon)),
        Figure(many(s.streak, 'day'), 'Streak', big: true, icon: A4Icon(A4Icons.flame, size: 22, color: c.accent)),
      ]),
    ]);
  }

  Widget _week(BuildContext context, Stats s) {
    final c = context.c;
    final read = s.days.fold(0, (n, d) => n + d.read), listen = s.days.fold(0, (n, d) => n + d.listen);
    final most = s.days.fold(1, (n, d) => d.total > n ? d.total : n);
    return _section('Last 7 days', [
      Card$([
        Figure(span(read + listen), 'Total'),
        Figure(span(read), 'Reading'),
        Figure(span(listen), 'Listening'),
        Figure(span((read + listen) ~/ 7), 'Daily average'),
      ], pad: 16),
      const SizedBox(height: 14),
      Row(children: [Dot(c.accent, 'Reading'), const SizedBox(width: 16), Dot(c.listen, 'Listening')]),
      const SizedBox(height: 14),
      for (final (i, d) in s.days.indexed)
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(dayName(d.day) + (i == 0 ? ' · Today' : ''), style: T.bodyM.copyWith(color: c.text)),
                    ),
                    Text(span(d.total), style: T.labelL.copyWith(color: d.total == 0 ? c.text3 : c.text)),
                  ],
                ),
                const SizedBox(height: 8),
                Bar(d.read / most, listen: d.listen / most),
              ],
            ),
          ),
        ),
    ]);
  }

  Widget _today(BuildContext context, Stats s) {
    final c = context.c;
    final t = s.days.first, last = s.last, item = app.lib[last?.item];
    Widget half(String caption, String value, Widget sub) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(caption, style: T.labelS.copyWith(color: c.text3)),
          const SizedBox(height: 4),
          Text(value, style: T.headline.copyWith(color: c.text)),
          const SizedBox(height: 4),
          sub,
        ],
      ),
    );
    return _section('Today', [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(16)),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              half('TODAY', span(t.total), Text('${span(t.read)} reading\n${span(t.listen)} listening', style: T.bodyS.copyWith(color: c.text2))),
              Container(width: 1, margin: const EdgeInsets.symmetric(horizontal: 20), color: c.line),
              half(
                'LAST SESSION',
                last == null ? 'None yet' : span(last.seconds),
                last == null
                    ? Text('Open a book to start one', style: T.bodyS.copyWith(color: c.text2))
                    : Row(
                        children: [
                          A4Icon2(last.act == Act.listen ? A4Icons.headphones : A4Icons.bookOpen, last.act == Act.listen ? c.listenText : c.accent, size: 14),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              item == null ? 'A deleted book' : app.lib.titleOf(item).title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: T.bodyS.copyWith(color: c.text2),
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    ]);
  }

  Widget _formats(BuildContext context, Stats s) {
    final c = context.c;
    final used = s.used, share = s.shares;
    final first = used.first, next = used.elementAtOrNull(1);
    final gap = next == null ? null : share[first.fmt]! - share[next.fmt]!;
    final close = next == null
        ? ''
        : gap! <= 3
        ? ', just ahead of ${formatName(next.fmt).$1}'
        : ', ahead of ${formatName(next.fmt).$1}';
    return _section('Formats you use most', [
      Text('${first.fmt.toUpperCase()} is your top format', style: T.titleL.copyWith(color: c.text)),
      const SizedBox(height: 4),
      Text('${share[first.fmt]}% of your ${span(s.total)}$close.', style: T.bodyM.copyWith(color: c.text2)),
      const SizedBox(height: 14),
      for (final (i, f) in used.indexed)
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 28,
                      child: Center(
                        child: Text('${i + 1}', style: T.headline.copyWith(color: f.audio ? c.listenText : c.accent)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(formatName(f.fmt).$1, style: T.titleS.copyWith(color: c.text)),
                          Text(f.files == 0 ? 'No longer here' : many(f.files, formatName(f.fmt).$2), style: T.bodyS.copyWith(color: c.text2)),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(span(f.seconds), style: T.labelL.copyWith(color: c.text)),
                        Text('${share[f.fmt]}%', style: T.bodyS.copyWith(color: c.text2)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Bar(f.audio ? 0 : f.seconds / s.total, listen: f.audio ? f.seconds / s.total : 0, height: 6),
              ],
            ),
          ),
        ),
      if (s.unused.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Text(
            'Not opened yet: ${[for (final f in s.unused) '${f.fmt.toUpperCase()} (${many(f.files, formatName(f.fmt).$2)})'].join(', ')}',
            style: T.bodyS.copyWith(color: c.text3),
          ),
        ),
    ]);
  }

  Widget _books(BuildContext context, Stats s) {
    final c = context.c;
    return _section('Top books · all time', [
      for (final (i, seconds) in s.top)
        Tap(
          radius: 8,
          onTap: () => goTo(BookStatsScreen(id: i.id)),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Cover(i, width: 36),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        i.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.titleS.copyWith(color: c.text),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _how(i),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: T.bodyS.copyWith(color: c.text2),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(span(seconds), style: T.labelL.copyWith(color: c.text)),
                const SizedBox(width: 14),
                A4Icon2(A4Icons.chevronRight, c.text3, size: 20),
              ],
            ),
          ),
        ),
    ]);
  }

  static String _how(Item i) {
    final b = BookStats(app.lib, i);
    if (b.read > 0 && b.listen > 0) return 'Read ${span(b.read)} · listened ${span(b.listen)}';
    if (i.finished) return b.listen > 0 ? 'Listened · finished' : 'Read · finished';
    if (i.kind == Kind.pdf || i.kind == Kind.comic) return 'Read · page ${i.unit + 1} of ${i.units}';
    return '${b.listen > 0 ? 'Listened' : 'Read'} · ${percent(i.progress)}';
  }

  Widget _library(BuildContext context, Stats s) {
    final t = app.lib.titles.toList();
    return _section('Library', [
      Card$([
        Figure('${t.where((i) => i.status == Status.reading).length}', 'In progress'),
        Figure('${t.where((i) => i.finished).length}', 'Finished'),
        Figure('${t.where((i) => i.status == Status.want).length}', 'Not started'),
      ]),
      if (s.finishedThisMonth > 0)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Text('${many(s.finishedThisMonth, 'book')} finished this month', style: T.bodyS.copyWith(color: context.c.text3)),
        ),
    ]);
  }

  Widget _saved(BuildContext context) {
    final all = app.lib.allSaved.toList();
    return _section('Saved', [
      Card$([
        Figure('${all.where((s) => s.kind == MarkKind.highlight).length}', 'Highlights'),
        Figure('${all.where((s) => s.note.isNotEmpty).length}', 'Notes'),
        Figure('${all.where((s) => s.kind == MarkKind.bookmark).length}', 'Bookmarks'),
      ]),
      const SizedBox(height: 14),
      Text(
        'Times are from your reading and listening sessions on this device. With Pro sync, sessions from your other devices count too.',
        style: T.bodyS.copyWith(color: context.c.text3),
      ),
    ]);
  }
}
