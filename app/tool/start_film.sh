#!/bin/sh
# Films the first start, the language page or the news without opening a window.
#
#   tool/start_film.sh -g welcome:1 -a 2,3 -o /tmp/buddies.png      moments side by side
#   tool/start_film.sh -g first -T 40 -p "4=Yorùbá;6=Continue" -o /tmp/start.mp4      a film, with taps on what is written there
#     -g first (with the long opening), welcome:PAGE, language, news or library      -p "SECOND=TEXT" or "SECOND=x,y" or "SECOND=x,y>x,y"
#     -z 390x844 (size)  -x 1.6 (text)  -t dark|light|black  -l en (language)  -s key=value,... (settings)  -m reduced|off
#     -d 1.5 (pixels per point)
#   JOBS=FILE tool/start_film.sh      many at once: a line for each, KEY=VALUE between tabs, with the names below
cd "$(dirname "$0")/.." || exit 1
while getopts g:T:o:a:z:x:t:l:s:m:p:d: k; do
  case $k in
    g) export GO="$OPTARG";; T) export LONG="$OPTARG";; o) export OUT="$OPTARG";; a) export AT="$OPTARG";; z) export SIZE="$OPTARG";; x) export TEXT="$OPTARG";;
    t) export THEME="$OPTARG";; l) export SPEAK="$OPTARG";; s) export SET="$OPTARG";; m) export MOTION="$OPTARG";; p) export TAPS="$OPTARG";; d) export DPR="$OPTARG";;
    *) exit 2;;
  esac
done
exec flutter test --no-pub -r compact tool/start_film_test.dart
