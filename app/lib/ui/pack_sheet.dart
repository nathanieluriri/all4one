import '../audio/packs.dart';
import '../data/fmt.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'widgets.dart';

/// Makes sure a pack is on the device. Shows what it is and how big it is, and
/// downloads it only when asked to.
Future<bool> needPack(BuildContext context, Pack pack, {required String title, required String body}) async {
  if (app.packs.ready(pack)) return true;
  return await openSheet<bool>(context, (_) => _PackSheet(pack, title, body)) ?? false;
}

class PackBar extends StatelessWidget {
  const PackBar(this.pack, {super.key});
  final Pack pack;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.packs,
        builder: (context, _) {
          final c = context.c, v = app.packs.progress(pack);
          if (v == null) return const SizedBox();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Bar(0, listen: v > 1 ? 1 : v),
            const SizedBox(height: 8),
            Text(v > 1 ? 'Unpacking' : '${bytes((pack.bytes * v).round())} of ${bytes(pack.bytes)}', style: T.bodyS.copyWith(color: c.text2)),
          ]);
        },
      );
}

class _PackSheet extends StatelessWidget {
  const _PackSheet(this.pack, this.title, this.body);
  final Pack pack;
  final String title, body;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.packs,
        builder: (context, _) {
          final c = context.c, busy = app.packs.progress(pack) != null, error = app.packs.error(pack);
          return ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
            Text(title, style: T.titleL.copyWith(color: c.text)),
            const SizedBox(height: 12),
            Text(body, style: T.bodyM.copyWith(color: c.text2)),
            const SizedBox(height: 16),
            if (busy) ...[
              PackBar(pack),
              const SizedBox(height: 12),
              A4Button('Stop the download', () => app.packs.cancel(pack), look: Look.outline, expand: true),
            ] else ...[
              if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(error, style: T.bodyM.copyWith(color: c.error))),
              A4Button(error == null ? 'Download ${bytes(pack.bytes)}' : 'Try again', () async {
                if (await app.packs.download(pack) && context.mounted) Navigator.pop(context, true);
              }, expand: true),
            ],
            const SizedBox(height: 8),
            A4Button('Not now', () => Navigator.pop(context, false), look: Look.text, expand: true),
          ]);
        },
      );
}
