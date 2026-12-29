import 'dart:async';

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
            Bar(0, listen: v.part, place: Place.packs),
            const SizedBox(height: 8),
            Text(packLine(app.packs.offer(pack), v), style: T.bodyS.copyWith(color: c.text2)),
          ]);
        },
      );
}

class _PackSheet extends StatefulWidget {
  const _PackSheet(this.pack, this.title, this.body);
  final Pack pack;
  final String title, body;
  @override
  State<_PackSheet> createState() => _PackSheetState();
}

class _PackSheetState extends State<_PackSheet> {
  Pack get pack => widget.pack;

  @override
  void initState() {
    super.initState();
    app.packs.addListener(_look);
    unawaited(app.packs.look(pack));
  }

  @override
  void dispose() {
    app.packs.removeListener(_look);
    super.dispose();
  }

  // The download may have been started before this sheet was opened.
  void _look() {
    if (!mounted || app.packs.progress(pack) != null) return;
    if (app.packs.ready(pack)) {
      app.packs.removeListener(_look);
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.packs,
        builder: (context, _) {
          final c = context.c, busy = app.packs.progress(pack) != null, error = app.packs.error(pack);
          return ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
            Text(widget.title, style: T.titleL.copyWith(color: c.text)),
            const SizedBox(height: 12),
            Text(widget.body, style: T.bodyM.copyWith(color: c.text2)),
            const SizedBox(height: 16),
            if (busy) ...[
              PackBar(pack),
              const SizedBox(height: 12),
              A4Button('Stop the download', () => app.packs.cancel(pack), look: Look.outline, expand: true),
            ] else ...[
              if (error != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(error, style: T.bodyM.copyWith(color: c.error))),
              A4Button(error == null ? 'Download ${bytes(app.packs.offer(pack).bytes)}' : 'Try again', () => app.packs.download(pack), expand: true),
            ],
            const SizedBox(height: 8),
            A4Button(busy ? 'Close, it goes on by itself' : 'Not now', () => Navigator.pop(context, false), look: Look.text, expand: true),
          ]);
        },
      );
}
