import 'dart:io';
import 'dart:math';

import '../data/settings.dart';
import '../motion/control.dart';
import '../motion/controls.dart';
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

String _name(Control c) => switch (c.id) { 'manga.star-rating' => 'Manga, slashed', 'manga.reel' => 'The reel', _ => c.style.title };

class MotionSettings extends StatelessWidget {
  const MotionSettings({super.key});

  /// A style for each place by chance, out of those that fit and are on. At least one is never the usual one.
  void _shuffle(Settings s) {
    final luck = Random(), all = <String, String>{}, was = s.raw('motionPlaces');
    final free = {for (final p in Place.values) p: [for (final c in _fit(p)) if (!s.motionOff.contains(c.style)) c.id]}..removeWhere((_, fit) => fit.length < 2);
    if (free.isEmpty) return showNote('There is only one style for every place, so there is nothing to mix');
    final sure = free.keys.elementAt(luck.nextInt(free.length));
    for (final MapEntry(key: p, value: fit) in free.entries) {
      if (p == sure) fit.remove(p.usual);
      final id = fit[luck.nextInt(fit.length)];
      if (id != p.usual) all[p.name] = id;
    }
    s.set('motionPlaces', all);
    showNote('Shuffled. ${_changed(s)} now', action: 'Put back', onAction: () => s.set('motionPlaces', was));
  }

  Future<void> _reset(BuildContext context, Settings s) async {
    if (!await confirm(context, title: 'Put animations back?', body: 'Every place wears its usual style again, and everything on this page is as it came.', yes: 'Put back')) return;
    for (final k in _keys) {
      s.set(k, null);
    }
    showNote('Animations are back to how they came');
  }

  @override
  Widget build(BuildContext context) => SettingsPage('Animations', (context, s) {
        final c = context.c, on = s.motion, look = Motion.of(context), device = MediaQuery.disableAnimationsOf(context);
        return [
          const _Strip(),
          A4Row('Animations', icon: A4Icons.sparkles, sub: 'Every button and switch reacts when you touch it', on: on, onTap: () => s.set('motion', on ? false : null)),
          if (look.reduced) foot(context, 'Your device asks for less motion, so things change at once without effects. You can overrule that below.'),
          if (on) ...[
            const Heading('HOW LIVELY'),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Seg({for (final v in Strength.values) v: v.title}, s.motionStrength, (v) => s.set('motionStrength', v == Strength.normal ? null : v.name)),
            ),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Text(s.motionStrength.line, style: T.bodyM.copyWith(color: c.text2))),
            const Heading('STYLES'),
            for (final f in Style.families)
              if (_built(f))
                A4Row(f.title, sub: f.line, onTap: () => goTo(FamilyPage(f)), trailing: A4Switch(!s.motionOff.contains(f), label: f.title, onChanged: (_) => switchFamily(f))),
            foot(context, 'The places of a style that is off wear Manga, and the plain look when Manga is off too.'),
            const Heading('PLACES'),
            A4Row('Where each style shows up', icon: A4Icons.layoutGrid, sub: _changed(s), chevron: true, onTap: () => goTo(const PlacesPage())),
            A4Row('Shuffle', icon: A4Icons.arrowLeftRight, sub: 'Mixes the styles, for fun', onTap: () => _shuffle(s)),
            A4Row('Try them all', icon: A4Icons.play, sub: 'Every control, to play with', chevron: true, onTap: () => goTo(const Gallery())),
            const Heading('DETAILS'),
            A4Row('Sound words', icon: A4Icons.type, sub: 'The loud words that pop up', value: s.soundWords == null ? 'Same as the app' : wordNames[s.soundWords], onTap: () async {
              final v = await pickOne(context, 'Sound words', {'': 'Same as the app', ...wordNames}, s.soundWords ?? '', sub: 'Our words for some languages are new. Tell us if one sounds wrong.');
              if (v != null) s.set('soundWords', v.isEmpty ? null : v);
            }),
          A4Row('Opening', icon: A4Icons.play, sub: 'The full one plays on the first start and after an update', value: _splash[s.splash ?? 'short'], onTap: () async {
            final v = await pickOne(context, 'Opening', _splash, s.splash ?? 'short', subs: const {'full': 'Every time', 'short': 'One second'});
            if (v != null) s.set('splash', v);
          }),
          ],
          if (Platform.isAndroid) A4Row('Haptics', icon: A4Icons.smartphone, sub: 'A light touch on the beat', on: s.haptics, onTap: () => s.set('haptics', s.haptics ? false : null)),
          A4Row('Follow Reduce motion', icon: A4Icons.eye, sub: device ? 'Your device asks for it now' : 'When your device asks for less motion, effects stop. The buddy has a switch of its own', on: s.motionReduce, onTap: () => s.set('motionReduce', s.motionReduce ? false : null)),
          A4Row('Put animations back', icon: A4Icons.rotateCcw, onTap: () => _reset(context, s)),
        ];
      });

  static const _splash = {'full': 'Full', 'short': 'Short', 'off': 'Off'};
  /// Counts what can be seen, not what was written down for a style that is not there.
  static String _changed(Settings s) => switch ([for (final MapEntry(key: p, value: id) in s.motionPlaces.entries) if (id != p.usual && (id == Place.none || _fit(p).any((c) => c.id == id))) p].length) { 0 => 'Each wears its usual style', 1 => '1 place wears something else', final n => '$n places wear something else' };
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
            Flexible(child: A4Button('Touch me', () {})),
            const SizedBox(width: 12),
            A4Switch(_on, label: 'A switch to try', onChanged: (v) => setState(() => _on = v)),
            const SizedBox(width: 12),
            Tap(circle: true, label: 'A check mark to try', selected: _check, onTap: () => setState(() => _check = !_check), child: Padding(padding: const EdgeInsets.all(8), child: CheckMark(_check))),
          ]),
          const SizedBox(height: 14),
          Seg(const {0: 'Bim', 1: 'Bam', 2: 'Boom'}, _seg, (v) => setState(() => _seg = v)),
          const SizedBox(height: 6),
          A4Slider(value: _slide, min: 0, max: 1, label: 'A slider to try', onChanged: (v) => setState(() => _slide = v)),
        ]),
      );
}

/// One family: its switch, and each place it could dress.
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
class PlacesPage extends StatelessWidget {
  const PlacesPage({super.key});
  @override
  Widget build(BuildContext context) => SettingsPage('Where each style shows up', (context, s) => [
        for (final p in Place.values)
          if (_fit(p).isNotEmpty) _PlaceCard(p, key: ValueKey(p)),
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
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(place.title, style: T.titleM.copyWith(color: c.text)),
          Text(place.where, style: T.bodyS.copyWith(color: c.text2)),
          film == null
              ? SizedBox(height: 64, child: Center(child: Text('Just the control, no drawing', style: T.bodyM.copyWith(color: c.text3))))
              : Preview(ControlLive(now!, key: ValueKey(now.id))),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final f in _fit(place)) A4Chip(_name(f), on: f == now, onTap: () => wearAt(place, f.id)),
            A4Chip('Plain', on: now == null || chosen, onTap: () => wearAt(place, Place.none)),
          ]),
        ]),
      ),
    );
  }
}
