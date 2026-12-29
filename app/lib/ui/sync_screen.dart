import 'dart:io';

import '../data/fmt.dart';
import '../data/lang.dart';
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
  if (!s.on) return t('sync.line.off');
  if (s.problem != null) return s.problem!;
  final at = app.settings.syncedAt;
  return at == 0 ? t('sync.line.never') : t('sync.line.on', {'when': ago(DateTime.fromMillisecondsSinceEpoch(at))});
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
  Widget build(BuildContext context) => SettingsPage(t('sync.title'), (context, s) {
        final c = context.c;
        return [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(t(s.proPreview ? 'sync.pro.testing' : 'sync.pro.title'), style: T.titleS.copyWith(color: c.text))),
                  const ProBadge(),
                ]),
                const SizedBox(height: 6),
                Text(t(s.proPreview ? 'sync.pro.testing.body' : 'sync.pro.body'),
                    style: T.bodyS.copyWith(color: c.text2)),
                const SizedBox(height: 12),
                A4Button(t(s.proPreview ? 'sync.pro.off' : 'sync.pro.see'), () {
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
          Heading(t('sync.heading')),
          ListenableBuilder(
            listenable: app.sync,
            builder: (context, _) {
              final sync = app.sync;
              return Column(children: [
                A4Row(t('sync.folder'), icon: A4Icons.folderSync, sub: s.syncFolder == null ? t('sync.folder.none') : _short(s.syncFolder!), chevron: true, onTap: () => _pick(context)),
                A4Row(t('sync.name'), icon: A4Icons.smartphone, value: _device(sync.name), onTap: () async {
                  final n = await askText(context, t('sync.name'), text: _device(sync.name));
                  if (n != null && n.trim().isNotEmpty && n.trim() != _device(sync.name)) s.set('deviceName', n.trim());
                }),
                if (sync.on) ...[
                  A4Row(t('sync.now'), icon: A4Icons.refreshCw, sub: sync.busy ? t('sync.busy') : sync.problem ?? (s.syncedAt == 0 ? t('sync.never') : t('sync.last', {'when': ago(DateTime.fromMillisecondsSinceEpoch(s.syncedAt))})), onTap: () async {
                    await sync.run();
                    if (context.mounted) await askSync(context);
                  }),
                  if (sync.devices.isNotEmpty) A4Row(t('sync.others'), icon: A4Icons.monitor, sub: sync.devices.map(_device).join(t('fmt.comma'))),
                  A4Row(t('sync.stop'), icon: A4Icons.cloudOff, sub: t('sync.stop.body'), onTap: () => s.set('syncFolder', null)),
                ],
              ]);
            },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text(t('sync.foot'), style: T.bodyS.copyWith(color: c.text3)),
          ),
        ];
      });

  static String _short(String f) {
    if (!f.startsWith('content:')) return f;
    return Uri.decodeComponent(f).split('/').last.split(':').last;
  }
}

/// What a device that nobody named says it is. Its reader may speak another language.
const _kinds = {'phone': 'phone', 'tablet': 'tablet', 'computer': 'computer', 'laptop': 'laptop', 'windows computer': 'windows', 'linux computer': 'linux'};

String _device(String name) => switch (_kinds[name.toLowerCase()]) {
  final kind? => t('sync.device.$kind'),
  _ => name,
};

String _onDevice(String name) => switch (_kinds[name.toLowerCase()]) {
  final kind? => t('sync.on.$kind'),
  _ => t('sync.on.named', {'device': name}),
};

/// "Page 118 · 49%"
String _where(Item i, int unit, Map<String, dynamic>? place, double progress) => switch (i.kind) {
  Kind.audio => t('sync.at.time', {'time': timer(place?['ms'] as int? ?? 0), 'percent': percent(progress)}),
  Kind.ebook => t('sync.at.chapter', {'n': unit + 1, 'percent': percent(progress)}),
  _ => t('sync.at.page', {'n': unit + 1, 'percent': percent(progress)}),
};

String _ask(Item i, Ahead a) => switch (i.kind) {
  Kind.audio => t('sync.ask.time', {'time': timer(a.place['ms'] as int? ?? 0), 'onDevice': _onDevice(a.device)}),
  Kind.ebook => t('sync.ask.chapter', {'n': a.unit + 1, 'onDevice': _onDevice(a.device)}),
  _ => t('sync.ask.page', {'n': a.unit + 1, 'onDevice': _onDevice(a.device)}),
};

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
    final here = t(Platform.isAndroid ? 'sync.thisPhone' : 'sync.thisComputer');
    Widget box(String label, String at, {bool far = false}) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            decoration: BoxDecoration(color: far ? c.accentBox : c.surface3, borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.bodyS.copyWith(color: far ? c.onAccentBox : c.text2)),
              const SizedBox(height: 4),
              FittedBox(fit: BoxFit.scaleDown, child: Text(at, maxLines: 1, style: T.titleS.copyWith(color: far ? c.onAccentBox : c.text))),
            ]),
          ),
        );
    final (stay, jump) = switch (i.kind) {
      Kind.ebook || Kind.audio => (t('sync.stay'), t('sync.jump')),
      _ => (t('sync.stayOn', {'n': i.unit + 1}), t('sync.jumpTo', {'n': a.unit + 1})),
    };
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Cover(title, width: 32, radius: 2),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.titleS.copyWith(color: c.text)),
            Text(t('sync.lastRead', {'onDevice': _onDevice(a.device), 'when': ago(a.when)}), maxLines: 2, overflow: TextOverflow.ellipsis, style: T.bodyS.copyWith(color: c.text2)),
          ]),
        ),
      ]),
      const SizedBox(height: 16),
      Text(_ask(i, a), style: T.titleL.copyWith(color: c.text)),
      const SizedBox(height: 16),
      Row(children: [box(here, _where(i, i.unit, i.place, i.progress)), const SizedBox(width: 8), box(_device(a.device), _where(i, a.unit, a.place, a.progress), far: true)]),
      const SizedBox(height: 16),
      Align(alignment: Alignment.centerRight, child: Wrap(alignment: WrapAlignment.end, spacing: 4, children: [
        A4Button(stay, () => Navigator.pop(context, false), look: Look.text),
        A4Button(jump, () => Navigator.pop(context, true)),
      ])),
    ]);
  }
}
