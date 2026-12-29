# The animation library

66 ready controls in five families, in our colours and the reader's language. Look at `art/sheets/` first.

| Family (name in the app) | Source, commit | Feeling |
|---|---|---|
| **Manga** | sakuga-vfx `32ff1ac` | Energy. The default for everyday controls |
| **Cartoon** | rubber-hose-ui `e1f5299` | Friendly, silly, 1930s |
| **Pixel quests** | pixel-worlds `0c3da84` | Small stories for waiting and serious steps |
| **Cockpit** | cockpit-ui `415c763` | Powerful machines |
| **Soap bubbles** | soap-film-ui `f536642` | Calm and pretty |

All at `github.com/finktheartist/<name>`, MIT, Copyright (c) 2026 Justin Finkelman.

## How it is built

```
app/lib/motion/
  style.dart     Style, Place, Strength, and which style a place wears now
  stage.dart     one overlay above the app, one ticker, stops when nothing lives
  fx.dart        the drawing pieces: burst, puff, cubes, smears, rays, lightning, slash
  words.dart     loads the sound words of one language, keeps their paths
  manga/ cartoon/ pixel/ cockpit/ soap/    one file per control
  gallery.dart   every control, live
```

- `A4Button`, `A4Switch`, `A4Slider`, `Seg`, `Field`, `showNote`, `openDialog`, `openMenu` and the rest of `ui/widgets.dart` **keep their names and parameters** and pick their skin by `Place`. Screens get the default look without being touched.
- Every control can also be used by name (`MangaDial(...)`) for later screens, with the same parameters as its plain sister: value, onChanged, label, enabled, role.
- Start from `reference/manga/fx.dart` (`FxStage`, `FxOverlay`, `FxControl`, `Spring`, `Word`). It works. Give it the words from `data/words` and the colours from `data/colours.json`.
- **Colours:** role `read` (violet), `listen` (amber), `danger` (from `error`), `done` (from `success`), each night and day: fill, shade, deep, line, accent, ink, word pair. Black theme uses night.
- **Clock:** everything is drawn from a time you can set, and a seed, so tests and pictures repeat exactly.

**The more specific place wins.** Shared widgets take an optional `place:`; without it they use their own row.

**On is always the filled accent, off the empty outline,** in every theme, whatever the sheets show for the toggle.

### Rules that make it look drawn, not computed

1. Two flat tones and a line. No gradients, no blur, no glow (soap is the one exception).
2. Things leave by shrinking or thinning, never by fading.
3. Squash keeps the volume. Springs for anything a hand moves.
4. Effects follow speed: a slow drag makes dust, a fast one makes a storm.
5. Solid pieces move at 16 pictures a second, words and springs at full rate.
6. One word per reaction, on the hit. Plain at rest.
7. The state changes at once. The effect only decorates.

### Better than the originals

- Never twice the same: small changes of angle, size and count on every play.
- The buddy notices: looks up at a burst, ducks under a slash.
- Quick repeats get smaller, not louder. A fourth quick tap on purpose earns one big one.
- Fix their flaws: white text on light rows, and the switch that keeps its Japanese word.
- Light, dark, black, 12 languages, screen readers, keyboard, haptics on the beat.

### Family notes

- **Manga:** `CustomPainter`. Port the timing from each control's source, then compare moment by moment.
- **Cartoon and Cockpit:** painted layers. Take the painted letters out (`reference/art/unletter.py`, `labels.json`), recolour (`recolour.py`, or your own way if better), export WebP at the size shown, draw our words on top. The four video clips of `agent` become sprite strips at 12 pictures a second. Cartoon art gets a cream sticker edge on dark pages. Cockpit panels stay dark on light pages, set into the page like a device. All art together under 6 MB in the app.
- **Pixel:** draw on a small canvas, scale with nearest neighbour. Labels: Reddit Sans 700 drawn small without smoothing, then scaled the same way, so all 12 languages work.
- **Soap:** one fragment shader (`reference/soap/soap.frag`), up to 8 shapes, tinted slightly to our violet and amber. Only inside its own box, asleep after 2 seconds of stillness. If a device cannot run it: a flat bubble with one highlight.

