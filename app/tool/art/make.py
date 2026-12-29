"""make.py : the painted art of the cartoon and cockpit families, from the originals to app/assets/motion.

    tool/art/make.sh /path/to/originals          all of it, in about two minutes

letters.py paints over what is written, recolour.py gives it our colours, clips.py turns the holograms into strips, and
this file cuts clean edges, scales to the size shown, and writes one list per family: art.json.
"""
import json, os, subprocess, sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
import cv2
import numpy as np
from PIL import Image
from clips import strip
from common import CLEAN, COCKPIT, FULL, HOSE, WORK, hex_rgb, load, resize, save_webp, smooth, spread, to_image, to_lab
from recolour import ROLES, clean_cut, ink_rim, to_rgb

APP = Path(__file__).resolve().parents[2]; OUT = APP / 'assets' / 'motion'

# ---------------------------------------------------------------- cartoon: every number as in the original's own files
# picture: its anchor there, in parts of it
CARTOON = {
    'bop-0': (.5, 1), 'bop-1': (.5, 1), 'bop-2': (.5, 1), 'bird-0': (.5, .5), 'bird-1': (.5, .5), 'spark': (.5, .5),
    'track-0': (.5, .5), 'track-1': (.5, .5), 'bulb-0': (.5, 1), 'bulb-1': (.5, 1), 'trombone': (.5, 1), 'note': (.5, .5),
    'box-0': (.5, 1), 'box-1': (.5, 1), 'check': (.5, .5), 'puff': (.5, .5), 'radio-0': (.5, 1), 'radio-1': (.5, 1), 'pen': (.06, .985),
    'tab-0': (.5, 1), 'tab-1': (.5, 1), 'thermo-0': (.5, .5), 'thermo-1': (.5, .5), 'drop': (.5, .5), 'star-0': (.5, 1), 'star-1': (.5, 1),
    'toaster-0': (.5, 1), 'toaster-1': (.5, 1), 'toast': (.5, .5), 'balloon': (.5, .5),
    'palm': (.42, .9), 'glove': (.42, .9), 'fist': (.47, .9), 'knuckle': (.42, .9), 'shoe': (.269, .122)}
DYED = 'bop-0 bop-1 bop-2 track-0 track-1 thermo-0 thermo-1 toaster-0 toaster-1 tab-0 box-0 box-1 radio-0 star-0 spark'.split()   # these take the colour of the role
OWN = {'box-0', 'box-1', 'radio-0', 'tab-0', 'bop-2', 'toaster-0', 'toaster-1'}   # amber so near to their cream that a tint is not good enough
CARTOON_SLOTS = {   # places to write that were empty in the original: box in parts of the picture, turn, letter height in parts of its height
    'tab-0': [dict(key='label', box=[.06, .42, .88, .52], size=.29)], 'tab-1': [dict(key='label', box=[.08, .30, .84, .56], size=.34)],
    'toast': [dict(key='message', box=[.14, .20, .72, .60], size=.28, turn=-.05, lines=2)], 'balloon': [dict(key='hint', box=[.13, .16, .74, .52], size=.25, turn=-.04, lines=3)]}
SPOTS = {   # where things are, in parts of the picture
    'trombone': dict(top=[.88, .8025], low=[.876, .936], bell=[.84, .2], cheek=[.28, .66], mouth=[.36, .585, .285, .2]),
    'thermo-0': dict(tube=[.292, .375, .665, .28], head=[.155, .5]), 'thermo-1': dict(tube=[.292, .375, .665, .28], head=[.155, .5]),
    'toaster-0': dict(slot=[.456, .118]), 'toaster-1': dict(slot=[.456, .118]), 'shoe': dict(hole=[.269, .122, .132, .034])}
