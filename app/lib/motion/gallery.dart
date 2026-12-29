import 'dart:math';

import 'package:flutter/scheduler.dart';

import '../data/lang.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import '../ui/app.dart';
import '../ui/widgets.dart';
import 'control.dart';
import 'controls.dart';
import 'film.dart';
import 'fx.dart';
import 'style.dart';

/// The twelve languages in their own words.
const wordNames = {
  'en': 'English', 'pcm': 'Nigerian Pidgin', 'yo': 'Yorùbá', 'ig': 'Igbo', 'ha': 'Hausa', 'sw': 'Kiswahili', //
  'fr': 'Français', 'es': 'Español', 'pt': 'Português', 'de': 'Deutsch', 'id': 'Bahasa Indonesia', 'ja': '日本語',
};

/// What the reader wears where. The usual choice is not written down, so that it stays the usual one. A family that is
/// off is switched on by picking something of it.
void wearAt(Place p, String id) {
  final s = app.settings, all = {...s.motionPlaces}, was = (s.raw('motionPlaces'), s.raw('motionOff')), style = controls[id]?.style;
  id == p.usual || id == p.fits.first ? all.remove(p) : all[p] = id;
  s.set('motionPlaces', all.isEmpty ? null : {for (final e in all.entries) e.key.name: e.value});
  if (style == null || !s.motionOff.contains(style)) return;
  switchFamily(style);
  showNote(t('motion.wasOff', {'style': style.title}), action: t('common.undo'), onAction: () {
    s
      ..set('motionPlaces', was.$1)
      ..set('motionOff', was.$2);
  });
}

void switchFamily(Style f) {
  final off = {...app.settings.motionOff};
  off.contains(f) ? off.remove(f) : off.add(f);
  app.settings.set('motionOff', off.isEmpty ? null : [for (final f in off) f.name]);
}

/// Every control of a family, live, with the places that can wear it.
class Gallery extends StatefulWidget {
  const Gallery({super.key, this.family = Style.manga});
  final Style family;
  @override
  State<Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<Gallery> {
  late Style _family = widget.family;
  bool _amber = false;
  bool? _dark;

  @override
  void dispose() {
    SchedulerBinding.instance.addPostFrameCallback((_) => trial.value = (strength: null, words: null));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.settings,
        builder: (context, _) {
          final own = context.c, look = Motion.of(context), dark = _dark ?? own.dark, colors = dark == own.dark ? own : (dark ? A4Colors.night : A4Colors.day), lang = look.words, strength = look.strength;
          final all = [for (final c in controls.values) if (c.style == _family && c.ready && c.film != null) c], there = [for (final s in Style.families) if (controls.values.any((c) => c.style == s && c.ready)) s];
          return A4Theme(
            colors: colors,
            child: Motion(
              look: look.copy(on: true, off: const {}),
              child: Builder(
                builder: (context) => A4Page(
                  bar: TopBar(t('motion.gallery')),
                  children: [
                    if (there.length > 1)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                        child: Wrap(spacing: 8, runSpacing: 8, children: [for (final s in there) A4Chip(s.title, on: s == _family, onTap: () => setState(() => _family = s))]),
                      ),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Text(_family.line, style: T.bodyM.copyWith(color: context.c.text2))),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                      child: Wrap(spacing: 16, runSpacing: 10, children: [
                        _Set(t('motion.set.colour'), A4Chip(t(_amber ? 'motion.listening' : 'motion.reading'), on: true, listen: _amber, onTap: () => setState(() => _amber = !_amber))),
                        _Set(t('motion.set.theme'), A4Chip(t(dark ? 'settings.theme.dark' : 'settings.theme.light'), onTap: () => setState(() => _dark = !dark))),
                        _Set(t('motion.set.strength'), A4Chip(strength.title, onTap: () => trial.value = (strength: Strength.values[(strength.index + 1) % 3], words: trial.value.words))),
                        _Set(t('motion.set.language'), A4Chip(wordNames[lang] ?? 'English', onTap: () async {
                          final v = await pickOne(context, t('motion.words'), wordNames, lang);
                          if (v != null && mounted) trial.value = (strength: trial.value.strength, words: v);
                        })),
                      ]),
                    ),
                    if (look.reduced) Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 0), child: Text(lessMotion, style: T.bodyS.copyWith(color: context.c.text3))),
                    for (final c in all) ControlTile(c, key: ValueKey((c.id, _amber)), role: _amber ? FxRole.listen : FxRole.read),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
          );
        },
      );
}

