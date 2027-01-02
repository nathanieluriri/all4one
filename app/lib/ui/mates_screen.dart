import 'dart:async';
import 'dart:io';

import '../audio/conversions.dart';
import '../audio/together.dart';
import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/mates.dart';
import '../data/models.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'convert_screen.dart';
import 'devices.dart';
import 'settings_screen.dart';
import 'shell.dart';
import 'sync_screen.dart' show deviceName;
import 'widgets.dart';

/// Lets the app ask and tell things about the people one reads with.
void meetMates() {
  meetShelves();
  app.mates.sayName = () => deviceName(app.sync.name);
  app.together
    ..onOffer = _offered
    ..onGone = (m) {
      showNote(t('mates.gone', {'name': m.name}));
    }
    ..onRefused = (m, why, voice) {
      showNote(switch (why) {
        'noBook' => t('mates.make.noBook', {'name': m.name}),
        'noVoice' => t('mates.make.noVoice', {'name': m.name, 'voice': voice}),
        'differs' => t('mates.make.differs'),
        _ => t('mates.make.refused', {'name': m.name}),
      });
    };
}

Future<bool> _offered(Offer o) async {
  final context = app.navigator.currentContext;
  if (context == null) return false;
  if (Platform.isAndroid) unawaited(app.live.ask());
  return confirm(
    context,
    title: t('mates.make', {'name': o.mate.name}),
    body: t('mates.make.ask', {'name': o.mate.name, 'book': o.item.title, 'size': bytes(Conversions.bytesFor(o.item, o.voice.engine))}),
    yes: t('mates.make.yes'),
    no: t('common.notNow'),
  );
}

String _at(Theirs x) => x.finished
    ? t('mates.finished', {'name': x.mate.name})
    : x.chapter.isEmpty
        ? t('mates.at', {'name': x.mate.name, 'percent': percent(x.progress)})
        : t('mates.atChapter', {'name': x.mate.name, 'chapter': x.chapter, 'percent': percent(x.progress)});

class MatesScreen extends StatelessWidget {
  const MatesScreen({super.key});

  @override
  Widget build(BuildContext context) => SettingsPage(t('settings.mates.title'), (context, s) => [
        ListenableBuilder(
          listenable: app.mates,
          builder: (context, _) {
            final c = context.c, m = app.mates;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              foot(context, t('mates.why')),
              if (s.incognito) Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 12), child: Text(t('mates.incognito'), style: T.bodyM.copyWith(color: c.error))),
              for (final x in m.all)
                A4Row(
                  x.name,
                  icon: A4Icons.smartphone,
                  plain: !x.here,
                  sub: x.here ? t('mates.here') : x.seenAt == null ? t('mates.offline') : t('mates.seen', {'when': ago(x.seenAt!)}),
                  chevron: true,
                  onTap: () => goTo(MateScreen(x.id)),
                ),
              Heading(t('mates.add')),
              A4Row(t('mates.show'), icon: A4Icons.scan, sub: t('mates.showSub'), dim: s.incognito, onTap: s.incognito ? null : () => _meet(context, show: true)),
              A4Row(t('mates.type'), icon: A4Icons.type, sub: t('mates.typeSub'), dim: s.incognito, onTap: s.incognito ? null : () => _meet(context, show: false)),
              foot(context, t('mates.foot')),
            ]);
          },
        ),
      ]);
}

Future<void> _meet(BuildContext context, {required bool show}) async {
  unawaited(show ? app.mates.show() : app.mates.search());
  await openSheet<void>(context, (_) => const _MeetSheet());
  final met = app.mates.met;
  app.mates.endMeeting();
  if (met != null) goTo(MateScreen(met.id));
}

class _MeetSheet extends StatelessWidget {
  const _MeetSheet();

