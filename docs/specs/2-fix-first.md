# Fix first

These come before anything pretty. Each one gets a test that fails on today's code.

## F1. "Add punctuation" can never install (proven)

**What readers see:** it downloads, then "Couldn't save the download" and "Try again", forever.

**Cause:** `PackStore.download` in `app/lib/audio/packs.dart` drops the first folder of every name with `full.split('/').skip(1)`. The names in this one archive start with `./`, so only the dot is dropped, nothing matches `keep`, the target folder is never made, and writing `done` into it throws. The complete `.part` file is kept, so each retry fails the same way. It fails on every device, not just some phones. It also means transcripts never got capitals or full stops (`startTranscribing` downloads the same pack).

**Smallest fix (tested):** `full.split('/').where((x) => x.isNotEmpty && x != '.').skip(1).join('/')`

**Also do:**
- After unpacking, check that every wanted file is there and not empty before `done` is written. Give each `Pack` a list of files it needs.
- If unpacking or the check fails, delete the `.part` file, so "Try again" really tries again.
- Check SHA-256 after the download. Sizes and sums: punctuation 30,667,839 bytes `9f5e5a72c7d2829635bd074fce92b6bbd5b78da8a52e7ad8ed1be933f366b99d`, Kokoro 132,371,493 `986f8279096a8feeba7debbb229c9d878cb52caed46ad53279b2a0557bf121d7`, recogniser 112,232,184 `c8bff1091c26c49731cddbcd60ef18061142ea11523df1b73bf1b14451b9c15e`.
- Three different messages: the connection stopped, the file arrived damaged (we fetch it again by ourselves once), not enough space (say how much is needed). Check free space before starting: pack size times 3.
- Pass the wanted endings to `unpackArchive` so only those files are written.
- Show unpacking as progress, not a full bar that stands still.
- On start, finish or clean up half-made packs. Transcripts still marked `heard` get their punctuation as soon as the pack is there (`Matcher.polish`).
- Give the punctuation pack its own card in `ListeningSettings`, next to Word matching.

**Tests:** archives with names starting `./`, with no top folder, cut short, with a wrong sum, with a missing wanted file, a full disk (inject the error), stop and resume.

## F2. Every closed book leaks about 450 MB (measured)

`NaturalSpeaker.stop()` in `app/lib/audio/voices.dart` kills its isolate. The model's native memory is never freed (sherpa_onnx has no finalizer; `OfflineTts.free()` must be called). Measured with the app's own class: 652, 1102, 1550, 1998 MB after four books. A phone kills the app long before that.

**Fix:** send a stop message; the isolate finishes the sentence, frees the model, closes its port and exits by itself. Keep **one** speaker for the whole app: opening another book reuses it. Free it after 3 minutes without work, on memory pressure while not speaking, and on close.

## F3. The recogniser leaks about 100 MB per chapter (measured)

Same mistake in `Ears.stop()` (`app/lib/audio/ears.dart`): 293, 389, 520, 608 MB. From reading `Matcher._work`, the queue is empty for a moment between chapters, so the model is dropped and loaded again for every chapter. **Fix:** free it properly and keep it for 60 seconds after the last job.

**Test for F2 and F3:** start and stop four times; memory after the fourth is within 120 MB of memory after the first.

## F4. Clearing "Cached narration" while a book is being read

`StorageSettings` deletes the `speech` folder under a playing narrator. Stop using those clips first, keep the current one, make the rest again. If a kept file is missing when it is needed, make it again instead of showing an error.

## F5. Settings that must survive "Put every setting back"

`Settings._kept` must also hold: app language, "onboarding done", measured voice speeds, "What's new" seen, last version seen.

## Background work that finishes

Today only sound keeps the app awake. Downloads, unpacking, matching, transcribing and making speech stop when the reader leaves the app.

- Android: one foreground service, `Work`, in Kotlin, no package. Started while the app is in front. Type `mediaProcessing` on API 35+, `dataSync` on 29 to 34. Low importance notification: what is happening, progress, "Stop". Handle `onTimeout` by stopping cleanly and saying so.
- One queue in Dart, `lib/platform/work.dart`: `Work.run(label, (progress) async { ... })`. Used by packs, matcher, speech and big imports.
- "Tell me when it's ready" posts one notification that opens the book at its place. Ask for the notification permission at the first download, transcription or that tap, once (`app.live.ask`). If it is refused the work goes on, and the same progress and Stop show in the app.
- Stop making speech ahead when the battery is under 15 % and not charging, unless the reader is waiting for it.
- Windows and Linux: nothing needed beyond the queue.
