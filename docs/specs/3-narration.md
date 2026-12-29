# Narration that starts sure and never stops

## Why it is slow today

`Narrator._ahead` prepares only three sentences, stops at the end of a section, and the Kokoro voice is heavy for a phone. On many phones it makes speech slower than it is spoken, so it runs dry again and again. Two cures, both needed: a lighter voice, and a real buffer.

## The voices

Readers see three: Quick, Natural, Worldwide. New downloads of Natural on computers get the faster build; phones and packs already there keep today's.

| Pack | Size | Good for | Measured speed (seconds of work per second of speech; lower is better), ARM server core, 4 / 2 / 1 threads | Memory |
|---|---|---|---|---|
| **Quick** (Kitten nano 0.8) | 19 MB | Phones, tablets | **0.091 / 0.149 / 0.267** | 228 MB |
| **Natural** (Kokoro int8, today's) | 132 MB | Computers, strong phones | 0.676 / 0.771 / 0.972 | 498 MB |
| **Natural, faster build** | about the same | Computers, phones with 6 GB or more | 0.453 / 0.806 / 1.531 | 832 MB |
| **Worldwide** (Supertonic 3 int8, 5 steps) | 129 MB | Books in 31 languages | 0.247 / 0.271 / 0.510 | 297 MB |

Quick is about 5 to 7 times faster than Natural and just as clearly understood: a speech recogniser got 1.2 % of its words wrong, against 1.6 % for Natural (246 words, measured). A common phone is 2.5 to 7 times slower than the core above (estimate), so only the device itself knows its speed: measure it there.

**Making the Quick pack:** take `kitten-nano-en-v0_8-fp32.tar.bz2` from the sherpa-onnx `tts-models` release, store the model with `tools/slim.py SRC OUT int8` (weights stored small, sums still done in full precision, same speed), add `voices.bin`, `tokens.txt`, `LICENSE` and the app's `lexicon-us-en.txt`. Same tool for the faster Natural build, from `kokoro-multi-lang-v1_0`. Supertonic: use `sherpa-onnx-supertonic-3-tts-int8-2026-05-11.tar.bz2` (128,774,318 bytes) as it is.

**Quick needs its sounds translated.** sherpa_onnx 2 has no espeak, so feed `phonemeCodepoints` as Kokoro does today, from `Lexicon.say()`, after these replacements in this order (without them 22 % of words come out wrong):

`ˈi→ˈiː`, `ˌi→ˌiː`, `ɜɹ→ɜː`, `əɹ→ɚ`, `A→eɪ`, `I→aɪ`, `W→aʊ`, `Y→ɔɪ`, `O→oʊ`, `Q→əʊ`, `ʤ→dʒ`, `ʧ→tʃ`, `ᵊ→ə`, `T→ɾ`, `ɑ→ɑː`, `ɔɹ→ɔːɹ`, then `ɔ` not followed by `ɪ` or `ː` → `ɔː`, then stressed `u` → `uː`.

**Quick's voices** (speaker number, our name): 0 Tobi, 1 Ada, 2 Femi, 3 Zuri, 4 Musa, 5 Amara, 6 Leo, 7 Nia. Even numbers are men, odd are women. Default 0. Worldwide's voices get names the same way, never numbers.

**Which voice reads what:** English books: the reader's pick. Other languages: Worldwide if its language list has it and it is downloaded, else a system voice in that language, else offer Worldwide, else the picked voice with one short note. Use `Item.language`; when empty, guess from common words in the first pages (small word lists, no package).

**Fitting the voice to the device:** right after a pack is installed, time one 8 second sentence with 2 threads, 4 threads and the number of fast cores (from `/sys/devices/system/cpu/cpu*/cpufreq/cpuinfo_max_freq`). Keep the fastest; within 8 % prefer fewer. Save speed and threads with `Settings.note`. Label: "Fitting the voice to this phone". Then every voice card tells the truth: "10 minutes gets ready in about 2 min on this phone". Before a voice has been measured, say "about 5 times faster than Natural", no minutes.

## The buffer

New class `Speech` (`lib/audio/speech.dart`) owns all making of speech; `Narrator` only plays.

- Works from the playhead onward, **across sections**, one sentence at a time, saves each, and keeps going to 30 minutes ahead (or the goal if that is larger), also while paused.
- `ready`: minutes of speech at 1x from the playhead without a gap. Goals count the same way, so 10 minutes is 10 minutes of speech at any speed. Only `left` and the running-dry sum use the playing speed. `rate`: seconds of speech made per second, smoothed. `left`: time to the goal.
- **Goal** = the setting (10 min), or the rest of the book if shorter.
- **"As soon as it's safe":** if the voice is faster than playback by 15 %, start after 20 seconds. If not, wait until `ready` is at least the rest of the chapter × (1 − rate ÷ speed) × 1.15.
- **Running dry:** the loader returns with a goal of 2 minutes. It never just goes silent.
- **Head start:** books that were narrated before begin getting ready as soon as they are opened.
- **Pressing play when 10 minutes are ready** starts at once, always.
- A jump never throws made speech away. Speech for a place left behind stays on disk.
- A voice slower than playback says so before the wait: "10 minutes ready plays for about 22 without a stop. Quick never stops." with a button for Quick.
- Delete `_slow`, the silent switch to a system voice and the one for `Files.lowMemory`; the honest offer replaces it. Keep the setting only for devices where even Quick is slower than speech.
- "Get more ready" in the voice sheet: this chapter, next 3 hours, whole book, each with size and time. If it does not fit the space for kept speech, the button says so and the same tap takes the next size up. Runs in `Work`.
- Speed changes only rescale the time left. A new voice starts a new buffer and keeps the old files until space is needed.

**Files:** store speech as FLAC, written by a small Dart encoder (fixed predictors, Rice coding, 4096 samples per block, no package). It halves the space (47 to 57 % of WAV, measured), and the bundled player decodes it on all three platforms. Save length, quiet stretches and word weights in the sidecar so playing never reads the samples again. Old `.wav` clips still play; `_tidy` removes them first. Test: bit-exact after `ffmpeg` decodes it. `_tidy` honours the setting and never deletes what lies ahead of the playhead.

**Leaving the app** while it gets ready: `Work` keeps it going, playback starts by itself, also with the screen off.

## The Reel, the loader

Look at `art/sheets/reel.webp`, then run `reference/manga/reel.dart`. It is the first round of the right idea; make it wonderful.

- The narration bar grows into a panel (about 330 high; text above stays readable). Label GETTING READY, chapter, voice, speed.
- **The buddy runs on a big tape reel like a log-roller.** Feet and rim move together, and the speed follows how fast speech is really made. Slow voice: a stroll. Fast voice: a sprint with speed lines.
- The words of the next sentences ride in on the tape and are wound on. The wound ring grows with the minutes.
- Every sentence: a small puff. Every minute: a hop and one small sound word. At the goal: brake, leap, burst, one big word, then the panel folds, the small reel stays in the bar, and the reading starts.
- **Each buddy has its own act:** Silk spins its thread into the tape, Pip runs all the way round the rim, Inko eats a letter now and then and burps a dot, Tako juggles four sentences, Lumen flies ahead and lights the words.
- Under it: a chunky bar with ten marks and smoke at its tip, "6:40 of 10 min ready", "about 50 s left".
- Buttons: "Start now" (from 20 seconds) and "Tell me when it's ready". A small chevron folds the panel to the normal bar with progress.
- After 30 seconds of waiting it stays interesting: the buddy looks at the reader when tapped, a tap on the reel gives it a spin, and a line of the book's own next chapter title or a gentle tip changes every 12 seconds.
- The buddies have six sets of pictures: idle, listen, walk, turn, air, sleep. Acts are made from those with drawn props, turns and squash. No new 3D pictures. The same goes for every home moment.
- Fixes the proof still needs: words from `data/words`; the finishing word must not cover the numbers or buttons; the ring's growth must be visible at a glance; text size 1.6; wide windows (stage left, numbers right); landscape phones (stage 90 high).
- Buddy off: the reel turns alone. Reduced motion: a still reel that fills. Screen readers hear "6 of 10 minutes ready" at most every 20 seconds.
- The same place can wear other families (4-motion.md, place `speechWait`).