  Future<void> _type(BuildContext context, String name) async {
    final code = (await askText(context, t('mates.ask', {'name': name}), hint: '123456', yes: t('common.done')))?.replaceAll(RegExp(r'\D'), '');
    if (code != null && code.length == 6) await app.mates.type(code);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.mates,
        builder: (context, _) {
          final c = context.c, m = app.mates, found = m.found, code = m.code;
          Widget say(String text, {Color? color}) => Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 16), child: Text(text, style: T.bodyM.copyWith(color: color ?? c.text2)));
          return ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 16), children: [
            SheetTitle(t(code != null ? 'mates.show' : 'mates.type')),
            ...switch (m.meeting) {
              Meeting.done => [
                  say(t('mates.paired', {'name': m.met?.name ?? ''}), color: c.text),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: A4Button(t('common.done'), () => Navigator.pop(context))),
                ],
              Meeting.nobody => [
                  say(t('mates.notFound')),
                  Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: A4Button(t('common.tryAgain'), m.search)),
                ],
              _ when code != null => [
                  Semantics(
                    label: t('mates.codeIs', {'code': code.split('').join(' ')}),
                    child: ExcludeSemantics(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        child: FittedBox(fit: BoxFit.scaleDown, child: Text('${code.substring(0, 3)} ${code.substring(3)}', style: T.display.copyWith(color: c.accent, fontSize: 52, letterSpacing: 4))),
                      ),
                    ),
                  ),
                  say(t('mates.codeHelp')),
                ],
              _ => [
                  if (m.meeting == Meeting.wrong) say(t('mates.wrong'), color: c.error),
                  if (m.meeting == Meeting.failed) say(t('mates.failed'), color: c.error),
                  if (found == null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                      child: Row(children: [
                        const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4)),
                        const SizedBox(width: 14),
                        Expanded(child: Text(t('mates.looking'), style: T.bodyM.copyWith(color: c.text2))),
                      ]),
                    )
                  else
                    A4Row(found.name, icon: A4Icons.smartphone, sub: t('mates.type'), chevron: m.meeting != Meeting.trying, onTap: m.meeting == Meeting.trying ? null : () => _type(context, found.name)),
                ],
            },
          ]);
        },
      );
}

class MateScreen extends StatelessWidget {
  const MateScreen(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([app.mates, app.lib]),
        builder: (context, _) {
          final m = app.mates[id];
          return SettingsPage(m?.name ?? t('settings.mates.title'), (context, s) {
            if (m == null) return const [];
            final c = context.c, theirs = app.mates.theirs.where((x) => x.mate == m).toList();
            return [
              Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 4), child: Text(m.here ? t('mates.here') : m.seenAt == null ? t('mates.offline') : t('mates.seen', {'when': ago(m.seenAt!)}), style: T.bodyM.copyWith(color: c.text2))),
              A4Row(t('far.books', {'name': m.name}), icon: A4Icons.libraryBig, chevron: true, onTap: () => showDevice(m.id)),
              A4Row(t('far.lend'), icon: A4Icons.arrowLeftRight, sub: t('far.lendSub'), on: m.share.lend, onTap: () => app.mates.share(m, (s) => s.lend = !s.lend)),
              Heading(t('mates.theirs', {'name': m.name})),
              if (theirs.isEmpty) foot(context, t('mates.nothing', {'name': m.name})),
              for (final x in theirs)
                () {
                  final mine = app.mates.find(x.hash, x.title);
                  return A4Row(
                    x.name,
                    icon: A4Icons.bookOpen,
                    plain: mine == null,
                    sub: [x.finished ? t('common.finished') : x.chapter.isEmpty ? percent(x.progress) : '${x.chapter}, ${percent(x.progress)}', ago(x.movedAt), if (mine != null) t('mates.sameBook')].join(' · '),
                    chevron: true,
                    onTap: () => mine == null ? showDevice(m.id) : goToItem(mine),
                  );
                }(),
              Heading(t('mates.share', {'name': m.name})),
              A4Row(t('mates.share.all'), icon: A4Icons.libraryBig, sub: t('mates.share.allSub'), on: m.share.all, onTap: () => app.mates.share(m, (s) => s.all = !s.all)),
              if (!m.share.all) ...[
                for (final i in [for (final b in m.share.books) ?app.lib[b]])
                  A4Row(i.title, icon: A4Icons.bookOpen, on: true, onTap: () => app.mates.share(m, (s) => s.books.remove(i.id))),
                A4Row(t('mates.share.one'), icon: A4Icons.plus, onTap: () => _pick(context, m)),
              ],
              A4Row(t('mates.share.marks'), icon: A4Icons.highlighter, on: m.share.marks, onTap: () => app.mates.share(m, (s) => s.marks = !s.marks)),
              const SizedBox(height: 12),
              A4Row(t('mates.stop'), icon: A4Icons.x, onTap: () async {
                if (!await confirm(context, title: t('mates.stop'), body: t('mates.stopAsk', {'name': m.name}), yes: t('mates.stop'), danger: true)) return;
                unawaited(app.mates.part(m));
                if (context.mounted) await Navigator.maybePop(context);
              }),
            ];
          });
        },
      );

  Future<void> _pick(BuildContext context, Mate m) async {
    final list = app.lib.everything.where((i) => !m.share.books.contains(i.id)).toList()..sort((a, b) => (b.openedAt ?? b.addedAt).compareTo(a.openedAt ?? a.addedAt));
    final i = await openSheet<Item>(
      context,
      (context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SheetTitle(t('mates.share', {'name': m.name})),
        Expanded(child: ListView.builder(itemCount: list.length, itemBuilder: (context, n) => A4Row(list[n].title, icon: A4Icons.bookOpen, sub: list[n].author.isEmpty ? null : list[n].author, onTap: () => Navigator.pop(context, list[n])))),
      ]),
      tall: true,
    );
    if (i != null) app.mates.share(m, (s) => s.books.add(i.id));
  }
}

