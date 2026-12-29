import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;

import '../buddy/buddy.dart';
import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/models.dart';
import '../motion/data.dart';
import '../motion/fx.dart' show FxRole;
import '../motion/haptics.dart';
import '../motion/style.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'listening_settings.dart';
import 'settings_screen.dart' show SettingsPage, foot;
import 'shell.dart';
import 'voice_sheet.dart' show roomName;
import 'widgets.dart';

/// Below this a new book or voice may not fit any more.
const _little = 500 << 20;
bool nearlyFull() => (app.packs.free(app.dir) ?? _little) < _little;

/// What was measured on the device, in bytes.
class _Space {
  const _Space(this.speech, this.voices, this.rest, this.free);
  final int speech, voices, rest;
  final int? free;
}

class StorageSettings extends StatefulWidget {
  const StorageSettings({super.key});
  @override
  State<StorageSettings> createState() => _StorageSettingsState();
}

class _StorageSettingsState extends State<StorageSettings> {
  /// Said once in each run of the app.
  static bool _heard = false;
  _Space? _space;
  bool _clearing = false, _leaving = false, _freed = false;
  Timer? _gone;

  @override
  void initState() {
    super.initState();
    unawaited(_measure());
  }

  @override
  void dispose() {
    _gone?.cancel();
    super.dispose();
  }

  static Future<int> _size(String dir) async {
    final d = Directory(dir);
    if (!d.existsSync()) return 0;
    var n = 0;
    try {
      await for (final f in d.list(recursive: true)) {
        if (f is File) n += await f.length();
      }
    } on FileSystemException {
      // Something went away while it was counted.
    }
    return n;
  }

  Future<void> _measure() async {
    final [speech, voices, books, all] = await Future.wait([for (final x in const ['speech', 'models', 'books', '']) _size(p.join(app.dir, x))]);
    if (mounted) setState(() => _space = _Space(speech, voices, max(0, all - speech - voices - books), app.packs.free(app.dir)));
  }

  Future<void> _free() async {
    final size = _space!.speech;
    setState(() => _clearing = _freed = true);
    await app.narrator.clearCache();
    await _measure();
    if (!mounted) return;
    setState(() => _clearing = false);
    Haptic.beat();
    showNote(t('settings.storage.freed', {'size': bytes(max(0, size - _space!.speech))}));
  }

  void _hear() {
    _heard = _leaving = true;
    final worn = Motion.read(context).at(Place.alarm);
    if (worn == null) return setState(() => _leaving = false);
    _gone = Timer(Duration(milliseconds: (worn.leave * 1000).round() + 100), () => mounted ? setState(() => _leaving = false) : null);
  }

