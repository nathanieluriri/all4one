import 'dart:io';
import 'dart:math';

import 'package:flutter/rendering.dart' show RenderClipRect;

import '../data/lang.dart';
import '../data/settings.dart';
import '../motion/control.dart';
import '../motion/controls.dart';
import '../motion/data.dart';
import '../motion/film.dart';
import '../motion/gallery.dart';
import '../motion/style.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'settings_screen.dart';
import 'shell.dart';
import 'tabs_screen.dart' show CheckMark;
import 'widgets.dart';

const _keys = ['motion', 'motionStrength', 'motionOff', 'motionPlaces', 'motionReduce', 'haptics', 'splash', 'soundWords', 'motionHalf'];

/// Which families are built, so that nothing here leads to an empty page.
bool _built(Style s) => controls.values.any((c) => c.style == s && c.ready);

Iterable<Control> _fit(Place p) => p.fits.map((id) => controls[id]).nonNulls.where((c) => c.takes(p.data));

String _name(Control c) => switch (c.id) { 'manga.star-rating' => t('motion.slashed'), 'manga.reel' => t('motion.reel'), _ => c.style.title };

class MotionSettings extends StatelessWidget {
  const MotionSettings({super.key});

  /// A style for each place by chance, out of those that fit and are on. At least one is never the usual one.
  void _shuffle(Settings s) {
    final luck = Random(), all = <String, String>{}, was = s.raw('motionPlaces');
    final free = {for (final p in Place.values) p: [for (final c in _fit(p)) if (!s.motionOff.contains(c.style)) c.id]}..removeWhere((_, fit) => fit.length < 2);
    if (free.isEmpty) return showNote(t('motion.nothingToMix'));
    final sure = free.keys.elementAt(luck.nextInt(free.length));
    for (final MapEntry(key: p, value: fit) in free.entries) {
      if (p == sure) fit.remove(p.usual);
      final id = fit[luck.nextInt(fit.length)];
      if (id != p.usual) all[p.name] = id;
    }
    s.set('motionPlaces', all);
    showNote(_changed(s, 'motion.shuffled'), action: t('common.putBack'), onAction: () => s.set('motionPlaces', was));
  }

  Future<void> _reset(BuildContext context, Settings s) async {
    if (!await confirm(context, title: t('motion.resetAsk'), body: t('motion.resetBody'), yes: t('common.putBack'))) return;
    for (final k in _keys) {
      s.set(k, null);
    }
    showNote(t('motion.resetDone'));
  }

  @override
  Widget build(BuildContext context) => SettingsPage(t('motion.title'), (context, s) {
        final c = context.c, on = s.motion, look = Motion.of(context), device = MediaQuery.disableAnimationsOf(context);
        return [
          const _Strip(),
          A4Row(t('motion.title'), icon: A4Icons.sparkles, sub: t('motion.titleSub'), on: on, onTap: () => s.set('motion', on ? false : null)),
          if (look.reduced) foot(context, t('motion.lessHere')),
          if (on) ...[
            Heading(t('motion.livelyHeading')),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Seg({for (final v in Strength.values) v: v.title}, s.motionStrength, (v) => s.set('motionStrength', v == Strength.normal ? null : v.name)),
            ),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Text(s.motionStrength.line, style: T.bodyM.copyWith(color: c.text2))),
            Heading(t('motion.stylesHeading')),
            for (final f in Style.families)
              if (_built(f))
                _FamilyRow(f, !s.motionOff.contains(f)),
            foot(context, t('motion.stylesFoot')),
            Heading(t('motion.placesHeading')),
            A4Row(t('motion.places'), icon: A4Icons.layoutGrid, sub: _changed(s, 'motion.places'), chevron: true, onTap: () => goTo(const PlacesPage())),
            A4Row(t('motion.shuffle'), icon: A4Icons.arrowLeftRight, sub: t('motion.shuffleSub'), onTap: () => _shuffle(s)),
            A4Row(t('motion.gallery'), icon: A4Icons.play, sub: t('motion.gallerySub'), chevron: true, onTap: () => goTo(const Gallery())),
            Heading(t('motion.detailsHeading')),
            A4Row(t('motion.words'), icon: A4Icons.type, sub: t('motion.wordsSub'), value: s.soundWords == null ? t('motion.sameAsApp') : wordNames[s.soundWords], onTap: () async {
              final v = await pickOne(context, t('motion.words'), {'': t('motion.sameAsApp'), ...wordNames}, s.soundWords ?? '', sub: t('motion.wordsFoot'));
              if (v != null) s.set('soundWords', v.isEmpty ? null : v);
            }),
            A4Row(t('motion.opening'), icon: A4Icons.play, sub: t('motion.openingSub'), value: _splash[s.splash ?? 'short'], onTap: () async {
              final v = await pickOne(context, t('motion.opening'), _splash, s.splash ?? 'short', subs: {'full': t('motion.opening.fullSub'), 'short': t('motion.opening.shortSub')});
              if (v != null) s.set('splash', v);
            }),
          ],
          if (Platform.isAndroid) A4Row(t('motion.haptics'), icon: A4Icons.smartphone, sub: t('motion.hapticsSub'), on: s.haptics, onTap: () => s.set('haptics', s.haptics ? false : null)),
          A4Row(t('settings.followReduce'), icon: A4Icons.eye, sub: t(device ? 'motion.reduceNow' : 'motion.reduceSub'), on: s.motionReduce, onTap: () => s.set('motionReduce', s.motionReduce ? false : null)),
          A4Row(t('motion.reset'), icon: A4Icons.rotateCcw, onTap: () => _reset(context, s)),
        ];
      });

  static Map<String, String> get _splash => {'full': t('motion.opening.full'), 'short': t('motion.opening.short'), 'off': t('common.off')};

  /// Counts what can be seen, not what was written down for a style that is not there.
  static String _changed(Settings s, String key) => switch ([for (final MapEntry(key: p, value: id) in s.motionPlaces.entries) if (id != p.usual && (id == Place.none || _fit(p).any((c) => c.id == id))) p].length) { 0 => t('$key.usual'), final n => t('$key.changed', {'n': n}) };
}

