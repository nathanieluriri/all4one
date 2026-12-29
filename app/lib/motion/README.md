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
- **Time is `dt` and `stage.now`**, chance is `rnd()` and `stage.random`, delays are `after()`. No `AnimationController`, `Timer`, `DateTime.now()` or `Random()`: films would not repeat, and the clock would not stop. After a late frame `dt` is cut short, so that no drawing jumps. What a finger holds down is counted with `stage.passed` instead: nobody has to hold longer because the device is slow.
- **At rest nothing runs.** `move` ends with false. A loop runs only while something is really busy.
- **Less motion** (`lively` is false): `wake()` puts every spring at its end at once and nothing is thrown. States must still be right, so work out what is shown from the data, not from an animation that has ended.
- **Colours** come from `colors` (drawing), `role.main(context.c)`, `role.box(context.c)` and `context.c`. Never write a colour, except the few that the original paints in real ones. Text on a fill: `role.onMain`, `role.onBox`. Bare lines on the page: `colors.bare`.
- **Text is the app's** (`T.`), real `Text`, never drawn into a path. Only `sfx` shouts. A word never is the only sign that something happened, and stays off what must be read then.
- **Meaning stays**: a label for screen readers (`Touch.label`, `toggled`, `selected`, or `Semantics`), the keyboard, a focus ring, 44 px to hit.
- **Never twice the same**: some chance in angles, sizes and counts. When the finger quickly presses the same thing again the answer shrinks, and the fourth is big; `strike()` does that for all you throw after it. The beats of one story are no repeats, however fast they come. Give different answers of one control a name each, `strike('open')` and `strike('pick')`, so that a quick pick doesn't count as a second opening.
- **One word at a time**: a new one takes the place of the one that still stands, and `strike()` sends the blades and bursts of the last reaction away. Several controls that follow each other, like notes, share one `Said` (see `manga/toast.dart`). Give what belongs to one word some time before the next. What is pressed all day asks `freshWord()` first.
- **Unseen is unheard**: `strike()` is 0 and nothing is thrown while the control is scrolled away, cut off or put away (`seen`).
- **Calm keeps the way**: `loud: true` leaves a piece out, so nothing that carries a movement may say it. Things still leave by shrinking.
- **Cheap**: under 4 ms a frame. Build paths once, not in every frame, no blur, no `saveLayer`, no `Opacity`. Things shrink away; they do not fade.
- No new package. No picture files either, except the painted art of the cartoon and cockpit families, which lives in `assets/motion/` (all of it under 6 MB). Comments only for reasons.

## The pieces

**`FxControl`** (mixin): `move(dt)`, `wake()`, `frame` (for `ListenableBuilder` or `CustomPainter(repaint:)`), `front` and `rear` (`Fx` over and behind), `staged(child)` or, in a painter of your own, `behind(canvas)`, `strike([beat])` (begins a reaction, answers its power), `after(sec, fn)`, `shout(at, cut)` (the buddy reacts; `cut` for slashes), `colors`, `lively`, `box`, `spot`. Hang what is not tied to a control on `stage.fx(role.colors(c))`, in app coordinates.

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
| `cut(life, (canvas, k, t) {...})` | a blade or burst of your own: loud, and gone when the next reaction has begun |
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

## Painted families: cartoon and cockpit

These two are put together from painted pictures. Every letter that was in them is gone, they are in our colours, and `assets/motion/<family>/art.json` knows each one: its size, where it is held, where a word stood, where a screen or a lamp is. Read `cartoon/toggle.dart` and `cockpit/loading.dart` first, they are finished. Then read the source of your control in the original and copy its numbers: the helpers have its names and its units.

Beside `../kit.dart` import `paint.dart` of your family. It brings the pictures (`art.dart`) and the signs (`signs.dart`) with it. Your state takes the pictures with a second mixin, always after `FxControl`:

