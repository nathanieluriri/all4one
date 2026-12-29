"""recolour.py : turns the painted artwork into the app's colours, keeping light, shadow, scratches and line work.

    run.sh recolour.py                 everything
    run.sh recolour.py launch/sheet    only some pieces

How it works: every pixel is measured as lightness, strength (chroma) and hue in OKLab. A RULE owns a hue range and says
which hue, strength and lightness it becomes. Ranges meet in soft shoulders that add up to one, and the results are mixed as
colours, not as hues, so the thin mixed pixels between two paints stay clean. Paint without colour goes to the neutral rule.
"""
import json, sys
import cv2
import numpy as np
from scipy.interpolate import PchipInterpolator
from common import CLEAN, COCKPIT, FULL, HOSE, lch, load, save_png, smooth, spread, to_lab, to_rgb


def curve(points):
    if np.isscalar(points): return lambda x: np.full_like(x, float(points))
    x, y = zip(*points); f = PchipInterpolator(x, y); return lambda v: f(np.clip(v, x[0], x[-1]))


class Rule:
    """hue: the range it owns, in degrees, going up. to: the new hue. keep: how much of the old hue variation stays.
    light: old lightness to new lightness. strong: factor on the strength, by old lightness. to may depend on the new lightness."""
    def __init__(s, hue, to, light=((0, 0), (1, 1)), strong=1.0, keep=0.15, most=0.4):
        s.a, s.b = hue; s.mid, s.half = s.a + (s.b - s.a) / 2, (s.b - s.a) / 2
        s.to, s.keep, s.most, s.light, s.strong = curve(to), keep, most, curve(light), curve(strong)

    def owns(s, h, soft):
        return 1 - smooth(np.abs((h - s.mid + 180) % 360 - 180), s.half - soft / 2, s.half + soft / 2)

    def paint(s, L, C, h):
        turn = np.clip((h - s.mid + 180) % 360 - 180, -s.half - 8, s.half + 8)
        new = s.light(L); t, c = np.radians(s.to(new) + s.keep * turn), np.minimum(C * s.strong(L), s.most)
        return np.dstack([new, c * np.cos(t), c * np.sin(t)])


def grey(tint=293, amount=0.012, warm=0.85):
    """Paint with almost no colour: warm greys stay warm, cold ones lean to violet, inks take a breath of the canvas hue."""
    ca, cb = np.cos(np.radians(tint)), np.sin(np.radians(tint))
    def paint(lab):
        L, C, h = lch(lab); t = amount * smooth(L, 0.03, 0.12) * (1 - smooth(L, 0.35, 0.7)); turn = (h - 62 + 180) % 360 - 180
        w = 1 - smooth(np.abs(turn), 40, 75); g = np.radians(64 + .35 * turn); cold = .8 * C * (1 - w)
        return np.dstack([L, warm * C * w * np.cos(g) + (cold + t) * ca, warm * C * w * np.sin(g) + (cold + t) * cb])
    return paint


def calm_colour(lab, r=2, eps=4e-4):
    """The files store colour at half size, so it bleeds over edges. Lightness is sharp: let it steer the colour again."""
    g = lab[..., 0].astype(np.float32); out = lab.copy(); box = lambda x: cv2.blur(x, (2 * r + 1, 2 * r + 1)); m, v = box(g), box(g * g); v = v - m * m
    for k in (1, 2):
        p = lab[..., k].astype(np.float32); mp = box(p); s = (box(g * p) - m * mp) / (v + eps); out[..., k] = box(s) * g + box(mp - s * m)
    return out


def recolour(lab, rules, neutral, soft=8, gate=(0.007, 0.02, 0.012, 0.022)):
    L, C, h = lch(lab); g = smooth(C, gate[0] + gate[1] * L, gate[0] + gate[2] + (gate[1] + gate[3]) * L)
    w = np.stack([r.owns(h, soft) for r in rules]); w = w / np.maximum(w.sum(0), 1) * g
    out = neutral(lab) * (1 - w.sum(0))[..., None]
    for r, k in zip(rules, w): out += r.paint(L, C, h) * k[..., None]
    return out


