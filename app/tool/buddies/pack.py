"""python pack.py shots/silk outdir puts all pictures of a buddy on one sheet.

The app draws from this sheet instead of the 3D shapes, so a buddy costs about as
much as an icon on any phone."""
import glob
import json
import os
import sys

from PIL import Image

SHEET, GAP = 2048, 8


def main(path, out):
    os.makedirs(out, exist_ok=True)
    name = os.path.basename(path.rstrip('/'))
    shots = {}
    for f in glob.glob(f'{path}/*-*.png'):
        k, i = os.path.basename(f)[:-4].split('-')
        shots[k, int(i)] = Image.open(f)
    boxes = {j: s.getbbox() or (0, 0, 1, 1) for j, s in shots.items()}
    x = y = tall = 0
    place = {}
    for j in sorted(shots, key=lambda j: (boxes[j][1] - boxes[j][3], j)):
        a, b, c, d = boxes[j]
        if x + c - a > SHEET:
            x, y, tall = 0, y + tall + GAP, 0
        place[j] = (x, y)
        x += c - a + GAP
        tall = max(tall, d - b)
    sheet = Image.new('RGBA', (SHEET, y + tall))
    info = {}
    for j, s in sorted(shots.items()):
        a, b, c, d = boxes[j]
        sheet.paste(s.crop(boxes[j]), place[j])
        info.setdefault(j[0], []).append([*place[j], c - a, d - b, a, b])
    sheet.save(f'{out}/{name}.webp', quality=84, alpha_quality=90, method=6)
    meta = json.load(open(f'{path}/info.json'))
    json.dump({**meta, 'shots': info}, open(f'{out}/{name}.json', 'w'), separators=(',', ':'))
    if os.path.exists(f'{path}/big.png'):
        big = Image.open(f'{path}/big.png')
        big = big.crop(big.getbbox())
        big.thumbnail((900, 900))
        big.save(f'{out}/{name}_big.webp', quality=88, alpha_quality=92, method=6)
    print(name, sheet.size, os.path.getsize(f'{out}/{name}.webp'))


if __name__ == '__main__':
    main(*sys.argv[1:])