  Widget _alarm(BuildContext context, _Space now) {
    final some = now.speech > 0 && !_clearing;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      child: Center(
        child: Placed(
          Place.alarm,
          AlarmData(t('settings.storage.full'), t('settings.storage.fullBody', {'size': bytes(now.free!)}), action: some ? t('settings.storage.free', {'size': bytes(now.speech)}) : null, onAction: some ? _free : null, close: _hear),
          plain: (context, d) => Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
            decoration: BoxDecoration(color: context.c.surface2, borderRadius: BorderRadius.circular(16), border: Border.all(color: context.c.error)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.title, style: T.titleM.copyWith(color: context.c.error)),
              const SizedBox(height: 4),
              Padding(padding: const EdgeInsets.only(right: 8), child: Text(d.body, style: T.bodyM.copyWith(color: context.c.text2))),
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(children: [
                  A4Button(t('common.close'), d.close, look: Look.text),
                  if (d.action != null) A4Button(d.action!, d.onAction, look: Look.text),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SettingsPage(t('settings.storage.title'), (context, s) {
        final c = context.c, now = _space, all = app.lib.everything.toList()..sort((a, b) => b.size - a.size);
        int of(Kind k) => all.where((i) => i.kind == k).fold(0, (n, i) => n + i.size);
        final parts = [
          _Part(t('settings.library.ebooks'), of(Kind.ebook), c.accent, .8),
          _Part(t('settings.library.papers'), of(Kind.pdf), Color.lerp(c.accent, c.dark ? c.text : c.canvas, .45)!, .92),
          _Part(t('settings.library.comics'), of(Kind.comic), Color.lerp(c.accent, c.dark ? c.canvas : c.text, .42)!, 1),
          _Part(t('settings.library.audio'), of(Kind.audio), c.listen, .72),
          if (now != null) ...[
            _Part(t('settings.storage.speechTitle'), now.speech, Color.lerp(c.listen, c.dark ? c.text : c.canvas, .5)!, .5),
            _Part(t('settings.leaves.voices'), now.voices, Color.lerp(c.listen, c.dark ? c.canvas : c.text, .42)!, .6),
            if (now.rest > 1 << 20) _Part(t('settings.storage.rest'), now.rest, c.track, .4),
          ],
        ].where((x) => x.size > 0).toList();
        final total = parts.fold(0, (n, x) => n + x.size), room = s.speechRoom << 20;
        final full = now?.free != null && now!.free! < _little;
        return [
          AnimatedSize(duration: Duration(milliseconds: Motion.of(context).on && !Motion.of(context).reduced ? 260 : 0), curve: Curves.easeInOut, alignment: Alignment.topCenter, child: full && (!_heard || _leaving) ? _alarm(context, now) : const SizedBox(width: double.infinity)),
          _Card(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.end, spacing: 16, children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(now == null ? '···' : bytes(total), style: T.display.copyWith(color: c.text)),
                Text(t('settings.storage.used'), style: T.bodyM.copyWith(color: c.text2)),
              ]),
              if (now?.free case final free?) Text(t('settings.storage.left', {'size': bytes(free)}), style: T.labelL.copyWith(color: full ? c.error : c.text2)),
            ]),
            const SizedBox(height: 18),
            ExcludeSemantics(child: _Shelf(now == null ? null : parts, buddy: s.buddyOn ? speciesOf(s.buddy) : null)),
            const SizedBox(height: 14),
            if (now != null)
              for (final x in parts)
                MergeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(children: [
                      Container(width: 14, height: 14, decoration: BoxDecoration(color: x.color, borderRadius: BorderRadius.circular(4))),
                      const SizedBox(width: 12),
                      Expanded(child: Text(x.name, style: T.bodyM.copyWith(color: c.text))),
                      const SizedBox(width: 12),
                      Text(bytes(x.size), style: T.bodyM.copyWith(color: c.text2)),
                    ]),
                  ),
                )
            else
              for (final w in const [.5, .4, .6]) Waiting(width: w),
            if (now != null && parts.isEmpty) Text(t('settings.storage.empty'), style: T.bodyM.copyWith(color: c.text2)),
          ])),
          const SizedBox(height: 16),
          _Card(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(t('settings.storage.speechTitle'), style: T.titleM.copyWith(color: c.text)),
            const SizedBox(height: 4),
            Text(t('settings.storage.speechWhy'), style: T.bodyM.copyWith(color: c.text2)),
            if (now != null && (now.speech > 0 || _freed)) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 46, 0, 20),
                child: Placed(
                  Place.storage,
                  ProgressData(min(1, now.speech / room), label: t('settings.storage.speechTitle'), height: 30, role: FxRole.listen),
                  plain: (context, d) => Bar(0, listen: d.value!, height: 10),
                ),
              ),
              Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 10, children: [
                if (now.speech == 0) Text(t('settings.storage.speechNone', {'most': roomName(s.speechRoom)}), style: T.bodyM.copyWith(color: c.text)) else ...[
                  Text(t('settings.storage.speechOf', {'size': bytes(now.speech), 'most': roomName(s.speechRoom)}), style: T.bodyM.copyWith(color: c.text)),
                  A4Button(t('settings.storage.free', {'size': bytes(now.speech)}), _clearing ? null : _free, look: Look.listen, say: t('settings.storage.clearSay')),
                ],
              ]),
            ] else ...[
              const SizedBox(height: 10),
              now == null ? const Waiting(width: .7) : Text(t('settings.storage.speechNone', {'most': roomName(s.speechRoom)}), style: T.bodyM.copyWith(color: c.text)),
            ],
          ])),
          const SizedBox(height: 8),
          A4Row(t('settings.leaves.voices'), icon: A4Icons.headphones, sub: t('settings.storage.foot'), chevron: true, onTap: () => goTo(const ListeningSettings())),
          if (all.isNotEmpty) Heading(t('settings.storage.biggestHeading')),
          for (final i in all.take(12)) A4Row(i.title, sub: '${i.badge}${i.author.isEmpty ? '' : ' · ${i.author}'}', value: bytes(i.size), onTap: () => goToItem(i)),
          if (all.isNotEmpty) foot(context, t('settings.storage.biggestFoot')),
        ];
      });
}

