"""python try.py silk out.png walk:0 walk:.25 idle:0 ... renders a strip to look at."""
import importlib
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit
from PIL import Image
from make import join

name, out, *poses = sys.argv[1:]
zoom = float(os.environ.get('ZOOM', 1.5))
m = importlib.import_module(name)
pic = m.PIC
W, H = round(pic['w'] * zoom), round(pic['h'] * zoom)
kit.scene(W, H, pic['span'], pic['ground'], int(os.environ.get('SAMPLES', 48)))
kit.floor()
shots = []
for p in poses:
    kind, t, *yaw = p.split(':')
    t0 = time.time()
    kit.clear()
    kit.mood(kind)
    m.build(kind, float(t))
    if yaw:
        kit.turn_all(float(yaw[0]))
    t1 = time.time()
    kit.shoot('/tmp/try_%s.png' % name)
    body = Image.open('/tmp/try_%s.png' % name).convert('RGBA')
    kit.shoot('/tmp/try_%s.png' % name, shadow=True)
    print(p, 'build %.1f render %.1f' % (t1 - t0, time.time() - t1), flush=True)
    shots.append(join(body, Image.open('/tmp/try_%s.png' % name).convert('RGBA'), pic['ground'], W, H, high=kind == 'air', off=pic.get('shade', (0, .20))))
sheet = Image.new('RGBA', (W * len(shots), H * 2))
for y, c in enumerate(((11, 10, 15, 255), (250, 247, 240, 255))):
    for i, s in enumerate(shots):
        bg = Image.new('RGBA', (W, H), c)
        bg.alpha_composite(s)
        sheet.paste(bg, (i * W, y * H))
sheet.convert('RGB').save(out)
