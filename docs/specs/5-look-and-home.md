# Look, first minutes, languages, home

## Logo

Look at `art/sheets/logo-kit.webp`. A thick white 4 whose dark opening is a cosy nook with two eyes looking out; the stem is an amber bookmark. Deep violet `#6E48DB` behind it, soft manga rays.

| File | Use |
|---|---|
| `icon.svg` | Windows `.ico` (16, 24, 32, 48, 64, 128, 256), Linux PNG 512, store picture |
| `android-back.svg`, `android-front.svg`, `android-mono.svg` | Android adaptive icon, as vector drawables; PNGs for API 24 and 25 |
| `mono.svg` | Notification icon, tray, one-colour places. Vector drawables have no masks: first turn the masks of both one-colour files into plain paths, then compare at 24 px with the logo kit |
| `mark.svg`, `mark-day.svg` | Inside the app |
| `wordmark-night.svg`, `wordmark-day.svg` | Library top bar, wide rail, More page, About page |

Replace: `res/mipmap-anydpi-v26/ic_launcher.xml` and its pictures, `values/colors.xml` `icon_back`, `windows/runner/resources/app_icon.ico`, `linux/packaging/one4all.png`, the text "one4all" in `more_screen.dart`, `about_screen.dart` and `lock_screen.dart`, and "one4all"/"a4o" in the rail in `shell.dart`. Keep both layers apart so Android can move them.

In the app the mark is drawn in code (`lib/ui/nook.dart`; the paths and `eyes(look, open)` are in `logo.py`), because **it is alive**: every 20 to 60 seconds the eyes blink or look at something new on the screen, they follow a dragged file, they close after 2 quiet minutes. A tap makes the buddy pop out of the nook, once per tap, never in the way.

## Splash

The two films in `art/splash/` are the target, `splash.html` holds the exact timing, `fx.dart` the effects.

**First start, 2.5 s:** the mark, eyes closed, wakes and looks around (0 to .26) · crouches with focus lines (.26) · leaps (.42) while a book, a comic page, a PDF sheet and headphones fly in from the corners · all hit at .62: white flash frame, rays, cubes, puffs, a huge "BOOM!" in the device's language · the buddy pops out of the nook and lands on the bookmark (.80 to 1.2) · the letters shoot out left and right (1.08) · "Welcome home" (1.5) · the wordmark flies to its place in the top bar while the page below rises (2.02 to 2.5).
**Where the wordmark lands:** the library's top bar. On the very first start the top left of the first welcome page, which rises. With an app lock, the wordmark of `LockScreen`. On wide windows the rail, on the narrow rail the mark alone.
**Every day, 1.1 s:** blink, crouch .10, letters .22, buddy .26, glint .40, flies home .74.

- The app loads underneath, the splash never adds waiting. A tap skips it.
- Not shown when the app is opened by a file, a notification or a media button, when it was only in the background, or with reduced motion (then a plain fade of 150 ms).
- Switch in Animations: Full, Short, Off. Default: full on the first start and after an update, short otherwise.
- **Native part:** Android 12+: `windowSplashScreenAnimatedIcon`, an animated vector of the same mark (inside the 192 dp circle) that opens its eyes and blinks, on the canvas colour of the theme. Below 12: layer-list with the mark. The first Flutter frame shows the mark at the same place and size, so nothing jumps. Desktop: show the window at the first frame, never a white flash.

## First start

After the first splash. Four pages, each can be skipped, back works, turning the phone or being killed loses nothing. Under 45 seconds.

