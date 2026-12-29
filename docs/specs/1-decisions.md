# Decisions

The owner asked for every question to be answered in advance. These answers stand, so do not ask again. If something is not here: pick what a first-time reader would find warmest and simplest, costs nothing to run, and is easy to undo. Write the choice in `GAUNTLET.md` and go on.

## Product

- **Audience and promise** stay as in `design/design-profile.md`: local first, books never leave the device, no server, no account, no ads.
- **Platforms:** Android 7+ (minSdk 24), Windows, Linux. Phones matter most.
- **Free or paid:** everything in these specs is free. Pip and Tako stay Pro. Nothing new goes behind Pro.
- **Existing users keep everything:** library, places, settings, downloaded voices. No setting they changed is changed back.
- **Version:** this is 0.3.0 everywhere: `pubspec.yaml`, `appVersion`, `VERSION` in `app.yml`.
- **Costs:** zero running cost. Only free, open-source parts, GitHub Actions and GitHub Releases.
- **New packages:** none expected. Add one only if writing it would take more than 300 lines, it is maintained, permissively licensed and works on all three platforms.
- **Analytics, crash reporting:** none.

## Look

- **Colour rules stay:** violet is reading, amber is listening only, red is errors only, green is finished only. Effects follow the role of the control they belong to.
- **Logo:** `art/logo/`. The 4 is a cosy nook where somebody lives; its stem is a bookmark. Replace the old one everywhere.
- **Name:** all4one, lower case. Short form in the narrow desktop rail: the mark alone, no "a4o".
- **Themes:** dark, light, true black, same as the device. Every effect must work in all of them.
- **Fonts:** Reddit Sans stays for the app. Sound words are drawn shapes, not a font.
- **Haptics:** yes, light, on by default, one switch. **Sound effects:** none, because people listen to books here.

## Motion

- **All five families are on by default.** One master switch, one switch per family, and a picker for every place.
- **Default strength:** Normal. Choices: Calm, Normal, Wild.
- **Reduced motion** on the device is followed by default: states change at once, no effects. A switch can overrule it.
- **Never over text being read.** While a page is open and its bars are hidden nothing plays, except what the reader's own touch starts.
- **How much a tap does:** filled and listening buttons get the full effect. Tonal, outline and text buttons squash and puff, no word. Danger wears the red role. Icon buttons, chips, plain rows and covers squash with two or three ticks. So every tap answers, and only the big ones shout.
- **Never slower:** the action happens on the touch, effects only decorate.
- **Port, do not embed:** no web view, no JavaScript, no video. Flutter `CustomPainter`, one fragment shader for soap, recoloured layered pictures for cartoon and cockpit.
- **Every one of the 66 controls is ported.** Each exists as a ready widget in the library and in the gallery, even if a place uses another by default.
- **Words** in the art are redrawn in the reader's language and our colours.
- **Credit:** MIT, "Copyright (c) 2026 Justin Finkelman". The notice ships in `assets/licences/` and shows on the licences page. Fonts used to draw the words (Knewave, Reggae One) are OFL: list them too.

## Languages

- **Twelve:** English (`en`), Nigerian Pidgin (`pcm`), Yorùbá (`yo`), Igbo (`ig`), Hausa (`ha`), Kiswahili (`sw`), French (`fr`), Spanish (`es`), Portuguese of Brazil (`pt`), German (`de`), Indonesian (`id`), Japanese (`ja`). No right-to-left language in this release.
- **Asked on first start,** with the device's language already picked. Can be changed in General at any time, without a restart.
- **Sound words** follow the app language, and can be set apart from it (many will want Japanese).
- **You write the translations.** Missing text falls back to English. Say honestly on the language page that they are new and that corrections are welcome.
- **Books, file names, authors** are never translated.
- **Tabs stay tabs.** The app calls a shelf a tab; the word does not change.

## Narration

- **Wait for 10 minutes of speech, then play.** Choices: as soon as it is safe, 2, 5, 10 (default), 20, 30 minutes.
- **"Start now"** is there from the first 20 seconds of speech.
- **The full wait is for the first start at a place** where nothing is ready. Jumps to a place that is not ready wait for 30 seconds of speech (2 minutes on a voice slower than speech).
- **First voice offered:** Quick on phones and tablets, Natural on computers.
- **Readers who already have Natural** keep it: on the first start of this version, if the `kokoro` pack is ready and no `voice` is stored, store `af_heart`. If it is slow on their phone they get one friendly offer of Quick, once.
- **Speech kept on the device:** 500 MB by default (250 MB, 500 MB, 1 GB, 2 GB).
- **Downloads on mobile data:** allowed, since the size is always on the button. No auto-downloads except the 30 MB punctuation pack that belongs to a transcription the reader started.
- **Cloud voices:** no.

## Hosting the voice packs

- If the starting prompt allows it (the one in PROMPT.md does): one **public prerelease named `voices-1`** on `nathanieluriri/all4one` with the voice packs and their licence files, made by a workflow in the repo. If that line was taken out, use the upstream archives instead, pinned by size and SHA-256. It holds only what we change: the small Kitten build and the faster Kokoro build (both Apache 2.0). Everything unchanged, Supertonic 3 too, comes from its upstream address, pinned by size and SHA-256. The rules for using Supertonic 3 (OpenRAIL-M) show before that download, with a link to the full text.
- The recogniser and punctuation packs stay at their upstream address, pinned by size and SHA-256, unless you find a licence that clearly allows a copy.

## Git and process

- Work on the branch you are given. Small commits with plain messages. Push often. **No pull request** unless the owner asks.
- **No sign of AI anywhere:** no co-author lines, no "generated with", no links to sessions, in commits, code, docs or releases.
- **No em dashes** in code, comments, commits, docs or app text.
- **Comments:** almost none. Only for a reason the code cannot show.
- Never skip, weaken or delete a test to get green.
- Never publish a real release. The draft made by CI is enough.
- Nothing about the owner goes to outside services.

## When you are stuck

- A tool or host is blocked: find another way, note it, go on with the next part, come back.
- No Android device: the emulator jobs in `.github/workflows/app.yml` are the Android test bench. Read the pictures and logs they upload.
- Something here turns out impossible: build the closest thing that keeps the feeling, write down what and why. Do not stop the whole run for one item.