HANDS = ['palm', 'glove', 'fist', 'knuckle', 'shoe']
CARTOON_CONTROLS = {
    'button': ['bop-0', 'bop-1', 'bop-2', 'bird-0', 'bird-1', 'spark', 'palm', 'fist'], 'toggle': ['track-0', 'track-1', 'bulb-0', 'bulb-1', 'fist'], 'slider': ['trombone', 'note', 'fist', 'shoe'],
    'checkbox': ['box-0', 'box-1', 'check', 'puff', 'knuckle', 'fist', 'shoe'], 'radio': ['radio-0', 'radio-1'], 'input': ['pen', 'palm'], 'tabs': ['tab-0', 'tab-1', 'puff', 'fist', 'shoe'],
    'progress': ['thermo-0', 'thermo-1', 'drop', 'puff', 'glove', 'fist'], 'rating': ['star-0', 'star-1', 'fist', 'shoe'], 'toast': ['toaster-0', 'toaster-1', 'toast', 'fist', 'palm'],
    'tooltip': ['bird-0', 'bird-1', 'balloon']}

# ---------------------------------------------------------------- cockpit
# picture: file, width in the app. 1080 is a phone 360 wide at three pixels a point; what may stand alone keeps more
WIDE = 1080
PIECES = {f'{c}-sheet': (f'{c}/sheet', 1048) for c in 'launch dial checklist lock mode alert tabs loading stepper input'.split()}
PIECES |= {f'{c}-cutin': (f'{c}/cutin', WIDE) for c in 'launch dial checklist lock mode alert tabs agent loading stepper input'.split()}
PIECES |= {'agent-base': ('agent/base', 940), 'launch-splash': ('launch/splash', WIDE), 'crt': ('launch/crt', 640), 'caution': ('launch/caution', 360), 'tri': ('dial/tri', 190), 'tag': ('dial/tag', 220), 'tile': ('tabs/tile', 480),
           'launch-open': ('launch/open', 500), 'launch-shut': ('launch/shut', 500), 'launch-cap': ('launch/open', 200), 'launch-strip': ('launch/strip', 640), 'dial-pod': ('dial/pod', 560), 'dial-cap': ('dial/cap', 200),
           'checklist-block': ('checklist/block', 600), 'lock-lock': ('lock/lock', 620), 'lock-release': ('lock/release', 620), 'mode-keys': ('mode/keys', 819), 'mode-hazard': ('mode/hazard', 240),
           'alert-panel': ('alert/panel', 960), 'tabs-monitor': ('tabs/tabs', 565), 'loading-gauge': ('loading/gauge', 738), 'stepper-buttons': ('stepper/stepper', 631), 'stepper-strip': ('stepper/lamps', 600), 'input-field': ('input/field', 960)}
RED = ['launch/sheet', 'launch/open', 'launch/caution', 'tabs/tile', 'alert/sheet']   # painted red there, the colour of the role here
AMBER_CUTINS = 'dial checklist mode tabs agent loading stepper input'.split()
KEYS = {'LAUNCH': 'launch', 'OUTPUT GAIN': 'dial', 'PRE-LAUNCH CHECK': 'checklist', 'SAFETY LOCK': 'lock', 'DRIVE MODE': 'mode', 'ALERT': 'alert', 'MONITOR SELECT': 'tabs', 'SYSTEM LOAD': 'loading', 'ACTIVE TIME': 'stepper', 'CALLSIGN': 'input',
        'AGENT': 'agent', 'CAUTION': 'caution', '危険': 'danger', '|': 'divider', 'MIN': 'least', 'MAX': 'most', 'LOCK': 'left', 'RELEASE': 'right', 'ID': 'count', 'ON': 'on', 'OFF': 'off'}


def row(xs, y, w, h, count=None): return [[round(x, 4), y, w, h] for x in xs]