# ---------------------------------------------------------------- cockpit
METAL = ((0, 0), (.10, .095), (.18, .150), (.28, .208), (.35, .260), (.42, .318), (.48, .368), (.55, .45), (.65, .60), (.80, .78), (1, 1))
METAL_STRONG = ((0, .9), (.18, 1.5), (.28, 1.42), (.42, 1.3), (.5, 1.25), (.65, 1.3), (.85, 1.3), (1, 1.2))
GLASS = ((0, 0), (.10, .095), (.18, .150), (.26, .195), (.5, .5), (1, 1))
AMBER_HUE = ((0, 50), (.3, 54), (.5, 62), (.68, 71), (.78, 76), (.86, 79), (1, 82))        # dark amber leans to brown, never to olive

DEEP_HUE = ((0, 48), (.3, 51), (.5, 57), (.68, 65), (.78, 72), (.86, 78), (1, 81))         # the orange plastic stays a shade redder than the stripes


def cockpit(red='violet', glass='violet', cover=False, plate=False):
    """The panel recipe. red: what the painted red becomes (violet, amber, danger). glass: the phosphor of a dark screen.
    cover: the shut launch cover, where a red button shines through orange plastic and both belong to the amber family. plate: the caution plate."""
    reds = {'violet': Rule((-2, 34.5), 293, ((0, 0), (.2, .18), (.4, .41), (.59, .61), (.75, .77), (1, 1)), ((0, .8), (.45, .84), (.59, .80), (.8, .85), (1, 1)), .2),
            'danger': Rule((-2, 34.5), 22, ((0, 0), (.3, .27), (.45, .44), (.59, .595), (.75, .77), (1, 1)), ((0, .8), (.45, .92), (.59, .92), (1, .9)), .3),
            'amber': Rule((-2, 34.5), AMBER_HUE, ((0, 0), (.2, .21), (.45, .59), (.59, .78), (.8, .89), (1, 1)), ((0, .8), (.45, .76), (.6, .72), (1, .8)), .1)}
    orange = Rule((34.5, 78), DEEP_HUE, ((0, 0), (.2, .2), (.45, .46), (.57, .59), (.70, .725), (.85, .87), (1, 1)), ((0, .8), (.45, .95), (.6, .9), (.7, .95), (1, .95)), .1)
    if plate:   # nothing on it is orange but the rims of its red bars
        for q in reds.values(): q.mid, q.half = 34, 36
        orange = Rule((71, 78), 74)
    shades = {'violet': 292, 'amber': 70, 'danger': 22}
    under = Rule((-2, 34.5), 47, ((0, 0), (.45, .40), (.6, .52), (1, .95)), 1.0, .2)   # the button seen through the shut cover
    return [under if cover else reds[red], orange,
            Rule((78, 108), AMBER_HUE, ((0, 0), (.4, .40), (.86, .835), (1, 1)), ((0, .8), (.4, .9), (.86, .94), (1, .95)), .1),     # hazard yellow
            Rule((108, 200), shades[glass], GLASS, ((0, .8), (.18, 1.2), (.26, .95), (.5, 1), (1, 1.1)), .05),                     # screen green and its reflections
            Rule((200, 244), 293, METAL, METAL_STRONG, .12),                                                                       # painted metal
            Rule((244, 292), 293, ((0, 0), (.2, .165), (.3, .235), (.37, .29), (.6, .56), (1, 1)), ((0, .6), (.3, .62), (.6, .9), (1, 1)), .1),   # navy strips
            Rule((292, 358), 292, ((0, 0), (.25, .10), (.6, .6), (1, 1)), ((0, .2), (.3, .3), (.6, 1), (1, 1)), .1)]                # leftovers of the cut-out key


def with_cream(lab, rules, neutral, soft=8, gate=(0.007, 0.02, 0.012, 0.022)):
    """Cream and orange share a hue. Weak paint in that range is cream and stays warm, strong paint is orange."""
    L, C, h = lch(lab); turn = (h - 62 + 180) % 360 - 180; cream = smooth(-C, -.10, -.062) * (1 - smooth(turn, 32, 42)) * smooth(turn, -62 + 26 * (1 - smooth(L, .25, .45)), -50 + 26 * (1 - smooth(L, .25, .45))) * smooth(C, .006, .02)
    t = np.radians(64 + .35 * turn); warm = np.dstack([L, .85 * C * np.cos(t), .85 * C * np.sin(t)])
    return recolour(lab, rules, neutral, soft, gate) * (1 - cream)[..., None] + warm * cream[..., None]


