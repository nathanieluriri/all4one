#!/bin/sh
# Films controls and lays their moments side by side in one PNG, without opening a window.
#
#   tool/motion_sheet.sh manga                              a whole family
#   tool/motion_sheet.sh manga.button,manga.toggle          some controls
#   tool/motion_sheet.sh fx   or   fx.burst,fx.puff         the drawing pieces alone
#     -t dark,light,black   -r read,listen,danger,done   -w en,yo,ja (sound words)   -s calm,normal,wild
#     -a 0,.1,.2 (moments)  -d 1.5 (pixels per point)    -n 7 (seed)                 -o out.png
#     -p ".05 .5 .5; .2 .5 .5" (taps in place of its own: second, and where as parts of the control)   -x 1.6 (text)   -l 2000 (how wide the sheet may be)
#     -b silk (which buddy, for a control that has one)
cd "$(dirname "$0")/.." || exit 1
export SHEET="$1"; shift
while getopts t:r:w:s:a:d:n:o:b:p:x:l: k; do
  case $k in
    t) export THEME="$OPTARG";; r) export ROLE="$OPTARG";; w) export WORDS="$OPTARG";; s) export STRENGTH="$OPTARG";;
    a) export AT="$OPTARG";; d) export DPR="$OPTARG";; n) export SEED="$OPTARG";; b) export BUDDY="$OPTARG";; p) export TAPS="$OPTARG";; x) export TEXT="$OPTARG";; l) export WIDE="$OPTARG";; o) export OUT="$(realpath -m "$OLDPWD/$OPTARG" 2>/dev/null)"; case $OPTARG in /*) export OUT="$OPTARG";; esac;;
    *) exit 2;;
  esac
done
exec flutter test --no-pub -r compact tool/motion_sheet_test.dart
