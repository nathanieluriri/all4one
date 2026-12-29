"""clips.py : the four turning holograms become strips of 48 drawings, twelve for each second.

A drawing keeps only how bright it is. The app turns that into alpha and gives it the colour of the state, white where
it is brightest: a picture with real alpha would be ten times as large.
"""
import cv2
import numpy as np
from PIL import Image
from common import COCKPIT, save_webp

FRAMES, COLS, SCALE = 48, 12, .56   # of the clip's 596 x 660, that is twice the size it is shown at
START = {'work': 4}   # it stands still for a moment first, which would show in a loop


def frames(name):
    c = cv2.VideoCapture(str(COCKPIT / 'agent' / f'{name}.mp4')); all = []
    while True:
        ok, f = c.read()
        if not ok: break
        all.append(f.astype(np.float32) / 255)
    a = START.get(name, 0); return [all[min(len(all) - 1, round(a + i * (len(all) - a) / FRAMES))] for i in range(FRAMES)]


def strip(name, out):
    """Writes the strip and says where a drawing lies in the clip, in parts of it."""
    fs = frames(name); top = np.max(fs, axis=0)[..., 1]; h, w = top.shape; ys, xs = np.nonzero(cv2.GaussianBlur(top, (0, 0), 2) > .07)
    x0, y0, x1, y1 = max(0, xs.min() - 6), max(0, ys.min() - 6), min(w, xs.max() + 7), min(h, ys.max() + 7)
    cw, ch = round((x1 - x0) * SCALE), round((y1 - y0) * SCALE); rows = -(-FRAMES // COLS); sheet = np.zeros((rows * ch, COLS * cw), np.float32)
    for i, f in enumerate(fs):
        s = cv2.resize(f[y0:y1, x0:x1], (cw, ch), interpolation=cv2.INTER_AREA); v = np.clip((s[..., 1] - .045) / .9, 0, 1)
        v = cv2.addWeighted(v, 1.35, cv2.GaussianBlur(v, (0, 0), 1.1), -.35, 0).clip(0, 1); v[v < .02] = 0   # the video softened its lines
        r, c = divmod(i, COLS); sheet[r * ch:(r + 1) * ch, c * cw:(c + 1) * cw] = v
    size = save_webp(out, Image.fromarray(np.rint(sheet * 255).astype(np.uint8), 'L').convert('RGB'), 74)
    return dict(size=[round((x1 - x0) * SCALE), ch], frames=FRAMES, cols=COLS, box=[round(float(v), 4) for v in (x0 / w, y0 / h, (x1 - x0) / w, (y1 - y0) / h)]), size


if __name__ == '__main__':
    import sys
    for n in sys.argv[1:] or ['idle', 'think', 'work', 'done']: print(n, strip(n, f'/tmp/{n}.webp'))