CRT = dict(glass=[.1614, .2085, .614, .582])
LAMPX = [183, 260, 341, 420, 500, 580, 659, 738, 820, 899]
PODLAMPS = [[110, 293], [117, 230], [142, 167], [189, 114], [250, 78], [322, 65], [391, 79], [455, 113], [496, 168], [519, 230], [527, 292]]
COCKPIT_SPOTS = {   # rectangles in parts of the picture: screens, caps and lamps
    'crt': CRT, 'tile': dict(glass=[.157, .193, .328, .414], lamp=[.605, .125]),
    'launch-open': dict(guard=[.18, 0, .64, .31], press=[.2, .36, .6, .47]), 'launch-shut': dict(guard=[.12, .06, .76, .86]),
    'launch-strip': dict(lamps=row([x / 1068 - .0515 / 2 for x in LAMPX], .335, .0515, .39)), 'stepper-strip': dict(lamps=row([.1435 + i * .07477 for i in range(10)], .268, .0516, .443)),
    'dial-pod': dict(knob=[.271, .257, .463, .479], cap=[.3439, .3324, .3172, .3281], lamps=[[round(x / 631, 4), round(y / 610, 4)] for x, y in PODLAMPS], lamp=.061),
    'checklist-block': dict(rows=[[.125, y, .71, .164] for y in (.132, .319, .506, .692)], keys=[[.1506, y + .0066, .1463, .1443] for y in (.132, .319, .506, .692)], labels=[[.34, round(.165 + y / 254 * .672, 4), .468, .1111] for y in (0, 71, 141.5, 211.5)]),
    'mode-keys': dict(keys=[[x, .435, .162, .455] for x in (.17, .355, .538, .723)], lamps=[[x, .208] for x in (.251, .436, .619, .804)], lamp=.066),
    'alert-panel': dict(glass=[.2626, .162, .606, .398], lamps=[[.101, y, .0825, .17] for y in (.113, .358, .611)], button=[.227, .699, .682, .132]),
    'tabs-monitor': dict(glass=[.1735, .295, .595, .477], keys=[[x, .021, .147, .123] for x in (.219, .421, .609)]),
    'loading-gauge': dict(bar=[.1179, .31, .58, .313], number=[.7466, .3596, .149, .2836]),
    'stepper-buttons': dict(glass=[.317, .30, .38, .404], less=[.133, .32, .146, .355], more=[.741, .32, .146, .355]),
    'input-field': dict(glass=[.0962, .36, .6794, .282], count=[.8126, .484, .0942, .14]),
    'agent-base': dict(glass=[.3138, .405, .416, .2856], lamps=[[x, .55] for x in (.1037, .1688, .2346)], lamp=.044, button=[.803, .415, .096, .285])}
A = lambda x, y, w, r: [round(v, 4) for v in (x, y, w, w * r)]   # left, top, width, height for its width; all in parts of the stage's width


def stage(high, *parts): return dict(size=[1000, high], parts={n: [x * 10, y * high / 100, w * 10] for n, x, y, w in parts})


