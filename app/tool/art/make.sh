#!/bin/sh
# Makes assets/motion/cartoon and assets/motion/cockpit again from the original paintings.
#
#   tool/art/make.sh ORIGINALS [--fast]
#
# ORIGINALS holds rubber-hose-ui (e1f5299) and cockpit-ui (415c763) from github.com/finktheartist. Needs Python with
# Pillow, numpy, scipy and opencv-python-headless. --fast takes the letters and colours of the last run and only exports.
export ART_SOURCE="$(realpath "${1:?usage: tool/art/make.sh ORIGINALS [--fast]}")" OMP_NUM_THREADS=1; shift
exec python3 "$(dirname "$0")/make.py" "$@"