### Cost

One ticker, off at rest. At most 400 living pieces. Under 4 ms a frame for the heaviest effect on desktop. If three reactions in a row take over 12 ms a frame, halve the pieces for that device and remember it.

## Settings: a new page "Animations" (after Appearance)

- A strip at the top with five small controls to touch.
- **Animations** on/off · **How lively:** Calm (squash and small puffs, no words), Normal, Wild (as much as the originals).
- **One row per family:** switch, one line, opens its controls and the places that use it.
- **Where each style shows up:** every place below with a live preview and the styles that fit, "Plain" included.
- **Shuffle:** mixes the styles for fun. **Put animations back.**
- **Sound words:** same as the app, or one of the twelve. **Splash:** Full, Short, Off. **Haptics.** **Follow Reduce motion** (rules effects and the splash; the buddy keeps its own switch).
- **Try them all:** the gallery.

A family switched off: its places wear Manga, and Plain if Manga is off too. Keys: `motion`, `motionStrength`, `motionOff`, `motionPlaces`, `motionReduce`, `haptics`, `splash`, `soundWords`. All on by default.

## Where each one goes

| Place | In the app | Default | Also fits |
|---|---|---|---|
| `button` | `A4Button` | Manga button | |
| `toggle` | `A4Switch`, `A4Row` with `on` | Manga toggle | Cartoon toggle, Cockpit mode |
| `check` | `CheckMark`, choosing many books | Manga checkbox | Cartoon checkbox |
| `pick` | `pickOne` rows | Manga radio | Cartoon radio |
| `slide` | `A4Slider`: text size, margins, spacing | Manga slider | Soap slider |
| `field` | `Field`, `askText` | Manga input | Cartoon input, Cockpit input |
| `segments` | `Seg` | Manga segmented | Cockpit tabs |
| `tabs` | `_NavBar`, `TabStrip` | Manga tabs | Cartoon tabs, Cockpit tabs |
| `menu` | `openMenu` | Manga select | Soap menu |
| `readerMenu` | Quick menu in the readers | Soap menu | Manga popover |
| `lookup` | Word look-up, footnotes | Manga popover | |
| `shortWait` | Look-ups, short loads | Pixel sigil | Manga progress |
| `dialog` | `openDialog`, `confirm`, `openCard` | Manga dialog | |
| `note` | `showNote` | Manga toast | Cartoon toast |
| `notes` | Several notes at once, import results | Manga notify-stack | Soap notifications |
| `tip` | Hover, hold, first-time hints | Cartoon tooltip | Manga tooltip |
| `progress` | `Bar` when something is running | Manga progress | Cartoon progress |
| `fold` | Chapters in `item_screen`, long groups | Manga accordion | |
| `sort` | Order of shelves in `TabsScreen` | Manga sortable | |
| `step` | Go to page, reminder time, your own sleep minutes | Manga stepper | Cockpit stepper |
| `copy` | Copy a quote (`SelectionBar`) | Manga copy | |
| `write` | Writing a note on a mark | Manga composer | |
| `find` | Library search, `FindPanel` | Manga command | Cockpit tabs |
| `pin` | Typing the app lock PIN. Four boxes, one more for each further digit. The finisher plays when the PIN is accepted; a wrong one shakes and clears | Manga otp | |
| `pinNew` | Choosing a PIN. 1 to 3 digits nothing, 4 a fence, 5 wood, 6 stone, 8 a castle; repeated or counting digits stay one step lower | Pixel keep | Manga otp |
| `unlock` | `LockScreen` opens | Cockpit lock | |
| `drop` | Files dragged over the window | Manga dropzone | |
| `add` | The add button in the library | Soap fab | Manga button |
| `shelves` | Tab names on a book, filter chips. It wins over `check` | Soap tags | Manga checkbox |
| `import` | More than ten books at once | Pixel round | Manga progress |
| `packs` | Voice and speech downloads, unpacking | Cockpit loading | Manga progress, Pixel round |
| `setUp` | First sync, first voice, step by step | Cockpit checklist | |
| `speechWait` | Getting 10 minutes ready | **The Reel** (3-narration.md) | Cockpit loading, Pixel round |
| `narrator` | Narrator's state in the voice sheet | Cockpit agent | Manga agent-status |
| `matching` | Matching, transcribing | Pixel sage | Manga agent-status |
| `speed` | Reading speed | Manga dial | Cockpit dial |
| `sleep` | Sleep timer, 5 to 90 minutes. "Off" and "End of chapter" stay as buttons under the ring | Soap dial | Cockpit stepper |
| `volume` | "Louder" in `SoundSheet` | Cartoon slider | Cockpit dial, Soap slider |
| `warmth` | Brightness and warmth of comic pages | Soap slider | Manga slider |
| `dayNight` | A bulb above the theme list. Night goes back to the reader's last dark theme; a flip leaves "Same as the device". The list of four stays | Cartoon toggle | Manga toggle |
| `focus` | Incognito | Cockpit mode | Manga toggle |
| `pull` | Pull down on the library | Soap pull-refresh | Manga pull-refresh |
| `rate` | Five optional stars on the finish card (H4) and the book's page, kept in `Item.extra['stars']` | Cartoon rating | Manga star-rating, Manga rating |
| `finished` | Marking as finished | Cartoon checkbox | Manga checkbox |
| `surprise` | "Surprise me" in the library's menu | Cartoon button | Manga button |
| `next` | "What next?": a deck of unread books, in the library's menu and on the finish card | Manga swipe-deck | |
| `delete` | Deleting many books | Pixel hoard | Manga hold-button |
| `holdReset` | Clear history, forget a place | Soap hold-button | Manga hold-button |
| `sendOff` | Sync now, export notes, share | Pixel raven | Cockpit launch |
| `bigReset` | Put every setting back | Cockpit launch | Manga hold-button |
| `storage` | Space used in `StorageSettings` | Cartoon progress | Manga progress |
| `alarm` | Storage nearly full, damaged file | Cockpit alert | |
| `deviceName` | Naming this device for sync | Cockpit input | Manga input |

