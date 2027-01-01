import 'dart:async';
import 'dart:io';
import 'dart:math';

import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/models.dart';
import '../data/settings.dart';
import '../data/sync.dart';
import '../motion/data.dart';
import '../motion/fx.dart' show FxRole;
import '../motion/haptics.dart';
import '../motion/style.dart';
import '../platform/files.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'buddies.dart';
import 'covers.dart';
import 'settings_screen.dart';
import 'shell.dart';
import 'widgets.dart';

String syncLine() {
  final s = app.sync;
  if (!s.on) return t('sync.line.off');
  if (s.problem != null) return s.problem!;
  final at = app.settings.syncedAt;
  return at == 0 ? t('sync.line.never') : t('sync.line.on', {'when': ago(DateTime.fromMillisecondsSinceEpoch(at))});
}

class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});
  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  late final _name = TextEditingController(text: _device(app.sync.name));
  final _focus = FocusNode(), _stays = ValueNotifier(false);
  bool _sending = false, _wrong = app.sync.problem != null;

  @override
  void initState() {
    super.initState();
    // Who types a name and goes on has named it.
    _focus.addListener(() => _focus.hasFocus ? null : _call(_name.text));
  }

  @override
  void dispose() {
    _focus.dispose();
    _name.dispose();
    _stays.dispose();
    super.dispose();
  }

  void _call(String text) {
    final n = text.trim();
    if (n.isEmpty) {
      _name.text = _device(app.sync.name);
    } else if (n != _device(app.sync.name)) {
      app.settings.set('deviceName', n);
    }
  }

  Future<void> _ask(BuildContext context) async {
    final n = await askText(context, t('sync.name'), text: _device(app.sync.name));
    if (n == null) return;
    _call(n);
    _name.text = _device(app.sync.name);
  }

  Future<void> _pick(BuildContext context) async {
    if (!app.settings.proPreview) return openPro(context);
    final f = await Files.pickSyncFolder();
    if (f == null) return;
    app.settings.set('syncFolder', f);
    if (context.mounted) await _send(context);
  }

  /// It is done in a moment. The sign of it stays a little longer, so that somebody sees it.
  Future<void> _send(BuildContext context) async {
    setState(() => _sending = true);
    await Future.wait([app.sync.run(), Future<void>.delayed(const Duration(milliseconds: 700))]);
    if (!mounted) return;
    setState(() => _sending = false);
    if (app.sync.problem != null) return Haptic.beat();
    if (context.mounted && app.sync.ahead.length == 1) await askSync(context);
  }

  Widget _now(BuildContext context, Settings s, Sync sync) {
    final c = context.c, busy = _sending || sync.busy, wrong = busy ? _wrong : sync.problem != null;
    _wrong = wrong;
    final line = wrong ? t('sync.unreachable') : busy ? t('sync.busy') : (s.syncedAt == 0 ? t('sync.never') : t('sync.last', {'when': ago(DateTime.fromMillisecondsSinceEpoch(s.syncedAt))}));
    void go() => unawaited(_send(context));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Box(
        worn: Motion.of(context).at(Place.sendOff) != null,
        child: Placed(
          Place.sendOff,
          HoldData(t('sync.now'), go, seconds: 0, icon: A4Icons.refreshCw, done: t('sync.done'), work: busy ? Work.writing : wrong ? Work.failed : Work.idle, role: FxRole.read),
          plain: (context, _) => A4Row(t('sync.now'), icon: A4Icons.refreshCw, sub: wrong ? null : line, onTap: busy ? null : go),
        ),
      ),
      if (Motion.of(context).at(Place.sendOff) != null && !wrong) Center(child: Padding(padding: const EdgeInsets.only(top: 10), child: Text(line, style: T.bodyM.copyWith(color: c.text2)))),
      if (wrong)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
          child: Semantics(
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(16)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(line, style: T.titleM.copyWith(color: c.error)),
                const SizedBox(height: 4),
                Text(t('sync.unreachableBody'), style: T.bodyM.copyWith(color: c.text2)),
                const SizedBox(height: 12),
                A4Button(t('sync.folderAgain'), () => _pick(context), look: Look.tonal),
              ]),
            ),
          ),
        ),
    ]);
  }

  /// The books that went on elsewhere, all at once.
  Widget _ahead(BuildContext context, List<Ahead> all) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        child: Placed(
          Place.notes,
          NotesData([
            for (final a in all) NoteData(_far(a), action: t('sync.jump'), onAction: () => unawaited(_go(a, true)), leaving: _stays, close: () => unawaited(_go(a, false))),
          ], clear: all.length > 1 ? t('sync.stayAll') : null, onClear: all.length > 1 ? () => [for (final a in all) unawaited(_go(a, false))] : null),
          plain: (context, d) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final n in d.notes)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 6, 4),
                  decoration: BoxDecoration(color: context.c.surface2, borderRadius: BorderRadius.circular(12)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Padding(padding: const EdgeInsets.only(right: 10), child: Text(n.text, style: T.bodyM.copyWith(color: context.c.text))),
                    Align(alignment: Alignment.centerRight, child: Wrap(children: [A4Button(t('sync.stay'), n.close, look: Look.text), A4Button(n.action!, n.onAction, look: Look.text)])),
                  ]),
                ),
              ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => SettingsPage(t('sync.title'), (context, s) {
        final c = context.c, named = Motion.of(context).at(Place.deviceName) != null;
        return [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(16)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(t(s.proPreview ? 'sync.pro.testing' : 'sync.pro.title'), style: T.titleS.copyWith(color: c.text))),
                  const ProBadge(),
                ]),
                const SizedBox(height: 6),
                Text(t(s.proPreview ? 'sync.pro.testing.body' : 'sync.pro.body'), style: T.bodyM.copyWith(color: c.text2)),
                const SizedBox(height: 12),
                A4Button(t(s.proPreview ? 'sync.pro.off' : 'sync.pro.see'), () {
                  if (!s.proPreview) {
                    openPro(context);
                    return;
                  }
                  s.set('proPreview', false);
                  if (proBuddies.contains(s.buddy)) s.set('buddy', 'silk');
                }, look: s.proPreview ? Look.outline : Look.tonal),
              ]),
            ),
          ),
          ListenableBuilder(
            listenable: app.sync,
            builder: (context, _) {
              final sync = app.sync, ahead = sync.ahead;
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (sync.on) ...[
                  const SizedBox(height: 10),
                  _now(context, s, sync),
                  const SizedBox(height: 12),
                ],
                if (sync.on && ahead.isNotEmpty) ...[Heading(t('sync.aheadHeading')), _ahead(context, ahead)],
                Heading(t('sync.heading')),
                A4Row(t('sync.folder'), icon: A4Icons.folderSync, sub: s.syncFolder == null ? t('sync.folder.none') : _short(s.syncFolder!), chevron: true, onTap: () => _pick(context)),
                if (sync.on && sync.devices.isNotEmpty) A4Row(t('sync.others'), icon: A4Icons.monitor, sub: sync.devices.map(_device).join(t('fmt.comma'))),
                if (!named)
                  A4Row(t('sync.name'), icon: A4Icons.smartphone, value: _device(sync.name), onTap: () => _ask(context))
                else ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t('sync.name'), style: T.bodyL.copyWith(color: c.text)),
                      const SizedBox(height: 2),
                      Text(t('sync.nameSub'), style: T.bodyM.copyWith(color: c.text2)),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: LayoutBuilder(builder: (context, room) {
                      final wide = min(400.0, room.maxWidth), high = wide * .3 + 14;
                      Widget field() => Material(type: MaterialType.transparency, child: Placed(Place.deviceName, FieldData(_name, hint: t('sync.name'), focus: _focus, onSubmit: _call), plain: (_, _) => const SizedBox()));
                      // The whole panel needs to know how high it may be. With large letters it is only a field, as high as it likes.
                      return Align(alignment: Alignment.centerLeft, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: wide, maxHeight: grow(context) > 1.25 ? double.infinity : high), child: field()));
                    }),
                  ),
                  const SizedBox(height: 14),
                ],
                if (sync.on) A4Row(t('sync.stop'), icon: A4Icons.cloudOff, sub: t('sync.stop.body'), onTap: () => s.set('syncFolder', null)),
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