```dart
class _CartoonRadioState extends State<CartoonRadio> with FxControl, Painted {
  @override
  FxRole get role => widget.data.role;
  @override
  ArtBook get book => ArtBook.cartoon;                       // or ArtBook.cockpit
  @override
  List<String> get pictures => const ['radio-0', 'radio-1'];  // only what is really drawn, each one lies in memory
```

`art` is null until all of them are decoded, some frames after the first. Until then paint nothing, but have your size and take taps. When the role changes, the old pictures stay until the new ones are there; when only your list changes, call `refresh()`. `arrived()` is called once, for something that has to start by itself. Pictures that nobody holds leave the memory.

**Colours.** A picture is painted in violet and turned into amber, red or green when it is drawn, by a matrix in `art.json`; where that was not good enough, a role has a file of its own or a patch. You see nothing of this: `Art` was taken for a role and draws in it. `role:` of a single `place` overrides it. These have no role and are always the same: birds, bulb, trombone, note, check, pen, drop, puff, toast, balloon, the radio that is not picked, the tab that is shut, hands and shoes. `star-0` and `spark` were painted gold and turn violet in `read`; give them `role: FxRole.listen` if they shall be gold. There is no green: `FxRole.done` shows the violet picture, and `role.light` gives green light in the cockpit. Use `alert` with `FxRole.danger`.

**Words.** No picture has any, so you write them into the slots, in the reader's language. What a picture itself says comes from `Signs.of(key)`; what the control is about comes from its data. A word starts at the size of the old one, shrinks until it fits, and is left out (null) when it would be smaller than `least` points. So nothing may depend on it: say it in `Touch.label` too. Text to be read, like a note or a hint, needs `least: 9` or more; if it does not fit, make the picture larger or put a real `Text` over it.

**Rest.** The originals never stop moving. Ours do: let what is alive slow down over a second or two, stop on a good drawing, and let `move` answer false. Less motion shows that drawing at once.

### Drawing a cartoon

The page is 300 wide and about 190 to 210 high, 24 drawings a second (`fps`). Scale the canvas and draw with the original's numbers, inside `Toon.draw`:

```dart
c..save()..scale(size.width / 300);
Toon.draw(c, art, dark: context.c.dark, draw: (t) {          // `dark` read in build, not in paint
  final way = t.reach(150, 100, 190, 60, sag: -9, w: 26);    // the arm behind the body
  t
    ..leg(140, 150, 132, 184, dir: -1, w: 34)
    ..place('box-0', 150, 170, 98, sx: sx, sy: sy, rot: tilt)  // width 98, its anchor on (150, 170)
    ..hand('fist', 190, 60, way, w: 26, inward: -1)            // the hand before it
    ..ticks(150, 110, 8, 60, 74);
});
c.restore();
```

On a dark page this runs twice, first for the cream sticker under everything, then for the picture. So it must draw the same both times: no `rnd()` and no changes of state in it, take `hash(n)`. Your own canvas calls go through `t.line`, `t.shape` or `t.over(() ...)`, which leaves the sticker out. `edge` is how wide the sticker is, in units of the page: about 1.7 points is right, so `1.7 / scale`, at most 3.4.

| | |
|---|---|
| `place` `write` | a picture by its anchor; a word in its slot, with the same numbers as its `place` |
| `hose` `reach` `arm` `hand` `leg` | a limb of ink; an arm without its hand (it answers the angle for it); both; a glove (`palm`, `glove`, `fist`, `knuckle`); a leg with its shoe |
| `ticks` `burst` `blots` `snore` | strokes round a point; pictures thrown out (`spark`, `puff`, `drop`); blots of ink; z z z (`still: true` at rest) |
| `beat(t)` `ringing(k)` `easeInOut` `hash` | the beat that all share, a spring let go `k` drawings ago, and so on |
| `eyes` with a `Gaze` | turns the eyes of a layer that was just put down with `place`, same numbers: `watch(face, finger)`, `rest()`, `blink()`; step it in `move` like a spring. For the faces listed in `_faces` (`bop-0` `box-0` `radio-0` `tab-0` `toaster-0` `trombone` `bulb-1`) |
| `toonSize` | how a page fits into the room that `LayoutBuilder` found |
| `toonInk` `t.mark` | the brown of the lines; what stands on the page by itself, cream when it is dark |

