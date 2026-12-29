"""unletter.py : finds the painted words, paints them over from the neighbouring paint, and writes labels.json.

Reads the original artwork, writes work/clean/<set>/<piece>.png and out/labels.json. Each row of WORDS gives a search
zone that is a little larger than the word; the word itself, its underline and its exact rectangle are found in the pixels.
"""
import json, sys
import cv2
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.linalg import spsolve
from common import CLEAN, COCKPIT, HOSE, OUT, PHONE, load, rgb_hex, save_png, smooth, to_lab, to_rgb

# piece, painted text, meaning in English, search zone x0 y0 x1 y1, alignment, role
WORDS = [
    ('launch/sheet', 'LAUNCH', 'Launch (panel name)', (138, 29, 268, 73), 'left', 'title'),
    ('launch/sheet', 'PNL-01', 'Panel 1', (1245, 27, 1361, 81), 'right', 'number'),
    ('launch/sheet', '発射', 'Launch, fire (stamp)', (128, 771, 219, 834), 'center', 'stamp'),
    ('dial/sheet', 'OUTPUT GAIN', 'Output gain (panel name)', (125, 23, 309, 61), 'left', 'title'),
    ('dial/sheet', 'PNL-14', 'Panel 14', (1270, 24, 1384, 77), 'right', 'number'),
    ('dial/sheet', '出力', 'Output, power (stamp)', (123, 757, 204, 816), 'center', 'stamp'),
    ('checklist/sheet', 'PRE-LAUNCH CHECK', 'Pre-launch check (panel name)', (106, 60, 373, 97), 'left', 'title'),
    ('checklist/sheet', 'PNL-08', 'Panel 8', (1285, 60, 1398, 114), 'right', 'number'),
    ('checklist/sheet', '点検', 'Inspection (stamp)', (107, 838, 181, 890), 'center', 'stamp'),
    ('lock/sheet', 'SAFETY LOCK', 'Safety lock (panel name)', (139, 42, 313, 79), 'left', 'title'),
    ('lock/sheet', 'PNL-03', 'Panel 3', (1237, 42, 1359, 80), 'right', 'number'),
    ('lock/sheet', '安全', 'Safety (stamp)', (139, 800, 226, 849), 'center', 'stamp'),
    ('mode/sheet', 'DRIVE MODE', 'Drive mode (panel name)', (128, 40, 317, 77), 'left', 'title'),
    ('mode/sheet', 'PNL-07', 'Panel 7', (1286, 21, 1413, 74), 'right', 'number'),
    ('mode/sheet', '駆動', 'Drive (stamp)', (123, 781, 213, 843), 'center', 'stamp'),
    ('alert/sheet', 'ALERT', 'Alert (panel name)', (118, 68, 234, 109), 'left', 'title'),
    ('alert/sheet', 'PNL-06', 'Panel 6', (1271, 72, 1393, 110), 'right', 'number'),
    ('alert/sheet', '警報', 'Alarm, warning (stamp)', (121, 779, 209, 830), 'center', 'stamp'),
    ('tabs/sheet', 'MONITOR SELECT', 'Monitor select (panel name)', (118, 34, 350, 69), 'left', 'title'),
    ('tabs/sheet', 'PNL-09', 'Panel 9', (1288, 21, 1411, 71), 'right', 'number'),
    ('tabs/sheet', '映像', 'Picture, video (stamp)', (117, 791, 203, 851), 'center', 'stamp'),
    ('loading/sheet', 'SYSTEM LOAD', 'System load (panel name)', (119, 40, 311, 73), 'left', 'title'),
    ('loading/sheet', 'PNL-05', 'Panel 5', (1366, 39, 1481, 74), 'right', 'number'),
    ('loading/sheet', '起動', 'Start up, boot (stamp)', (117, 344, 194, 389), 'center', 'stamp'),
    ('stepper/sheet', 'ACTIVE TIME', 'Active time (panel name)', (124, 40, 287, 72), 'left', 'title'),
    ('stepper/sheet', 'PNL-12', 'Panel 12', (1154, 21, 1265, 69), 'right', 'number'),
    ('stepper/sheet', '活動', 'Activity (stamp)', (101, 319, 171, 364), 'center', 'stamp'),
    ('input/sheet', 'CALLSIGN', 'Callsign, the name used on the radio (panel name)', (136, 30, 280, 66), 'left', 'title'),
    ('input/sheet', 'PNL-10', 'Panel 10', (1268, 42, 1369, 87), 'right', 'number'),
    ('input/sheet', '識別', 'Identification (stamp)', (109, 343, 187, 393), 'center', 'stamp'),
    ('agent/base', 'AGENT', 'Agent (panel name)', (145, 145, 305, 216), 'center', 'title'),
    ('agent/base', 'PNL-15', 'Panel 15', (1203, 145, 1368, 216), 'center', 'number'),
    ('launch/caution', 'CAUTION', 'Caution', (81, 37, 309, 119), 'center', 'plate'),
    ('launch/caution', '|', 'divider between the two words', (316, 33, 338, 120), 'center', 'divider'),
    ('launch/caution', '危険', 'Danger', (343, 43, 453, 109), 'center', 'plate'),
    ('dial/tag', 'PNL-14', 'Panel 14', (32, 34, 181, 98), 'left', 'number'),
    ('dial/pod', 'MIN', 'Minimum', (108, 379, 183, 425), 'center', 'scale'),
    ('dial/pod', 'MAX', 'Maximum', (454, 378, 532, 421), 'center', 'scale'),
    ('lock/lock', 'LOCK', 'Locked, held', (23, 273, 142, 332), 'center', 'side'),
    ('lock/lock', 'RELEASE', 'Released, let go', (547, 274, 733, 332), 'center', 'side'),
    ('lock/release', 'LOCK', 'Locked, held', (50, 271, 195, 333), 'center', 'side'),
    ('lock/release', 'RELEASE', 'Released, let go', (602, 274, 746, 332), 'center', 'side'),
    ('input/field', 'ID', 'Identifier, above the character count', (823, 95, 875, 143), 'center', 'caption'),
    ('hose/track-0', 'ON', 'On', (46, 36, 168, 112), 'left', 'state'),
    ('hose/track-1', 'OFF', 'Off', (366, 36, 514, 114), 'right', 'state'),
]
# a painted shadow edge that runs under a word: the paint on its left and on its right is filled apart
EDGES = {('dial/pod', 'MAX'): [(476.5, 350), (474.5, 362), (471, 375), (466, 391), (459.5, 409), (451, 424), (437, 441), (400, 470), (380, 350)]}
# the plate, the arrow tag and other small parts are the same file in several controls
SHARED = {'launch/caution': 'launch dial checklist lock alert loading stepper', 'dial/tag': 'dial mode tabs'}


