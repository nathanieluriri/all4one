# all4one: make it feel alive, make readers feel at home

Read these in order, all of them, before changing anything.

1. [1-decisions.md](1-decisions.md): every question already answered. **It wins when two files disagree.**
2. [2-fix-first.md](2-fix-first.md): real bugs, with proof, and the download and background work.
3. [3-narration.md](3-narration.md): fast voices, the 10 minute buffer, the Reel loader.
4. [4-motion.md](4-motion.md): the animation library (66 controls, 5 families), settings, where each one goes.
5. [5-look-and-home.md](5-look-and-home.md): logo, splash, onboarding, 12 languages, home moments, other improvements.
6. [6-checks.md](6-checks.md): parts, order, critics, acceptance list, how to test.

[PROMPT.md](PROMPT.md) is the text that starts the building agent.

## What is already made for you

| Folder | What it holds | State |
|---|---|---|
| `art/logo/` | The new logo as SVG (mark, icon, Android layers, one colour, wordmarks) and `logo.py` that draws them | Final |
| `art/splash/` | The two splash films (watch them first), the page that draws them (`splash.html`) and its timing | Final target |
| `art/sheets/` | Pictures of all 30 manga controls in our colours and words, frame by frame; the originals of the other families; the Reel; the logo kit | Final target |
| `data/words.tsv`, `data/words/*.json` | 57 sound words in 12 languages, drawn and traced: `[width, height, svg path]`, 520 wide | Final, see W rules in 5 |
| `data/colours.json` | The effect colours per role, night and day | Final |
| `reference/manga/` | **Working Flutter code**: the effect engine (`fx.dart`), button, progress bar and the Reel | Works on Linux, first round, improve it |
| `reference/soap/` | Soap film as a Flutter fragment shader, with five scenes | Works, not finished |
| `reference/art/` | Scripts that recolour the painted art and take the painted letters out | Started, not finished |
| `tools/` | `letters.py` (paints words), `photograph.js` (photographs the originals at exact moments), `race.py` and `slim.py` (voice speed and size), `wer.py` (how clearly a voice is understood) | Work; some paths at the top need setting |

Code in `reference/` was not reviewed. Read it before using it, and hold it to the same critics as your own.

## Numbers you can rely on, and guesses

Measured: everything marked "measured" in 2 and 3. Guesses are marked "estimate". Never show an estimate to a reader as a fact: the app measures the reader's own device.

## Done means

Every row of the acceptance list in [6-checks.md](6-checks.md) passes with evidence, every part and the whole app passed a fresh blind critic with nothing left to fix, CI is green, and `GAUNTLET.md` tells the honest story.
