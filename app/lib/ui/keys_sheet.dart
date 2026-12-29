import '../data/lang.dart';
import '../theme/tokens.dart';
import 'widgets.dart';

/// The list of keys that `?` shows.
Future<void> showKeys(BuildContext context) => openSheet<void>(context, (_) => const _Keys(), tall: true, width: 520);

class _Keys extends StatelessWidget {
  const _Keys();

  @override
  Widget build(BuildContext context) => ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Semantics(header: true, child: Text(t('keys.title'), style: T.titleL.copyWith(color: context.c.text)))),
        for (final (key, does) in const [
          ('about.keys.open', 'library.addFiles'),
          ('about.keys.search', 'about.keys.searchDoes'),
          ('about.keys.pages', 'about.keys.pagesDoes'),
          ('about.keys.next', 'about.keys.nextDoes'),
          ('about.keys.back', 'about.keys.backDoes'),
          ('about.keys.ends', 'about.keys.endsDoes'),
          ('T', 'about.keys.contentsDoes'),
          ('B', 'common.markPage'),
          ('about.keys.size', 'about.keys.sizeDoes'),
          ('F11', 'about.keys.fullDoes'),
          ('about.keys.play', 'about.keys.playDoes'),
          ('about.keys.skip', 'about.keys.skipDoes'),
          ('about.keys.speed', 'about.keys.speedDoes'),
          ('about.keys.esc', 'common.back'),
          ('?', 'keys.list'),
        ])
          _row(context, key.startsWith('about.') ? t(key) : key, t(does)),
      ]);

  Widget _row(BuildContext context, String key, String does) {
    final c = context.c;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(flex: 5, child: Text(does, style: T.bodyM.copyWith(color: c.text))),
          const SizedBox(width: 12),
          Expanded(
            flex: 6,
            child: Align(alignment: Alignment.centerRight, child: Container(
              constraints: const BoxConstraints(minWidth: 32),
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 5),
              decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(7), boxShadow: [BoxShadow(color: c.lineStrong, offset: const Offset(0, 2))]),
              child: Text(key, textAlign: TextAlign.center, style: T.labelM.copyWith(color: c.text)),
            )),
          ),
        ]),
      ),
    );
  }
}