def still_glass(lab):
    """Dark screens arrive with blocks and steps from compression. Light drawn on them would show that, so they get calm paint."""
    L, C, h = lch(lab); glass = (h > 125) & (h < 205) & (C > .014) & (L < .30) & (L > .11)
    glass = cv2.morphologyEx(glass.astype(np.uint8), cv2.MORPH_OPEN, np.ones((9, 9), np.uint8)); n, ids, st, _ = cv2.connectedComponentsWithStats(glass)
    out = lab.copy()
    for i in range(1, n):
        if st[i][4] < 2500: continue
        m = (ids == i).astype(np.float64); x, y, w, hh = st[i][:4]; s = (slice(max(0, y - 20), y + hh + 20), slice(max(0, x - 20), x + w + 20)); k = m[s]
        soft = cv2.GaussianBlur(lab[s] * k[..., None], (0, 0), 9) / np.maximum(cv2.GaussianBlur(k, (0, 0), 9), 1e-3)[..., None]
        inner = cv2.GaussianBlur(cv2.erode(k, np.ones((7, 7), np.uint8), borderValue=0), (0, 0), 1.5)[..., None] * k[..., None]
        out[s] = out[s] * (1 - inner) + soft * inner
    return out


PANES = {'stepper/stepper': (.30, .28, .715, .73), 'alert/panel': (.25, .14, .885, .60)}   # screens painted brown or red, in parts of their picture


def dark_glass(lab, box, before):
    """A brown screen becomes the same violet glass as the others. The gleam in its corner stays."""
    h, w = lab.shape[:2]; m = np.zeros((h, w), np.uint8); m[int(box[1] * h):int(box[3] * h), int(box[0] * w):int(box[2] * w)] = 1
    L = cv2.GaussianBlur(before[..., 0], (0, 0), 2); n, ids, st, _ = cv2.connectedComponentsWithStats(((L < .36) & (m > 0)).astype(np.uint8)); big = 1 + np.argmax(st[1:, 4])
    k = cv2.GaussianBlur((ids == big).astype(np.float64), (0, 0), 1.2)[..., None]; soft = cv2.GaussianBlur(before[..., 0], (0, 0), 6); base = np.median(before[..., 0][ids == big])
    deep = np.clip(.155 + (np.minimum(before[..., 0], soft + .02) - base) * .8, .09, .3); t = np.radians(288)
    return lab * (1 - k) + np.dstack([deep, .042 * np.cos(t) * np.ones_like(deep), .042 * np.sin(t) * np.ones_like(deep)]) * k


# ---------------------------------------------------------------- the cut-in pictures
VIVID = ((0, 0), (.3, .29), (.45, .45), (.65, .665), (.75, .75), (.85, .84), (1, 1))
VIOLET_HUE = ((0, 286), (.3, 288), (.5, 291), (.7, 294), (.85, 297), (1, 297))
TEAL = (293, ((0, 0), (.13, .12), (.24, .20), (.42, .335), (.5, .42), (.65, .60), (.8, .79), (1, 1)), ((0, .9), (.4, 1.2), (.65, 1.1), (1, 1)), .06)
SPARKS = [[(862, 150), (905, 85), (960, 65), (1100, 40), (1100, 431), (860, 431), (885, 385), (930, 345), (1000, 295), (1000, 270), (940, 290), (870, 320), (815, 320), (835, 215)],
          [(815, 108), (870, 140), (864, 160), (815, 122)], [(728, 238), (760, 230), (808, 216), (836, 220), (836, 240), (800, 241), (770, 256), (718, 280)],
          [(800, 52), (832, 75), (822, 82), (796, 58)], [(855, 60), (893, 92), (882, 112), (850, 72)], [(783, 144), (795, 141), (820, 160), (810, 167)], [(766, 174), (786, 177), (789, 187), (766, 187)]]
