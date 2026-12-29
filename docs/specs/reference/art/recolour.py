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
from common import CLEAN, COCKPIT, CONTROLS, FULL, HOSE, hex_rgb, lch, load, save_png, smooth, spread, to_lab, to_rgb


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


def grey(tint=293, amount=0.012, warm=0.62):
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
METAL_STRONG = ((0, .8), (.18, 1.1), (.28, .95), (.42, .88), (.5, .95), (.65, 1.2), (.85, 1.3), (1, 1.2))
GLASS = ((0, 0), (.10, .095), (.18, .150), (.26, .195), (.5, .5), (1, 1))
AMBER_HUE = ((0, 50), (.3, 54), (.5, 61), (.68, 68), (.78, 73), (.86, 77), (1, 80))        # dark amber leans to brown, never to olive


def cockpit(red='violet', glass='violet', cover=False):
    """The panel recipe. red: what the painted red becomes (violet, amber, danger). glass: the phosphor of a dark screen.
    cover: the shut launch cover, where a red button shines through orange plastic and both belong to the amber family."""
    reds = {'violet': Rule((-2, 34.5), 293, ((0, 0), (.2, .18), (.4, .44), (.59, .675), (.75, .80), (1, 1)), ((0, .8), (.45, .74), (.59, .69), (.8, .8), (1, 1)), .2),
            'danger': Rule((-2, 34.5), 22, ((0, 0), (.3, .27), (.45, .46), (.59, .62), (.75, .78), (1, 1)), ((0, .8), (.45, .84), (.59, .76), (1, .8)), .3),
            'amber': Rule((-2, 34.5), AMBER_HUE, ((0, 0), (.2, .2), (.45, .54), (.59, .69), (.8, .84), (1, 1)), ((0, .7), (.5, .72), (.6, .66), (1, .8)), .1)}
    orange = Rule((34.5, 78), AMBER_HUE, ((0, 0), (.2, .2), (.45, .49), (.57, .62), (.70, .755), (.85, .87), (1, 1)), ((0, .7), (.45, .80), (.6, .80), (.7, .84), (1, .85)), .1)
    shades = {'violet': 292, 'amber': 70, 'danger': 22}
    return [orange if cover else reds[red], orange,
            Rule((78, 108), AMBER_HUE, ((0, 0), (.4, .40), (.86, .848), (1, 1)), ((0, .7), (.4, .8), (.86, .80), (1, .9)), .1),     # hazard yellow
            Rule((108, 200), shades[glass], GLASS, ((0, .8), (.18, 1.2), (.26, .95), (.5, 1), (1, 1.1)), .05),                     # screen green and its reflections
            Rule((200, 244), 293, METAL, METAL_STRONG, .12),                                                                       # painted metal
            Rule((244, 292), 293, ((0, 0), (.2, .165), (.3, .235), (.37, .29), (.6, .56), (1, 1)), ((0, .6), (.3, .62), (.6, .9), (1, 1)), .1),   # navy strips
            Rule((292, 358), 292, ((0, 0), (.25, .10), (.6, .6), (1, 1)), ((0, .2), (.3, .3), (.6, 1), (1, 1)), .1)]                # leftovers of the cut-out key


def with_cream(lab, rules, neutral, soft=8, gate=(0.007, 0.02, 0.012, 0.022)):
    """Cream and orange share a hue. Weak paint in that range is cream and stays warm, strong paint is orange."""
    L, C, h = lch(lab); turn = (h - 62 + 180) % 360 - 180; cream = smooth(-C, -.10, -.062) * (1 - smooth(turn, 32, 42)) * smooth(turn, -62 + 26 * (1 - smooth(L, .25, .45)), -50 + 26 * (1 - smooth(L, .25, .45))) * smooth(C, .006, .02)
    t = np.radians(64 + .35 * turn); warm = np.dstack([L, .62 * C * np.cos(t), .62 * C * np.sin(t)])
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


