import 'dart:async';
import 'dart:math';

import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/models.dart';
import '../data/stats.dart';
import '../motion/kit.dart' show FxControl, FxRole, Haptic, Motion, Spring, Style;
import '../motion/data.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'covers.dart';
import 'home_buddy.dart';
import 'open.dart';
import 'shell.dart';
import 'widgets.dart';

/// Books that were finished on a page that must not be disturbed. Their party waits until it is closed.
final _due = <Item>[];

void bookFinished(Item i) {
  if (!app.settings.finishedNotice || app.settings.incognito) return;
  _due
    ..removeWhere((x) => x.id == i.id)
    ..add(i);
  party();
}

/// Holds the party that waits, if nothing lies over the main pages.
void party() {
  if (_due.isEmpty) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final nav = app.navigator.currentState;
    if (_due.isEmpty || nav == null || nav.canPop()) return;
    final i = _due.removeLast();
    _due.clear();
    if (app.lib[i.id] != null) unawaited(celebrate(app.rootContext, i));
  });
}

Future<void> celebrate(BuildContext context, Item i) {
  final low = MediaQuery.sizeOf(context).height < 480;
  return openCard<void>(context, (_) => PartyCard(i), width: low ? 600 : 340, pad: low ? 16 : 24);
}

/// The one that follows in the same series.
Item? nextInSeries(Item i) {
  if (i.series == null) return null;
  final same = app.lib.titles.where((x) => x.id != i.id && x.series == i.series && !x.finished && (x.seriesNo ?? 0) > (i.seriesNo ?? 0)).toList()
    ..sort((a, b) => (a.seriesNo ?? 0).compareTo(b.seriesNo ?? 0));
  return same.firstOrNull;
}

/// Unread and stopped books, up to twelve: first what follows a finished one, last what was put off.
List<Item> nextBooks() {
  final after = {for (final i in app.lib.titles) if (i.finished) ?nextInSeries(i)?.id};
  int put(Item i) => (i.extra['later'] as num?)?.toInt() ?? 0;
  int rank(Item i) => after.contains(i.id) ? 0 : i.progress > 0 ? 1 : 2;
  final now = app.lib.titles.where((i) => i.status == Status.reading && i.openedAt != null).toList()..sort((a, b) => b.openedAt!.compareTo(a.openedAt!));
  final list = app.lib.titles.where((i) => !i.finished && i.id != now.firstOrNull?.id).toList()
    ..sort((a, b) {
      final x = put(a).compareTo(put(b));
      if (x != 0) return x;
      final y = rank(a).compareTo(rank(b));
      return y != 0 ? y : b.addedAt.compareTo(a.addedAt);
    });
  return list.take(12).toList();
}

/// Stars for a book, kept with it. The same number again takes them away.
class Stars extends StatelessWidget {
  const Stars(this.item, {super.key});
  final Item item;

  void _give(int n) {
    item.extra['stars'] = n;
    app.lib.save(item);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.lib,
        builder: (context, _) => Placed(
          Place.rate,
          RateData((item.extra['stars'] as num?)?.toInt() ?? 0, _give, label: t('party.stars'), role: FxRole.listen),
          plain: (context, d) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var n = 1; n <= 5; n++)
                Tap(
                  circle: true,
                  label: t('party.star', {'n': n}),
                  selected: d.stars >= n,
                  onTap: () => _give(n == d.stars ? 0 : n),
                  child: SizedBox.square(dimension: 48, child: CustomPaint(painter: _Star(d.stars >= n ? context.c.listen : null, context.c.track))),
                ),
            ],
          ),
        ),
      );
}

/// "How was it?" over the stars. Those that jump need the room round the question.
class StarsAsked extends StatelessWidget {
  const StarsAsked(this.item, {super.key});
  final Item item;
  @override
  Widget build(BuildContext context) {
    final ask = Text(t('party.how'), textAlign: TextAlign.center, style: T.labelL.copyWith(color: context.c.text2)), stars = Center(heightFactor: 1, child: Stars(item));
    return Motion.of(context).at(Place.rate)?.style == Style.cartoon ? Stack(children: [Positioned(left: 0, right: 0, top: 0, child: ask), stars]) : Column(children: [ask, const SizedBox(height: 6), stars]);
  }
}