CUTINS = {   # what differs from picture to picture; the shapes are in the picture's own pixels
    'launch': dict(turn=345), 'lock': dict(turn=345), 'loading': dict(yellow=122, turn=345), 'agent': dict(fire=1.75), 'tabs': dict(red='plum'), 'mode': dict(turn=374),
    'stepper': dict(fire=1.5, yellow=97, sparks=SPARKS, turn=345), 'alert': dict(red='danger'),
    'dial': dict(head=True, skin=[(0, 0), (1400, 0), (1400, 342), (0, 342)], tan=(.72, 7, 1.04)),
    'checklist': dict(fire=1.7, turn=335, skin=[(640, 105), (812, 105), (812, 200), (795, 260), (735, 335), (655, 335), (640, 200)], tan=(.92, 3, 1)),
    'input': dict(skin=[(618, 100), (800, 60), (830, 0), (1130, 0), (1130, 250), (1060, 361), (905, 361), (905, 392), (800, 392), (618, 362)], tan=(.84, 4, 1), cloth=1.35)}


def speed_lines(lab):
    """Behind the pilot's head: the strong reds that touch the left or right border of the picture."""
    L, C, h = lch(lab); line = ((h < 62) | (h > 350)) & (C > .075); ids = cv2.connectedComponents(line.astype(np.uint8), connectivity=4)[1]
    hit = np.unique(np.r_[ids[:, :4].ravel(), ids[:, -4:].ravel()]); back = np.isin(ids, hit[hit > 0]).astype(np.uint8)
    return cv2.dilate(cv2.morphologyEx(back, cv2.MORPH_CLOSE, np.ones((9, 9), np.uint8)), np.ones((5, 5), np.uint8))