/// A press on the words shows everything the style has; the switch is a control of its own.
class _FamilyRow extends StatelessWidget {
  const _FamilyRow(this.family, this.on);
  final Style family;
  final bool on;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 20),
        child: Row(children: [
          Expanded(
            child: Tap(
              onTap: () => goTo(FamilyPage(family)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
                child: Row(children: [
                  _Face(family, on),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(family.title, style: T.bodyL.copyWith(color: context.c.text)),
                      const SizedBox(height: 2),
                      Text(family.line, style: T.bodyM.copyWith(color: context.c.text2)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
          A4Switch(on, label: family.title, onChanged: (_) => switchFamily(family)),
        ]),
      );
}

/// Five small controls to touch, dressed as they are in the app.
class _Strip extends StatefulWidget {
  const _Strip();
  @override
  State<_Strip> createState() => _StripState();
}

class _StripState extends State<_Strip> {
  bool _on = true, _check = false;
  double _slide = .4;
  int _seg = 0;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        padding: const EdgeInsets.fromLTRB(20, 34, 20, 18),
        decoration: BoxDecoration(color: context.c.surface, borderRadius: BorderRadius.circular(24)),
        child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Flexible(child: A4Button(t('motion.try.button'), () {})),
            const SizedBox(width: 12),
            A4Switch(_on, label: t('motion.try.switch'), onChanged: (v) => setState(() => _on = v)),
            const SizedBox(width: 12),
            Tap(circle: true, label: t('motion.try.check'), selected: _check, onTap: () => setState(() => _check = !_check), child: Padding(padding: const EdgeInsets.all(8), child: CheckMark(_check))),
          ]),
          const SizedBox(height: 14),
          Seg({for (final (i, x) in const ['bim', 'bam', 'boom'].indexed) i: t('motion.try.$x')}, _seg, (v) => setState(() => _seg = v)),
          const SizedBox(height: 6),
          A4Slider(value: _slide, min: 0, max: 1, label: t('motion.try.slider'), onChanged: (v) => setState(() => _slide = v)),
        ]),
      );
}

/// One control that says what a family is like.
const _faces = {Style.manga: 'manga.checkbox', Style.cartoon: 'cartoon.checkbox', Style.pixel: 'pixel.raven', Style.cockpit: 'cockpit.lock', Style.soap: 'soap.dial'};

class _Face extends StatelessWidget {
  const _Face(this.family, this.on);
  final Style family;
  final bool on;
  @override
  Widget build(BuildContext context) => Container(
        width: 64,
        height: 56,
        padding: const EdgeInsets.all(6),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: context.c.surface2, borderRadius: BorderRadius.circular(14)),
        foregroundDecoration: on ? null : BoxDecoration(color: context.c.canvas.withValues(alpha: .6), borderRadius: BorderRadius.circular(14)),
        child: Motion(look: Motion.of(context).copy(off: const {}), child: ControlPicture(controls[_faces[family]]!)),
      );
}