# ---------------------------------------------------------------- the cut-in pictures
VIVID = ((0, 0), (.3, .29), (.45, .45), (.65, .665), (.75, .75), (.85, .84), (1, 1))
VIOLET_HUE = ((0, 286), (.3, 288), (.5, 291), (.7, 294), (.85, 297), (1, 297))
TEAL = (293, ((0, 0), (.13, .12), (.24, .20), (.42, .335), (.5, .42), (.65, .60), (.8, .79), (1, 1)), ((0, .9), (.4, 1.2), (.65, 1.1), (1, 1)), .06)
SPARKS = [[(862, 150), (905, 85), (960, 65), (1100, 40), (1100, 431), (860, 431), (885, 385), (930, 345), (1000, 295), (1000, 270), (940, 290), (870, 320), (815, 320), (835, 215)],
          [(815, 108), (870, 140), (864, 160), (815, 122)], [(728, 238), (760, 230), (808, 216), (836, 220), (836, 240), (800, 241), (770, 256), (718, 280)],
          [(800, 52), (832, 75), (822, 82), (796, 58)], [(855, 60), (893, 92), (882, 112), (850, 72)], [(783, 144), (795, 141), (820, 160), (810, 167)], [(766, 174), (786, 177), (789, 187), (766, 187)]]
CUTINS = {   # what differs from picture to picture; the shapes are in the picture's own pixels
    'launch': dict(turn=345), 'lock': dict(turn=345), 'loading': dict(yellow=122, turn=345), 'agent': {}, 'tabs': dict(red='plum'), 'mode': dict(turn=374),
    'stepper': dict(yellow=97, sparks=SPARKS, turn=345), 'alert': dict(red='danger'),
    'dial': dict(head=True, skin=[(0, 0), (1400, 0), (1400, 342), (0, 342)], tan=(.72, 7, 1.04)),
    'checklist': dict(turn=335, skin=[(640, 105), (812, 105), (812, 200), (795, 260), (735, 335), (655, 335), (640, 200)], tan=(.92, 3, 1)),
    'input': dict(skin=[(618, 100), (800, 60), (830, 0), (1130, 0), (1130, 250), (1060, 361), (905, 361), (905, 392), (800, 392), (618, 362)], tan=(.84, 4, 1), cloth=1.35)}


def speed_lines(lab):
    """Behind the pilot's head: the strong reds that touch the left or right border of the picture."""
    L, C, h = lch(lab); line = ((h < 62) | (h > 350)) & (C > .075); ids = cv2.connectedComponents(line.astype(np.uint8), connectivity=4)[1]
    hit = np.unique(np.r_[ids[:, :4].ravel(), ids[:, -4:].ravel()]); back = np.isin(ids, hit[hit > 0]).astype(np.uint8)
    return cv2.dilate(cv2.morphologyEx(back, cv2.MORPH_CLOSE, np.ones((9, 9), np.uint8)), np.ones((5, 5), np.uint8))


