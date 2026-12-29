import '../data/lang.dart';
import '../theme/tokens.dart';
import 'widgets.dart';

/// Every key that does something on a page: `?` shows it.
Future<void> openKeys(BuildContext context, List<(List<String> keys, String what)> all) => openSheet<void>(
      context,
      (context) => ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 8), children: [
        SheetTitle(t('keys.title')),
        for (final (keys, what) in all)
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: Row(children: [
                Expanded(child: Text(what, style: T.bodyM.copyWith(color: context.c.text))),
                const SizedBox(width: 16),
                for (final (i, k) in keys.indexed) ...[if (i > 0) const SizedBox(width: 6), _Key(k)],
              ]),
            ),
          ),
      ]),
      width: 420,
    );

class _Key extends StatelessWidget {
  const _Key(this.name);
  final String name;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      constraints: const BoxConstraints(minWidth: 32, minHeight: 30),
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(7), border: Border(bottom: BorderSide(color: c.lineStrong, width: 2.5))),
      child: Center(widthFactor: 1, heightFactor: 1, child: Text(name, style: T.labelM.copyWith(color: c.text, letterSpacing: 0))),
    );
  }
}
