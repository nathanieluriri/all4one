# Parts, critics, checks

## Order

| Part | What | Bar to beat |
|---|---|---|
| 0 | Baseline: build, run all tests, take today's pictures, start `GAUNTLET.md`. One fresh critic reads these specs for gaps and contradictions; fix them here. | |
| 1 | Fix first (2) | A download in Pocket Casts: it just works |
| 2 | Voices, buffer, Reel (3) | Pocket Casts playing a downloaded episode: starts sure, never stops |
| 3 | Motion engine, settings, gallery, 30 manga controls (4) | The original pages, side by side at the same moments |
| 4 | 11 cartoon and 11 cockpit controls (4) | The original pages, side by side |
| 5 | 6 pixel and 8 soap controls (4) | The original pages, side by side |
| 6 | Logo, icons, splash (5) | Our two films, and Duolingo's start |
| 7 | Languages and first start (5) | Duolingo's first minute; WhatsApp's wording in that language |
| 8 | Places, home moments, more improvements (4, 5) | Duolingo for warmth, Pocket Casts for calm |
| 9 | The whole app, end to end | All of the above together, one voice, one feeling |

Part 2 puts `fx.dart`, `words.dart` and `style.dart` in place, since the Reel needs them, and part 3 finishes them. Part 8 translates every text it adds, and part 9 checks all languages again.

Parts 4 and 5 can run beside each other in separate worktrees once part 3 has passed.

## The loop

1. Build the part. Test it. Gather evidence: test output, numbers, pictures of real screens in dark, light and black, phone (390×844), small phone (360×640), tablet, desktop.
2. A **fresh** critic gets the spec, the bar, the built app and the evidence. Never your story, never earlier verdicts. It uses the app itself. It returns PASS or FAIL; every issue has steps to see it. PASS is a right answer when it cannot find a real gap.
3. Use different eyes per part: correctness, the bar, a hostile user, speed and memory, accessibility, a first-time reader. Add their findings together.
4. Fix everything confirmed. Each confirmed bug gets a lasting test. Then a **new** critic. Repeat until PASS.
5. **No limit on rounds or time.** These rules keep it moving: the same issue twice means change the approach, not the detail; a finding nobody can reproduce is closed with the proof; pure taste with no gap to the spec or the bar goes to a notes list.
6. The whole app is done when **two fresh critics in a row**, with different eyes, find nothing to fix.
7. `GAUNTLET.md` at the repo root is updated after every round, and everything is pushed, so another session can go on from any point.

## How to run things

- Flutter 3.50.4. In `app/`: `flutter analyze --no-fatal-infos`, `dart run tool/pack_fixtures.dart`, `flutter test`.
- Demo build for pictures: `flutter build linux --debug --dart-define=DEMO=true`, run under `xvfb-run` with `A4_SIZE=390x844`, `A4_GO=stats` (names in `lib/demo/demo.dart`; add one for every new screen, `gallery:<style>:<control>:<moment>` too).
- Android: `.github/workflows/app.yml` builds the APKs and drives an emulator with pictures on every push to `app/**`. Extend `app/integration_test/` for new flows. The repo is public, so this is free.
- Originals: a workflow started by hand clones the five libraries at the commits in 4, runs `tools/photograph.js` in the runner's browser with the moments in `tools/photograph-<family>.json` (at least 6 per control, with real drags and holds) and uploads the frames to the draft of this version.
- Effects are drawn from a clock you can set, so a picture of moment .42 s is always the same picture.

## Acceptance list

| | Must be true | Evidence |
|---|---|---|
| A1 | The punctuation pack installs from the real archive; a transcript gets capitals and full stops | Test, picture |
| A2 | Damaged, cut, wrong or space-less downloads recover, with the right words on screen | Tests |
| A3 | Four books opened and closed: memory grows less than 120 MB after the first; same for four matching jobs | Numbers |
| A4 | Downloads, matching and getting ready go on while the app is in the background on Android, with a notification and Stop | Emulator log, pictures |
| B1 | Play on a fresh book: the Reel, honest progress, starts by itself at 10 minutes | Film |
| B2 | "Start now" from 20 s, "Tell me when it's ready", every buffer choice, short books | Tests |
| B3 | 30 minutes of narration on a throttled device without one silent gap, over chapter borders | Log |
| B4 | A slow voice waits long enough or offers Quick; it never stutters | Test with a slowed voice |
| B5 | Each buddy has its own act; buddy off, reduced motion, landscape, wide, text 1.6 all look right | Pictures |
| B6 | Quick voice: word errors under 3 % with `tools/wer.py` on the first 20 sentences of the shipped Alice, both files kept beside the tool; Natural users keep their pack | Numbers, upgrade test |
| B7 | FLAC files decode bit for bit and play on Android, Windows, Linux | Tests, CI |
| C1 | All 66 controls exist as widgets and in the gallery, in dark, light and black, violet and amber | Sheets |
| C2 | Side by side with the original, a stranger cannot call ours the weaker one | Critic, sheets |
| C3 | No letter of the original art is left in Japanese when another language is set | Sheets in 12 languages |
| C4 | Master switch, families, places, strength, reduced motion all work at once, without a restart | Tests |
| C5 | Effects cost under 4 ms a frame on desktop for the heaviest one, nothing is drawn at rest, no jank on the emulator beyond today's | Timeline |
| C6 | Nothing plays over text being read; no tap is ever delayed or swallowed by an effect | Tests |
| D1 | New logo everywhere, sharp from 16 px to 512 px, round and square masks, themed icon | Sheet |
| D2 | Splash without a jump or flash between native and Flutter, matches the films, tap skips | Frames cut from `adb shell screenrecord` over a cold start |
| D3 | First start in all 12 languages; kill, turn, back, skip, open by file | Integration test |
| D4 | No English left over in the other 11 languages, no cut text | Tests, pictures |
| E1 | H1 to H12 and M1 to M11 done | One picture or test each |
| E2 | Start time, scrolling and app size measured before and after: start not slower, app at most 12 MB larger | Numbers |
| E3 | All old tests still pass, unchanged unless the spec changed the behaviour | CI |
| E4 | A reader coming from the last version keeps books, places, settings, voices | Test |
| E5 | Licences page lists the animation libraries, fonts, voices and their terms | Picture |
| E6 | No em dash, no AI mention, almost no comments in anything added | Search |