def source(piece):
    return HOSE / (piece[5:] + '.webp') if piece.startswith('hose/') else COCKPIT / (piece + '.webp')


def find(L, zone, edge=0.10):
    """The word inside a zone: which way it differs from the paint, its parts, and its underline if it has one."""
    x0, y0, x1, y1 = zone; z = L[y0:y1, x0:x1]
    rim = np.concatenate([z[0], z[-1], z[:, 0], z[:, -1]]); paint = np.median(rim); d = z - paint
    d = d if (d > 0.16).sum() > (d < -0.16).sum() else -d
    n, lab, st, _ = cv2.connectedComponentsWithStats((d > edge).astype(np.uint8), connectivity=8); parts = []
    for i in range(1, n):
        x, y, w, h, area = st[i]
        if x == 0 or y == 0 or x + w == z.shape[1] or y + h == z.shape[0] or area < 9 or d[lab == i].max() < 0.2: continue
        parts.append((i, x + x0, y + y0, w, h))
    tall = max(p[4] for p in parts); line = [p for p in parts if p[3] > 5 * p[4] and p[4] < 0.45 * tall]; word = [p for p in parts if p not in line]
    box = lambda ps: [int(min(p[1] for p in ps)), int(min(p[2] for p in ps)), int(max(p[1] + p[3] for p in ps)), int(max(p[2] + p[4] for p in ps))]
    mask = np.zeros(L.shape, np.uint8); mask[y0:y1, x0:x1] = np.isin(lab, [p[0] for p in parts])
    return mask, box(word), box(line) if line else None


def membrane(img, hole, solid, tone):
    """Stretch the surrounding paint over a hole. Only paint is pulled in; ink lines beside the hole are left alone."""
    H, W = hole.shape; ids = -np.ones((H, W), int); ys, xs = np.nonzero(hole); ids[ys, xs] = np.arange(len(ys)); n = len(ys)
    diag, rows, cols, rhs = np.full(n, 1e-6), [], [], np.tile(tone * 1e-6, (n, 1))   # a pocket with no paint beside it takes the plate's tone
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        y, x = np.clip(ys + dy, 0, H - 1), np.clip(xs + dx, 0, W - 1); inside = hole[y, x] > 0; known = ~inside & (solid[y, x] > 0)
        k = np.nonzero(inside)[0]; diag[k] += 1; rows.append(k); cols.append(ids[y[k], x[k]])
        k = np.nonzero(known)[0]; diag[k] += 1; rhs[k] += img[y[k], x[k]]
    rows, cols = np.concatenate(rows), np.concatenate(cols)
    A = coo_matrix((np.r_[-np.ones(len(rows)), diag], (np.r_[rows, np.arange(n)], np.r_[cols, np.arange(n)])), shape=(n, n)).tocsc()
    out = img.copy(); out[ys, xs] = np.column_stack([spsolve(A, rhs[:, c]) for c in range(img.shape[2])]); return out


