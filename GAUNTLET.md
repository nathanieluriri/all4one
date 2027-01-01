# GAUNTLET: one4all 0.3.0, alive and at home

Started 29 December 2026. Status: in progress. Work branch: `feel-at-home`.

## Contract

- **Goal:** everything in `docs/specs`, every row of the acceptance list in `docs/specs/6-checks.md` proven.
- **Bar:** per part, in the table below.
- **Budget:** none. No limit on rounds or time. A part ends when a fresh critic finds nothing real to fix; the whole ends when two in a row do.
- **Evidence rule:** critics run the app (Linux demo build under xvfb, tests, the emulator job's pictures and logs) and see only the spec, the bar, the app and the evidence.

## Parts

| # | Part | Bar | Status | Rounds |
|---|---|---|---|---|
| 0 | Baseline and a critic on the specs | A builder needs no question | passed | 1 |
| 1 | Fix first | A download in Pocket Casts | critique | 1 |
| 2 | Voices, buffer, Reel | Pocket Casts playing a downloaded episode | pending | 0 |
| 3 | Motion engine, settings, gallery, 30 manga controls | The originals, moment by moment | pending | 0 |
| 4 | 11 cartoon, 11 cockpit | The originals | pending | 0 |
| 5 | 6 pixel, 8 soap | The originals | pending | 0 |
| 6 | Logo, icons, splash | Our two films, Duolingo's start | pending | 0 |
| 7 | Languages, first start | Duolingo's first minute, WhatsApp's wording | pending | 0 |
| 8 | Places, home moments, more improvements | Duolingo for warmth, Pocket Casts for calm | pending | 0 |
| 9 | The whole app | All together | pending | 0 |

## Before (0.2.0, commit 7e71785, measured on the Linux work machine)

| What | Number |
|---|---|
| Start to first useful frame, median of 10 | 341 ms empty, 360 ms with 500 books |
| Scrolling 500 books, phone size | build 0.63 / 1.81 / 2.57 ms, raster 10.28 / 12.82 / 16.59 ms (mean, p90, p99, no graphics card) |
| Scrolling 500 books, 1180 x 780 | build 1.59 / 3.77 / 10.53 ms, raster 28.68 / 33.18 / 39.78 ms |
| Linux bundle | 84.14 MB, packed 35.08 MB |
| Android APK | 75.11 MB arm64, 61.09 MB 32-bit |
| Memory after 1, 2, 3, 4 narrated books | 596, 975, 1348, 1725 MB |
| Memory after 1, 2, 3, 4 matching jobs | 377, 542, 704, 866 MB |
| Tests | 42 passed |

## Decisions made on the way

- The critic on the specs found 30 gaps. All are answered in the spec files themselves.
- `Work.run` jobs run side by side under one notification, so an import never waits for a download.
- Imports count as big from 10 books or 50 MB.
- Stop keeps a half download for two weeks, or until something else needs the space. The same button offers to go on. An Android timeout goes on by itself when the reader is back.
- A lost connection never ends a download. Only a Stop does.
- Back on the first page leaves the app like Home does, and work holds the player's service so that a swipe from the recent apps doesn't end it.

## Round history

### Part 0

**Round 1.** 10 blocking and 20 smaller gaps, among them: the splash landed on a screen a new reader does not have, one-colour logo files that Android cannot draw, places in the table with no home in the app, Natural users who would have been switched. Fixed in the specs.

Found in the old app on the way: every .txt book is titled "book", the finished tick covers the author and badges cover titles on small covers, "Listening" is cut at 360 wide, the light item page has a grey header behind dark covers, a garbled first frame on some Linux starts, two unused web files in the app. They belong to M11.

## Durable checks added

- `packs_test`, `kept_test`, `work_test`, `pack_sheet_test`, `real_packs_test`, `integration_test/work_test`, `integration_test/leave_test`, `work_strip_test`: archives of every odd shape, downloads that stop, arrive damaged or find no space, models that are freed.
- `conversions_test`, `mates_test`, `convert_screen_test`: a book made in the background by one device or two, pauses, restarts, and who may read what.
- `motion_pixel_a_test`, `ramp_test`: the light of a pixel picture makes no textures, and looks like a gradient. Hundreds of gradients at a time ended the Android emulator when ten or more books came in.

## Pictures and scripts outside the repo

None needed to go on. The old version is commit 7e71785.