def cutin(lab, red='vivid', role='violet', turn=394.5, yellow=112, skin=None, tan=(1, 0, 1), cloth=1.0, head=False, sparks=None, fire=1.0):
    """red: what the reds become. turn: the hue, counted on past 360, where violet hands over to amber; a glow of orange over
    blue or purple crosses all the hues between, so a low turn with a wide shoulder keeps such a glow clean."""
    L, C, h = lch(lab); wide = 8 if turn > 380 else 44; low = (0.004, 0.012, 0.008, 0.016) if red == 'vivid' else (0.007, 0.02, 0.012, 0.022)
    reds = dict(vivid=Rule((292, turn), VIOLET_HUE, ((0, 0), (.3, .29), (.45, .44), (.6, .62), (.72, .74), (1, 1)), ((0, 1.1), (.3, 1.08), (.45, .95), (.6, .82), (.75, .9), (1, 1)), .04, .185),
                danger=Rule((292, turn), 20, ((0, 0), (.13, .13), (.32, .30), (.55, .585), (.7, .74), (1, 1)), ((0, .7), (.3, .85), (.55, .80), (1, .9)), 0),
                plum=Rule((292, turn), 308, ((0, 0), (.3, .31), (.6, .6), (1, 1)), ((0, .8), (.3, .95), (1, .9)), .05))
    orange = Rule((turn - 360, 78), DEEP_HUE, ((0, 0), (.2, .19), (.45, .46), (.57, .60), (.70, .745), (.85, .87), (1, 1)), ((0, .7), (.45, .92), (.6, .9), (.7, .92), (1, .9)), .1)
    gold = Rule((78, yellow), AMBER_HUE, ((0, 0), (.4, .40), (.86, .845), (.95, .93), (1, 1)), ((0, .7), (.4, .9), (.86, .92), (.95, .74), (1, .6)), .1)
    vivid = Rule((yellow, 292), VIOLET_HUE, VIVID, ((0, 1.2), (.3, 1.2), (.5, 1.35), (.7, 1.35), (.9, 1.15), (1, 1)), .04, .185)
    if role == 'amber':   # the lines behind it are the listening colour, the machine in front keeps its own
        blaze = ((0, 0), (.3, .33), (.45, .50), (.6, .67), (.75, .80), (.85, .89), (1, 1)), ((0, .8 * fire), (.3, .62 * fire), (.45, .72 * fire), (.6, .72 * fire), (.75, .8 * fire), (.9, .9 * fire), (1, 1))
        vivid, reds['vivid'] = Rule((yellow, 292), AMBER_HUE, *blaze, .04, .16), Rule((292, turn), AMBER_HUE, *blaze, .04, .16)
    teal = Rule((yellow, 292), TEAL[0], TEAL[1], ((0, .9), (.4, 1.2 * cloth), (.65, 1.1), (1, 1)), .06)
    k = smooth(C, .05, .10)
    if role == 'amber': k = cv2.GaussianBlur(cv2.morphologyEx(k, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (15, 15))), (0, 0), .8)   # the soft rims of what glows
    if red != 'vivid': k = np.where((h < 34) | (h > 292), 1.0, k)
    mix = lambda rules, y=None: with_cream(lab, rules, grey(), wide, low)
    if wide > 8 and red == 'vivid': reds['plum'] = reds['vivid']
    out = mix([orange, gold, teal, reds['plum' if red == 'vivid' else red]]) * (1 - k)[..., None] + mix([orange, gold, vivid, reds[red]]) * k[..., None]
    if sparks:   # the flashes share their colour with the speed lines, so they are told apart by where they are
        m = np.zeros(L.shape, np.uint8)
        for shape in sparks: cv2.fillPoly(m, [np.array(shape, np.int32)], 1)
        flash = [orange, Rule((78, 122), AMBER_HUE, ((0, 0), (.4, .4), (.86, .85), (.95, .92), (1, 1)), ((0, .7), (.86, .85), (1, .8)), 0), Rule((122, 292), *TEAL)]
        s = cv2.GaussianBlur(m.astype(np.float64), (0, 0), 1.5)[..., None]; hot = mix(flash)
        if role == 'amber': hot = hot * (1 - k)[..., None] + mix([orange, flash[1], Rule((122, 292), AMBER_HUE, *blaze, .04, .16), reds['vivid']]) * k[..., None]
        out = out * (1 - s) + hot * s
    if skin:
        m = np.zeros(L.shape, np.uint8); cv2.fillPoly(m, [np.array(skin, np.int32)], 1)
        if head:
            back = speed_lines(lab); m = 1 - back; b = cv2.GaussianBlur(back.astype(np.float64), (0, 0), 1.0)[..., None]
            lines = Rule((-20, 70), VIOLET_HUE, ((0, 0), (.3, .27), (.45, .42), (.6, .60), (.72, .74), (1, 1)), ((0, 1.1), (.3, 1.05), (.45, .95), (.6, .86), (.72, .90), (1, 1)), .04, .185)
            if role == 'amber': lines = Rule((-20, 70), AMBER_HUE, *blaze, .04, .16)
            out = out * (1 - b) + recolour(lab, [lines], grey(), 8, low) * b
        body = (1 - smooth(np.abs((h - 47 + 180) % 360 - 180), 24, 34)) * smooth(C, .035, .06) * cv2.GaussianBlur(m.astype(np.float64), (0, 0), 1.0)
        t = np.radians(h + tan[1]); lift = L * (1 + (tan[2] - 1) * smooth(L, .3, .6)); natural = np.dstack([lift, C * tan[0] * np.cos(t), C * tan[0] * np.sin(t)])
        out = out * (1 - body[..., None]) + natural * body[..., None]
    return out


# ---------------------------------------------------------------- rubber hose
ROLES = {   # of the red paint: hue by lightness, old lightness to new, strength by old lightness, most strength
    'read': (292, ((0, 0), (.3, .29), (.44, .43), (.58, .56), (.65, .645), (.70, .715), (.78, .80), (1, 1)), ((0, .8), (.45, .95), (.6, .84), (.7, .82), (.8, .8), (1, .8)), .19),
    'listen': (((0, 48), (.45, 55), (.62, 65), (.75, 75), (.88, 82), (1, 85)), ((0, 0), (.3, .33), (.44, .55), (.58, .72), (.65, .785), (.70, .825), (.78, .87), (1, 1)), ((0, .8), (.45, .8), (.6, .74), (.7, .74), (1, .75)), .165),
    'danger': (22, ((0, 0), (.3, .28), (.44, .42), (.58, .55), (.65, .625), (.70, .69), (.78, .79), (1, 1)), ((0, .8), (.45, .95), (.6, .93), (.7, .9), (1, .85)), .2)}
