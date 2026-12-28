import 'dart:io';

import '../data/fmt.dart';
import '../data/models.dart';
import '../data/sync.dart';
import '../platform/files.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'buddies.dart';
import 'covers.dart';
import 'settings_screen.dart';
import 'widgets.dart';

String syncLine() {
  final s = app.sync;
  if (!s.on) return 'Pro · keep your place on every device';
  if (s.problem != null) return s.problem!;
  final at = app.settings.syncedAt;
  return at == 0 ? 'On · not synced yet' : 'On · synced ${ago(DateTime.fromMillisecondsSinceEpoch(at))}';
}

class SyncScreen extends StatelessWidget {
  const SyncScreen({super.key});

  Future<void> _pick(BuildContext context) async {
    if (!app.settings.proPreview) return openPro(context);
    final f = await Files.pickSyncFolder();
    if (f == null) return;
    app.settings.set('syncFolder', f);
    await app.sync.run();
    if (context.mounted) await askSync(context);
  }

  @override
  Widget build(BuildContext context) => SettingsPage('Sync and Pro', (context, s) {
        final c = context.c;
        return [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(s.proPreview ? 'Pro is on for testing' : 'all4one Pro', style: T.titleS.copyWith(color: c.text))),
                  const ProBadge(),
                ]),
                const SizedBox(height: 6),
                Text(s.proPreview ? 'Nothing was paid. Pro isn\'t on sale yet, so this switch stands in for it.' : 'All five reading buddies, and your place kept in step on every device. It isn\'t on sale yet, and you can try it for free.',
                    style: T.bodyS.copyWith(color: c.text2)),
                const SizedBox(height: 12),
                A4Button(s.proPreview ? 'Turn Pro off' : 'See what\'s in Pro', () {
                  if (!s.proPreview) {
                    openPro(context);
                    return;
                  }
                  s.set('proPreview', false);
                  if (proBuddies.contains(s.buddy)) s.set('buddy', 'silk');
                }, look: Look.outline),
              ]),
            ),
          ),
          const Heading('Sync'),
          ListenableBuilder(
            listenable: app.sync,
            builder: (context, _) {
              final sync = app.sync;
              return Column(children: [
                A4Row('Sync folder', icon: A4Icons.folderSync, sub: s.syncFolder == null ? 'Pick a folder that your devices share, such as one kept by Syncthing, Nextcloud or Dropbox' : _short(s.syncFolder!), chevron: true, onTap: () => _pick(context)),
                A4Row('Name of this device', icon: A4Icons.smartphone, value: sync.name, onTap: () async {
                  final n = await askText(context, 'Name of this device', text: sync.name);
                  if (n != null && n.trim().isNotEmpty) s.set('deviceName', n.trim());
                }),
                if (sync.on) ...[
                  A4Row('Sync now', icon: A4Icons.refreshCw, sub: sync.busy ? 'Syncing' : sync.problem ?? (s.syncedAt == 0 ? 'Not synced yet' : 'Last synced ${ago(DateTime.fromMillisecondsSinceEpoch(s.syncedAt))}'), onTap: () async {
                    await sync.run();
                    if (context.mounted) await askSync(context);
                  }),
                  if (sync.devices.isNotEmpty) A4Row('Other devices', icon: A4Icons.monitor, sub: sync.devices.join(', ')),
                  A4Row('Stop syncing', icon: A4Icons.cloudOff, sub: 'Files already in the folder stay there', onTap: () => s.set('syncFolder', null)),
                ],
              ]);
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text('Places, highlights, notes, tabs and reading sessions go into the folder as one small file per device. Your books never do. Each device needs its own copy of a book.', style: T.bodyS.copyWith(color: c.text3)),
          ),
        ];
      });

  static String _short(String f) {
    if (!f.startsWith('content:')) return f;
    return Uri.decodeComponent(f).split('/').last.split(':').last;
  }
}

/// "Page 118 · 49%"
String _where(Item i, int unit, Map<String, dynamic>? place, double progress) {
  final at = switch (i.kind) {
    Kind.audio => timer(place?['ms'] as int? ?? 0),
    Kind.ebook => 'Chapter ${unit + 1}',
    _ => 'Page ${unit + 1}',
  };
  return '$at · ${percent(progress)}';
}

String _spot(Item i, Ahead a) => switch (i.kind) { Kind.audio => 'at ${timer(a.place['ms'] as int? ?? 0)}', Kind.ebook => 'in chapter ${a.unit + 1}', _ => 'on page ${a.unit + 1}' };

/// Asks about each book that is further along on another device.
Future<void> askSync(BuildContext context, {Item? only}) async {
  for (final a in app.sync.ahead) {
    if (only != null && a.item.id != only.id && a.item.id != only.pair || !context.mounted) continue;
    final jump = await openCard<bool>(context, (_) => SyncPrompt(a));
    if (jump == null) return;
    jump ? app.sync.take(a) : app.sync.stay(a);
    if (jump && app.player.item?.id == a.item.id) await app.player.seek(a.place['ms'] as int);
  }
}

class SyncPrompt extends StatelessWidget {
  const SyncPrompt(this.a, {super.key});
  final Ahead a;

  @override
  Widget build(BuildContext context) {
    final c = context.c, i = a.item, title = app.lib.titleOf(i);
    final name = a.device, there = name.replaceRange(0, 1, name[0].toUpperCase());
    final own = const {'phone', 'tablet', 'computer', 'laptop'}.contains(name.toLowerCase()) || name.endsWith('computer') ? 'your $name' : name;
    final here = Platform.isAndroid ? 'This phone' : 'This computer';
    Widget box(String label, String at, {bool far = false}) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            decoration: BoxDecoration(color: far ? c.accentBox : c.surface3, borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.bodyS.copyWith(color: far ? c.onAccentBox : c.text2)),
              const SizedBox(height: 4),
              Text(at, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.titleS.copyWith(color: far ? c.onAccentBox : c.text)),
            ]),
          ),
        );
    final (stay, jump) = switch (i.kind) {
      Kind.ebook || Kind.audio => ('Stay here', 'Jump there'),
      _ => ('Stay on ${i.unit + 1}', 'Jump to ${a.unit + 1}'),
    };
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Cover(title, width: 32, radius: 2),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.titleS.copyWith(color: c.text)),
            Text('Last read on $own · ${ago(a.when)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: T.bodyS.copyWith(color: c.text2)),
          ]),
        ),
      ]),
      const SizedBox(height: 16),
      Text('You\'re ${_spot(i, a)} on $own. Jump there?', style: T.titleL.copyWith(color: c.text)),
      const SizedBox(height: 16),
      Row(children: [box(here, _where(i, i.unit, i.place, i.progress)), const SizedBox(width: 8), box(there, _where(i, a.unit, a.place, a.progress), far: true)]),
      const SizedBox(height: 16),
      Align(alignment: Alignment.centerRight, child: Wrap(alignment: WrapAlignment.end, spacing: 4, children: [
        A4Button(stay, () => Navigator.pop(context, false), look: Look.text),
        A4Button(jump, () => Navigator.pop(context, true)),
      ])),
    ]);
  }
}
