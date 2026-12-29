Voice packs for all4one. The app downloads them when a reader asks for a voice, and then makes speech on the device. Nobody needs to download them by hand.

| File | Voice in the app | What it is | Licence |
|---|---|---|---|
| `quick.tar.bz2` | Quick | Kitten TTS nano 0.8 by KittenML, weights stored smaller | Apache 2.0 |
| `natural.tar.bz2` | Natural, on computers | Kokoro 82M v1.0 by hexgrad, weights stored smaller | Apache 2.0 |
| `kokoro-int8-multi-lang-v1_0.tar.bz2` | Natural, on phones | Kokoro 82M v1.0, an unchanged copy from sherpa-onnx | Apache 2.0 |
| `sherpa-onnx-supertonic-3-tts-int8-2026-05-11.tar.bz2` | Worldwide | Supertonic 3 by Supertone Inc., an unchanged copy from sherpa-onnx | OpenRAIL-M |

Supertonic 3 comes with rules for its use. They are in `LICENSE-Supertonic-3-OpenRAIL-M.txt`, unchanged, and they go with every copy. The MIT text inside that archive is about Supertone's sample code, not about the model.

What was changed in the first two is written in the `NOTICE.txt` inside each. They are made by `app/tool/voices/build.sh`, and `SHA256SUMS` holds the sums that the app checks.
