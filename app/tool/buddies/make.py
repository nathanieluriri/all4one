"""python make.py silk outdir renders every picture of a buddy into one sheet.

The app draws these pictures instead of the 3D shapes, so a buddy costs about as
much as an icon on any phone."""
import importlib
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit
import numpy as np
from PIL import Image

LOOPS = {'walk': 16, 'idle': 20, 'listen': 20, 'air': 6, 'sleep': 10}
FACING = {'idle': -.42, 'listen': -.34, 'sleep': -.30}
FRONT = -math.radians(90 - 38)
SHEET = 2048


def clean(im, ground, w, h):
    """Softens the shadow, which would look heavy on a white page, and lets it end
    before the edge of the picture."""
    a = np.asarray(im).astype(np.float32) / 255
    lit = a[..., :3].max(-1)
    dark = np.clip(1 - lit / .10, 0, 1) * (a[..., 3] < .97)
    y, x = np.mgrid[0:h, 0:w]
    edge = np.clip(1.25 - 1.25 * np.sqrt(((x / w - .5) / .47) ** 2 + ((y / h - ground) / .20) ** 2) ** 2.2, 0, 1)
    a[..., 3] *= 1 - dark * (1 - .62 * edge)
    a[..., 3][a[..., 3] < .012] = 0
    return Image.fromarray((a * 255 + .5).astype(np.uint8), 'RGBA')


def main(name, out, zoom=1.35, samples=36, part=None):
    os.makedirs(out, exist_ok=True)
    m = importlib.import_module(name)
    pic = m.PIC
    w, h = round(pic['w'] * zoom), round(pic['h'] * zoom)
    kit.scene(w, h, pic['span'], pic['ground'], samples)
    kit.floor()

    def shot(kind, t, yaw):
        kit.clear()
        m.build(kind, t)
        if yaw:
            kit.turn_all(yaw)
        p = f'/tmp/{name}.png'
        kit.shoot(p)
        return clean(Image.open(p).convert('RGBA'), pic['ground'], w, h)

    jobs = [(k, i, i / n, FACING.get(k, 0)) for k, n in LOOPS.items() for i in range(n)]
    jobs += [('turn', i, 0, FRONT * (i + 1) / 4) for i in range(4)]
    shots = {}
    for k, i, t, yaw in jobs:
        shots[k, i] = shot('walk' if k == 'turn' else k, t, yaw)
    boxes = {j: s.getbbox() or (0, 0, 1, 1) for j, s in shots.items()}
    x = y = tall = 0
    place = {}
    for j in sorted(shots, key=lambda j: -(boxes[j][3] - boxes[j][1])):
        a, b, c, d = boxes[j]
        if x + c - a + 2 > SHEET:
            x, y, tall = 0, y + tall + 2, 0
        place[j] = (x, y)
        x += c - a + 2
        tall = max(tall, d - b)
    sheet = Image.new('RGBA', (SHEET, y + tall))
    info = {}
    for (k, i), s in shots.items():
        a, b, c, d = boxes[k, i]
        sheet.paste(s.crop(boxes[k, i]), place[k, i])
        info.setdefault(k, []).append((i, [*place[k, i], c - a, d - b, a, b]))
    sheet.save(f'{out}/{name}.webp', quality=86, alpha_quality=92, method=6)
    # Where the feet stand, and how many pixels one body unit is.
    meta = dict(w=w, h=h, x=w / 2, y=round(h * pic['ground'], 1), unit=round(w / pic['span'], 2), shots={k: [f for _, f in sorted(v)] for k, v in info.items()})
    json.dump(meta, open(f'{out}/{name}.json', 'w'), separators=(',', ':'))

    s = kit.bpy.context.scene
    s.render.resolution_percentage = 170
    kit.clear()
    m.build('idle', .1)
    kit.turn_all(-.42)
    bpy_floor = kit.bpy.data.objects['floor']
    bpy_floor.hide_render = True
    kit.shoot(f'/tmp/{name}_big.png')
    big = Image.open(f'/tmp/{name}_big.png').convert('RGBA')
    big = big.crop(big.getbbox())
    big.thumbnail((640, 640))
    big.save(f'{out}/{name}_big.webp', quality=88, alpha_quality=92, method=6)
    print(name, sheet.size, os.path.getsize(f'{out}/{name}.webp'))


if __name__ == '__main__':
    main(*sys.argv[1:3], **{k: float(v) if '.' in v else int(v) for k, v in (a.split('=') for a in sys.argv[3:])})