STAGES = {   # the original's page: 1000 wide; left, top and width of each part on it, from the back to the front
    'launch': stage(660, ('launch-sheet', 1.5, 4.5, 97), ('crt', 6, 14, 44), ('launch-strip', 6.5, 73.5, 50), ('caution', 62.5, 74.5, 27), ('launch-open', 60, 8.5, 30), ('launch-cutin', 0, 15, 100)),
    'dial': stage(660, ('dial-sheet', 1.5, 5.3, 97), ('crt', 42.5, 12.9, 52.5), ('tag', 30.5, 14.6, 11.5), ('tri', 6.4, 14.6, 7.6), ('caution', 11.5, 69, 25), ('dial-pod', 9, 21.5, 31), ('dial-cutin', 0, 15, 100)),
    'checklist': stage(660, ('checklist-sheet', 1.5, 2.6, 97), ('crt', 53.5, 16, 40), ('tri', 55, 71.5, 8.4), ('caution', 65.5, 72, 25), ('checklist-block', 6, 13.5, 45), ('checklist-cutin', 0, 15, 100)),
    'lock': stage(660, ('lock-sheet', 1.5, 5, 97), ('crt', 48.5, 17.5, 42), ('tri', 50.5, 76.5, 7.6), ('caution', 60, 77, 23), ('lock-lock', 12.5, 22, 33), ('lock-cutin', 0, 14, 100)),
    'mode': stage(660, ('mode-sheet', 1.5, 5, 97), ('crt', 52.5, 19, 39), ('tag', 9, 26, 12), ('mode-hazard', 24, 26.6, 19), ('mode-keys', 6.5, 43, 45), ('mode-cutin', 0, 13, 100)),
    'alert': stage(660, ('alert-sheet', 1.5, 3.2, 97), ('tri', 57, 70, 7), ('caution', 66, 70.5, 19), ('alert-panel', 15, 19, 70), ('alert-cutin', 0, 14, 100)),
    'tabs': stage(660, ('tabs-sheet', 1.5, 4, 97), ('tile', 57, 24, 32), ('tag', 58.5, 60, 12), ('tri', 74, 59, 7.6), ('tabs-monitor', 7.5, 13.5, 46), ('tabs-cutin', 0, 13, 100)),
    'agent': stage(820, ('agent-idle', 27.75, 2.2, 46.7), ('agent-base', 7, 60.5, 86), ('agent-cutin', 0, 14, 100)),
    'loading': stage(380, ('loading-sheet', 1.5, 11, 97), ('loading-gauge', 6, 15.5, 54), ('tri', 62.5, 37, 8.4), ('caution', 71.5, 38, 22.5), ('loading-cutin', 0, 20, 100)),
    'stepper': stage(380, ('stepper-sheet', 1.5, 14, 97), ('stepper-strip', 40.5, 28, 46), ('tri', 45, 52, 7.4), ('caution', 54.5, 53, 20), ('stepper-buttons', 7.5, 26.5, 29), ('stepper-cutin', 0, 10, 100)),
    'input': stage(380, ('input-sheet', 1.5, 11.6, 97), ('tile', 70, 30.5, 21.5), ('input-field', 5, 26, 63), ('input-cutin', 0, 9, 100))}
MORE = {'launch': ['launch-shut', 'launch-cap', 'launch-splash'], 'dial': ['dial-cap'], 'lock': ['lock-release'], 'agent': ['agent-think', 'agent-work', 'agent-done']}


def slots(found, piece, size):
    out = []
    for r in found:
        if r['piece'] != piece: continue
        w, h = size; box = lambda b: [round(v, 4) for v in (b[0] / w, b[1] / h, b[2] / w, b[3] / h)]; text = r['text']
        key = KEYS.get(text) or ('number' if r['role'] == 'number' else 'stamp')
        s = dict(key=key, was=text, box=box(r['rect']), room=box(r['room']), size=round(r['letter_height'] / h, 4), color=r['painted_colour'], align=r['align'], turn=-.07 if piece.startswith('hose/') else 0)
        if r['underline']: s['line'] = box(r['underline'])
        out.append(s)
    return out


def matrix(a, b, alpha):
    """The colour matrix that comes closest to turning picture a into b. Ink and cream count for more, because an eye sees them drift first."""
    x = a.reshape(-1, 3); ink, cream = (np.linalg.norm(x - c, axis=1) < r for c, r in (((.145, .114, .086), .12), ((.98, .90, .78), .16)))
    w = (alpha.ravel() * (1 + 3 * ink + 2 * cream))[:, None]; m = np.linalg.lstsq(np.c_[x, np.ones(len(x))] * w, b.reshape(-1, 3) * w, rcond=None)[0].T
    off = np.abs(to_lab(np.clip(np.c_[x, np.ones(len(x))] @ m.T, 0, 1)) - to_lab(b.reshape(-1, 3))).sum(-1); return [round(float(v), 4) for v in m.ravel()], float(np.average(off, weights=alpha.ravel()))


def lone(a):
    """Faint dust round a piece would show in its sticker edge: what hangs on nothing solid goes."""
    solid = cv2.dilate((a > .5).astype(np.uint8), np.ones((5, 5), np.uint8)); return np.where(solid > 0, np.clip((a - .06) / .94, 0, 1), 0)