The colours of the theme are for what lies behind (`p.shade` for a disc of light) and never for limbs or outlines.

| Control | Layers, back to front | Slots and places |
|---|---|---|
| button | he sits on a pill with the label; arms `palm`; one of `bop-0`, `bop-1` (hit) and `bop-2` (dazed); `bird-0` `bird-1` in turns round his head; the hitting `fist`; `spark` | no slot: the label is a `Text` of yours |
| toggle | light, rail `track-0` (on) or `track-1` (off), arms `fist`, `bulb-1` (awake) or `bulb-0` (asleep). Finished | `on` in `track-0`, `off` in `track-1` |
| slider | legs `shoe`; `trombone`; the slide, drawn with `line` and `shape`; arm; `trombone` again, clipped to cheek and mouth; `fist`; `note` | places in `trombone`: `top` and `low`, where the two tubes come out; `bell`, `cheek`, `mouth` |
| checkbox | legs `shoe`, arms with `reach`, `box-0` (off) or `box-1` (on, from the third drawing), `check`, `knuckle` or `fist`, `puff` when the tick goes | none; `check` is held in its middle |
| radio | `radio-1` (asleep) or `radio-0` (picked), `snore`, ticks. As small as 32 points high | none, labels are the row's |
| input | the line under the text, arm `palm`, `pen`, held at its nib | none, the field is a real one |
| tabs | legs `shoe` of the picked one, `tab-1` for the others, arms `fist`, `tab-0` (the one with a face) for the picked one, `puff` | `label` in both |
| progress | arms `glove`, at the end `fist`; `thermo-0` (straining) or `thermo-1` (glad, at 0 and when done); what fills the tube; `drop`; `puff` | places in both: `tube` (a rectangle, fill it as a `RRect`), `head` (a point, where arms and drops come from). The number is yours, under it |
| rating | asleep `star-1`, nearly grey, with `snore`; awake legs `shoe`, arms `fist`, `star-0`, ticks | none |
| toast | arms `fist` (winding up) or `palm`; `toaster-1` (winding up) or `toaster-0`; `toast` over it, cut into three so that it is as wide as its words, clipped at the front edge of the slot | the words are a `Text`; place `slot` in both toasters, a point |
| tooltip | the string; a balloon drawn as a path, so that it is only as large as its words (`balloon` is the painted one, for large pages); `bird-0` `bird-1` in turns | the hint is a `Text` |

### Drawing the cockpit

A `Deck` is one frame of a panel. Its page is that of the original, 1000 wide, and `art.json` says where each part lies on it. `deck.u` is the size of one unit in points.

```dart
final deck = Deck(c, art, 'launch', size.width);     // Deck.aspect('launch') gives the height; the sheet fills nearly all of it
impactFrames(c, Offset.zero & size, _since, p, () {   // two flat drawings after a hit, _since in seconds, -1 for none
  deck
    ..mount('launch-sheet')                           // a part with its hard shadow
    ..signs('launch-sheet', stamp: false)             // its name, its number, the bars; no stamp where a part covers it
    ..mount('crt')
    ..mount('caution')
    ..caution()                                       // the two words on the plate
    ..mount('launch-strip');
  Screen.draw(c, deck.spot('crt', 'glass'), wide: 220, color: role.light, t: _t, draw: (s) {
    s.text('1.5 x', 14, 96, size: 30, room: 190);
    s.block(const Rect.fromLTWH(14, 130, 60, 12));
  });
  for (final (i, r) in deck.spots('launch-strip', 'lamps').indexed) {
    if (i < _lit) lamp(c, r.center, 0, role.light, cell: r);
  }
});
cutIn(c, art, 'launch-cutin', Rect.fromLTWH(0, h * .15, w, h * .5), _since - .42, rail: role.light);
```