def cutin(lab, red='vivid', turn=394.5, yellow=112, skin=None, tan=(1, 0, 1), cloth=1.0, head=False, sparks=None):
    """red: what the reds become. turn: the hue, counted on past 360, where violet hands over to amber; a glow of orange over
    blue or purple crosses all the hues between, so a low turn with a wide shoulder keeps such a glow clean."""
    L, C, h = lch(lab); wide = 8 if turn > 380 else 44; low = (0.004, 0.012, 0.008, 0.016) if red == 'vivid' else (0.007, 0.02, 0.012, 0.022)
    reds = dict(vivid=Rule((292, turn), VIOLET_HUE, ((0, 0), (.3, .29), (.45, .44), (.6, .62), (.72, .74), (1, 1)), ((0, 1.1), (.3, 1.08), (.45, .95), (.6, .82), (.75, .9), (1, 1)), .04, .185),
                danger=Rule((292, turn), 20, ((0, 0), (.13, .13), (.32, .30), (.55, .585), (.7, .74), (1, 1)), ((0, .7), (.3, .85), (.55, .80), (1, .9)), 0),
                plum=Rule((292, turn), 308, ((0, 0), (.3, .31), (.6, .6), (1, 1)), ((0, .8), (.3, .95), (1, .9)), .05))
    orange = Rule((turn - 360, 78), AMBER_HUE, ((0, 0), (.2, .19), (.45, .46), (.57, .61), (.70, .755), (.85, .87), (1, 1)), ((0, .7), (.45, .80), (.6, .80), (.7, .84), (1, .85)), .1)
    gold = Rule((78, yellow), AMBER_HUE, ((0, 0), (.4, .40), (.86, .848), (.95, .93), (1, 1)), ((0, .7), (.4, .8), (.86, .80), (.95, .62), (1, .6)), .1)
    vivid = Rule((yellow, 292), VIOLET_HUE, VIVID, ((0, 1.2), (.3, 1.2), (.5, 1.35), (.7, 1.35), (.9, 1.15), (1, 1)), .04, .185)
    teal = Rule((yellow, 292), TEAL[0], TEAL[1], ((0, .9), (.4, 1.2 * cloth), (.65, 1.1), (1, 1)), .06)
    k = smooth(C, .05, .10)
    if red != 'vivid': k = np.where((h < 34) | (h > 292), 1.0, k)
    mix = lambda rules, y=None: with_cream(lab, rules, grey(), wide, low)
    if wide > 8 and red == 'vivid': reds['plum'] = reds['vivid']
    out = mix([orange, gold, teal, reds['plum' if red == 'vivid' else red]]) * (1 - k)[..., None] + mix([orange, gold, vivid, reds[red]]) * k[..., None]
    if sparks:   # the flashes share their colour with the speed lines, so they are told apart by where they are
        m = np.zeros(L.shape, np.uint8)
        for shape in sparks: cv2.fillPoly(m, [np.array(shape, np.int32)], 1)
        flash = [orange, Rule((78, 122), AMBER_HUE, ((0, 0), (.4, .4), (.86, .85), (.95, .92), (1, 1)), ((0, .7), (.86, .85), (1, .8)), 0), Rule((122, 292), *TEAL)]
        s = cv2.GaussianBlur(m.astype(np.float64), (0, 0), 1.5)[..., None]; out = out * (1 - s) + mix(flash) * s
    if skin:
        m = np.zeros(L.shape, np.uint8); cv2.fillPoly(m, [np.array(skin, np.int32)], 1)
        if head:
            back = speed_lines(lab); m = 1 - back; b = cv2.GaussianBlur(back.astype(np.float64), (0, 0), 1.0)[..., None]
            lines = Rule((-20, 70), VIOLET_HUE, ((0, 0), (.3, .27), (.45, .42), (.6, .60), (.72, .74), (1, 1)), ((0, 1.1), (.3, 1.05), (.45, .95), (.6, .86), (.72, .90), (1, 1)), .04, .185)
            out = out * (1 - b) + recolour(lab, [lines], grey(), 8, low) * b
        body = (1 - smooth(np.abs((h - 47 + 180) % 360 - 180), 24, 34)) * smooth(C, .035, .06) * cv2.GaussianBlur(m.astype(np.float64), (0, 0), 1.0)
        t = np.radians(h + tan[1]); lift = L * (1 + (tan[2] - 1) * smooth(L, .3, .6)); natural = np.dstack([lift, C * tan[0] * np.cos(t), C * tan[0] * np.sin(t)])
        out = out * (1 - body[..., None]) + natural * body[..., None]
    return out


# ---------------------------------------------------------------- rubber hose
HOSE_RED = ((0, 0), (.3, .29), (.44, .43), (.58, .56), (.65, .645), (.70, .715), (.78, .80), (1, 1))
TONGUES = {'thermo-1': [(52, 98), (142, 98), (142, 160), (52, 160)], 'toaster-0': [(120, 180), (290, 180), (290, 285), (120, 285)]}   # stay coral although the rest of the red turns


