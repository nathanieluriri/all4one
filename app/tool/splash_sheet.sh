#!/bin/bash
# Lays our opening film under the one it was made after (docs/specs/art/splash), moment by moment.
#
#   tool/splash_sheet.sh full|short OUT.png [SIZE] [SETTINGS] [BUDDY] [MOMENTS]
#   tool/splash_sheet.sh full /tmp/full.png 390x844 theme=light silk 0.1,0.4,0.65
#
# Needs ffmpeg, ImageMagick, xvfb and `flutter build linux --debug --dart-define=DEMO=true`.
set -euo pipefail
app=$(realpath "$(dirname "$0")/..") kind=$1 out=$(realpath "$2") size=${3:-390x844} set=${4:-theme=dark} buddy=${5:-inko}
case $kind in
  full) film=first-start; at=${6:-0.017,0.183,0.317,0.450,0.550,0.617,0.650,0.683,0.733,0.817,0.917,1.017,1.117,1.183,1.317,1.483,1.950,2.083,2.150,2.217,2.283,2.417,2.550};;
  short) film=every-day; at=${6:-0.017,0.083,0.150,0.250,0.317,0.383,0.483,0.617,0.750,0.783,0.850,0.917,0.983,1.083,1.233};;
  *) sed -n 2,7p "$0"; exit 2;;
esac
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/film" "$work/ours" "$work/data"
ffmpeg -v error -i "$app/../docs/specs/art/splash/splash-$film.mp4" "$work/film/%03d.png"
A4_SHOTS=$work/ours A4_SIZE=$size A4_GO=splash:$kind:$at:$buddy A4_SET=$set timeout 120 xvfb-run -a -s '-screen 0 1700x1200x24' "$app/build/linux/x64/debug/bundle/all4one" --data="$work/data" > "$work/log" 2>&1 || { tail -20 "$work/log"; exit 1; }
rows=()
high=${size#*x}
n=0
for t in ${at//,/ }; do
  # Picture n of the film was taken n sixtieths of a second after its start.
  f=$(printf '%03d' "$(python3 -c "print(max(1, round($t * 60)))")")
  convert \( "$work/film/$f.png" -resize "x$((high < 844 ? high : 844))" \) "$work/ours/$(printf '%.3f' "$t").png" -background '#3A3648' -gravity center -append -resize 50% -gravity northwest -splice 0x16 -fill white -pointsize 12 -annotate +4+2 "$t s" "$work/$(printf '%03d' $n).png"
  rows+=("$work/$(printf '%03d' $n).png")
  n=$((n + 1))
done
montage "${rows[@]}" -background '#3A3648' -tile "$([ "${size%x*}" -gt 700 ] && echo 4 || echo 8)x" -geometry +4+4 "$out"
echo "$out: the film above, ours below"
