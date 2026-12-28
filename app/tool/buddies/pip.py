"""Pip, a leopard gecko with sticky toes."""
import math

import numpy as np

from kit import *

PIC = dict(w=400, h=208, span=4.15, ground=.78)

SUN, HONEY, SPOT, MILK, LEAF = rgb('FFB02E'), rgb('FFD27A'), rgb('8A4410'), rgb('FFF3D6'), 'E8A21A'

_g = np.random.default_rng(11)
SPOTS = np.stack([_g.uniform(.36, .985, 120), _g.uniform(.10, .90, 120) * math.pi, _g.uniform(.45, 1.0, 120)], 1)


def spine(kind, t):
    ph = t * TAU
    x = np.linspace(-2.25, 1.28, 90)
    s = np.clip((x + 2.25) / 3.53, 0, 1)
    if kind == 'walk':
        y = (.16 * (1 - s) + .045) * np.sin(ph - s * 7.5)
    elif kind == 'sleep':
        y = np.zeros_like(x)
    else:
        y = (.10 * (1 - s) ** 1.5) * np.sin(ph - s * 5) + .22 * (1 - s) ** 2
    z = .36 + .05 * np.sin(s * math.pi) + .10 * smooth(.72, 1, s) - .26 * smooth(.42, .05, s)
    if kind == 'walk':
        z = z + .012 * math.cos(2 * ph)
    if kind == 'idle':
        z = z + (.012 * math.sin(ph) + .05) * smooth(.6, 1, s)
    if kind == 'listen':
        z = z + (.045 * math.sin(2 * ph) + .07) * smooth(.62, 1, s)
    if kind == 'air':
        z = z + .55 + .30 * smooth(.5, 0, s) * math.sin(ph) + .10 * smooth(.6, 1, s)
    if kind == 'sleep':
        z = z - .10 - .09 * smooth(.72, 1, s) + .010 * math.sin(ph) * np.sin(s * math.pi)
        # Curls up round itself.
        a = -2.35 * (1 - s) ** 1.25 * 1.15
        step = np.gradient(x)
        dx, dy = np.cos(a), np.sin(a)
        px, py = np.cumsum(dx * step), np.cumsum(dy * step)
        x, y = px - px[-1] + .60, py - py[-1] - .30
    return np.stack([x, y, z], 1), s


def girth(u):
    return np.interp(u, [0, .06, .18, .32, .40, .48, .58, .68, .745, .80, .87, .93, .975, 1], [.018, .05, .125, .165, .15, .225, .265, .235, .185, .225, .285, .255, .165, .055])