# of the blue and green paint: the same
COLD = {'read': (288, ((0, 0), (.4, .39), (1, .985)), 1.08), 'listen': (((0, 52), (.5, 60), (.72, 72), (.85, 79), (1, 82)), ((0, 0), (.3, .33), (.5, .66), (.62, .775), (.75, .85), (1, 1)), 1.5), 'danger': (20, ((0, 0), (.3, .29), (.5, .5), (.62, .63), (.75, .765), (1, .98)), 1.5)}
GOLD = ('star-0', 'spark')
TONGUES = {'thermo-1': (40, 106, 150, 172)}   # a mouth inside the paint that turns: its tongue stays coral


def tongue(L, C, box):
    """What is red in a mouth, that is, shut in by ink on all sides."""
    x0, y0, x1, y1 = box; n, ids, st, _ = cv2.connectedComponentsWithStats((L[y0:y1, x0:x1] > .4).astype(np.uint8), connectivity=4); m = np.zeros(L.shape, np.uint8)
    for i in range(1, n):
        x, y, w, h, area = st[i]
        if x and y and x + w < x1 - x0 and y + h < y1 - y0 and area > 60 and C[y0:y1, x0:x1][ids == i].mean() > .09: m[y0:y1, x0:x1][ids == i] = 1
    return cv2.GaussianBlur(cv2.dilate(m, np.ones((5, 5), np.uint8)).astype(np.float64), (0, 0), .7)