/// On the page of a book: where the others are in it, what they see, and making its sound together.
class WithMates extends StatelessWidget {
  const WithMates(this.item, {super.key});
  final Item item;

  Future<void> _make(BuildContext context, Mate m) async {
    final pick = await voiceFor(context, item);
    if (pick == null) return;
    final (v, lang) = pick;
    if (!v.made) return showNote(t('mates.make.noVoice', {'name': m.name, 'voice': v.name}));
    if (Platform.isAndroid) unawaited(app.live.ask());
    showNote(t('mates.make.asked', {'name': m.name}));
    await app.together.ask(m, item, v, lang);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([app.mates, app.conversions]),
        builder: (context, _) {
          final c = context.c, mates = app.mates.all, at = app.mates.inBook(item);
          if (mates.isEmpty) return const SizedBox();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Heading(t('settings.mates.title')),
            if (at.isNotEmpty)
              Container(
                margin: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(16)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Bar(item.progress, label: item.title, marks: [for (final x in at) x.progress]),
                  for (final x in at) ...[
                    const SizedBox(height: 12),
                    Text(_at(x), style: T.titleS.copyWith(color: c.text)),
                    Text(ago(x.movedAt), style: T.bodyS.copyWith(color: c.text2)),
                    if (x.marks.isNotEmpty)
                      Align(alignment: Alignment.centerLeft, child: A4Button(t('mates.marks', {'name': x.mate.name}), () => openSheet<void>(context, (_) => _Marks(x), tall: true), look: Look.text)),
                  ],
                ]),
              ),
            for (final m in mates) ...[
              A4Row(
                t('mates.shareBook', {'name': m.name}),
                icon: A4Icons.eye,
                sub: m.share.all ? t('mates.share.all') : t('mates.shareBookSub'),
                on: app.mates.shares(m, item),
                onTap: () => m.share.all ? goTo(MateScreen(m.id)) : app.mates.share(m, (s) => s.books.contains(item.id) ? s.books.remove(item.id) : s.books.add(item.id)),
              ),
              if (m.here && canConvert(item) && !app.conversions.list.any((j) => j.item.id == item.id && j.mate == m.id))
                A4Row(t('mates.make', {'name': m.name}), icon: A4Icons.headphones, listen: true, sub: app.together.asked(m) ? t('mates.make.asked', {'name': m.name}) : t('mates.make.sub'), onTap: app.together.asked(m) ? null : () => _make(context, m)),
            ],
          ]);
        },
      );
}

class _Marks extends StatelessWidget {
  const _Marks(this.x);
  final Theirs x;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ListView(padding: const EdgeInsets.only(bottom: 20), children: [
      SheetTitle(t('mates.marks', {'name': x.mate.name}), sub: x.name),
      for (final m in x.marks)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(percent(m.at), style: T.bodyS.copyWith(color: c.text3)),
            if (m.text.isNotEmpty) Text(m.text, style: T.bodyM.copyWith(color: c.text)),
            if (m.note.isNotEmpty) Text(m.note, style: T.bodyM.copyWith(color: c.accent)),
          ]),
        ),
    ]);
  }
}