"What next?" and "Surprise me" are new and small: a deck of up to 12 unread or stopped books, throw left for later, right to open; and one button that opens a random unread one. Both work without any network.

## All 66

Words are keys in `data/words.tsv`.

**Manga (30)**

| Control | What happens | Words |
|---|---|---|
| button | Squashes, one inverted frame, spiky burst with cubes and clouds, smoke rings drift off | don |
| toggle | Knob smears across, splash crown where it lands | kachi |
| slider | Value bubble leans with speed, clouds trail the hand, crescent on release | |
| checkbox | Two crescents cut in, cubes, the tick is brushed, glint | zuza |
| radio | Fan of wedges, puffs | pon |
| input | Outline slams around the field, corner wedges, dust at the caret with every key | |
| tabs | Raised tab slides, puffs from under it | |
| progress | Storm cloud at the tip throws pebbles, % tag leans, burst at the end | gogo, don |
| rating | Stars pop in turn, burst at five | pon |
| toast | Smears in, skids to a stop in dust | zuza |
| tooltip | Bubble springs out with a ring | kachi |
| dropzone | Files land and leave a crater | dogon |
| command | Focus lines on opening, a slash wraps the chosen row, starburst on go | bashi, supa, don |
| agent-status | Aura, lightning, speed lines, sparkle, by state | gogo, bachi, shubaba, kira |
| select | A slash opens the seam, options flap down in turn, ring on the pick | shupa, patapata, pachin |
| pull-refresh | Liquid neck stretches, snaps, splashes | basha |
| swipe-deck | Dry-brush throw, card spins away | hyun |
| stepper | Digits leave after-images | kacha |
| copy | Target brackets lock on, starburst, cubes | kasha |
| accordion | Slides open, flaps like a cape, snaps shut | shu, basa, pachin |
| segmented | After-images, brake dust | shun, kyu |
| composer | Keys rattle, a beam sends it | katakata, doon |
| otp | Each digit strikes, bolts between them, finisher on the last | ka, bachi, don |
| dialog | Falls from the sky, smoke crater; a blade zips it away | hyun, zudon, shu |
| hold-button | Air is sucked in, cracks spread, shatters | gigigi, zubaan |
| star-rating | Z slash across the stars, cross-shaped nova | shakin, kiraan |
| notify-stack | Notes fly in on trails, missiles clear them | hyururu, shubaba, bon |
| popover | Pops, or unrolls like a scroll and rolls up | pon, shururu, shu |
| sortable | Lifts, brackets show the slot, slams in | fuwa, gachan |
| dial | Whip lines, turbo, everything shakes at the top | byun, buon, dododo |