def soft_mean(img, ok, s):
    w = cv2.GaussianBlur(ok.astype(np.float64), (0, 0), s); return cv2.GaussianBlur(img * ok[..., None], (0, 0), s) / np.maximum(w, 1e-6)[..., None]


def grow(mask):
    """The word with its soft rim, the small gaps inside and between its letters included."""
    e = lambda n: cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (n, n))
    return cv2.dilate(cv2.morphologyEx(cv2.copyMakeBorder(mask, 20, 20, 20, 20, cv2.BORDER_CONSTANT), cv2.MORPH_CLOSE, e(15))[20:-20, 20:-20], e(11))


def cover(lab, mask, zone, seed, side=None):
    """Paint over one word: the smooth colour comes from its rim, the brush texture from clean paint nearby.
    side limits the work to one side of a painted shadow edge that runs under the word."""
    pad = 26; x0, y0, x1, y1 = zone; H, W = mask.shape; X0, Y0, X1, Y1 = max(0, x0 - pad), max(0, y0 - pad), min(W, x1 + pad), min(H, y1 + pad)
    p = lab[Y0:Y1, X0:X1].copy(); m = mask[Y0:Y1, X0:X1]; near = np.ones(m.shape, bool) if side is None else side[Y0:Y1, X0:X1] > 0.5
    hole = grow(m) * near.astype(np.uint8)
    ring = (cv2.dilate(hole, np.ones((9, 9), np.uint8)) - hole) * near; tone = np.median(p[ring > 0], axis=0)
    paint = (np.abs(p - tone) < (0.09, 0.05, 0.05)).all(-1)   # the plate itself, without ink, chips, screws or highlights
    paint = cv2.erode(paint.astype(np.uint8), np.ones((3, 3), np.uint8)) if paint.mean() > 0.3 else paint.astype(np.uint8)
    n, lines, st, _ = cv2.connectedComponentsWithStats(((p[..., 0] < 0.2) & (m == 0)).astype(np.uint8), connectivity=8)
    for i in range(1, n):   # an ink line that only passes by stays; a dark speck of the word itself goes
        if tone[0] > 0.24 and ((lines == i) & (hole == 0)).sum() > 40: hole[lines == i] = 0
    ok = (paint > 0) & (hole == 0) & near; calm = soft_mean(p, ok, 3); calm = np.where(ok[..., None], calm, p)
    filled = membrane(calm, hole, ok, tone)
    grain = np.clip(p - soft_mean(p, ok, 3), (-0.03, -0.01, -0.01), (0.03, 0.01, 0.01)) * ok[..., None]; clear = cv2.erode(ok.astype(np.uint8), np.ones((3, 3), np.uint8))
    ys, xs = np.nonzero(hole); best, src = -1, None; rng = np.random.default_rng(seed)
    for _ in range(400):   # move the hole about until most of it lies on clean paint, and borrow the grain from there
        dy, dx = int(rng.integers(-pad, pad + 1)), int(rng.integers(-3 * pad, 3 * pad + 1)); y, x = ys + dy, xs + dx
        inside = (y >= 0) & (y < p.shape[0]) & (x >= 0) & (x < p.shape[1]); s = clear[y[inside], x[inside]].sum() / len(ys)
        if s > best: best, src = s, (dy, dx, inside)
    dy, dx, inside = src; g = np.zeros((len(ys), 3)); g[inside] = grain[ys[inside] + dy, xs[inside] + dx] * clear[ys[inside] + dy, xs[inside] + dx][:, None]
    filled[ys, xs] += g
    soft = np.minimum(cv2.GaussianBlur(hole.astype(np.float64), (0, 0), 0.8) * 1.0, 1); soft = np.where(hole > 0, np.maximum(soft, 0.5), 0)
    soft[cv2.erode(hole, np.ones((3, 3), np.uint8)) > 0] = 1
    out = lab.copy(); out[Y0:Y1, X0:X1] = p * (1 - soft[..., None]) + filled * soft[..., None]; return out