def hose(lab, name):
    """The hand painted set. Red bodies turn violet, yellows amber, blues lavender; cream, ink, bread and tongues keep their warmth."""
    L, C, h = lch(lab); violet = name.startswith(('bop', 'thermo', 'toaster'))
    polar = lambda l, c, d: np.dstack([l, c * np.cos(np.radians(d)), c * np.sin(np.radians(d))])
    own = lambda a, b, soft: 1 - smooth(np.abs((h - (a + b) / 2 + 180) % 360 - 180), (b - a) / 2 - soft / 2, (b - a) / 2 + soft / 2)
    bread = name == 'toast'; strong = smooth(C, .09, .14)
    warm = polar(L, C * curve(((0, .85), (.10, .84), (.14, .93), (.25, .93)))(C), h - (0 if bread else 4.5) * strong)
    out = warm.copy()
    if violet:   # the red paint, its lights and its shades; ink is brown too, but far weaker
        w = own(-25, 50, 16) * smooth(C, .05, .095); keep = np.zeros(L.shape, np.uint8)
        if name in TONGUES: cv2.fillPoly(keep, [np.array(TONGUES[name], np.int32)], 1)
        w = w * (1 - (cv2.GaussianBlur(keep.astype(np.float64), (0, 0), .8) if name in TONGUES else 0))
        new = polar(curve(HOSE_RED)(L), np.minimum(C * curve(((0, .8), (.45, .95), (.6, .84), (.7, .82), (.8, .8), (1, .8)))(L), .19), 292 + .12 * ((h - 33 + 180) % 360 - 180))
        out = out * (1 - w)[..., None] + new * w[..., None]
    if name.startswith('bop'):   # the black eye
        w = own(285, 345, 16) * smooth(C, .03, .06); out = out * (1 - w)[..., None] + polar(L * .74, C * 1.0, np.full_like(L, 306.0)) * w[..., None]
    w = own(108, 296, 24) * smooth(C, .006, .016)
    if name == 'track-0': cold = polar(curve(((0, 0), (.3, .32), (.46, .515), (.6, .66), (1, 1)))(L), curve(((0, 0), (.02, .06), (.05, .165), (.1, .19)))(C), np.full_like(L, 291.0))
    elif name == 'track-1': cold = polar(L * .86, curve(((0, 0), (.015, .022), (.03, .040), (.06, .06)))(C), np.full_like(L, 292.0))
    elif name == 'pen': cold = polar(L * .98, curve(((0, 0), (.01, .045), (.022, .095), (.06, .13)))(C), np.full_like(L, 291.0))
    else: cold = polar(L * .985, curve(((0, 0), (.012, .032), (.025, .066), (.045, .088), (.09, .12)))(C), np.full_like(L, 287.0))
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
            save_png(FULL / 'hose' / (f.stem + '.png'), to_rgb(hose(calm_colour(to_lab(rgb)), f.stem)), a)
        sys.exit()
    for piece in todo:
        name, _, opt = piece.partition(':'); src = CLEAN / (name + '.png')
        if not src.exists(): src = next((COCKPIT / (name + e) for e in ('.webp', '.jpg') if (COCKPIT / (name + e)).exists()))
        rgb, a = load(src); lab = still_glass(calm_colour(to_lab(rgb))); kw = dict(o.split('=') for o in opt.split(',') if o)
        out = cutin(calm_colour(to_lab(rgb)), **CUTINS[name.split('/')[0]]) if name.endswith('cutin') else with_cream(lab, cockpit(**kw), grey()); save_png(FULL / 'cockpit' / (name + ('-' + '-'.join(kw.values()) if kw else '') + '.png'), to_rgb(out), a); print(piece)