/// Panels stay as wide as a phone, and off the edge. A plain row takes all there is.
class _Box extends StatelessWidget {
  const _Box({required this.worn, required this.child});
  final bool worn;
  final Widget child;
  @override
  Widget build(BuildContext context) => !worn ? child : Center(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 340), child: child)));
}

/// What a device that nobody named says it is. Its reader may speak another language.
const _kinds = {'phone': 'phone', 'tablet': 'tablet', 'computer': 'computer', 'laptop': 'laptop', 'windows computer': 'windows', 'linux computer': 'linux'};

/// What a device is called, in the language of the app when nobody named it.
String deviceName(String name) => _device(name);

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

String _far(Ahead a) {
  final book = app.lib.titleOf(a.item).title, on = _onDevice(a.device);
  return switch (a.item.kind) {
    Kind.audio => t('sync.far.time', {'book': book, 'time': timer(a.place['ms'] as int? ?? 0), 'onDevice': on}),
    Kind.ebook => t('sync.far.chapter', {'book': book, 'n': a.unit + 1, 'onDevice': on}),
    _ => t('sync.far.page', {'book': book, 'n': a.unit + 1, 'onDevice': on}),
  };
}

Future<void> _go(Ahead a, bool jump) async {
  jump ? app.sync.take(a) : app.sync.stay(a);
  if (jump && app.player.item?.id == a.item.id) await app.player.seek(a.place['ms'] as int);
}

/// Asks about each book that is further along on another device.
Future<void> askSync(BuildContext context, {Item? only}) async {
  if (only == null && app.sync.ahead.length > 2) {
    // One card after the other would be a queue. The page shows them all together.
    return showNote(t('sync.manyAhead', {'n': app.sync.ahead.length}), action: t('common.show'), onAction: () => goTo(const SyncScreen()));
  }
  for (final a in app.sync.ahead) {
    if (only != null && a.item.id != only.id && a.item.id != only.pair || !context.mounted) continue;
    final jump = await openCard<bool>(context, (_) => SyncPrompt(a));
    if (jump == null) return;
    await _go(a, jump);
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