class _Star extends CustomPainter {
  _Star(this.fill, this.line);
  final Color? fill;
  final Color line;
  @override
  void paint(Canvas c, Size s) {
    final mid = s.center(Offset.zero), path = Path();
    for (var i = 0; i < 10; i++) {
      final a = -pi / 2 + i * pi / 5, r = i.isEven ? 14.0 : 6.4;
      i == 0 ? path.moveTo(mid.dx + cos(a) * r, mid.dy + sin(a) * r) : path.lineTo(mid.dx + cos(a) * r, mid.dy + sin(a) * r);
    }
    path.close();
    if (fill != null) c.drawPath(path, Paint()..color = fill!);
    c.drawPath(
        path,
        Paint()
          ..color = fill ?? line
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 2.4);
  }

  @override
  bool shouldRepaint(_Star old) => old.fill != fill || old.line != line;
}

/// The end of a book: the buddy dances, how long it took, stars, and what comes next.
class PartyCard extends StatefulWidget {
  const PartyCard(this.item, {super.key});
  final Item item;
  @override
  State<PartyCard> createState() => _PartyCardState();
}

class _PartyCardState extends State<PartyCard> with FxControl {
  final _grow = Spring(1, 300, 12);
  bool _on = false;

  @override
  FxRole get role => widget.item.isAudio ? FxRole.listen : FxRole.read;

  @override
  bool move(double dt) {
    _grow.step(dt);
    return !_grow.rests;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_on) return;
    _on = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _cheer() : null);
  }

  void _cheer() {
    if (!lively) return;
    _grow.x = .86;
    wake();
    after(.42, () {
      if (!mounted || strike() == 0) return;
      Haptic.beat();
      final w = context.size!.width, mid = Offset(w / 2, 84);
      rear
        ..burst(mid, r: 104)
        ..shards(mid, n: 12, speed: 340, size: 9);
      front
        ..kira(mid + const Offset(-96, -34), r: 15)
        ..kira(mid + const Offset(104, -8), r: 12);
      shout(mid + const Offset(0, 60));
    });
    for (final (i, x) in const [.18, .82, .5].indexed) {
      after(.9 + i * .34, () {
        if (!mounted) return;
        final at = Offset(context.size!.width * x, 26 + 18.0 * (i % 2));
        front
          ..kira(at, r: 10 + 3.0 * i)
          ..drops(at, n: 5);
        Haptic.tick();
      });
    }
  }

  /// "19 days, 8h 05m together"
  String? _took() {
    final i = widget.item, s = BookStats(app.lib, i).total, from = i.startedAt, to = i.finishedAt ?? clock();
    final days = from == null ? null : dayOf(to).difference(dayOf(from)).inHours ~/ 24 + 1;
    if (s < 60) return days == null ? null : t('party.days', {'n': days});
    return days == null ? t('party.time', {'time': span(s)}) : t('party.took', {'n': days, 'time': span(s)});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, i = widget.item, next = nextInSeries(i), low = MediaQuery.sizeOf(context).height < 480, took = _took();
    void go(VoidCallback open) {
      Navigator.pop(context);
      open();
    }

    final pair = SizedBox(
      height: low ? 96 : 138,
      child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
        Transform.rotate(angle: -.05, alignment: Alignment.bottomRight, child: DecoratedBox(position: DecorationPosition.foreground, decoration: BoxDecoration(borderRadius: BorderRadius.circular(5), border: Border.all(color: c.line)), child: Cover(i, width: low ? 60 : 86))),
        if (HomeBuddy.here) HomeBuddy(low ? 56 : 82, hops: 7),
      ]),
    );
    final words = [
      Semantics(
        header: true,
        child: Text(t('party.title', {'title': i.title.split(RegExp('[;:]')).first.trim()}), textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis, style: T.titleL.copyWith(color: c.text)),
      ),
      if (took != null) ...[const SizedBox(height: 6), Text(took, textAlign: TextAlign.center, style: T.bodyM.copyWith(color: c.text2))],
    ];
    final more = [
      if (next != null)
          Tap(
            radius: 12,
            onTap: () => go(() => goToItem(next)),
            child: Ink(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                Cover(next, width: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t('party.series'), style: T.labelM.copyWith(color: c.accent)),
                    const SizedBox(height: 2),
                    Text(next.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.titleS.copyWith(color: c.text)),
                  ]),
                ),
                A4Icon2(A4Icons.chevronRight, c.text3, size: 20),
              ]),
            ),
          )
        else if (nextBooks().isNotEmpty)
          A4Button(t('next.title'), () => go(() => openNext(shellNav.currentContext!)), look: Look.tonal, expand: true),
      const SizedBox(height: 8),
      A4Button(t('common.done'), () => Navigator.pop(context), look: Look.text, expand: true),
    ];
    return ListenableBuilder(
      listenable: frame,
      builder: (context, child) => Transform.scale(scale: _grow.x, child: child),
      child: staged(low
          ? Row(children: [
              Expanded(child: Column(mainAxisSize: MainAxisSize.min, children: [pair, const SizedBox(height: 12), ...words])),
              const SizedBox(width: 20),
              Expanded(child: Column(mainAxisSize: MainAxisSize.min, children: [StarsAsked(i), const SizedBox(height: 10), ...more])),
            ])
          : Column(mainAxisSize: MainAxisSize.min, children: [pair, const SizedBox(height: 16), ...words, const SizedBox(height: 22), StarsAsked(i), const SizedBox(height: 16), ...more])),
    );
  }
}