def hose(lab, name, role='read'):
    """The hand painted set. Red bodies, greens and blues take the colour of the role; cream, ink, brass, bread and tongues keep their warmth."""
    L, C, h = lch(lab); body = name.startswith(('bop', 'thermo', 'toaster'))
    polar = lambda l, c, d: np.dstack([l, c * np.cos(np.radians(d)), c * np.sin(np.radians(d))])
    own = lambda a, b, soft: 1 - smooth(np.abs((h - (a + b) / 2 + 180) % 360 - 180), (b - a) / 2 - soft / 2, (b - a) / 2 + soft / 2)
    bread = name == 'toast'; strong = smooth(C, .09, .14)
    out = polar(L, C * curve(((0, .92), (.10, .9), (.14, .95), (.25, .95)))(C), h - (0 if bread else 3) * strong)
    if body:   # the red paint, its lights and its shades; ink is brown too, but far weaker
        hue, light, strength, most = ROLES[role]
        w = own(-25, 50, 16) * smooth(C, .05, .095)
        if name in TONGUES: w = w * (1 - tongue(L, C, TONGUES[name]))
        if name == 'toaster-0': w[:, :300] = 0
        new = curve(light)(L); paint = polar(new, np.minimum(C * curve(strength)(L), most), curve(hue)(new) + .12 * ((h - 33 + 180) % 360 - 180))
        out = out * (1 - w)[..., None] + paint * w[..., None]
    if name in GOLD and role != 'listen':   # a gold star in another colour
        w = own(55, 110, 14) * smooth(C, .085, .13); hue = {'read': 293, 'danger': 22}[role]
        out = out * (1 - w)[..., None] + polar(curve(((0, 0), (.3, .29), (.6, .47), (.8, .66), (.9, .77), (1, 1)))(L), np.minimum(C * 1.0, .18), np.full_like(L, float(hue))) * w[..., None]
    if name.startswith('bop'):   # the black eye
        w = own(285, 345, 16) * smooth(C, .03, .06); eye = {'read': (.74, 306), 'listen': (.8, 330), 'danger': (.9, 318)}[role]
        out = out * (1 - w)[..., None] + polar(L * eye[0], C, np.full_like(L, float(eye[1]))) * w[..., None]
    w = own(108, 296, 24) * (smooth(C, .002, .007) if name == 'pen' else smooth(C, .006, .016)); hue, lift, more = COLD[role]
    if name == 'track-0':
        light = {'read': ((0, 0), (.3, .32), (.46, .515), (.6, .66), (1, 1)), 'listen': ((0, 0), (.3, .5), (.46, .735), (.6, .84), (1, 1)), 'danger': ((0, 0), (.3, .34), (.46, .555), (.6, .68), (1, 1))}[role]
        new = curve(light)(L); cold = polar(new, curve({'read': ((0, 0), (.02, .06), (.05, .165), (.1, .19)), 'listen': ((0, 0), (.02, .06), (.05, .15), (.1, .165)), 'danger': ((0, 0), (.02, .06), (.05, .165), (.1, .19))}[role])(C), curve({'read': 291, 'listen': ((0, 52), (.7, 72), (1, 82)), 'danger': 23}[role])(new))
    elif name == 'track-1': cold = polar(L * .86, curve(((0, 0), (.015, .022), (.03, .040), (.06, .06)))(C), np.full_like(L, {'read': 292., 'listen': 60., 'danger': 15.}[role]))
    elif name == 'pen': cold = polar(L * (.98 if role == 'read' else 1.25), curve(((0, 0), (.01, .045), (.022, .095), (.06, .13)))(C) * (1 if role == 'read' else .95), np.full_like(L, {'read': 291., 'listen': 60., 'danger': 20.}[role]))
    elif name == 'tab-1':   # a thin grey wash: the whole tab is dyed, or it would turn blotchy. It is shut, so it is cream in every role
        w = smooth(L, .3, .5); new = curve(((0, 0), (.7, .875), (1, 1)))(L); cold = polar(new, .045 + .5 * C, np.full_like(L, 78.))
    elif name == 'tab-0':   # the open one wears the role; eyes, tongue and ink keep theirs
        own_paint = np.zeros(L.shape, np.uint8); k = L.shape[1] / 250
        for x, y, rx, ry in ((111, 34, 15, 18), (146, 33, 11, 15), (139, 50, 7, 6)): cv2.ellipse(own_paint, (round(x * k), round(y * k)), (round(rx * k), round(ry * k)), 0, 0, 360, 1, -1)
        w = smooth(L, .3, .5) * (1 - cv2.GaussianBlur(own_paint.astype(np.float64), (0, 0), .8)) * (1 - own(-25, 48, 12) * smooth(C, .07, .1))
        paint = {'read': ((0, 0), (.89, .715), (1, .86)), 'listen': ((0, 0), (.89, .80), (1, .92)), 'danger': ((0, 0), (.89, .70), (1, .86))}[role]
        new = curve(paint)(L); cold = polar(new, np.clip(C * 1.5, 0, {'read': .125, 'listen': .15, 'danger': .14}[role]), {'read': 293., 'listen': 73., 'danger': 22.}[role] * np.ones_like(L))
    else: new = curve(lift)(L); cold = polar(new, np.minimum(curve(((0, 0), (.012, .036), (.025, .074), (.045, .098), (.09, .13)))(C) * more, .165), curve(hue)(new))
    return out * (1 - w)[..., None] + cold * w[..., None]


# ---------------------------------------------------------------- cut edges and stickers
def clean_cut(rgb, a, reach=3):
    """The parts were cut from a magenta backdrop with a hard edge. Drop the slivers it left, smooth the outline, darken its rim."""
    s = (a > .5).astype(np.uint8)
    if s.all(): return rgb, a
    edge = max(1, int((s - cv2.erode(s, np.ones((3, 3), np.uint8), borderValue=0)).sum())); hard = ((a > .04) & (a < .96)).sum() / edge < .3
    p = 8; big = cv2.copyMakeBorder(s, p, p, p, p, cv2.BORDER_CONSTANT)
    big = cv2.morphologyEx(big, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * reach + 1, 2 * reach + 1)))
    n, ids, st, _ = cv2.connectedComponentsWithStats(big, connectivity=4); keep = [i for i in range(1, n) if st[i][4] > .01 * st[1:, 4].max()]
    big = np.isin(ids, keep).astype(np.uint8); core = big[p:-p, p:-p]
    if hard:   # soften over about two pixels, a little inside the old outline, straight sides on the picture's border stay
        f = cv2.GaussianBlur(cv2.copyMakeBorder(core, p, p, p, p, cv2.BORDER_REPLICATE).astype(np.float64), (0, 0), 1.1)[p:-p, p:-p]; new = smooth(f, .30, .86)
    else: new = a * cv2.dilate(core, np.ones((5, 5), np.uint8))
    return spread(rgb, np.where(core > 0, 1.0, 0.0)), new