def cartoon(name):
    rgb, a = load(FULL / 'hose' / f'{name}.png'); a = lone(a); h, w = a.shape; pic = dict(size=[w, h], anchor=list(CARTOON[name]))
    rgb = spread(rgb, a); total = save_webp(OUT / 'cartoon' / f'{name}.webp', to_image(rgb, a), 88, 88)
    if name in DYED:
        for role in ('listen', 'danger') if not name.startswith(('star', 'spark')) else ('read', 'danger'):
            other = load(FULL / 'hose' / f'{name}-{role}.png')[0]
            if role == 'listen' and name in OWN: total += save_webp(OUT / 'cartoon' / f'{name}-{role}.webp', to_image(spread(other, a), a), 88, 88); pic.setdefault('own', []).append(role)
            else: pic.setdefault('tint', {})[role], off = matrix(rgb, other, a)
    if name.startswith(('star', 'spark')) and name in DYED: pic['base'] = 'listen'
    return name, pic, total


def button():
    """Where the red button lies in the painting of the open guard: its middle and radius, with half of its ink line."""
    lab = to_lab(load(COCKPIT / 'launch' / 'open.webp')[0]); m = (lab[..., 1] > .12) & (lab[..., 2] < .5 * lab[..., 1] + .06); m[:430] = False
    m = cv2.morphologyEx(m.astype(np.uint8), cv2.MORPH_OPEN, np.ones((9, 9), np.uint8)); line = max(cv2.findContours(m, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)[0], key=cv2.contourArea)
    (x, y), r = cv2.minEnclosingCircle(line); return x, y, r + 5


def round_cut(rgb, x, y, r):
    """A round piece, cut out with a small margin."""
    v, u = np.mgrid[0:rgb.shape[0], 0:rgb.shape[1]]; a = np.clip(r - np.hypot(u - x + .5, v - y + .5), 0, 1); n = int(r) + 2; s = slice(int(y) - n, int(y) + n), slice(int(x) - n, int(x) + n)
    s = slice(max(0, s[0].start), s[0].stop), slice(max(0, s[1].start), s[1].stop); return rgb[s], a[s]


def changed(a, b, alpha, one):
    """What differs between two roles: its box and a soft mask of it."""
    m = (np.abs(to_lab(a) - to_lab(b)).sum(-1) > .035) & (alpha > .05); m = cv2.dilate(cv2.morphologyEx(m.astype(np.uint8), cv2.MORPH_OPEN, np.ones((2, 2), np.uint8)), np.ones((7, 7), np.uint8))
    if one: n, ids, st, _ = cv2.connectedComponentsWithStats(m); m = (ids == 1 + np.argmax(st[1:, 4])).astype(np.uint8)
    ys, xs = np.nonzero(m); return (max(0, xs.min() - 2), max(0, ys.min() - 2), min(a.shape[1], xs.max() + 3), min(a.shape[0], ys.max() + 3)), cv2.GaussianBlur(m.astype(np.float64), (0, 0), 1)


def cockpit(name):
    piece, wide = PIECES[name]; cut = name.endswith('cutin'); src = FULL / 'cockpit' / (piece + ('-1' if name == 'launch-shut' else '') + '.png')
    def ready(path):
        rgb, a = load(path)
        if cut: a = None
        elif name.endswith('-cap'): rgb, a = round_cut(rgb, *button()) if name == 'launch-cap' else round_cut(rgb, rgb.shape[1] / 2, rgb.shape[0] / 2, rgb.shape[1] / 2)
        else: rgb, a = clean_cut(rgb, a); rgb = to_rgb(ink_rim(to_lab(rgb), a))
        full = rgb.shape[1], rgb.shape[0]; return (*resize(rgb, a, min(wide, full[0]), full[1] * min(wide, full[0]) / full[0]), full)
    rgb, a, full = ready(src); q = 86 if cut else 90; total = save_webp(OUT / 'cockpit' / f'{name}.webp', to_image(rgb, a), q, 85); pic = dict(size=list(full), anchor=[0, 0])
    if piece in RED:
        for role, was in (('listen', 'amber'), ('danger', 'danger')):
            other = ready(FULL / 'cockpit' / f'{piece}-{was}.png')[0]; (x0, y0, x1, y1), m = changed(rgb, other, a, piece == 'launch/open'); h, w = a.shape; s = slice(y0, y1), slice(x0, x1)
            total += save_webp(OUT / 'cockpit' / f'{name}-{role}.webp', to_image(other[s], (m * a)[s]), 86, 80); pic.setdefault('patch', {})[role] = [round(float(v), 4) for v in (x0 / w, y0 / h, (x1 - x0) / w, (y1 - y0) / h)]
    if cut and piece.split('/')[0] in AMBER_CUTINS: total += save_webp(OUT / 'cockpit' / f'{name}-listen.webp', to_image(ready(FULL / 'cockpit' / f'{piece}-amber.png')[0]), q); pic['own'] = ['listen']
    return name, pic, total