1. **Your language.** Twelve names, each written in its own language, the device's one picked. A tap changes the page at once, and the sound word "BOOM!" pops in that language. Small line below: "Sound words: same as the app", which opens the list.
2. **Your buddy.** The five walk in. The picked one hops. Pip and Tako can be watched and wear the Pro mark. "Nobody, thanks" is a fair choice.
3. **How lively?** Five cards, one per family, each with a real control to play with, all switched on. Below: Calm, Normal, Wild, and the theme (dark, light, black, same as device).
4. **Your books.** "Add files", "Add a folder", "Try it with Alice" (a small public domain EPUB, Alice's Adventures in Wonderland, shipped with the app, added only on this tap, without any Gutenberg name in it).

Readers who already have books skip all this. They get one "What's new" card in the library: language, Animations, Quick voice, each with a button. Opened by a file on the very first start: show the book, do onboarding on the next normal start. "See the welcome again" lives in About.

## Languages

- About 1,250 texts, 4,400 words. Move them to `app/assets/lang/<code>.json`, looked up with `t('library.empty.title', {'n': 3})`. No package.
- Plurals: Japanese, Indonesian, Yorùbá, Igbo use one form. French and Brazilian Portuguese use the singular for 0 and 1. The rest: 1, and others.
- `lib/data/fmt.dart`: months, days, dates, times, sizes, counts per language.
- `material_ui` exports `GlobalMaterialLocalizations` with en, de, es, fr, id, ja, pt and sw. Use it, and add one small delegate that gives pcm, yo, ig and ha our own texts.
- Kotlin texts (notifications, Live, Work) come from Dart, not `strings.xml`. File names of Android channels may stay.
- Fonts: Reddit Sans, Literata and Atkinson lack ɓ ɗ ƙ ƴ Ɓ Ɗ Ƙ Ƴ. Atkinson also lacks ẹ ọ ṣ ị ụ ṅ in both cases, ₦ and ŋ; all lack ḿ and ǹ. Add a tiny Noto Sans subset (OFL) with all of these as `fontFamilyFallback`. For Yorùbá `ǹ` write n + U+0300. Japanese uses system fonts.
- Style: warm, short, how friends talk. Pidgin is real Pidgin, not English with changed spelling. Keep "one4all" and buddy names.
- Tests: every key in every language, same placeholders, no text left in `lib/ui` that is not looked up, no overflow at 360 wide with text size 1.3 for all twelve on the main screens.
- **Sound words:** `data/words/<code>.json`. Say on the language page: "Our words for some languages are new. Tell us if one sounds wrong." Yorùbá, Igbo, Hausa, Pidgin and Kiswahili were checked against dictionaries where possible, not by a native speaker.
- Draw size: width × clamp(√((original height ÷ original width) ÷ (h ÷ w)), 1, 1.45), then keep it inside the screen. `original` is the Japanese entry of the same key. To change a word: edit `words.tsv`, run `tools/letters.py`.

## Home moments

| | Moment |
|---|---|
| H1 | The library greets by time of day and says what waits: "Good evening. Chapter 4 is waiting." The buddy sits on the edge of the book being read. |
| H2 | A book opens like a book: its cover grows and swings open into the page. Closing puts it back on the shelf. |
| H3 | New books land on the shelf one by one with a small bounce (the pixel heroes when there are more than ten). |
| H4 | Finishing a book is a party: the buddy dances, five stars with little legs, days and hours it took, next in the series. |
| H5 | The empty library shows the nook from inside: a lamp, a chair, the buddy waving, three ways to begin. |
| H6 | "Where were we?" After 3 days away: one tap jumps back a page. |
| H7 | Kind numbers: "You read on 4 days this week." Never a lost streak, never guilt. The "Streak" with the flame on Stats becomes "days this week". |
| H8 | The sleep timer fades the voice over 20 seconds, the buddy lies down, the page dims. |
| H9 | Switching day and night: the bulb is pulled, the light spreads from it over the screen. |
| H10 | Light haptics on the beats of effects. |
| H11 | Pull down on the library: soap bubbles, or the buddy peeks. Syncs when sync is on. |
| H12 | Stats rise and count up the first time they are seen each day. |

## More improvements

| | Improvement |
|---|---|
| M1 | **"Say it like this":** hold a word while listening, type how it sounds, hear it, keep it for this book or all books. Names are what voices get wrong most. |
| M2 | Loading shows shapes of what is coming, never a blank page. Anything over 300 ms shows life. |
| M3 | Every error says what happened, what is safe, and has one button that helps. |
| M4 | Deleting: "Undo" for 8 seconds instead of a question, except for two or more books (hold to delete). The book hides at once and is deleted for real after 8 s or when the app closes. |
| M5 | A voice per book, remembered. |
| M6 | Voice samples play before downloading (a few seconds each, shipped as Opus, under 300 KB together). |
| M7 | Storage page: one picture of what takes space, one tap to free kept speech. |
| M8 | Screen readers can do everything, 48 dp targets, focus ring on desktop, text size 1.6, contrast 4.5 to 1. |
| M9 | Keyboard on desktop: space, arrows, `?` shows the list. |
| M10 | Start is not slower than today; scrolling 500 books stays smooth. |
| M11 | Fix whatever else you or a critic finds on the way, in the same spirit. Write it down. |