def ink_rim(lab, a, width=4):
    """Whatever the backdrop dyed on the outline turns back into ink."""
    s = (a > .5).astype(np.uint8); rim = s - cv2.erode(s, np.ones((2 * width + 1, 2 * width + 1), np.uint8), borderValue=1); L, C, h = lch(lab)
    k = cv2.GaussianBlur(((rim > 0) & (h > 296) & (h < 352) & (C > .02) & (L < .45)).astype(np.float64), (0, 0), .8)[..., None]
    return lab * (1 - k) + np.dstack([np.minimum(L, .09), np.full_like(L, .002), np.full_like(L, -.006)]) * k


def sticker(rgb, a, width, colour='F2F1F6', fill=1.0, up=4):
    """The piece on a cream cut-out that is `width` pixels wider all round. Returns the picture and the margin it was given.
    fill rounds off the narrow gaps between fingers and curls, the way a real sticker is cut."""
    pad = int(np.ceil(width)) + 2; h, w = a.shape; A = cv2.copyMakeBorder(a, pad, pad, pad, pad, cv2.BORDER_CONSTANT)
    B = cv2.resize(cv2.GaussianBlur(A, (0, 0), .7), None, fx=up, fy=up, interpolation=cv2.INTER_CUBIC) > .45
    r = width * fill * up; q = int(r) + 2; far = cv2.copyMakeBorder((~B).astype(np.uint8), q, q, q, q, cv2.BORDER_CONSTANT, value=1)
    wide = cv2.distanceTransform(far, cv2.DIST_L2, cv2.DIST_MASK_PRECISE) <= width * up + r          # grow by the edge and the filling ...
    back = cv2.distanceTransform(wide.astype(np.uint8), cv2.DIST_L2, cv2.DIST_MASK_PRECISE)[q:-q, q:-q]
    cut = cv2.resize(np.clip(back - r + .5, 0, 1), (w + 2 * pad, h + 2 * pad), interpolation=cv2.INTER_AREA)   # ... and shrink by the filling
    P = cv2.copyMakeBorder(spread(rgb, a), pad, pad, pad, pad, cv2.BORDER_REPLICATE); c = hex_rgb(colour); out = np.maximum(cut, A)
    return (P * A[..., None] + c * (out - A)[..., None]) / np.maximum(out, 1e-6)[..., None] * (out > 0)[..., None] + c * (out <= 0)[..., None], out, pad


if __name__ == '__main__':
    todo = sys.argv[1:]
    if todo[0] == 'hose':
        for f in sorted(HOSE.glob('*.webp')):
            if f.stem.startswith('sfx') or (len(todo) > 1 and f.stem not in todo): continue
            src = CLEAN / 'hose' / (f.stem + '.png'); rgb, a = load(src if src.exists() else f); rgb = spread(rgb, a)
            for role in ROLES: save_png(FULL / 'hose' / (f.stem + ('' if role == ('listen' if f.stem in GOLD else 'read') else '-' + role) + '.png'), to_rgb(hose(calm_colour(to_lab(rgb)), f.stem, role)), a)
        sys.exit()
    for piece in todo:
        name, _, opt = piece.partition(':'); src = CLEAN / (name + '.png')
        if not src.exists(): src = next((COCKPIT / (name + e) for e in ('.webp', '.jpg') if (COCKPIT / (name + e)).exists()))
        rgb, a = load(src); lab = still_glass(calm_colour(to_lab(rgb))); kw = dict(o.split('=') for o in opt.split(',') if o)
        out = cutin(calm_colour(to_lab(rgb)), **{**CUTINS[name.split('/')[0]], **kw}) if name.endswith('cutin') else with_cream(lab, cockpit(**kw, plate=name.endswith('caution')), grey())
        if name in PANES: out = dark_glass(out, PANES[name], lab)
        save_png(FULL / 'cockpit' / (name + ('-' + '-'.join(kw.values()) if kw else '') + '.png'), to_rgb(out), a); print(piece)
