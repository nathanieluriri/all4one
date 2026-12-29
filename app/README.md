# all4one

One reader for ebooks, comics, PDFs and audiobooks, for Android, Windows and Linux. Books stay on the device.

## What it opens

| Kind | Files |
| --- | --- |
| Ebooks | epub, mobi, azw3, fb2, docx, txt, md |
| Comics | cbz, cbr, cb7, cbt |
| Documents | pdf |
| Audio | m4b, m4a, mp3, aac, ogg, opus, flac, wav, or a folder of tracks as one book |

Files with store locks (Adobe, Kindle, Audible) are refused with a plain reason.

## Run it

Flutter 3.50.4.

```
flutter pub get
flutter run -d linux      # or windows, or an Android phone
flutter test
```

Linux also needs `clang cmake ninja-build libgtk-3-dev libmpv-dev`. `espeak-ng` adds a simple built-in voice.

Fill the library with the design's twelve books, to compare screens with Figma:

```
flutter run -d linux --dart-define=DEMO=true
```

Open a file of every kind in the real app:

```
dart run tool/pack_fixtures.dart
flutter test integration_test/app_test.dart -d linux
```

`.github/workflows/app.yml` runs the tests, builds all three apps, runs that check on Linux, Windows and an emulated Android phone, and leaves the apps on a draft release.

## Where things are

- `lib/formats`: reads each file type
- `lib/reader`: page layout for ebooks, panel finding for comics, text reflow for PDFs
- `lib/audio`: audiobook player, narration, matching a recording to its text, media keys
- `lib/data`: library, places, stats, sync, settings (SQLite)
- `lib/ui`: screens
- `lib/buddy`: the five reading buddies: how they walk, jump, rest and listen
- `tool/buddies`: their 3D models (Blender's Python module) and the script that packs the pictures
- `native`: libarchive, bzip2 and the LZMA SDK, for cbr, cb7 and tar comics
- `android`, `windows/runner/native`: file picking, system voices and media controls

## The buddies

The logo is drawn in code in `lib/ui/nook.dart`. `python3 tool/logo.py` makes every icon outside the app from `docs/specs/art/logo`, and the picture of Android's own splash. That one and the first frame of `lib/ui/splash.dart` have to stay the same: `tool/splash_check.py` looks for a jump in a recorded start. `tool/splash_sheet.sh` lays the opening films under the ones in `docs/specs/art/splash`. A page that comes before the library gets the landing name with `Nook(home: 2)`, and its content rises with `Rise`.

Each buddy is a 3D model in `tool/buddies`, rendered to small pictures that the app plays back. That costs a phone about as much as drawing an icon. `.github/workflows/buddies.yml` renders them again when a model changes and leaves the files on a draft release; copy them to `assets/buddies`.

## Notifications

On Android the player shows the cover with the buddy, and Android 16 also gets a live progress bar that the buddy walks along, which phones with an island or a status chip can show there. A daily reminder is off until someone picks a time in Settings, General.

## Speech

Three kinds of voices, each downloaded once when someone asks for it: Quick (Kitten, 18 MB), Natural (Kokoro, 107 MB on computers, 126 MB on phones) and Worldwide (Supertonic 3, 123 MB, 31 languages). `lib/audio/packs.dart` lists where they come from: first the prerelease `voices-1` of this repository, then the sherpa-onnx releases. The English listener that matches a recording to its book (107 MB) and a small one for capitals and full stops (29 MB) come from there too. Every download is checked against its SHA-256 before it is used. Nothing is sent anywhere.

`Speech` in `lib/audio/speech.dart` makes all speech, sentence by sentence, up to 30 minutes ahead of the reader, and keeps it as FLAC. `Narrator` only plays what is there. When too little is ready it waits, and the reader sees how far it is.

`tool/voices/build.sh WORK OUT` makes the packs from the upstream archives, always the same bytes. `.github/workflows/voices.yml` does the same and can put them on `voices-1`; it only starts by hand. `tool/voices/samples_test.dart` makes the short samples in `assets/voices`.

`A4_PACKS=/some/folder flutter test test/real_packs_test.dart` downloads the real models into that folder once and checks that they work and that their memory comes back. Without `A4_PACKS` those tests are skipped.

## Work in the background

Downloads, matching and big imports run through `Work.run` in `lib/platform/work.dart`. On Android that holds one foreground service (`Work.kt`) with one quiet notification and a Stop button, so they go on when the reader leaves the app.

## Not real yet

- Pro has no payment behind it. "Try Pro for free" turns it on.
- Reading groups and nudges between friends need a server and are not built yet.
- Sync writes one small file per device into a folder the reader picks, such as a Syncthing or cloud drive folder. There is no all4one server.
- `android/app/test.p12` is a public key for test builds only. A store release needs a private key kept out of this repository.
