#!/bin/sh
# Films the reading page while speech gets ready, with a pretended voice and without opening a window.
#
#   tool/reel_film.sh -g wait:0:24 -T 31 -o /tmp/wait.mp4          a film
#   tool/reel_film.sh -g wait:4:5:pip -a 2,3,4 -o /tmp/pip.png     moments side by side; e.7 counts from the end of the wait
#     -g as in lib/demo/wait.dart   -z 390x844 (size)  -x 1.6 (text)  -t dark|light|black  -w en (sound words)
#     -s key=value,... (settings)   -m reduced|off     -b silk (buddy) or none            -d 1.5 (pixels per point)
#     -p "9.5 .3 .7 ..." (taps: second, and where as parts of the screen, separated by ;)   -f 0 (first second kept)
#     -c h (crop to the lowest h points)
cd "$(dirname "$0")/.." || exit 1
while getopts g:T:o:a:z:x:t:w:s:m:b:d:p:f:c: k; do
  case $k in
    g) export GO="$OPTARG";; T) export LONG="$OPTARG";; o) export OUT="$OPTARG";; a) export AT="$OPTARG";; z) export SIZE="$OPTARG";; x) export TEXT="$OPTARG";;
    t) export THEME="$OPTARG";; w) export WORDS="$OPTARG";; s) export SET="$OPTARG";; m) export MOTION="$OPTARG";; b) export BUDDY="$OPTARG";; d) export DPR="$OPTARG";;
    p) export TAPS="$OPTARG";; f) export FROM="$OPTARG";; c) export CROP="$OPTARG";;
    *) exit 2;;
  esac
done
exec flutter test --no-pub -r compact tool/reel_film_test.dart