class FamilyPage extends StatelessWidget {
  const FamilyPage(this.family, {super.key});
  final Style family;
  @override
  Widget build(BuildContext context) => SettingsPage(family.title, (context, s) => [
        Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 4), child: Text(family.line, style: T.bodyM.copyWith(color: context.c.text2))),
        A4Row(family.title, on: !s.motionOff.contains(family), onTap: () => switchFamily(family)),
        for (final c in controls.values)
          if (c.style == family && c.ready && c.film != null) ControlTile(c),
        const SizedBox(height: 24),
      ]);
}

/// Every place with what it wears now, live, and the styles that fit.
class PlacesPage extends StatefulWidget {
  const PlacesPage({super.key});
  @override
  State<PlacesPage> createState() => _PlacesPageState();
}

const _rooms = {
  'everyday': [Place.button, Place.toggle, Place.check, Place.pick, Place.slide, Place.step, Place.field, Place.segments, Place.tabs, Place.menu, Place.dialog, Place.note, Place.notes, Place.tip, Place.fold],
  'reading': [Place.readerMenu, Place.lookup, Place.shortWait, Place.find, Place.copy, Place.write, Place.warmth],
  'listening': [Place.speed, Place.sleep, Place.volume, Place.speechWait, Place.narrator, Place.packs, Place.matching, Place.progress],
  'library': [Place.add, Place.drop, Place.import, Place.shelves, Place.sort, Place.pull, Place.next, Place.surprise, Place.finished, Place.rate, Place.delete],
  'settings': [Place.dayNight, Place.focus, Place.pin, Place.pinNew, Place.unlock, Place.storage, Place.alarm, Place.deviceName, Place.sendOff, Place.setUp, Place.holdReset, Place.bigReset],
};

class _PlacesPageState extends State<PlacesPage> {
  String? _room;

  @override
  Widget build(BuildContext context) => SettingsPage(t('motion.placesTitle'), (context, s) => [
        Padding(padding: const EdgeInsets.fromLTRB(20, 2, 20, 12), child: Text(t('motion.placesHow'), style: T.bodyM.copyWith(color: context.c.text2))),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final r in [null, ..._rooms.keys]) A4Chip(t('motion.room.${r ?? 'all'}'), on: r == _room, onTap: () => setState(() => _room = r)),
          ]),
        ),
        for (final MapEntry(key: room, value: all) in _rooms.entries)
          if (_room == null || _room == room) ...[
            Heading(t('motion.room.$room')),
            for (final p in all)
              if (_fit(p).isNotEmpty) _PlaceCard(p, key: ValueKey(p)),
          ],
        const SizedBox(height: 24),
      ]);
}

class _PlaceCard extends StatelessWidget {
  const _PlaceCard(this.place, {super.key});
  final Place place;

  @override
  Widget build(BuildContext context) {
    final c = context.c, look = Motion.of(context), now = look.at(place), film = now?.film, chosen = look.places[place] == Place.none;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(place.title, style: T.titleM.copyWith(color: c.text)),
          Text(place.where, style: T.bodyS.copyWith(color: c.text2)),
          film == null
              ? SizedBox(height: 64, child: Center(child: Text(t('motion.noDrawing'), style: T.bodyM.copyWith(color: c.text3))))
              : Preview(ControlLive(now!, key: ValueKey(now.id))),
          LayoutBuilder(builder: (context, room) {
            final fit = _fit(place).toList(), n = fit.length + 1, wide = max(64 * min(1.6, grow(context)), min(96.0, (room.maxWidth - 8 * (n - 1)) / n)).floorToDouble();
            return Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in fit) _Choice(_name(f), f == now, wide, () => wearAt(place, f.id), ControlPicture(f)),
              _Choice(t('motion.family.plain'), now == null || chosen, wide, () => wearAt(place, Place.none), PlainPicture(place)),
            ]);
          }),
        ]),
      ),
    );
  }
}

/// A style to pick, with a small picture of it.
class _Choice extends StatelessWidget {
  const _Choice(this.name, this.on, this.wide, this.onTap, this.picture);
  final String name;
  final bool on;
  final double wide;
  final VoidCallback onTap;
  final Widget picture;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Tap(
      radius: 14,
      selected: on,
      onTap: onTap,
      child: Container(
        width: wide,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(color: on ? c.accentBox : c.surface2, borderRadius: BorderRadius.circular(14), border: Border.all(color: on ? c.accent : c.surface2, width: 2)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(height: 44, child: Center(child: picture)),
          const SizedBox(height: 6),
          Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: T.labelM.copyWith(color: on ? c.onAccentBox : c.text2)),
        ]),
      ),
    );
  }
}

