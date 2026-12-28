"""Lumen, a firefly who lights the words."""
import math

import numpy as np

from kit import *

PIC = dict(w=300, h=292, span=2.95, ground=.873, shade=(-.09, .10))
# Turned further to the side than the others, so that the light stays in view.
FACING = {'idle': -.10, 'listen': -.04, 'sleep': -.10}

SHELL, WARM, GLOW, MILK, BARK = rgb('5A2C0C'), rgb('B8691C'), rgb('FFC23D'), rgb('FFF1CF'), rgb('2B140A')


def build(kind, t):
    ph = t * TAU
    fly = kind != 'sleep'
    z = {'walk': .98 + .05 * math.sin(ph * 2), 'idle': .98 + .07 * math.sin(ph), 'air': 1.02 + .04 * math.sin(ph), 'sleep': .40 + .01 * math.sin(ph), 'listen': .96 + .06 * math.sin(2 * ph)}[kind]
    tip = {'walk': .30, 'idle': .42, 'air': .10, 'sleep': .04, 'listen': .42 + .05 * math.sin(2 * ph)}[kind]
    sway = .05 * math.sin(ph) if kind == 'idle' else 0
    c, s = math.cos(tip), math.sin(tip)
    # x runs from tail to head along the tilted body
    M = np.array([[c, 0, -s], [0, 1, 0], [s, 0, c]])
    at = lambda x, y, zz: np.array([.05, sway, z]) + M @ np.array([x, y, zz])
    shell = skin('shell', rough=.22, coat=1, sss=.05)
    hide = skin('beetle', rough=.55, sheen=.5)
    fur = skin('fur', rough=.62, sheen=.5)

    # Glowing tail
    pulse = {'walk': 1, 'idle': .85 + .15 * math.sin(ph), 'air': 1.1, 'sleep': .40 + .10 * math.sin(ph), 'listen': .80 + .35 * math.sin(2 * ph)}[kind]
    lamp = skin('lamp', color=rgb('FFA41C'), rough=.3, sss=.4, coat=.7, glow=1)
    lamp.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value = .62 * pulse
    lamp.node_tree.nodes['Principled BSDF'].inputs['Emission Color'].default_value = (1, .47, .05, 1)
    for i, (x, r) in enumerate(((-.93, .165), (-.76, .255), (-.56, .305))):
        ball('lamp', at(x, 0, -.05 + .02 * i), (.17, r * .98, r * .95), lamp, turn=(0, -tip, 0))
    for x, r in ((-.36, .318), (-.18, .30)):
        ball('belly', at(x, 0, -.01), (.17, r, r * .95), shell, turn=(0, -tip, 0), paint=lambda d: mix(np.broadcast_to(SHELL, d.shape), np.broadcast_to(WARM, d.shape), smooth(.3, -.6, d[..., 2])))
    chest = ball('chest', at(.08, 0, .04), (.27, .29, .28), hide, turn=(0, -tip, 0), paint=lambda d: np.broadcast_to(WARM, d.shape))
    fuzz_ball(chest, 9000, .085, .0050, fur, lambda d: mix(np.broadcast_to(rgb('FFB84D'), d.shape), np.broadcast_to(MILK, d.shape), smooth(.1, -.6, d[..., 2])), 9, lean=.6)

    # Head
    nod = {'sleep': -.12}.get(kind, .02 * math.sin(ph))
    h = at(.40, 0, .17) + np.array([0, 0, nod])
    R = .335
    face = lambda d: mix(np.broadcast_to(SHELL, d.shape), np.broadcast_to(WARM * 1.1, d.shape), smooth(.15, .75, d[..., 0]) * smooth(.55, -.1, d[..., 2]))
    ball('headball', h, (R, R * 1.06, R * .96), shell, paint=face, fine=(64, 48))
    shut = {'sleep': .95, 'listen': .95 * smooth(.35, .5, t) * smooth(.98, .86, t)}.get(kind, 0)
    if kind == 'idle':
        shut = float(np.interp(t, [0, .42, .465, .51, 1], [0, 0, 1, 0, 0]))
    lid = skin('lumen_lid', color=WARM, rough=.3, coat=.6)
    for q in (1, -1):
        eye(h + np.array([.225, .160 * q, .050]), .170, (1, .22 * q, .02), iris='D98A17', white=True, pupil=.58, wide=1.16, lid=shut, lid_skin=lid)
    if kind in ('listen', 'walk', 'air'):
        headphones(h, np.eye(3), R * 1.09, R * 1.0, back=-.03, size=.98)
    smile = [h + unit(np.array([.90, y, -.42 - .05 * (1 - (y / .2) ** 2)])) * R * 1.005 for y in np.linspace(-.2, .2, 9)]
    tube('smile', sweep(smile, 22), .013, skin('dark', color=BARK * .5, rough=.4), sides=8)
    for q in (1, -1):
        ball('cheek', h + unit(np.array([.70, .66 * q, -.36])) * R * .985, (.018, .055, .040), skin('blush', color=rgb('FF7A3D'), rough=.5, sss=.4), turn=(0, .4, .75 * q))
        w = .05 * math.sin(ph * 2 + q)
        a = h + np.array([.05, .12 * q, .30])
        tube('horn', sweep([a, a + np.array([.03 + w, .07 * q, .16]), a + np.array([.16 + w, .15 * q, .27])], 18), lambda u: .020 - .006 * u, skin('dark', color=BARK, rough=.4), sides=10)
        ball('bob', a + np.array([.16 + w, .15 * q, .27]), .050, lamp)

    # Wings
    beat = math.sin(ph * 2) if kind == 'walk' else math.sin(ph * 4 if kind in ('idle', 'listen') else ph)
    glass = skin('glass', color=(1, .95, .86), rough=.2, clear_=.25, spec=.6, coat=.4, glow=.22)
    glass.node_tree.nodes['Principled BSDF'].inputs['Alpha'].default_value = .58
    vein = skin('vein', color=rgb('E0A45A'), rough=.4)
    for q in (1, -1):
        root = at(.10, .13 * q, .26)
        # Hard wing covers, open in flight
        open_ = 1.0 if fly else .0
        way = unit(np.array([-.72, (.20 + .75 * open_) * q, .16 + .85 * open_]))
        far = root + way * .72
        side = unit(np.cross(way, (0, 0, 1)))
        lift = np.cross(side, way)
        cover = sweep([root, root + way * .4 + lift * (.05 if fly else .07), far], 40)
        tube('cover', cover, lambda u: .175 * np.sin(np.clip(u * .93 + .05, 0, 1) * math.pi) ** .55, shell, paint=lambda U, A: mix(np.broadcast_to(SHELL, U.shape + (3,)), np.broadcast_to(rgb('FF9E2C'), U.shape + (3,)), .85 * smooth(.80, .97, np.abs(np.cos(A)))), high=.26, wide=1.05, sides=36, up=lift)
        if not fly:
            continue
        for k, (sweep_, long) in enumerate(((.02, .98), (-.55, .74))):
            ang = (.86 + .36 * beat) - k * .16
            d = unit(np.array([-.30 + sweep_, q * math.cos(ang), math.sin(ang)]))
            ahead = unit(np.cross(d, np.cross((1, 0, .2), d)))
            n = 26
            u = np.linspace(0, 1, n)
            wide = .23 * np.sin(np.clip(u * .90 + .06, 0, 1) * math.pi) ** .7
            line = root + d[None] * (u * long)[:, None]
            v = np.concatenate([line + ahead * wide[:, None] * .75, line - ahead * wide[:, None] * 1.25])
            o = add('wing', v, [(i, i + 1, n + i + 1, n + i) for i in range(n - 1)], glass)
            for w_ in (-.45, .1):
                tube('vein', line + ahead * (wide * w_)[:, None], .006, vein, sides=6)

    # Small legs that dangle
    for i, x in enumerate((.18, .02, -.14)):
        for q in (1, -1):
            a = at(x, .16 * q, -.20)
            dang = .04 * math.sin(ph * 2 + i + q)
            e = a + np.array([.05 + dang, .08 * q, -.24]) if fly else np.array([a[0] + .06, a[1] + .16 * q, .03])
            k = (a + e) / 2 + np.array([.09 if i == 0 else -.02, .06 * q, .05])
            tube('leg', sweep([a, k, e], 14), lambda u: .032 - .010 * u, skin('dark', color=BARK, rough=.35), sides=10)
            ball('shoe', e, (.044, .034, .030), lamp if False else skin('shoe', color=rgb('FFB84D'), rough=.35, coat=.5), fine=(18, 12))