class _Card extends StatelessWidget {
  const _Card({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 20),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        decoration: BoxDecoration(color: context.c.surface, borderRadius: BorderRadius.circular(24)),
        child: child,
      );
}

/// The shape of a line that is on its way.
class Waiting extends StatelessWidget {
  const Waiting({super.key, this.width = .6, this.height = 14});
  final double width, height;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: width,
          child: Container(height: height, decoration: BoxDecoration(color: context.c.surface3, borderRadius: BorderRadius.circular(height / 2))),
        ),
      );
}

class _Part {
  const _Part(this.name, this.size, this.color, this.high);
  final String name;
  final int size;
  final Color color;

  /// How tall its books stand on the shelf, from 0 to 1.
  final double high;
}

/// What takes space, as books on a shelf: the wider, the more. The buddy sits where there is room left.
class _Shelf extends StatelessWidget {
  const _Shelf(this.parts, {this.buddy});
  final List<_Part>? parts;
  final Species? buddy;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
        tween: Tween(begin: 0.0, end: parts == null ? 0.0 : 1.0),
        duration: Duration(milliseconds: Motion.of(context).on && !Motion.of(context).reduced ? 520 : 0),
        curve: Curves.easeOutBack,
        builder: (context, up, _) => SizedBox(
          height: 128,
          child: Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _ShelfPainter(parts, context.c, up, buddy == null ? 8 : 86))),
            if (buddy case final b?) Positioned(right: 6, bottom: 7, child: BuddyPicture(b, size: 72, even: true)),
          ]),
        ),
      );
}

class _ShelfPainter extends CustomPainter {
  _ShelfPainter(this.parts, this.c, this.up, this.keep);
  final List<_Part>? parts;
  final A4Colors c;
  final double up, keep;

  @override
  void paint(Canvas canvas, Size size) {
    const plank = 8.0, least = 13.0, gap = 5.0;
    final floor = size.height - plank, all = parts ?? [for (final h in const [.8, 1.0, .7, .9]) _Part('', 1, c.surface3, h)], total = all.fold(0, (n, x) => n + x.size);
    final room = size.width - 12 - keep - all.length * (least + gap), luck = Random(4);
    var x = 8.0;
    for (final part in all) {
      final wide = least + (total == 0 ? 0 : room * part.size / total), n = max(1, (wide / 21).round()), each = wide / n;
      final dark = Color.lerp(part.color, const Color(0xFF14101F), .3)!, pale = Color.lerp(part.color, const Color(0xFFFFFFFF), .42)!;
      for (var i = 0; i < n; i++) {
        final high = (floor - 10) * part.high * (.86 + .14 * luck.nextDouble()) * (parts == null ? .8 : max(0, up)), r = Rect.fromLTRB(x + i * each + .75, floor - high, x + (i + 1) * each - .75, floor);
        if (high < 4) continue;
        final band = r.top + high * (.14 + .1 * luck.nextDouble()), book = RRect.fromRectAndCorners(r, topLeft: const Radius.circular(3), topRight: const Radius.circular(3));
        canvas
          ..save()
          ..clipRRect(book)
          ..drawRect(r, Paint()..color = part.color);
        if (parts != null) {
          canvas
            ..drawRect(Rect.fromLTRB(r.right - max(2, each * .2), r.top, r.right, r.bottom), Paint()..color = dark)
            ..drawRect(Rect.fromLTRB(r.left, band, r.right, band + 4), Paint()..color = pale)
            ..drawRect(Rect.fromLTRB(r.left, r.bottom - high * .16, r.right, r.bottom - high * .16 + 3), Paint()..color = pale);
        }
        canvas.restore();
      }
      x += wide + gap;
    }
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(0, floor, size.width, size.height), const Radius.circular(4)), Paint()..color = c.lineStrong);
  }

  @override
  bool shouldRepaint(_ShelfPainter old) => old.up != up || old.c != c || old.keep != keep || old.parts != parts;
}
