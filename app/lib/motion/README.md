# The animation library

A **place** in the app (`Place`, in `style.dart`) hands its data (`data.dart`) to the **control** that the reader chose for it. A control is one file. It draws with the pieces of `fx.dart` on the one stage of `stage.dart`. Read `manga/button.dart`, `manga/toggle.dart` and `manga/progress.dart` first: they are finished and show all of what follows.

## A control in five steps

1. **Open your file**, `lib/motion/<family>/<control>.dart`. It exists and is registered. You change no other file, so nobody gets in your way. A drawing that several controls of a family share goes into a file of its own beside them.
2. **Look up its places** in `Place` and which data they give (the last column). Write one skin for each of these types. Several places may give the same type, and a skin must do for all of them.
3. **Write the widget**: import `../kit.dart` (and `dart:math`) and nothing else of the library, mix in `FxControl`, keep springs, move them in `move`, and wrap it in `Touch` if it is pressed.
4. **Declare it** with its words, its skins and its film. As soon as it has a skin, the app, the settings and the gallery show it.
5. **Film it**, look, change it, film it again. Then add its behaviour to a test file of your own, `test/motion_<family>_test.dart`.

```dart
import '../kit.dart';

final mangaCopy = Control(
  Style.manga, 'copy',
  words: ['pon'],                              // all it may shout; a test checks that they exist
  skins: [Skin<ButtonData>(MangaCopy.new)],
  film: Film((toy) => ButtonData('Copy', () => toy.count++), acts: tap(.05), shots: const [0, .1, .2, .4, .8]),
);

class MangaCopy extends StatefulWidget {
  const MangaCopy(this.data, {super.key});
  final ButtonData data;
  @override
  State<MangaCopy> createState() => _MangaCopyState();
}

class _MangaCopyState extends State<MangaCopy> with FxControl {
  final _squash = Spring(1, 520, 15);          // where it is, how stiff, how damped
  @override
  FxRole get role => widget.data.look.role;
  @override
  bool move(double dt) {                       // true: another frame please
    _squash.step(dt);
    return !_squash.rests;
  }

  void _down(Offset _) {
    _squash.to = .7;
    wake();                                    // after every change that move has to follow
  }

  void _up(Offset _) {                         // onTap has already run
    Haptic.beat();
    _squash.to = 1;
    wake();
    if (strike() == 0) return;                 // nothing will be seen: throw nothing
    final mid = context.size!.center(Offset.zero);
    rear.burst(mid, r: 60);                    // behind the control
    front
      ..puff(mid)                              // over everything
      ..sfx('pon', mid - const Offset(0, 60), or: mid + const Offset(0, 60), size: 90);
  }

  @override
  Widget build(BuildContext context) => Touch(
        label: widget.data.label, radius: 22, onTap: widget.data.onTap,
        onDown: _down, onUp: _up, onCancel: () { _squash.to = 1; wake(); },
        child: staged(ListenableBuilder(       // staged: draws what is thrown behind
          listenable: frame,
          builder: (context, child) => Transform.scale(scaleY: _squash.x, child: child),
          child: const SizedBox(width: 120, height: 44),
        )),
      );
}
```

## The rules

- **The answer comes first.** The value changes and `onTap` runs before any picture. Never wait for an effect, never disable a control while it plays, and take every tap that comes in between. `Touch` does this for you. If you handle drags yourself, call back on each move.
- **The box that takes the finger never moves or changes size.** Only what is painted inside it does, with `Transform` or a painter. So nothing around it jumps, and lists scroll.
- **All numbers are in the control's own coordinates**: (0, 0) is its top left corner, whatever it scrolls to.
- **Time is `dt` and `stage.now`**, chance is `rnd()` and `stage.random`, delays are `after()`. No `AnimationController`, `Timer`, `DateTime.now()` or `Random()`: films would not repeat, and the clock would not stop.
- **At rest nothing runs.** `move` ends with false. A loop runs only while something is really busy.
- **Less motion** (`lively` is false): `wake()` puts every spring at its end at once and nothing is thrown. States must still be right, so work out what is shown from the data, not from an animation that has ended.
- **Colours** come from `colors` (drawing), `role.main(context.c)`, `role.box(context.c)` and `context.c`. Never write a colour, except the few that the original paints in real ones. Text on a fill: `role.onMain`, `role.onBox`. Bare lines on the page: `colors.bare`.
- **Text is the app's** (`T.`), real `Text`, never drawn into a path. Only `sfx` shouts. A word never is the only sign that something happened, and stays off what must be read then.
- **Meaning stays**: a label for screen readers (`Touch.label`, `toggled`, `selected`, or `Semantics`), the keyboard, a focus ring, 44 px to hit.
- **Never twice the same**: some chance in angles, sizes and counts. Quick repeats shrink and the fourth is big; `strike()` does that for all you throw after it.
- **Cheap**: under 4 ms a frame. Build paths once, not in every frame, no blur, no `saveLayer`, no `Opacity`. Things shrink away; they do not fade.
- No new package. No picture files either, except the painted art of the cartoon and cockpit families, which lives in `assets/motion/` (all of it under 6 MB). Comments only for reasons.

