"""python make.py silk shots 0 2 renders the first half of a buddy's pictures.
pack.py then puts them on one sheet for the app."""
import importlib
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit
import numpy as np
from PIL import Image, ImageFilter

LOOPS = {'walk': 16, 'idle': 20, 'listen': 20, 'air': 6, 'sleep': 10}
FACING = {'idle': -.42, 'listen': -.34, 'sleep': -.30}
FRONT = -math.radians(90 - 38)


def join(body, shade, ground, w, h, off=(0, .20)):
    """Puts the buddy on its shadow, which is kept light for white pages and ends
    before the edge of the picture."""
    soft = shade.getchannel('A').resize((w, h), Image.BICUBIC).filter(ImageFilter.GaussianBlur(h * .026))
    s = np.asarray(soft).astype(np.float32) / 255
    y, x = np.mgrid[0:h, 0:w]
    edge = np.clip(1.25 - 1.25 * np.sqrt(((x / w - .5) / .47) ** 2 + ((y / h - ground - off[0]) / off[1]) ** 2) ** 2.2, 0, 1)
    low = np.clip((h - 2 - y) / (h * .13), 0, 1)
    s *= edge * low * low * (3 - 2 * low) * .62
    s[s < .008] = 0
    out = Image.new('RGBA', (w, h), (30, 16, 6, 0))
    out.putalpha(Image.fromarray((s * 255 + .5).astype(np.uint8)))
    out.alpha_composite(body)
    return out


def main(name, out, part=0, parts=1, zoom=1.35, samples=36, only=''):
    out = os.path.join(out, name)
    os.makedirs(out, exist_ok=True)
    m = importlib.import_module(name)
    pic, facing = m.PIC, FACING | getattr(m, 'FACING', {})
    w, h = round(pic['w'] * zoom), round(pic['h'] * zoom)
    kit.scene(w, h, pic['span'], pic['ground'], samples)
    kit.floor()
    jobs = [(k, i, i / n, facing.get(k, 0)) for k, n in LOOPS.items() for i in range(n)]
    jobs += [('turn', i, 0, FRONT * (i + 1) / 4) for i in range(4)]
    jobs += [('big', 0, 0, facing['listen'])]
    if only:
        jobs = [j for j in jobs if j[0] == only]
    tmp = f'/tmp/{name}{part}.png'
    for k, i, t, yaw in jobs[part::parts]:
        kind = {'turn': 'walk', 'big': 'listen'}.get(k, k)
        kit.clear()
        kit.mood(kind)
        m.build(kind, t)
        if yaw:
            kit.turn_all(yaw)
        if k == 'big':
            kit.bpy.context.scene.render.resolution_percentage = 260
            kit.shoot(f'{out}/big.png')
            kit.bpy.context.scene.render.resolution_percentage = 100
            continue
        kit.shoot(tmp)
        if k == 'air':
            Image.open(tmp).convert('RGBA').save(f'{out}/{k}-{i:02}.png')
            continue
        body = Image.open(tmp).convert('RGBA')
        kit.shoot(tmp, shadow=True)
        join(body, Image.open(tmp).convert('RGBA'), pic['ground'], w, h, off=pic.get('shade', (0, .20))).save(f'{out}/{k}-{i:02}.png')
    # Where the feet stand, and how many pixels one body unit is.
    json.dump(dict(w=w, h=h, x=w / 2, y=round(h * pic['ground'], 1), unit=round(w / pic['span'], 2)), open(f'{out}/info.json', 'w'))
    print(name, part, len(jobs[part::parts]))


if __name__ == '__main__':
    a = [x for x in sys.argv[1:] if '=' not in x]
    main(a[0], a[1], *map(int, a[2:]), **{k: v if v.isalpha() else float(v) if '.' in v else int(v) for k, v in (x.split('=') for x in sys.argv[1:] if '=' in x)})
