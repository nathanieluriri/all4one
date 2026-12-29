import 'package:flutter/scheduler.dart';

import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import '../ui/app.dart';
import '../ui/widgets.dart';
import 'control.dart';
import 'controls.dart';
import 'film.dart';
import 'fx.dart';
import 'stage.dart';
import 'style.dart';
import 'words.dart';

/// The twelve languages in their own words.
const wordNames = {
  'en': 'English', 'pcm': 'Nigerian Pidgin', 'yo': 'Yorùbá', 'ig': 'Igbo', 'ha': 'Hausa', 'sw': 'Kiswahili', //
  'fr': 'Français', 'es': 'Español', 'pt': 'Português', 'de': 'Deutsch', 'id': 'Bahasa Indonesia', 'ja': '日本語',
};

/// What the reader wears where, written so that the usual choice takes no room.
void wearAt(Place p, String id) {
  final all = {...app.settings.motionPlaces};
  id == p.fits.first ? all.remove(p) : all[p] = id;
  app.settings.set('motionPlaces', all.isEmpty ? null : {for (final e in all.entries) e.key.name: e.value});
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
  String? _lang;
  Strength? _strength;

  @override
  void dispose() {
    final look = MotionLook.from(app.settings);
    SchedulerBinding.instance.addPostFrameCallback((_) => Words.use(look.words));
    stage.strength = look.strength;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.settings,
        builder: (context, _) {
          final own = context.c, look = Motion.of(context), dark = _dark ?? own.dark, colors = dark == own.dark ? own : (dark ? A4Colors.night : A4Colors.day), lang = _lang ?? look.words, strength = _strength ?? look.strength;
          final all = [for (final c in controls.values) if (c.style == _family && c.ready && c.film != null) c], there = [for (final s in Style.families) if (controls.values.any((c) => c.style == s && c.ready)) s];
          return A4Theme(
            colors: colors,
            child: Motion(
              look: look.copy(on: true, off: const {}, strength: strength),
              child: Builder(
                builder: (context) => A4Page(
                  bar: const TopBar('Try them all'),
                  children: [
                    if (there.length > 1)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                        child: Wrap(spacing: 8, runSpacing: 8, children: [for (final s in there) A4Chip(s.title, on: s == _family, onTap: () => setState(() => _family = s))]),
                      ),
                    Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Text(_family.line, style: T.bodyM.copyWith(color: context.c.text2))),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                      child: Wrap(spacing: 8, runSpacing: 8, children: [
                        A4Chip(_amber ? 'Listening' : 'Reading', on: true, listen: _amber, onTap: () => setState(() => _amber = !_amber)),
                        A4Chip(dark ? 'Dark' : 'Light', onTap: () => setState(() => _dark = !dark)),
                        A4Chip(strength.title, onTap: () => setState(() => stage.strength = _strength = Strength.values[(strength.index + 1) % 3])),
                        A4Chip(wordNames[lang] ?? 'English', onTap: () async {
                          final v = await pickOne(context, 'Sound words', wordNames, lang);
                          if (v == null) return;
                          await Words.use(v);
                          if (mounted) setState(() => _lang = v);
                        }),
                      ]),
                    ),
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

class ControlTile extends StatefulWidget {
  const ControlTile(this.control, {super.key, this.role = FxRole.read});
  final Control control;
  final FxRole role;
  @override
  State<ControlTile> createState() => _ControlTileState();
}

class _ControlTileState extends State<ControlTile> with SingleTickerProviderStateMixin {
  final _key = GlobalKey<ControlLiveState>();
  Ticker? _ticker;

  /// Lets the script press it.
  void _play() {
    final live = _key.currentState!, run = FilmRun(live.film, live.toy, () => _key.currentContext?.findRenderObject() as RenderBox?);
    live.film.start?.call(live.toy);
    live.toy
      ..value = 0
      ..on = false;
    var last = Duration.zero;
    _ticker?.dispose();
    _ticker = createTicker((now) {
      run.step((now - last).inMicroseconds / 1e6);
      last = now;
      if (run.over) _ticker!.stop();
    })
      ..start();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, control = widget.control, film = control.film!, look = Motion.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Container(
        decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(20)),
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(control.title, style: T.titleM.copyWith(color: c.text))),
            IconBtn(A4Icons.play, 'Play ${control.title}', _play, size: 20),
          ]),
          SizedBox(
            height: (film.size.height * .6).clamp(110, 260),
            child: Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: film.width ?? film.size.width - 24), child: ControlLive(control, key: _key, role: widget.role))),
          ),
          const SizedBox(height: 8),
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
                look.at(p) == control ? Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12), child: Text('In use', style: T.labelL.copyWith(color: c.text3))) : A4Button('Use here', () => wearAt(p, control.id), look: Look.text),
              ]),
            ),
        ]),
      ),
    );
  }
}