## The pieces

**`FxControl`** (mixin): `move(dt)`, `wake()`, `frame` (for `ListenableBuilder` or `CustomPainter(repaint:)`), `front` and `rear` (`Fx` over and behind), `staged(child)` or, in a painter of your own, `behind(canvas)`, `strike()` (begins a reaction, answers its power), `after(sec, fn)`, `shout(at, cut)` (the buddy reacts; `cut` for slashes), `colors`, `lively`, `box`, `spot`. Hang what is not tied to a control on `stage.fx(role.colors(c))`, in app coordinates.

**`Spring(x, stiff, damp)`**: set `.to`, call `.step(dt)`, read `.x`; `.x = 1.2` gives it a kick; `.rests`.

**`Touch`** makes anything a button. **`Pressed.of(context)`** is a listenable that is true while the row round you is held, or null outside a row. **`Haptic.beat()`** when something lands, **`Haptic.tick()`** for each small step.

**`Fx`**: every piece takes the place first, then named sizes. `sized(by)` and `dyed(colors)` give another brush. `some(n)` thins a number out for the strength and a slow device: use it for your own loops. Sizes follow the strength by themselves.

| | |
|---|---|
| `puff` `burst` `shards` | clouds that drift, the jagged star behind a hit, solid chips that fall |
| `ring` `donut` `wob` | a flat shock ring, a tilted ring of smoke, the brackets of something shaking |
| `lines` `ticks` | speed lines, the short strokes of surprise |
| `kira` `starNova` `slash` | a twinkle, a big one, the crescent of a blade |
| `splash` `drops` `splashCrown` `liquidBurst` | a small splash, drops, a crown, a wide spill |
| `sfx(name, at, or:, size:, rot:, life:, look:)` | a sound word; `or` is where it goes if `at` is off the screen; `size` is its width in Japanese, other languages get the same area |
| `yutaponCubes` `pebble` `crystals` | large cubes, one stone hopping, ice (give the pieces) |
| `smokePlume` `smokeRingWisp` `groundSlamSmoke` `brakeDust` `mechaExhaust` `dialBackfire` | smoke: thrown, ring, from the floor, braking, from vents, from a dial |
| `impactRays` `impactFlash` `focusLines` `inkBurst` | rays, flash, lines round the screen's edge, a splash of ink |
| `kutsunaBolt` `animeBolt` | lightning that branches, one thick bolt |
| `suctionLines` `windRibbon` `windSpear` `capeVortex` `auraSwirl` | air: drawn in, curling, straight, a cape, round something |
| `smearTrail` `dryBrushFangs` `afterimageRoll` `afterimageDash` | what something fast leaves behind; `Roll` for figures |
| `ignitionFlare` `beamJet` `itanoContrail` | flare, beam, a missile's trail along your own curve |
| `zipTail` `dialogZipDismiss` `slashWrap` `seamSlash` `zSlash` | zips and cuts, for things that open and go |
| `scrollUnfurl` `scrollRollShut` | paper that rolls out and up |
| `add(life, (canvas, k, t) {...}, loud:)` | your own: `k` from 0 to 1, `t` in seconds, canvas in your coordinates; `loud: true` leaves it out when calm |