/// A chip under what it changes.
class _Set extends StatelessWidget {
  const _Set(this.name, this.chip);
  final String name;
  final Widget chip;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text(name, style: T.labelM.copyWith(color: context.c.text3)), const SizedBox(height: 4), chip]);
}

String get lessMotion => t('motion.lessGallery');

/// A control as it stands under words: as high as it wants to be, but with room for what flies over it.
class Preview extends StatelessWidget {
  const Preview(this.live, {super.key, this.least = 96});
  final ControlLive live;
  final double least;

  @override
  Widget build(BuildContext context) {
    final film = live.control.film!, most = (film.most ?? (film.size.height * .7).clamp(120.0, 210.0)) * (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1, 1.5);
    return Padding(
      padding: EdgeInsets.only(top: film.air, bottom: 16),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: least, maxHeight: max(least, most)),
        child: Center(heightFactor: 1, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: film.width ?? film.size.width - 24), child: live)),
      ),
    );
  }
}

class ControlTile extends StatefulWidget {
  const ControlTile(this.control, {super.key, this.role = FxRole.read});
  final Control control;
  final FxRole role;
  @override
  State<ControlTile> createState() => _ControlTileState();
}

class _ControlTileState extends State<ControlTile> with SingleTickerProviderStateMixin {
  final _key = GlobalKey<ControlLiveState>();
  late final _ticker = createTicker(_tick);
  var _last = Duration.zero;
  FilmRun? _run;

  void _tick(Duration now) {
    _run!.step((now - _last).inMicroseconds / 1e6);
    _last = now;
    if (_run!.over) _ticker.stop();
  }

  /// Lets the script press it, from the beginning each time.
  void _play() {
    if (Motion.read(context).reduced) showNote(lessMotion);
    final live = _key.currentState!;
    _ticker.stop();
    _run?.stop();
    live.toy
      ..value = 0
      ..on = false
      ..index = 0
      ..count = 0
      ..text.clear();
    live.film.start?.call(live.toy);
    _run = FilmRun(live.film, live.toy, () => _key.currentContext?.findRenderObject() as RenderBox?);
    _last = Duration.zero;
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    // Its control goes with it, and may not hear of the finger in the middle of that.
    if (_run case final run?) SchedulerBinding.instance.addPostFrameCallback((_) => run.stop());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, control = widget.control, film = control.film!, look = MotionLook.from(app.settings);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Container(
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(20)),
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(control.title, style: T.titleM.copyWith(color: c.text))),
            IconBtn(A4Icons.play, t('motion.play', {'control': control.title}), _play, size: 20),
          ]),
          Preview(ControlLive(control, key: _key, role: widget.role), least: (film.size.height * .5).clamp(110, 200)),
          for (final p in control.places)
            Padding(
              padding: const EdgeInsets.only(bottom: 4, right: 8),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.title, style: T.bodyM.copyWith(color: c.text)),
                    Text(p.where, style: T.bodyS.copyWith(color: c.text3)),
                  ]),
                ),
                look.at(p) == control ? Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12), child: Text(t('motion.inUse'), style: T.labelL.copyWith(color: c.text3))) : A4Button(t('motion.useHere'), () => wearAt(p, control.id), look: Look.text),
              ]),
            ),
        ]),
      ),
    );
  }
}