/// How a control stands when nobody touches it, small. Nothing in it can be pressed or read out.
class ControlPicture extends StatefulWidget {
  const ControlPicture(this.control, {super.key});
  final Control control;
  @override
  State<ControlPicture> createState() => _ControlPictureState();
}

class _ControlPictureState extends State<ControlPicture> {
  final _toy = Toy(), _stays = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    final film = widget.control.film!;
    film.start?.call(_toy);
    film.pose?.call(_toy);
  }

  @override
  void dispose() {
    _toy.dispose();
    _stays.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final control = widget.control, film = control.film!;
    // What only opens for a while is shown open.
    final note = NoteData(t('motion.film.linked'), leaving: _stays, close: () {}), items = [MenuItem(t('common.open'), A4Icons.bookOpen, () {}), MenuItem(t('common.save'), A4Icons.bookmark, () {})];
    final open = <(Object, double, double)>[
      (note, 270, 130), (NotesData([note]), 270, 130), (const WaitData(.4, ready: 240), 250, 130), (DropData(over: true, label: t('motion.film.drop')), 190, 130), (AddData(t('common.add'), const []), 90, 90), //
      (MenuData(items: items, from: const Rect.fromLTWH(150, 4, 30, 10), leaving: _stays, onPick: (_) {}, close: () {}), 210, 150),
      (DialogData(Padding(padding: const EdgeInsets.all(20), child: Text(t('motion.film.deleteAsk'), style: T.titleL.copyWith(color: context.c.text))), leaving: _stays, width: 200), 240, 130),
      (TipData(t('common.markPage'), from: const Rect.fromLTWH(105, 118, 30, 20), leaving: _stays), 240, 140),
    ];
    // The pile of notes would wait for its flight.
    final own = control.id == 'manga.notify-stack' ? controls['manga.toast']! : control;
    final (w, wide, high) = film.show == null
        ? (control.wear(film.data(_toy)), film.width ?? film.size.width - 24, (film.size.height * .7).clamp(120.0, 210.0))
        : [for (final (data, w, h) in open) if (own.wear(data) case final it?) (SizedBox(width: w, height: h, child: it) as Widget?, w, h)].firstOrNull ?? (null, 0.0, 0.0);
    if (w == null) return A4Icon2(A4Icons.ellipsisVertical, context.c.text2);
    return _still(context, w, wide, high);
  }
}

Widget _still(BuildContext context, Widget child, double wide, double high) => ExcludeSemantics(
      child: ExcludeFocus(
        child: IgnorePointer(
          child: _Hushed(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: MediaQuery.withNoTextScaling(
                child: Material(
                  type: MaterialType.transparency,
                  textStyle: DefaultTextStyle.of(context).style,
                  child: ConstrainedBox(constraints: BoxConstraints(maxWidth: wide, maxHeight: high), child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    );

/// Says of what is in it that it can't be seen, so nothing is thrown or shouted from a small picture.
class _Hushed extends SingleChildRenderObjectWidget {
  const _Hushed({super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderHushed();
}

class _RenderHushed extends RenderClipRect {
  @override
  bool paintsChild(RenderBox child) => false;
}

/// The same place without a drawing.
class PlainPicture extends StatelessWidget {
  const PlainPicture(this.place, {super.key});
  final Place place;

  @override
  Widget build(BuildContext context) {
    final Widget w = switch (place.data) {
      const (ButtonData) || const (HoldData) || const (AddData) => A4Button(t('motion.film.keepReading'), () {}),
      const (ToggleData) => const A4Switch(true),
      const (CheckData) => const CheckMark(true),
      const (AmountData) => A4Slider(value: .5, min: 0, max: 1, onChanged: (_) {}),
      const (ProgressData) || const (WorkData) || const (StepsData) => const SizedBox(width: 140, child: Bar(.6)),
      const (ChoiceData) => Seg({for (final (i, x) in const ['bim', 'bam'].indexed) i: t('motion.try.$x')}, 0, (_) {}),
      _ => A4Icon2(A4Icons.minus, context.c.text3),
    };
    return Motion(look: MotionLook.plain, child: _still(context, w, 190, 80));
  }
}
