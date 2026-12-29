"""Shared helpers: colour space, picture files, edges, resizing. Used by every tool in this folder."""
import json, os
from pathlib import Path
import cv2
import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ART = Path(os.environ.get('ART_SOURCE', './finktheartist'))
COCKPIT, HOSE = ART / 'cockpit-ui' / 'art', ART / 'rubber-hose-ui' / 'art'
OUT = Path(os.environ.get('ART_OUT', HERE.parent))
CLEAN, FULL, PHONE = OUT / 'work' / 'clean', OUT / 'work' / 'full', OUT / 'out'
CONTROLS = 'launch dial checklist lock mode alert tabs agent loading stepper input'.split()
PALETTE = json.loads((HERE.parent.parent / 'data' / 'colours.json').read_text())['tokens']

# ---- OKLab: equal steps look equal, so light and shadow survive a change of hue
_M1 = np.array([[0.4122214708, 0.5363325363, 0.0514459929], [0.2119034982, 0.6806995451, 0.1073969566], [0.0883024619, 0.2817188376, 0.6299787005]])
_M2 = np.array([[0.2104542553, 0.7936177850, -0.0040720468], [1.9779984951, -2.4285922050, 0.4505937099], [0.0259040371, 0.7827717662, -0.8086757660]])
_I1, _I2 = np.linalg.inv(_M1), np.linalg.inv(_M2)


def to_lab(rgb):
    lin = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
    return np.cbrt(lin @ _M1.T) @ _M2.T


def _lin(lab):
    return ((lab @ _I2.T) ** 3) @ _I1.T


def to_rgb(lab):
    """Back to sRGB. A colour the screen cannot show loses strength, never lightness or hue."""
    lin = _lin(lab)
    bad = (lin < -1e-4).any(-1) | (lin > 1.0001).any(-1)
    if bad.any():
        p = lab[bad].copy(); p[:, 0] = np.clip(p[:, 0], 0, 1); lo, hi = np.zeros(len(p)), np.ones(len(p))
        for _ in range(12):
            mid = (lo + hi) / 2; q = p.copy(); q[:, 1:] *= mid[:, None]; t = _lin(q)
            ok = ((t >= -1e-4) & (t <= 1.0001)).all(-1); lo, hi = np.where(ok, mid, lo), np.where(ok, hi, mid)
        p[:, 1:] *= lo[:, None]; lin[bad] = _lin(p)
    lin = np.clip(lin, 0, 1)
    return np.where(lin <= 0.0031308, lin * 12.92, 1.055 * lin ** (1 / 2.4) - 0.055)


def hex_rgb(h):
    h = h.lstrip('#'); return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])


def rgb_hex(c):
    return ''.join(f'{int(round(float(np.clip(v, 0, 1)) * 255)):02X}' for v in c)


def hex_lab(h):
    return to_lab(hex_rgb(h))


def lch(lab):
    return lab[..., 0], np.hypot(lab[..., 1], lab[..., 2]), np.degrees(np.arctan2(lab[..., 2], lab[..., 1])) % 360


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


# ---- pictures: floats 0 to 1, colour and alpha apart
def load(path):
    im = np.asarray(Image.open(path).convert('RGBA')).astype(np.float64) / 255
    return im[..., :3], im[..., 3]


def to_image(rgb, a=None):
    r = np.clip(np.rint(rgb * 255), 0, 255).astype(np.uint8)
    if a is None: return Image.fromarray(r, 'RGB')
    return Image.fromarray(np.dstack([r, np.clip(np.rint(a * 255), 0, 255).astype(np.uint8)]), 'RGBA')


def save_png(path, rgb, a=None):
    path = Path(path); path.parent.mkdir(parents=True, exist_ok=True); to_image(rgb, a).save(path, compress_level=1)


def save_webp(path, im, quality=86, alpha=90):
    path = Path(path); path.parent.mkdir(parents=True, exist_ok=True)
    im.save(path, 'WEBP', quality=quality, alpha_quality=alpha, method=6); return path.stat().st_size


def resize(rgb, a, w, h):
    """Smaller or larger with the colour weighted by alpha, so no dark or light rim appears at a cut edge."""
    size = (max(1, int(round(w))), max(1, int(round(h))))
    if size == (rgb.shape[1], rgb.shape[0]): return rgb, a
    mode = cv2.INTER_AREA if size[0] < rgb.shape[1] else cv2.INTER_CUBIC
    if a is None: return np.clip(cv2.resize(rgb, size, interpolation=mode), 0, 1), None
    pre = cv2.resize(np.dstack([rgb * a[..., None], a]), size, interpolation=mode); al = np.clip(pre[..., 3], 0, 1)
    return np.clip(pre[..., :3] / np.maximum(al, 1e-4)[..., None], 0, 1), al


def spread(rgb, a, steps=3):
    """Carry the colour of the piece a few pixels out under its transparent rim."""
    solid = (a > 0.6).astype(np.uint8)
    if solid.all(): return rgb
    dist, idx = cv2.distanceTransformWithLabels(1 - solid, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    ys, xs = np.nonzero(solid); order = np.zeros(idx.max() + 1, int); order[idx[ys, xs]] = np.arange(len(ys))
    near = order[idx]; out = rgb.copy(); m = solid == 0; out[m] = rgb[ys[near[m]], xs[near[m]]]; return out


def over(rgb, a, bg):
    bg = hex_rgb(bg) if isinstance(bg, str) else bg
    return rgb if a is None else rgb * a[..., None] + bg * (1 - a[..., None])