def build(kind, t):
    ph = t * TAU
    path, s = spine(kind, t)
    hide = skin('gecko', rough=.42, sss=.22, coat=.18, bump=.35, bump_size=26, soft=.05, reach=.10)
    pads = skin('pads', rough=.4, sss=.3, soft=.03, reach=.08)

    def paint(U, A):
        up = np.sin(A)
        c = mix(np.broadcast_to(SUN, U.shape + (3,)), np.broadcast_to(HONEY, U.shape + (3,)), smooth(.55, .05, up))
        c = mix(c, np.broadcast_to(MILK, U.shape + (3,)), smooth(-.12, -.55, up))
        mark = np.zeros(U.shape)
        for (u0, a0, size) in SPOTS:
            near = girth(u0) / .26
            r = .24 * size * (.55 + .45 * near)
            d = np.sqrt(((U - u0) * 3.53 / .26) ** 2 + ((A - a0) * near) ** 2)
            mark = np.maximum(mark, smooth(r, r * .70, d))
        mark *= smooth(.05, .30, up) * smooth(.995, .955, U)
        bands = smooth(.35, .75, np.sin(U * 78)) * smooth(.40, .34, U) * smooth(-.25, .1, up)
        c = mix(c, np.broadcast_to(SPOT, U.shape + (3,)), np.maximum(mark * .92, bands * .85))
        # The smile.
        line = np.exp(-(((up + .06 - .55 * (U - .90)) / .035) ** 2)) * smooth(.865, .885, U) * smooth(.975, .955, U)
        return mix(c, np.broadcast_to(SPOT * .45, U.shape + (3,)), line * .9)

    wide = lambda u: np.interp(u, [0, .4, .58, .75, .87, .96, 1], [1, 1.02, 1.14, 1.08, 1.26, 1.2, 1.1])
    high = lambda u: np.interp(u, [0, .4, .58, .75, .87, .96, 1], [1, .98, .92, .95, .84, .74, .72])
    # Finer rings than the path itself, so that spots stay round.
    fine = np.linspace(0, 1, 170)
    p = np.stack([np.interp(fine, s, path[:, k]) for k in range(3)], 1)
    b = tube('gecko', p, girth, hide, paint=paint, wide=wide, high=high, sides=56)

    def on(u):
        i = int(round(u * 169))
        f = b['t'][i]
        side = unit(np.cross((0, 0, 1), f))
        return p[i], f, side, np.cross(f, side)

    # Eyes
    c, f, side, top = on(.905)
    shut = {'sleep': .96, 'listen': .96 * smooth(.35, .5, t) * smooth(.98, .86, t)}.get(kind, 0)
    if kind == 'idle':
        shut = float(np.interp(t, [0, .50, .545, .59, 1], [0, 0, 1, 0, 0]))
    for q in (1, -1):
        at = c + side * .235 * q + top * .150 - f * .02
        ball('brow', at - top * .02 - side * .03 * q, (.215, .185, .185), hide, turn=(0, 0, math.atan2(f[1], f[0])), paint=lambda d: np.broadcast_to(SUN, d.shape))
        eye(at + side * .030 * q + top * .018 + f * .015, .182, f * .62 + side * .74 * q + top * .10, iris=LEAF, white=True, pupil=.56, wide=1.12, lid=shut, lid_skin=skin('gecko_lid', color=HONEY, rough=.45, sss=.2))
    if kind in ('listen', 'walk', 'air'):
        c, f, side, top = on(.845)
        headphones(c + top * .03, np.stack([f, side, top], 1), .315, .30, size=.92)
    tip, f1, side1, top1 = on(.985)
    for q in (1, -1):
        ball('nose', tip + side1 * .062 * q + top1 * .072, (.022, .016, .016), skin('nose', color=SPOT * .4, rough=.5), fine=(14, 10))
    if kind == 'idle':
        # A quick lick.
        out = float(np.interp(t, [0, .74, .80, .88, .94, 1], [0, 0, 1, 1, 0, 0]))
        if out > .02:
            tongue = sweep([tip - top1 * .05 - f1 * .02, tip - top1 * .045 + f1 * .13 * out, tip + top1 * (.02 + .10 * out) + f1 * .24 * out], 12)
            tube('tongue', tongue, lambda u: .040 + .020 * u, skin('tongue', color=rgb('F2607A'), rough=.25, sss=.3, coat=.6), high=.5, sides=14)

    # Legs, moving in diagonal pairs
    for i, (u, rest, a, l) in enumerate((((.715), (.36, .60), .34, .36), ((.455), (-.16, .62), .36, .38))):
        for q in (1, -1):
            c, f, side, top = on(u)
            hip = c + side * .15 * q - top * .06
            foot = np.array([c[0], c[1] * .3, 0]) + np.array([rest[0], rest[1] * q, 0])
            lift = 0
            if kind == 'walk':
                g = (t + (0 if (i == 0) == (q > 0) else .5)) % 1
                if g < .6:
                    foot[0] += .30 * (1 - 2 * g / .6)
                else:
                    k = (g - .6) / .4
                    foot[0] += .30 * (2 * (k * k * (3 - 2 * k)) - 1)
                    lift = math.sin(k * math.pi)
                    foot[2] = .17 * lift
            elif kind == 'air':
                foot = c + f * (.42 if i == 0 else -.34) + side * .52 * q - top * (.14 + .04 * math.sin(ph + i))
            elif kind == 'sleep':
                foot = np.array([c[0], c[1], 0]) + f * (.26 if i == 0 else .12) * [1, 1, 0] + side * .36 * q
            knee = bend(hip, foot + (0, 0, .05), a, l, up=(-.5 if i == 0 else .45, 1.0 * q, .75))
            path2 = sweep([hip, hip + (knee - hip) * .6, knee, knee + (foot - knee) * .6 + (0, 0, .035), foot + (0, 0, .045)], 30)
            tube('leg', path2, lambda u: .098 - .046 * u + .012 * np.exp(-((u - .45) / .1) ** 2), hide, paint=lambda U, A: mix(np.broadcast_to(SUN, U.shape + (3,)), np.broadcast_to(SPOT, U.shape + (3,)), .85 * smooth(.55, .8, np.sin(U * 17 + 1)) * smooth(.92, .7, U)), sides=22)
            way = unit(np.array([foot[0] - knee[0], (foot[1] - knee[1]) * 1.3, 0]) + f * [.55, .55, 0])
            if kind == 'air':
                way = unit(f * (.6 if i == 0 else -.4) + side * q * .8)
            across = np.cross((0, 0, 1), way)
            for fan in (-1.25, -.62, 0, .62, 1.25):
                w = way * math.cos(fan) + across * math.sin(fan)
                e = foot + w * .185 + np.array([0, 0, .035 - .05 * lift])
                tube('toe', sweep([foot + (0, 0, .045), foot + w * .10 + (0, 0, .055), e], 10), lambda u: .030 + .006 * u, pads, paint=lambda U, A: np.broadcast_to(HONEY, U.shape + (3,)), sides=12)
                ball('pad', e + w * .012, (.054, .054, .034), pads, paint=lambda d: np.broadcast_to(MILK, d.shape), fine=(18, 12))
