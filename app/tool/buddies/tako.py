"""Tako, a small octopus."""
import math

import numpy as np

from kit import *

PIC = dict(w=272, h=248, span=2.85, ground=.80)

CORAL, SUN, DEEP, MILK = rgb('FF8A2A'), rgb('FFB648'), rgb('D9541E'), rgb('FFE7C4')
_g = np.random.default_rng(4)
FRECKLES = [(_g.uniform(.56, .95), _g.uniform(0, TAU), _g.choice([.026, .036, .050])) for _ in range(26)]


# How wide the head is on the way up.
_dome = np.linspace(0, 1, 40)[1:]
WIDE = np.array([0, .05, .14, .26, .36, .48, .58, *(.64 + .36 * np.sin(_dome * math.pi / 2))]), np.array([.20, .30, .39, .405, .40, .475, .53, *(.545 * np.cos(_dome * math.pi / 2) + .004)])


def build(kind, t):
    ph = t * TAU
    wet = skin('wet', rough=.28, sss=.35, coat=.8, soft=.06, reach=.14, tint=(1, .38, .16))
    cup = skin('cup', rough=.35, sss=.4, coat=.5)
    bob = {'walk': .045 * math.sin(2 * ph), 'idle': .022 * math.sin(ph), 'sleep': .014 * math.sin(ph), 'air': .05 * math.sin(ph), 'listen': .04 * math.sin(2 * ph)}[kind]
    squash = {'walk': .03 * math.sin(2 * ph + .8), 'idle': .018 * math.sin(ph), 'sleep': .02 * math.sin(ph) - .10, 'air': .10 + .06 * math.sin(ph), 'listen': .035 * math.sin(2 * ph + .6)}[kind]
    z = .34 + bob - (.13 if kind == 'sleep' else 0) + (.24 if kind == 'air' else 0)
    lean = {'walk': -.16 + .05 * math.sin(2 * ph), 'air': -.30, 'sleep': -.10, 'listen': -.05 + .10 * math.sin(ph)}.get(kind, -.05 + .03 * math.sin(ph))
    tall = 1 + squash

    # The bulb of the head and the face are one skin
    path = sweep([(0, 0, z - .16), (.02, 0, z + .16), (.01 + lean * .4, 0, z + .48 * tall), (-.05 + lean * 1.1, 0, z + .78 * tall), (-.14 + lean * 1.9, .03 * math.sin(ph), z + 1.10 * tall)], 220)

    def paint(U, A):
        c = mix(np.broadcast_to(SUN, U.shape + (3,)), np.broadcast_to(CORAL, U.shape + (3,)), smooth(.15, .75, U))
        c = mix(c, np.broadcast_to(DEEP, U.shape + (3,)), .55 * smooth(.72, 1.0, U))
        for u, a, r in FRECKLES:
            wide = np.interp(u, *WIDE)
            far = np.hypot((U - u) * 1.26, ((A - a + math.pi) % TAU - math.pi) * wide)
            c = mix(c, np.broadcast_to(mix(SUN, MILK, .55), U.shape + (3,)), .85 * smooth(r, r * .72, far))
        return c

    # Closer rings near the top keep it round.
    fine = lambda s: np.sin(np.asarray(s) * math.pi / 2)
    dome = np.stack([np.interp(fine(np.linspace(0, 1, 160)), np.linspace(0, 1, 220), path[:, k]) for k in range(3)], 1)
    tube('bulb', dome, lambda s: np.interp(fine(s), *WIDE) * (1 - squash * .5), wet, paint=lambda U, A: paint(fine(U), A), sides=140, up=(0, 1, 0))

    # Face
    shut = {'sleep': .95, 'listen': .95 * smooth(.35, .5, t) * smooth(.98, .86, t)}.get(kind, 0)
    if kind == 'idle':
        shut = float(np.interp(t, [0, .20, .245, .29, 1], [0, 0, 1, 0, 0]))
    lid = skin('tako_lid', color=mix(SUN, CORAL, .5), rough=.35, sss=.3, coat=.6)
    c = path[66]
    for q in (1, -1):
        at = c + np.array([.300, .215 * q, .03])
        ball('brow', at - np.array([.035, .01 * q, -.012]), (.165, .185, .185), wet, paint=lambda d: np.broadcast_to(mix(SUN, CORAL, .45), d.shape))
        eye(at + np.array([.022, .018 * q, 0]), .172, (1, .30 * q, .04), iris='C4560F', white=True, pupil=.58, wide=1.14, lid=shut, lid_skin=lid)
    if kind in ('listen', 'walk', 'air'):
        # The band follows the outline of the head, a little off the skin.
        u = fine(np.linspace(.232, 1, 60))
        mid = np.stack([np.interp(u, np.linspace(0, 1, 220), path[:, k]) for k in range(3)], 1)
        w = np.interp(u, *WIDE) * (1 - squash * .5)
        out_y, out_z = np.gradient(mid[:, 2]), -np.gradient(w)
        n = np.hypot(out_y, out_z) + 1e-9
        half = np.stack([mid[:, 0] - .03, w + .045 * out_y / n, mid[:, 2] + .045 * out_z / n], 1)[[*range(0, 56, 5), 59]]
        half[-1, 1] = 0
        band = sweep(list(half) + [p * [1, -1, 1] for p in half[-2::-1]], 90)
        headphones(c + np.array([-.03, 0, .06]), np.eye(3), .415, .80, size=1.05, over=band)
    m = c + np.array([.405, 0, -.150])
    if kind == 'air':
        ball('mouth', m - (.02, 0, 0), (.03, .05, .06), skin('mouth', color=rgb('6B2208'), rough=.4))
    else:
        smile = [m + np.array([-.55 * y * y, y, .055 * (y / .1) ** 2 - .02]) for y in np.linspace(-.10, .10, 7)]
        tube('smile', sweep(smile, 20), .0145, skin('mouth', color=rgb('6B2208'), rough=.4), sides=8)
    for q in (1, -1):
        ball('cheek', c + np.array([.318, .335 * q, -.150]), (.03, .055, .040), skin('blush', color=rgb('FF6A4D'), rough=.5, sss=.4), turn=(0, 0, .9 * q))

    # Arms
    for i in range(8):
        a = (i + .5) / 8 * TAU
        w = ph + i * 2.4
        out, side = np.array([math.cos(a), math.sin(a), 0]), np.array([-math.sin(a), math.cos(a), 0])
        root = np.array([.02, 0, z - .06]) + out * .24
        if kind == 'air':
            # Streaming behind as it swims
            back = np.array([-.35 + .12 * math.cos(a), .30 * math.sin(a), -.62])
            pts = [root, root + out * .14 + back * .25, root + out * .10 + back * .62 + side * .05 * math.sin(w), root + out * .05 + back * 1.0 + side * .09 * math.sin(w - 1), root + back * 1.28 + side * .10 * math.sin(w - 2) + out * .05]
        else:
            reach = {'walk': .10 * math.cos(w), 'idle': .015 * math.sin(w), 'sleep': -.10, 'listen': .02 * math.sin(2 * w)}[kind]
            rise = {'walk': .10 * max(0, math.sin(w)), 'idle': 0, 'sleep': 0, 'listen': .05 * max(0, math.sin(2 * ph + i * 3.14))}[kind]
            curl = {'walk': .10 * math.sin(w - .8), 'idle': .05 * math.sin(w), 'sleep': .10, 'listen': .05 * math.sin(w)}[kind]
            wave = float(np.interp(t, [0, .45, .55, .85, .95, 1], [0, 0, 1, 1, 0, 0])) if kind == 'idle' and i == 5 else 0
            q1 = root + out * .20 + np.array([0, 0, -.07 + rise * .4])
            q2 = np.array([root[0], root[1], 0]) + out * (.44 + reach) + side * (.05 + curl * .5) + np.array([0, 0, .085 + rise])
            q3 = np.array([root[0], root[1], 0]) + out * (.66 + reach) + side * (.10 + curl) + np.array([0, 0, .055 + rise * .6])
            q4 = q3 + out * .13 + side * (.12 + curl * .4) + np.array([0, 0, .10])
            q5 = q4 - out * .03 + side * .10 + np.array([0, 0, .09])
            if wave:
                h = np.array([.02, -.10, .42]) + np.array([.12 * math.sin(ph * 6), 0, 0])
                q2 = q2 * (1 - wave) + (root + out * .30 + np.array([0, 0, .04])) * wave
                q3 = q3 * (1 - wave) + (root + out * .50 + h * .7) * wave
                q4 = q4 * (1 - wave) + (root + out * .56 + h * 1.4) * wave
                q5 = q5 * (1 - wave) + (root + out * .50 + h * 1.9) * wave
            pts = [root - out * .06 + (0, 0, .05), q1, q2, q3, q4, q5]
        p = sweep(pts, 54)
        arm = tube('arm', p, lambda u: np.interp(u, [0, .12, .4, .75, .95, 1], [.150, .135, .100, .058, .032, .014]), wet, paint=lambda U, A: mix(mix(np.broadcast_to(SUN, U.shape + (3,)), np.broadcast_to(CORAL, U.shape + (3,)), U), np.broadcast_to(MILK, U.shape + (3,)), smooth(-.25, -.7, np.sin(A))), sides=24)
        for j in range(10, 50, 5):
            v = arm['v'][j]
            low = v[18]
            n = unit(low - arm['path'][j])
            e = Vector(n).to_track_quat('X', 'Z').to_euler()
            s = float(np.interp(j / 54, [0, 1], [.050, .014]))
            for k in (15, 21):
                q = v[k]
                ball('sucker', q, (s * .45, s, s), cup, turn=(0, e[1], e[2]), paint=lambda d: np.broadcast_to(MILK, d.shape), fine=(14, 10))
