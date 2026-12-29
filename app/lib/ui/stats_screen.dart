import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/models.dart';
import '../data/stats.dart';
import '../motion/style.dart';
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
            maxLines: 2,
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
    // Four in a row leave no room for large text.
    child: children.length > 3 && grow(context) > 1.25 && MediaQuery.sizeOf(context).width < 480
        ? Column(children: [for (var i = 0; i < children.length; i += 2) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 14), child: _line(children.skip(i).take(2)))])
        : _line(children),
  );

  static Widget _line(Iterable<Widget> all) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [for (final w in all) Expanded(child: w)],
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

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> with SingleTickerProviderStateMixin {
  /// The first time they are seen on a day the numbers count up.
  late final _count = AnimationController(vsync: this, duration: const Duration(milliseconds: 900), value: 1);
  double get _k => Curves.easeOutCubic.transform(_count.value);
  int _n(int v) => (v * _k).round();

  @override
  void initState() {
    super.initState();
    shellTab.addListener(_seen);
    WidgetsBinding.instance.addPostFrameCallback((_) => _seen());
  }

  @override
  void dispose() {
    shellTab.removeListener(_seen);
    _count.dispose();
    super.dispose();
  }

  void _seen() {
    if (!mounted || shellTab.value != 2) return;
    final day = date(clock(), 'y-MM-dd'), look = Motion.read(context);
    if (app.settings.raw('statsSeen') == day) return;
    app.settings.note('statsSeen', day);
    if (look.on && !look.reduced) _count.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app.lib, _count]),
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
        bar: TopBar(t('stats.title'), root: true),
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
    return _section(t('stats.overview'), [
      Card$([
        Figure(
          '${_n(app.lib.titles.length)}',
          t('stats.inLibrary'),
          big: true,
          icon: A4Icon(A4Icons.libraryBig, size: 22, color: c.accent, rest: c.icon),
        ),
        Figure(span(_n(s.total)), t('stats.allTime'), big: true, icon: A4Icon(A4Icons.clock, size: 22, color: c.icon)),
        Figure(t('stats.days', {'n': _n(s.daysThisWeek)}), t('stats.thisWeek'), big: true, icon: A4Icon(A4Icons.calendarDays, size: 22, color: c.accent, rest: c.icon)),
      ]),
    ]);
  }

  Widget _week(BuildContext context, Stats s) {
    final c = context.c;
    final read = s.days.fold(0, (n, d) => n + d.read), listen = s.days.fold(0, (n, d) => n + d.listen);
    final most = s.days.fold(1, (n, d) => d.total > n ? d.total : n);
    return _section(t('stats.week'), [
      Card$([
        Figure(span(_n(read + listen)), t('stats.total')),
        Figure(span(_n(read)), t('common.reading')),
        Figure(span(_n(listen)), t('common.listening')),
        Figure(span(_n((read + listen) ~/ 7)), t('stats.average')),
      ], pad: 16),
      const SizedBox(height: 14),
      Text(s.daysThisWeek == 0 ? t('stats.kind.none') : s.daysThisWeek == 7 ? t('stats.kind.all') : t('stats.kind', {'n': s.daysThisWeek}), style: T.titleM.copyWith(color: c.text)),
      const SizedBox(height: 10),
      Wrap(spacing: 16, children: [Dot(c.accent, t('common.reading')), Dot(c.listen, t('common.listening'))]),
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
                      child: Text(i == 0 ? t('stats.dayToday', {'date': dayName(d.day)}) : dayName(d.day), style: T.bodyM.copyWith(color: c.text)),
                    ),
                    Text(span(d.total), style: T.labelL.copyWith(color: d.total == 0 ? c.text3 : c.text)),
                  ],
                ),
                const SizedBox(height: 8),
                Bar(d.read / most * _k, listen: d.listen / most * _k),
              ],
            ),
          ),
        ),
    ]);
  }

  Widget _today(BuildContext context, Stats s) {
    final c = context.c;
    final day = s.days.first, last = s.last, item = app.lib[last?.item];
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
    return _section(t('stats.today'), [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(16)),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              half(t('stats.todayCaps'), span(_n(day.total)), Text('${t('stats.timeReading', {'time': span(day.read)})}\n${t('stats.timeListening', {'time': span(day.listen)})}', style: T.bodyS.copyWith(color: c.text2))),
              Container(width: 1, margin: const EdgeInsets.symmetric(horizontal: 20), color: c.line),
              half(
                t('stats.lastSession'),
                last == null ? t('stats.noneYet') : span(last.seconds),
                last == null
                    ? Text(t('stats.openOne'), style: T.bodyS.copyWith(color: c.text2))
                    : Row(
                        children: [
                          A4Icon2(last.act == Act.listen ? A4Icons.headphones : A4Icons.bookOpen, last.act == Act.listen ? c.listenText : c.accent, size: 14),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              item == null ? t('stats.deletedBook') : app.lib.titleOf(item).title,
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
    final lead = next == null
        ? 'stats.topShare'
        : gap! <= 3
        ? 'stats.topShareJustAhead'
        : 'stats.topShareAhead';
    return _section(t('stats.formats'), [
      Text(t('stats.topFormat', {'format': first.fmt.toUpperCase()}), style: T.titleL.copyWith(color: c.text)),
      const SizedBox(height: 4),
      Text(t(lead, {'percent': t('fmt.percent', {'n': share[first.fmt]!}), 'time': span(s.total), if (next != null) 'next': formatName(next.fmt)}), style: T.bodyM.copyWith(color: c.text2)),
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
                          Text(formatName(f.fmt), style: T.titleS.copyWith(color: c.text)),
                          Text(f.files == 0 ? t('stats.noLongerHere') : formatCount(f.fmt, f.files), style: T.bodyS.copyWith(color: c.text2)),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(span(f.seconds), style: T.labelL.copyWith(color: c.text)),
                        Text(t('fmt.percent', {'n': share[f.fmt]!}), style: T.bodyS.copyWith(color: c.text2)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Bar(f.audio ? 0 : f.seconds / s.total * _k, listen: f.audio ? f.seconds / s.total * _k : 0, height: 6),
              ],
            ),
          ),
        ),
      if (s.unused.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Text(
            t('stats.notOpened', {
              'list': [for (final f in s.unused) t('stats.notOpenedOne', {'format': f.fmt.toUpperCase(), 'count': formatCount(f.fmt, f.files)})].join(t('fmt.comma')),
            }),
            style: T.bodyS.copyWith(color: c.text3),
          ),
        ),
    ]);
  }

  Widget _books(BuildContext context, Stats s) {
    final c = context.c;
    return _section(t('stats.topBooks'), [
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
    if (b.read > 0 && b.listen > 0) return t('stats.readAndListened', {'read': span(b.read), 'listened': span(b.listen)});
    if (i.finished) return t(b.listen > 0 ? 'stats.listenedFinished' : 'stats.readFinished');
    if (i.kind == Kind.pdf || i.kind == Kind.comic) return t('stats.readPage', {'n': i.unit + 1, 'all': i.units});
    return t(b.listen > 0 ? 'stats.listenedPart' : 'stats.readPart', {'percent': percent(i.progress)});
  }

  Widget _library(BuildContext context, Stats s) {
    final all = app.lib.titles.toList();
    return _section(t('stats.library'), [
      Card$([
        Figure('${_n(all.where((i) => i.status == Status.reading).length)}', t('common.inProgress')),
        Figure('${_n(all.where((i) => i.finished).length)}', t('common.finished')),
        Figure('${_n(all.where((i) => i.status == Status.want).length)}', t('common.notStarted')),
      ]),
      if (s.finishedThisMonth > 0)
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Text(t('stats.finishedThisMonth', {'n': s.finishedThisMonth}), style: T.bodyS.copyWith(color: context.c.text3)),
        ),
    ]);
  }

  Widget _saved(BuildContext context) {
    final all = app.lib.allSaved.toList();
    return _section(t('stats.saved'), [
      Card$([
        Figure('${_n(all.where((s) => s.kind == MarkKind.highlight).length)}', t('common.highlights')),
        Figure('${_n(all.where((s) => s.note.isNotEmpty).length)}', t('common.notes')),
        Figure('${_n(all.where((s) => s.kind == MarkKind.bookmark).length)}', t('common.bookmarks')),
      ]),
      const SizedBox(height: 14),
      Text(
        t('stats.foot'),
        style: T.bodyS.copyWith(color: context.c.text3),
      ),
    ]);
  }
}