To draw: `cel` (a shape in two tones with a line), `cloud`, `blob`, `spark`, `star`, `drop`, `solid` with `cubeMesh`, `stumpMesh`, `pyramidMesh`, `ribbon`, `needle`, `wisp`, `drawBolt`, `poly`, `polar`, `flat` (fill), `pen` (line), `mangaCard` (the ink box of cards, menus and fields), `mangaInk` (its line). Numbers: `rnd` `lerp` `clamp01` `span` `inn` `out` `back` `fall` (the last part of a life) and `onTwos` (holds each drawing for two frames, as solids do).

Sound words: the first column of `docs/specs/data/words.tsv`, in twelve languages. They follow the reader's choice.

## Things that open and go

Dialogs, menus, notes and hints get a `leaving` that turns true when they are closed. The answer has been given then; only the picture stays, `Control(leave: .4)` seconds, with nothing to press. A menu (`MenuData`) and a hint (`TipData`) get the whole screen and stand beside `from`; keep them on it. In the film use `show:` and open them with the app's own `openDialog`, `openMenu`, `showNote` or `Hint`, from a button with `look: Look.text` so that it does not outshine you:

```dart
import '../../ui/widgets.dart' show A4Button, openDialog;

film: Film((_) => 0, acts: [...tap(.05), ...tap(1, x: 1.9, y: 1.4)], size: const Size(400, 320),   // 1.9 of its width to the right: the answer in the card
    show: (context, toy) => A4Button('Open', look: Look.text, () => openDialog(context, 'Sure?', (_) => const Text('...'), const [('No', 0), ('Yes', 1)]))),
```

For something that leaves a page or a list there is `Leaving(seconds:, here:, builder:)`.

## Where controls are worn

`ui/widgets.dart` already dresses buttons, switches, rows, one of a list, sliders, fields, segments, tabs, check marks, dialogs, menus, notes, hints and bars, each with an optional `place:` for another place than the usual. Everything else that can be pressed goes through `Tap`, which gives way with some ticks. A place that has no shared widget yet is worn like this, on its screen:

```dart
Placed(Place.fold, FoldData(...), plain: (context, d) => /* what the screen shows today */)
```

`plain` is what stays when animations are off: it must do all that the control does. The wait before a book is read aloud (`Place.speechWait`, in `ui/speech_wait.dart`) is a stage of 60 to 152 points in height that fills its box. It is given `ProgressData`, so whatever shows a part can stand there. What it really gets is a `WaitData`: what is ready, how fast it is made, every sentence, the buddy, the finish (`over`, for `leave` seconds) and the fold (`open`, `home`). The panel round it has the numbers and buttons, and they stay readable whatever happens on the stage. `tool/reel_film.sh` films all of it on the real reading page.

Text being read stays quiet: `QuietPage(hidden: menusAreOpen, child: ...)`. There only what is touched plays, inside its own box.

## Look at it

```sh
tool/motion_sheet.sh manga.copy -o /tmp/copy.png              # the moments of its film side by side
tool/motion_sheet.sh manga.copy -t dark,light,black -r read,listen,danger -w en,yo,ja -s calm,normal,wild
tool/motion_sheet.sh manga.copy -a 0,.05,.1,.15,.2 -d 3       # closer, in time and in size
tool/motion_sheet.sh fx.burst                                 # a piece alone; "fx" shows them all
```

It takes seconds, needs no window and prints what painting costs. Compare with `docs/specs/reference` and `docs/specs/art/sheets`. In the running app: More, Animations, a family, a control. In a demo build `A4_GO=gallery:manga:copy:0.35` stops it at that moment, and `A4_SET=theme=light,motionStrength=wild` changes settings first.

A film has `acts` (`tap`, `drag`, `run`, or `(seconds, (finger) {...})`), `shots`, `size` (the picture), `width` (of the control), `start` and `pose` (how it stands in the settings). Its `Toy` keeps `value`, `on`, `index`, `count`, `text`, `leaving` and `role`.

## Test it

`test/motion_test.dart` checks for every control that its words exist and that it fits its places. For yours add: the value changes in the same frame as the tap, ten quick taps give ten answers, less motion shows the end at once, `stage.running` is false after it has played, and it says its label. `frame`, `words` and `rest` at the top of that file are the way to pump it. In tests `stage.reset(7)` gives the same picture each time.

```sh
flutter analyze && flutter test test/motion_test.dart test/motion_routes_test.dart
```
