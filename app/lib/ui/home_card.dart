import 'dart:math';

import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/models.dart';
import '../reader/document.dart' show chapterName;
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'covers.dart';
import 'flight.dart';
import 'home_buddy.dart';
import 'open.dart';
import 'party.dart';
import 'widgets.dart';

/// "Good evening."
String greeting(DateTime now) => t(switch (now.hour) { >= 5 && < 12 => 'home.morning', >= 12 && < 18 => 'home.afternoon', >= 18 && < 23 => 'home.evening', _ => 'home.night' });

/// The book that was read or heard last and isn't at its end.
Item? waiting() => (app.lib.titles.where((i) => i.status == Status.reading && i.openedAt != null).toList()..sort((a, b) => b.openedAt!.compareTo(a.openedAt!))).firstOrNull;

/// The first thing on the shelf: a greeting, and the book that waits, with the buddy on its edge.
class HomeCard extends StatelessWidget {
  const HomeCard({super.key});

  /// "Chapter 4 is waiting."
  static String _line(Item i) {
    final list = app.lib.store.chapters(i.id), long = clock().difference(i.openedAt!).inDays >= 3;
    var where = i.place$;
    if (i.kind == Kind.pdf || i.kind == Kind.comic) {
      where = t('common.pageNo', {'n': i.unit + 1});
    } else if (i.unit < list.length) {
      final name = chapterName(list[i.unit].title, i.unit);
      where = name.length > 32 || name == 'Chapter ${i.unit + 1}' ? t('common.chapterNo', {'n': i.unit + 1}) : name;
    }
    return t(long ? 'home.where' : 'home.waits', {'place': where});
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Listenable.merge([app.lib, app.settings]), builder: (context, _) => _card(context));

  Widget _card(BuildContext context) {
    final c = context.c, i = waiting(), low = MediaQuery.sizeOf(context).height < 480, wide = MediaQuery.sizeOf(context).width >= Gap.wide, side = wide ? 24.0 : 16.0;
    final hello = Semantics(header: true, child: Text(greeting(clock()), maxLines: 2, style: T.titleL.copyWith(color: c.text)));
    final buddy = low ? 30.0 : 40.0, sits = HomeBuddy.here;
    if (i == null) {
      return Padding(
        padding: EdgeInsets.fromLTRB(side, 12, side, 4),
        child: Row(children: [
          if (sits) ...[HomeBuddy(buddy + 8), const SizedBox(width: 12)],
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [hello, const SizedBox(height: 2), Text(t('home.nothing'), style: T.bodyM.copyWith(color: c.text2))])),
          const SizedBox(width: 12),
          A4Button(t('next.title'), () => openNext(context), look: Look.tonal),
        ]),
      );
    }
    final w = low ? 48.0 : 68.0, tint = i.isAudio ? c.listenText : c.accent, up = sits ? buddy * .8 : 0.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(side, low ? 8 : 12, side, 4),
      child: Stack(children: [
        Padding(
          padding: EdgeInsets.only(top: up),
          child: Tap(
            radius: 16,
            listen: i.isAudio,
            label: '${greeting(clock())} ${_line(i)} ${t('history.continueBook', {'title': i.title, 'place': percent(i.progress)})}',
            onTap: () => openBook(context, i),
            child: Ink(
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(16)),
              padding: EdgeInsets.fromLTRB(12, low ? 8 : 12, 12, low ? 8 : 12),
              child: Row(children: [
                SizedBox(width: w, height: w * 1.5 - 12),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    hello,
                    const SizedBox(height: 2),
                    Text(_line(i), maxLines: 2, overflow: TextOverflow.ellipsis, style: T.bodyM.copyWith(color: c.text2)),
                    SizedBox(height: low ? 6 : 10),
                    Row(children: [
                      Expanded(child: Bar(i.isAudio ? 0 : i.progress, listen: i.isAudio ? i.progress : 0, height: 5)),
                      const SizedBox(width: 10),
                      Text(percent(i.progress), style: T.labelM.copyWith(color: c.text2)),
                    ]),
                  ]),
                ),
                if (grow(context) < 1.3 || wide) const SizedBox(width: 12),
                if (grow(context) < 1.3 || wide) Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: i.isAudio ? c.listenBox : c.accentBox, shape: BoxShape.circle),
                  child: A4Icon2(i.isAudio ? A4Icons.headphones : A4Icons.bookOpen, i.isAudio ? c.onListenBox : c.onAccentBox, size: 22),
                ),
              ]),
            ),
          ),
        ),
        // The cover stands a little out of the card, and the buddy on its edge.
        Positioned(left: 12, top: up - 4 + (low ? 4 : 0), child: IgnorePointer(child: ExcludeSemantics(child: Standing(i.id, child: _Lifted(i, w, tint))))),
        if (sits) Positioned(left: 12 + w / 2 - buddy * .85, top: up - 4 + (low ? 4 : 0) + 3 - buddy * 1.15, child: HomeBuddy(buddy)),
      ]),
    );
  }
}

class _Lifted extends StatelessWidget {
  const _Lifted(this.item, this.width, this.edge);
  final Item item;
  final double width;
  final Color edge;
  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(max(2, width * .06)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: context.c.dark ? .5 : .22), blurRadius: 8, offset: const Offset(0, 3))]),
        child: Cover(item, width: width, radius: width * .06),
      );
}