| | |
|---|---|
| `deck.at` `box` `spot` `spots` `points` | where things are, in points: a part, a rectangle of the page, one place in a part, several, several points. `on:` for a part that you put somewhere else |
| `mount(as:, on:, shadow:)` `write` `signs` `caution` | a part, another picture in its place, elsewhere; a word in a slot; all words of a sheet; the plate |
| `Screen.draw` | light on a dark glass, `wide` units across. In it `block`, `line`, `warn`, `text` (coarse dots, any language), `snow`; `ink`, `soft`; `flash: true` turns it round |
| `Struck(() => hit, frame, p, child:)` | goes round real text that lies over the panel, so that it turns light and dark round with `impactFrames` |
| `lamp` `glow` `lit` | a lamp that is on, round or a `cell`; light that falls on a part for a moment; a key lit through its paint |
| `impactFrames` `cutIn` `shake` | the reactions; when they come is in `cockpit/loading.dart`: hit at 0, word at .168, band from .42 for 1.5 s. Calm has no impact and no band |
| `slam(front, 'don', at)` | the word that falls onto the panel, 2.4 times too large first. Throw it at .168, after the impact |
| `onlyPanel(control)` `panelBox(aspect, room)` `onPanel(c, art, 'launch', size, (deck) {...})` `PanelRing` | for the skin: the control stays as large as its panel; that size; its page moved so that the sheet fills it; its focus ring |
| `deck.slice(part, from, to)` | only a piece of a part, for plates that have to be longer or shorter than they were painted (`checklist`, `mode`) |
| `role.dye` | the light of the role behind the cream of a key, for `lit` |
| `twelfth(t)` `hash(n)` | twelve drawings a second; the same number for the same `n` |
| `art.turn(c, 'agent-idle', clip, t, color)` | the hologram. It is only light: draw `well` under it, or it cannot be seen on a light page |

Painted glass has a gleam in its top left corner: on the `crt`, begin a line of text at the top at x 50 of 220, or lower than that. On a screen a capital needs about 9 units to be read, and what the reader must know stands in real `Text` or on a screen large enough. A lamp that is off is painted; draw only those that are on. `impactFrames` is the only thing that may use a layer, for two drawings. Shadows and glows reach outside; the picture never does what the finger's box does not.

`cockpit/parts.dart` has what the five controls with text share: `stretch` lets a painted part grow where nothing lies in it (`Cut` says where, `grown` where its places are then), `keycap` `window` `plate` `screw` are the same paint at any width, `spell` puts words in dots on a screen in one or two lines, `beacon` is the triangle with its light, and `Climax` is the big reaction on one clock.

All sheets have their name as a slot (`launch`, `dial` and so on, the same word as the control), `number`, and `stamp`, which `signs` does for you. `caution` has `caution`, `divider` and `danger`, which `caution()` does. `tag` has `number`. `crt` has the place `glass`, `tile` has `glass` and the point `lamp`.

