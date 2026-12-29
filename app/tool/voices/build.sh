#!/usr/bin/env bash
# Makes the voice packs of the release voices-1 from the upstream archives:
#   build.sh WORK OUT
# The same input always gives the same bytes. The app holds their SHA-256.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
work=$(mkdir -p "$1" && cd "$1" && pwd) out=$(mkdir -p "$2" && cd "$2" && pwd)
py=${PYTHON:-python3}
from=https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models

get() { # NAME SHA256
  [ -e "$work/$1" ] || curl -sSfL --retry 5 -o "$work/$1" "$from/$1"
  echo "$2  $work/$1" | sha256sum -c -
}
open() { rm -rf "${work:?}/$2" && mkdir -p "$work/$2" && tar xjf "$work/$1" -C "$work/$2" --strip-components=1 --exclude='*espeak-ng-data*' --exclude='*/dict/*'; }
pack() { # FOLDER, which becomes FOLDER.tar.bz2
  find "$work/pack/$1" -type f -exec chmod 644 {} + && chmod 755 "$work/pack/$1"
  tar --format=ustar --sort=name --owner=0 --group=0 --numeric-owner --mtime=@1767225600 -cf - -C "$work/pack" "$1" | bzip2 -9 > "$out/$1.tar.bz2"
}

get kitten-nano-en-v0_8-fp32.tar.bz2 16092117bfe591ddcd58d078e1454603b8e1caea46f85653b2c2efae76bd883e
get kokoro-multi-lang-v1_0.tar.bz2 554078e536e7f426be00f3bda601307dbc26b3baa3607af962abe61fe167c25c
get kokoro-int8-multi-lang-v1_0.tar.bz2 986f8279096a8feeba7debbb229c9d878cb52caed46ad53279b2a0557bf121d7
get sherpa-onnx-supertonic-3-tts-int8-2026-05-11.tar.bz2 82fa96f91c4ef8abaae3a14a3f4153facf88bed821d1f7331cec2700f432c427
open kitten-nano-en-v0_8-fp32.tar.bz2 kitten
open kokoro-multi-lang-v1_0.tar.bz2 kokoro

rm -rf "$work/pack" && mkdir -p "$work/pack/quick" "$work/pack/natural"
"$py" "$here/../../../docs/specs/tools/slim.py" "$work/kitten/model.fp32.onnx" "$work/pack/quick/model.onnx" int8
cp "$work/kitten/"{voices.bin,tokens.txt,LICENSE} "$work/kokoro/lexicon-us-en.txt" "$work/pack/quick/"
cp "$here/NOTICE-quick.txt" "$work/pack/quick/NOTICE.txt"
"$py" "$here/../../../docs/specs/tools/slim.py" "$work/kokoro/model.onnx" "$work/pack/natural/model.onnx" int8
cp "$work/kokoro/"{voices.bin,tokens.txt,LICENSE,lexicon-us-en.txt,lexicon-gb-en.txt} "$work/pack/natural/"
cp "$here/NOTICE-natural.txt" "$work/pack/natural/NOTICE.txt"
pack quick
pack natural

# These two stay as they are upstream.
cp "$work/kokoro-int8-multi-lang-v1_0.tar.bz2" "$work/sherpa-onnx-supertonic-3-tts-int8-2026-05-11.tar.bz2" "$out/"
cp "$work/kokoro/LICENSE" "$out/LICENSE-Kokoro-and-Kitten-Apache-2.0.txt"
(cd "$out" && sha256sum -- *.tar.bz2 | tee SHA256SUMS && sha256sum -c "$here/SHA256SUMS")
