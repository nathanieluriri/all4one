"""Looks through the frames of a recorded cold start: the mark of the system's splash and that of the app have to be one.

python3 tool/splash_check.py FOLDER_OF_PNGS [OUT.png] [--canvas 0B0A0F]

From the first frame with the ribbon to the crouch of the film, the ribbon may not move, change its size or go out, and
nothing else may light up. Needs Pillow and numpy.
"""
import argparse, os, sys
import numpy as np
from PIL import Image

ask = argparse.ArgumentParser()
ask.add_argument('folder'); ask.add_argument('out', nargs='?'); ask.add_argument('--canvas', default='0B0A0F')
ask = ask.parse_args()
canvas = np.array(list(bytes.fromhex(ask.canvas)))
files = sorted(f for f in os.listdir(ask.folder) if f.endswith('.png'))


def ribbon(pic):
    amber = np.abs(pic.astype(int) - (255, 193, 92)).max(-1) < 34
    ys, xs = np.where(amber)
    return None if len(ys) < 60 else tuple(int(round(np.percentile(q, p))) for q in (xs, ys) for p in (1, 99))


seen, bad, first, slack = [], [], None, 0
for f in files:
    pic = np.asarray(Image.open(f'{ask.folder}/{f}').convert('RGB'))
    box = ribbon(pic)
    if first is None:
        if box is None: continue
        first = box
        slack = max(2, round((box[3] - box[2]) * .012))
    if box and box[3] - box[2] < .92 * (first[3] - first[2]) and abs(box[3] - first[3]) <= 3 * slack: break  # it crouches
    seen.append(f)
    if box is None:
        bad.append(f'{f}: the mark is gone')
        continue
    if max(abs(a - b) for a, b in zip(box, first)) > slack: bad.append(f'{f}: the ribbon is at {box}, it was at {first}')
    h, w, _ = pic.shape
    edge = pic[int(h * .12):int(h * .88):7, [w // 12, w - w // 12]].reshape(-1, 3)
    if np.abs(edge.astype(int) - canvas).max() > 26: bad.append(f'{f}: something else than the canvas is seen')
else:
    bad.append('the film never began' if first else 'the mark was never seen')
if ask.out and seen:
    small = [Image.open(f'{ask.folder}/{seen[round(i)]}').convert('RGB') for i in np.linspace(0, len(seen) - 1, min(12, len(seen)))]
    small = [p.resize((240, round(p.height * 240 / p.width))) for p in small]
    sheet = Image.new('RGB', (246 * len(small), small[0].height), '#3A3648')
    for i, p in enumerate(small): sheet.paste(p, (i * 246, 0))
    sheet.save(ask.out)
print(f'{len(seen)} frames with the mark before the film moves, ribbon at {first}')
print('\n'.join(bad) or 'the mark never moved')
sys.exit(bool(bad))