/// "What next?": a deck of books to throw left for later or right to open.
Future<void> openNext(BuildContext context) => openSheet<void>(context, (_) => const NextDeck(), center: true, tall: true, width: 420);

class NextDeck extends StatefulWidget {
  const NextDeck({super.key});
  @override
  State<NextDeck> createState() => _NextDeckState();
}

class _NextDeckState extends State<NextDeck> {
  final _books = nextBooks();
  int _top = 0;

  void _open(Item i) {
    Navigator.pop(context);
    goToItem(i);
  }

  void _throw(int n, bool right) {
    final i = _books[n];
    if (right) return _open(i);
    i.extra['later'] = clock().millisecondsSinceEpoch;
    app.lib.save(i);
    setState(() => _top = n + 1);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, now = _books.elementAtOrNull(_top), high = MediaQuery.sizeOf(context).height, deck = (high * .5).clamp(170.0, 400.0);
    if (_books.isEmpty) return Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Empty(A4Icons.libraryBig, t('next.none'), t('next.none.body')));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(header: true, child: Text(t('next.title'), style: T.titleL.copyWith(color: c.text))),
        if (high >= 480 && Motion.of(context).at(Place.next) != null) Padding(padding: const EdgeInsets.fromLTRB(24, 4, 24, 0), child: Text(t('next.how'), textAlign: TextAlign.center, style: T.bodyS.copyWith(color: c.text2))),
        const SizedBox(height: 14),
        Placed(
          Place.next,
          DeckData(_books.length, (context, n) => Cover(_books[n], width: 200, radius: 0), _throw, left: t('next.later'), right: t('common.open'), size: const Size(200, 300), end: Padding(padding: const EdgeInsets.all(16), child: Text(t('next.end'), textAlign: TextAlign.center, style: T.bodyM.copyWith(color: c.text2)))),
          plain: (context, d) => SizedBox(
            height: deck,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: _books.length,
              separatorBuilder: (_, _) => const SizedBox(width: 14),
              itemBuilder: (context, n) => Center(child: Tap(radius: 8, label: _books[n].title, onTap: () => _open(_books[n]), child: Cover(_books[n], width: deck / 1.6))),
            ),
          ),
        ).bounded(Motion.of(context).at(Place.next) == null ? null : deck),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: now == null || Motion.of(context).at(Place.next) == null
                ? const SizedBox(width: double.infinity, height: 44)
                : Column(key: ValueKey(now.id), children: [
                    Text(now.title, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: T.titleM.copyWith(color: c.text)),
                    const SizedBox(height: 2),
                    Text([if (now.author.isNotEmpty) now.author, now.progress > 0 ? now.place$ : now.unitsLong].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: T.bodyM.copyWith(color: c.text2)),
                  ]),
          ),
        ),
      ],
    );
  }
}

