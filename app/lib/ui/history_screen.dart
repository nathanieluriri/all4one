import '../data/fmt.dart';
import '../data/models.dart';
import '../data/stats.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'covers.dart';
import 'open.dart';
import 'shell.dart';
import 'widgets.dart';

class _Entry {
  _Entry(this.item, this.at);
  final Item item;
  DateTime at;
  int read = 0, listen = 0;
  double from = 1, to = 0;
  String? event;
}

/// Not in the design file: the books opened lately, then every day with what
/// was read, started and finished on it.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app.lib,
    builder: (context, _) {
      final c = context.c, lib = app.lib;
      final days = <DateTime, List<_Entry>>{};
      for (final s in lib.sessions) {
        final raw = lib[s.item];
        if (raw == null) continue;
        final item = lib.titleOf(raw), list = days[dayOf(s.start)] ??= [];
        final end = s.start.add(Duration(seconds: s.seconds));
        var e = list.where((e) => e.item.id == item.id && e.event == null).firstOrNull;
        if (e == null) list.add(e = _Entry(item, end));
        if (end.isAfter(e.at)) e.at = end;
        s.act == Act.read ? e.read += s.seconds : e.listen += s.seconds;
        if (s.from < e.from) e.from = s.from;
        if (s.to > e.to) e.to = s.to;
      }
      for (final i in lib.titles) {
        if (i.finishedAt case final f?) (days[dayOf(f)] ??= []).add(_Entry(i, f)..event = 'Finished');
      }
      final order = days.keys.toList()..sort((a, b) => b.compareTo(a));
      final recent = lib.titles.where((i) => i.openedAt != null && !i.finished).toList()..sort((a, b) => b.openedAt!.compareTo(a.openedAt!));
      if (order.isEmpty && recent.isEmpty) {
        return ColoredBox(
          color: c.canvas,
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                const TopBar('History', root: true),
                Expanded(
                  child: Empty(
                    A4Icons.history,
                    app.settings.incognito ? 'Incognito mode is on' : 'No history yet',
                    app.settings.incognito
                        ? 'Nothing you read or listen to is written down until you turn it off in More.'
                        : 'Books you read or listen to show up here, day by day.',
                  ),
                ),
              ],
            ),
          ),
        );
      }
      return A4Page(
        bar: const TopBar('History', root: true),
        children: [
          if (recent.isNotEmpty) ...[
            const Heading('CONTINUE'),
            SizedBox(
              height: 52 + 60 * grow(context),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
                itemCount: recent.length.clamp(0, 12),
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, n) => _Continue(recent[n]),
              ),
            ),
          ],
          for (final d in order) ...[
            Heading(when(d, app.settings.dateFormat).toUpperCase()),
            for (final e in (days[d]!..sort((a, b) => b.at.compareTo(a.at)))) _row(context, e),
          ],
        ],
      );
    },
  );

  Widget _row(BuildContext context, _Entry e) {
    final c = context.c;
    final parts = [
      if (e.event != null) e.event!,
      if (e.read > 0) 'Read ${span(e.read)}',
      if (e.listen > 0) '${e.read > 0 ? 'listened' : 'Listened'} ${span(e.listen)}',
      if (e.event == null && e.to > e.from) 'to ${percent(e.to)}',
    ];
    final clockTime = '${e.at.hour.toString().padLeft(2, '0')}:${e.at.minute.toString().padLeft(2, '0')}';
    return Tap(
      onTap: () => goToItem(e.item),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
        child: Row(
          children: [
            Cover(e.item, width: 36),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.titleS.copyWith(color: c.text),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    parts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.bodyS.copyWith(color: e.event == null ? c.text2 : c.success),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(clockTime, style: T.bodyS.copyWith(color: c.text3)),
          ],
        ),
      ),
    );
  }
}

class _Continue extends StatelessWidget {
  const _Continue(this.item);
  final Item item;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Tap(
      radius: 12,
      label: 'Continue ${item.title}, ${item.place$}',
      onTap: () => openBook(context, item),
      child: Ink(
        width: 252,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
        child: Row(
          children: [
            Cover(item, width: 50),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: T.titleS.copyWith(color: c.text),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${item.place$} · ${percent(item.progress)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: T.bodyS.copyWith(color: c.text2),
                  ),
                  const SizedBox(height: 6),
                  Bar(item.isAudio ? 0 : item.progress, listen: item.isAudio ? item.progress : 0, height: 4),
                ],
              ),
            ),
            const SizedBox(width: 4),
            A4Icon(item.isAudio ? A4Icons.headphones : A4Icons.bookOpen, size: 18, color: item.isAudio ? c.listenText : c.accent),
          ],
        ),
      ),
    );
  }
}