def room(lab, box, limit=(150, 26)):
    """How far a longer translation may grow from the old word before it meets ink, a screw, a chip or an edge."""
    x0, y0, x1, y1 = box; tone = np.median(lab[y0:y1, x0:x1].reshape(-1, 3), axis=0)
    bad = (np.abs(lab - tone) > (0.075, 0.05, 0.05)).any(-1); H, W = bad.shape; b = [x0, y0, x1, y1]; stop = [False] * 4; lim = [x0 - limit[0], y0 - limit[1], x1 + limit[0], y1 + limit[1]]
    while not all(stop):
        for k in range(4):
            if stop[k]: continue
            t = list(b); t[k] += -1 if k < 2 else 1
            if not (0 <= t[0] and 0 <= t[1] and t[2] <= W and t[3] <= H) or t[k] == lim[k]: stop[k] = True; continue
            strip = {0: bad[t[1]:t[3], t[0]], 1: bad[t[1], t[0]:t[2]], 2: bad[t[1]:t[3], t[2] - 1], 3: bad[t[3] - 1, t[0]:t[2]]}[k]
            if strip.sum() > 1: stop[k] = True
            else: b = t
    m = 5; return [min(b[0] + m, x0), min(b[1] + m, y0), max(b[2] - m, x1), max(b[3] - m, y1)]


def work(piece):
    rgb, a = load(source(piece)); lab = to_lab(rgb); rows = []; L0 = lab[..., 0].copy()
    todo = [w for w in WORDS if w[0] == piece]; found = []
    for w in todo:
        mask, box, line = find(L0, w[3]); seen = mask > 0; col = np.median(lab[cv2.erode(mask, np.ones((3, 3), np.uint8)) > 0], axis=0); found.append((w, mask, box, line, col))
    for k, (w, mask, box, line, col) in enumerate(found):
        edge = EDGES.get((piece, w[1]))
        if edge is None: lab = cover(lab, mask, w[3], k + 1); continue
        big = np.zeros((lab.shape[0] * 4, lab.shape[1] * 4), np.uint8); cv2.fillPoly(big, [np.rint(np.array(edge) * 4).astype(np.int32)], 1)
        left = cv2.resize(big.astype(np.float64), (lab.shape[1], lab.shape[0]), interpolation=cv2.INTER_AREA)
        one, two = cover(lab, mask, w[3], k + 1, left), cover(lab, mask, w[3], k + 2, 1 - left)
        hole = grow(mask) > 0; t = cv2.GaussianBlur(left, (0, 0), 0.6)[..., None]; rim = hole & (t[..., 0] > 0.02) & (t[..., 0] < 0.98)
        lab = np.where(hole[..., None], np.where(left[..., None] > 0.5, one, two), lab)
        inn, out = [np.median(q[(cv2.erode(((left > 0.5) == s).astype(np.uint8), np.ones((7, 7), np.uint8)) > 0) & hole], axis=0) for q, s in ((one, True), (two, False))]
        lab[rim] = (inn * t + out * (1 - t))[rim]   # the edge itself, softened over a pixel
    for w, mask, box, line, col in found:
        x0, y0, x1, y1 = box; r = room(lab, box) if w[5] != 'divider' else list(box); size = [rgb.shape[1], rgb.shape[0]]
        rows.append(dict(control='toggle' if piece.startswith('hose/') else piece.split('/')[0], piece=piece, size=size, role=w[5], text=w[1], meaning=w[2],
                         rect=[x0, y0, x1 - x0, y1 - y0], room=[r[0], r[1], r[2] - r[0], r[3] - r[1]], rotation=0, align=w[4],
                         letter_height=int(round((y1 - y0) * (0.72 if any(ord(c) > 0x2E80 for c in w[1]) else 1))), painted_colour=rgb_hex(to_rgb(col)),
                         underline=[line[0], line[1], line[2] - line[0], line[3] - line[1]] if line else None))
    save_png(CLEAN / (piece + '.png'), to_rgb(lab), a); return rows


if __name__ == '__main__':
    from concurrent.futures import ProcessPoolExecutor
    pieces = list(dict.fromkeys(w[0] for w in WORDS)); pieces = [p for p in pieces if len(sys.argv) < 2 or p in sys.argv[1:]]
    with ProcessPoolExecutor(4) as pool: rows = [r for rs in pool.map(work, pieces) for r in rs]
    for r in rows: print(f"{r['piece']:16s} {r['text']:18s} rect {r['rect']} room {r['room']} line {r['underline']} {r['painted_colour']}")
    if len(sys.argv) < 2:
        PHONE.mkdir(parents=True, exist_ok=True); (OUT / 'work' / 'labels-found.json').write_text(json.dumps(rows, ensure_ascii=False, indent=1))
        print(len(rows), 'words painted over in', len(pieces), 'pieces')