| Control | Parts, back to front (after `<name>-sheet`) | More slots and places | Instead, or later |
|---|---|---|---|
| launch | `crt`, `launch-strip`, `caution`, `launch-open` | `launch-strip`: `lamps` (10 cells). `launch-open`: `guard`, `press`, `cap` | `launch-shut` (`guard`) in place of `launch-open` while the guard is down; `launch-cap` drawn into `cap`, a little lower and smaller, for the button held down; `launch-splash` behind the cut-in |
| dial | `crt`, `tag`, `tri`, `caution`, `dial-pod` | `dial-pod`: slots `least` `most`; `knob`, `cap`, `lamps` (points), `lamp` (radius, part of the width) | `dial-cap` drawn into `cap` and turned by you |
| checklist | `crt`, `tri`, `caution`, `checklist-block` | `checklist-block`: `rows`, `keys`, `labels`, four each; write the labels with `letter` | `lit` over the keys that are on |
| lock | `crt`, `tri`, `caution`, `lock-lock` | slots `left` `right` in both locks | `lock-release` in place of `lock-lock` when it is open (`mount('lock-lock', as: 'lock-release')`) |
| mode | `crt`, `tag`, `mode-hazard`, `mode-keys` | `mode-keys`: `keys` (4), `lamps` (4 points), `lamp` (radius) | `lit` over the key that is pressed |
| alert | `tri`, `caution`, `alert-panel` | `alert-panel`: `glass`, `lamps` (3 cells), `button` | |
| tabs | `tile`, `tag`, `tri`, `tabs-monitor` | `tabs-monitor`: `glass`, `keys` (3) | `Screen.snow` between two pictures |
| agent | no sheet: hologram, then `agent-base` in front of its feet | `agent-base`: slots `agent` `number`; `glass`, `lamps` (3 points), `lamp` (radius), `button` | `agent-think`, `agent-work`, `agent-done` in place of `agent-idle`: same box, 4 s each, all four hold about 1 MB of files, so hold only the one that plays and the one that follows |
| loading | `loading-gauge`, `tri`, `caution`. Finished | `loading-gauge`: `bar`, `number` | |
| stepper | `stepper-strip`, `tri`, `caution`, `stepper-buttons` | `stepper-strip`: `lamps` (10 cells). `stepper-buttons`: `glass`, `less`, `more` | |
| input | `tile`, `input-field` | `input-field`: slot `count`; `glass`, `count` | the field is a real one, over `glass` |

Each has its `<name>-cutin` for the band. Those of launch, lock and alert are the same in all roles, the others have an amber one.

In a row or a bar there is no room for a whole panel. Take one part of it, as `loading` does below 64 points: a gauge, a key, the stepper's buttons, a `tile`. `Deck(c, art, name, w).mount(part, on: rect)` puts it anywhere.

### Films, tests, new pictures

Films wait for the pictures by themselves, also for those that something brings when it opens. In a test they come only in real time:

```dart
await t.runAsync(ArtBook.settled);   // after the first pump, and after a change of role
await t.pump();
```

`test/motion_art_test.dart` shows it, and checks that every picture in the lists exists, that they are given back, and both finished controls. Look at your control on a dark and on a light page, in `read` and `listen` (`-t dark,light -r read,listen`), and with `-w yo,de,ha` for long words and dots under letters. The test machine has no Japanese letters: `ja` shows boxes there.

Never edit a file in `assets/motion/cartoon` or `assets/motion/cockpit` by hand. `tool/art/make.sh ORIGINALS` makes all of them and both lists again in about two minutes, `--fast` only the sizes and lists. What is made, in which size, with which slots and places, stands in the tables at the top of `tool/art/make.py`.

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
tool/motion_sheet.sh manga.copy -p ".05 .5 .5; .2 .5 .5"          # pressed twice, quickly; -x 1.6 large text; -l 1900 wraps the sheet
tool/motion_sheet.sh fx.burst                                 # a piece alone; "fx" shows them all
```

It takes seconds, needs no window and prints what painting costs. Compare with `docs/specs/reference` and `docs/specs/art/sheets`. In the running app: More, Animations, a family, a control. In a demo build `A4_GO=gallery:manga:copy:0.35` stops it at that moment, and `A4_SET=theme=light,motionStrength=wild` changes settings first.

A film has `acts` (`tap`, `drag`, `run`, or `(seconds, (finger) {...})`), `shots`, `size` (the picture), `width` (of the control), `start` and `pose` (how it stands in the settings), `air` (room over it there, for what stands out of its box) and `most` (how high it may get there). Its `Toy` keeps `value`, `on`, `index`, `count`, `text`, `leaving` and `role`.

## Test it

`test/motion_test.dart` checks for every control that its words exist and that it fits its places, `test/motion_manga_all_test.dart` for every family that nothing is left on the page after its film. For yours add: the value changes in the same frame as the tap, ten quick taps give ten answers, less motion shows the end at once, `stage.running` is false after it has played, and it says its label. `frame`, `words` and `rest` at the top of that file are the way to pump it. In tests `stage.reset(7)` gives the same picture each time.

```sh
flutter analyze && flutter test test/motion_test.dart test/motion_routes_test.dart
```