def clip(name):
    info, total = strip(name, OUT / 'cockpit' / f'agent-{name}.webp'); return f'agent-{name}', dict(size=[596, 660], anchor=[0, 0], strip=info), total


def run(tool, *args): subprocess.run([sys.executable, str(Path(__file__).with_name(tool)), *args], check=True, stdout=subprocess.DEVNULL)


def paint(args): run('recolour.py', *args)


def write(family, pictures, controls):
    dump = lambda v: json.dumps(v, ensure_ascii=False, separators=(',', ':')); (OUT / family / 'art.json').write_text('{"pictures":{\n' + ',\n'.join(f'{dump(k)}:{dump(v)}' for k, v in pictures.items()) + '\n},"controls":{\n' + ',\n'.join(f'{dump(k)}:{dump(v)}' for k, v in controls.items()) + '\n}}\n')


def main():
    os.environ.setdefault('OMP_NUM_THREADS', '1'); cv2.setNumThreads(1)
    for f in ('cartoon', 'cockpit'):
        (OUT / f).mkdir(parents=True, exist_ok=True)
        for old in (OUT / f).glob('*'): old.unlink()
    jobs = [p + (':cover=1' if p == 'launch/shut' else '') for p, _ in PIECES.values()] + [f'{p}:red={r}' for p in RED for r in ('amber', 'danger')] + [f'{c}/cutin:role=amber' for c in AMBER_CUTINS]
    with ProcessPoolExecutor(4) as pool:
        if '--fast' not in sys.argv:
            run('letters.py'); list(pool.map(paint, [jobs[i::8] for i in range(8)] + [['hose']]))
        toon, steel, clips = pool.map(cartoon, CARTOON), pool.map(cockpit, PIECES), pool.map(clip, ('idle', 'think', 'work', 'done')); toon, steel = list(toon), list(steel) + list(clips)
    found = json.loads((WORK / 'labels-found.json').read_text()); pictures = {}
    for name, pic, _ in toon:
        s = slots(found, f'hose/{name}', pic['size']) + CARTOON_SLOTS.get(name, [])
        if s: pic['slots'] = s
        if name in SPOTS: pic['spots'] = SPOTS[name]
        pictures[name] = pic
    write('cartoon', pictures, {k: dict(pictures=v) for k, v in CARTOON_CONTROLS.items()}); pictures = {}
    x, y, r = button(); COCKPIT_SPOTS['launch-open']['cap'] = [round(float(v), 4) for v in ((int(x) - int(r) - 2) / 853, (int(y) - int(r) - 2) / 1076, (int(r) + 2) * 2 / 853, (int(r) + 2) * 2 / 1076)]
    for name, pic, _ in steel:
        s = slots(found, PIECES[name][0], pic['size']) if name in PIECES else []
        if s: pic['slots'] = s
        if name in COCKPIT_SPOTS: pic['spots'] = COCKPIT_SPOTS[name]
        pictures[name] = pic
    write('cockpit', pictures, {k: dict(pictures=[*v['parts'], *MORE.get(k, [])], stage=v['size'], parts=v['parts']) for k, v in STAGES.items()})
    for family, rows in (('cartoon', toon), ('cockpit', steel)): print(family, len(list((OUT / family).glob('*.webp'))), 'files', round(sum(r[2] for r in rows) / 1024), 'KB')


if __name__ == '__main__': main()
