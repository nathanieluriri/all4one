import '../buddy/buddy.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'widgets.dart';

final buddyNames = {for (final s in Species.values) s.name: s.title};
const proBuddies = {'pip', 'tako'};
bool buddyOpen(String id) => !proBuddies.contains(id) || app.settings.proPreview;

/// The buddy in use, moving, over a row of all five. Pro ones open the Pro sheet.
class BuddyPicker extends StatelessWidget {
  const BuddyPicker({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: app.settings, builder: (context, _) => _picker(context));

  Widget _picker(BuildContext context) {
    final c = context.c, s = app.settings, now = speciesOf(s.buddy);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(children: [
            AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: s.buddyOn ? 1 : .35,
              child: Container(
                height: 176,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: RadialGradient(center: const Alignment(0, -.1), radius: 1.1, colors: [Color.lerp(c.surface2, c.listen, c.dark ? .16 : .22)!, c.surface2]),
                ),
                child: Stack(children: [
                  Positioned.fill(bottom: 30, child: LiveBuddy(now, listens: true, day: !context.c.dark, still: Padding(padding: const EdgeInsets.all(18), child: BuddyPicture(now, size: 110)))),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 12,
                    child: Text('${now.title} · ${now.line}', maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: T.labelM.copyWith(color: c.text2)),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 12),
            Row(children: [
              for (final (i, b) in Species.values.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _tile(context, b, s.buddyOn && b == now)),
              ],
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _tile(BuildContext context, Species b, bool on) {
    final c = context.c, s = app.settings, pro = proBuddies.contains(b.name);
    return Tap(
      radius: 12,
      label: '${b.title}${pro ? ', comes with Pro' : ''}',
      selected: on,
      onTap: () {
        if (!buddyOpen(b.name)) {
          openPro(context);
          return;
        }
        s
          ..set('buddy', b.name)
          ..set('buddyOn', true);
      },
      child: Column(children: [
        AspectRatio(
          aspectRatio: 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            decoration: BoxDecoration(color: on ? c.listenBox : c.surface2, borderRadius: BorderRadius.circular(12), border: Border.all(color: on ? c.listen : c.surface2, width: 2)),
            child: LayoutBuilder(builder: (context, box) => BuddyPicture(b, size: box.maxWidth, even: true)),
          ),
        ),
        const SizedBox(height: 6),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(b.title, style: T.labelM.copyWith(color: on ? c.listenText : c.text2)),
          if (pro) ...[const SizedBox(width: 3), A4Icon(A4Icons.crown, size: 12, color: c.text2)],
        ]),
      ]),
    );
  }
}

/// "Pip and Tako come with Pro". Nothing is on sale yet, and the sheet says so.
Future<void> openPro(BuildContext context) => openSheet<void>(context, (_) => const _ProSheet(), center: true, tall: true);

class ProBadge extends StatelessWidget {
  const ProBadge({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(6, 3, 7, 3),
        decoration: BoxDecoration(color: context.c.surface3, borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          A4Icon(A4Icons.crown, size: 12, color: context.c.text),
          const SizedBox(width: 4),
          Text('PRO', style: T.badge.copyWith(color: context.c.text)),
        ]),
      );
}

class _ProSheet extends StatelessWidget {
  const _ProSheet();

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget locked(Species s, String name) => Expanded(
          child: Column(children: [
            Container(
              height: 104,
              alignment: Alignment.center,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
              child: BuddyPicture(s, size: 104),
            ),
            const SizedBox(height: 6),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(name, style: T.labelM.copyWith(color: c.text2)),
              const SizedBox(width: 3),
              A4Icon(A4Icons.crown, size: 12, color: c.text2),
            ]),
          ]),
        );
    return ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
      Row(children: [locked(Species.pip, 'Pip'), const SizedBox(width: 8), locked(Species.tako, 'Tako')]),
      const SizedBox(height: 14),
      Row(children: [
        Flexible(child: Text('Pip and Tako come with Pro', style: T.titleL.copyWith(color: c.text))),
        const SizedBox(width: 10),
        const ProBadge(),
      ]),
      const SizedBox(height: 14),
      Text('Pro unlocks every reading buddy and keeps your place in sync on all your devices.', style: T.bodyM.copyWith(color: c.text2)),
      const SizedBox(height: 14),
      for (final t in const ['All five reading buddies', 'Sync progress, stats, notes and tabs across devices', 'Your books still never leave your device'])
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            A4Icon2(A4Icons.check, c.accent, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(t, style: T.bodyM.copyWith(color: c.text))),
          ]),
        ),
      const SizedBox(height: 4),
      Text('Not on sale yet', style: T.titleM.copyWith(color: c.text)),
      const SizedBox(height: 2),
      Text('The price isn\'t set. In this test version you can try Pro for free.', style: T.bodyS.copyWith(color: c.text2)),
      const SizedBox(height: 14),
      A4Button('Try Pro for free', () {
        app.settings.set('proPreview', true);
        Navigator.pop(context);
        showNote('Pro is on for testing. You can turn it off in Sync and Pro');
      }, expand: true),
      const SizedBox(height: 6),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        A4Button('Not now', () => Navigator.pop(context), look: Look.text),
        A4Button('Restore purchase', () => showNote('There is nothing to restore. Pro isn\'t on sale yet'), look: Look.text),
      ]),
    ]);
  }
}