extension on Widget {
  Widget bounded(double? high) => high == null ? this : SizedBox(height: high, child: Center(child: this));
}

/// "Surprise me": a book out of those nobody has begun.
Future<void> openSurprise(BuildContext context) => openCard<void>(context, (_) => const _Surprise());

class _Surprise extends StatefulWidget {
  const _Surprise();
  @override
  State<_Surprise> createState() => _SurpriseState();
}

class _SurpriseState extends State<_Surprise> with FxControl {
  static final _luck = Random();
  final _pop = Spring(1, 340, 13), _tilt = Spring(0, 260, 10);
  Item? _book;

  @override
  FxRole get role => FxRole.read;

  @override
  bool move(double dt) {
    _pop.step(dt);
    _tilt.step(dt);
    return !(_pop.rests && _tilt.rests);
  }

  void _pull() {
    var all = app.lib.titles.where((i) => i.status == Status.want).toList();
    if (all.isEmpty) all = app.lib.titles.where((i) => !i.finished).toList();
    if (all.isEmpty) all = app.lib.titles.toList();
    if (all.length > 1) all.removeWhere((i) => i.id == _book?.id);
    if (all.isEmpty) return;
    setState(() => _book = all[_luck.nextInt(all.length)]);
    _pop.x = .3;
    _tilt.x = _luck.nextBool() ? .4 : -.4;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, i = _book, low = MediaQuery.sizeOf(context).height < 480, w = low ? 64.0 : 110.0;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Semantics(header: true, child: Text(t('surprise.title'), textAlign: TextAlign.center, style: T.titleL.copyWith(color: c.text))),
      SizedBox(height: low ? 10 : 18),
      ListenableBuilder(
        listenable: frame,
        builder: (context, child) => Transform.rotate(angle: _tilt.x, child: Transform.scale(scale: _pop.x, child: child)),
        child: i == null
            ? Container(
                width: w,
                height: w * 1.5,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.accentBox, borderRadius: BorderRadius.circular(6)),
                child: Text('?', style: T.display.copyWith(color: c.onAccentBox, fontSize: w * .56)),
              )
            : Tap(radius: 6, label: t('library.coverOf', {'title': i.title}), onTap: () => _open(i), child: Cover(i, width: w)),
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 46 * grow(context),
        child: i == null
            ? Text(t('surprise.line'), textAlign: TextAlign.center, style: T.bodyM.copyWith(color: c.text2))
            : Column(children: [
                Text(i.title, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: T.titleM.copyWith(color: c.text)),
                Text(i.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.bodyM.copyWith(color: c.text2)),
              ]),
      ),
      if (i != null) ...[A4Button(t('surprise.open'), () => _open(i), expand: true), const SizedBox(height: 6)],
      ConstrainedBox(
        constraints: BoxConstraints(maxHeight: low ? 56 : 160),
        child: A4Button(t(i == null ? 'surprise.go' : 'surprise.again'), _pull, icon: A4Icons.sparkles, look: i == null ? Look.filled : Look.tonal, place: Place.surprise),
      ),
      const SizedBox(height: 4),
      A4Button(t('common.close'), () => Navigator.pop(context), look: Look.text),
    ]);
  }

  void _open(Item i) {
    Navigator.pop(context);
    unawaited(openBook(app.rootContext, i));
  }
}