**Cartoon (11)**

| Control | What happens | Words |
|---|---|---|
| button | A gloved fist bops a red dome, bandage and little birds | bop |
| toggle | A grumpy bulb is pulled awake or to sleep | kachi |
| slider | A trombone slides and blows | toot |
| checkbox | The box slaps on his own tick | splat |
| radio | Sleeping faces, the chosen one wakes | pon |
| input | A pen with legs runs along and waves | |
| tabs | Cards stand up | pon |
| progress | A thermometer strains to the top, wipes his brow | phew |
| rating | Stars with arms and legs jump up | pon |
| toast | A toaster pops the note out | ding |
| tooltip | A bluebird brings the hint on a balloon | tweet |

**Pixel quests (6)**

| Control | What happens |
|---|---|
| keep | A raccoon tries to get into a castle that grows with a better PIN |
| round | Tavern heroes keep busy while the bar fills |
| hoard | A dragon burns the list while you hold; let go and it stops |
| sage | Thinks, searches, reads, writes, needs you, done |
| raven | Takes the letter and flies out of the window |
| sigil | A rune that spins, then glows, cracks or resets |

**Cockpit (11)**

| Control | What happens | Words |
|---|---|---|
| launch | Guard lifts, hold through the countdown, ignition | gakon, kyuin, hasshin |
| dial | Clicks, trembles, red zone | kachi, gogo, don |
| checklist | Switches flip one by one, all green | kachi, don |
| lock | Bolts slam shut, or open | gachan, kaijo |
| mode | Two keys, off and focus; a press changes the whole panel | kachi, shuchu |
| alert | Sirens and missiles | bii, keiho |
| tabs | Static, then the picture locks on | zaza, hakken |
| agent | A small hologram shows what is going on | pipi |
| loading | Visor closes, the display wakes up | don |
| stepper | A plug charges the battery cell by cell | pipi, juden |
| input | An operator listens and confirms | katakata, ryokai |

**Soap bubbles (8)**

| Control | What happens |
|---|---|
| slider | The filled part is a film that wobbles with the hand |
| hold-button | Swells, tears, falls apart in droplets |
| pull-refresh | A drop stretches and pinches off |
| menu | Bubbles split off the button |
| fab | One bubble buds into four: files, folder, new shelf, "Try it with Alice" or "Surprise me" |
| notifications | Pills merge and part |
| tags | Shelves float like bubbles; picked ones shimmer |
| dial | A shimmering ring for minutes |

## The gallery

"Try them all": one page per family, each control live, with its name, where it is used, and a button to use it there. A switch for violet or amber, light or dark, language, strength. Demo mode opens any control at any moment of its film, so each one can be photographed for the critics.
