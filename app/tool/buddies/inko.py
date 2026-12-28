"""Inko, an inchworm who wears glasses."""
import math

import numpy as np

from kit import *

PIC = dict(w=320, h=216, span=3.0, ground=.84)

HONEY, PEACH, MILK, ROSE, LEAF = rgb('FFC24F'), rgb('FF9A2E'), rgb('FFF0CC'), rgb('FF7F50'), 'B8720E'
LONG = 2.45


def arch(back, front, long, rise=0.0):
    """A back that spans the two grips and keeps its length."""
    d = front - back

    def curve(h):
        s = np.linspace(0, 1, 80)
        q = np.clip((s - .13) / .74, 0, 1)
        hump = np.sin(np.pi * q) ** 1.6
        x = back + d * (s - .085 * min(1.5, h) * np.sin(TAU * q))
        z = h * hump + rise * smooth(.80, 1, s)
        return np.stack([x, np.zeros_like(s), z], 1)

    lo, hi = 0, 2
    for _ in range(26):
        mid = (lo + hi) / 2
        c = curve(mid)
        lo, hi = (mid, hi) if np.linalg.norm(np.diff(c, axis=0), axis=1).sum() < long else (lo, mid)
    return curve(lo)


def build(kind, t):
    ph = t * TAU
    r = .235
    near, far = 1.30, 2.10
    if kind == 'walk':
        # The front reaches while the back holds, then the back catches up.
        ease = lambda x: x * x * (3 - 2 * x)
        step = far - near
        if t < .5:
            front, back = near + step * ease(t * 2), 0
        else:
            front, back = far, step * ease(t * 2 - 1)
        mid = step * t + (near + far) / 4 + .22
        front, back = front - mid, back - mid
        lift = .10 + .16 * math.sin(min(1, t * 2) * math.pi)
    elif kind == 'air':
        front, back, lift = .42, -.42, .1
    elif kind == 'sleep':
        front, back, lift = .82, -.86, -.02 + .012 * math.sin(ph)
    elif kind == 'listen':
        front, back, lift = .58, -.80, .27 + .045 * math.sin(2 * ph)
    else:
        front, back, lift = .58, -.80, .26 + .02 * math.sin(ph)
    if kind == 'air':
        # Tucked into a ball.
        a = np.linspace(-.80 * math.pi, .78 * math.pi, 80) + .10 * math.sin(ph)
        body = np.stack([-.10 - .40 * np.cos(a), np.zeros(80), .92 + .40 * np.sin(a)], 1)
    else:
        body = arch(back, front, LONG if kind != 'sleep' else 1.98, lift)
        body[:, 2] += r * .98
        if kind == 'idle':
            body[:, 1] = -.05 * np.linspace(0, 1, 80) ** 3 * math.sin(ph) - .06 * np.linspace(0, 1, 80) ** 4
    p = sweep(body[::4], 150)
    hide = skin('gummy', rough=.33, sss=.45, coat=.55, reach=.16, tint=(1, .5, .18))
    n = 10

    def dent(U, A):
        k = np.abs(np.sin(np.clip(U, 0, 1) * n * math.pi))
        return .84 + .20 * k ** .55

    def paint(U, A):
        up = np.sin(A)
        which = (np.floor(np.clip(U, 0, .999) * n) % 2)
        c = mix(np.broadcast_to(HONEY, U.shape + (3,)), np.broadcast_to(PEACH, U.shape + (3,)), which)
        c = mix(c, np.broadcast_to(MILK, U.shape + (3,)), smooth(-.15, -.65, up))
        dot = np.exp(-(((np.sin(U * n * math.pi) - 1) / .25) ** 2) - ((A - 1.15) / .16) ** 2) + np.exp(-(((np.sin(U * n * math.pi) - 1) / .25) ** 2) - ((A - 1.99) / .16) ** 2)
        return mix(c, np.broadcast_to(ROSE, U.shape + (3,)), np.clip(dot, 0, 1) * .75)

    b = tube('body', p, lambda u: r * np.interp(u, [0, .03, .09, .5, .9, 1], [.45, .78, .96, 1.02, .98, .86]), hide, paint=paint, sides=40, dent=dent)

    def at(u):
        i = int(round(u * 149))
        f = b['t'][i]
        side = np.array([0, 1.0, 0])
        return p[i], f, side, np.cross(f, side)

    # Feet
    feet = skin('feet', color=PEACH, rough=.35, sss=.35, coat=.4)
    if kind != 'air':
        for u, s in ((.045, 1.25), (.125, 1.25), (.80, .8), (.865, .8), (.93, .75)):
            c, f, side, top = at(u)
            for q in (1, -1):
                k = c - top * r * .78 + side * .10 * q
                e = np.array([k[0] + f[0] * .02, k[1] + .045 * q, max(.03, k[2] - .15 * s)])
                tube('foot', sweep([k + top * .06, (k + e) / 2, e], 10), lambda v, s=s: (.052 - .014 * v) * s, feet, sides=14)

    # Head
    c, f, side, top = at(1)
    up = np.array([0, 0, 1.0])
    face = unit(np.array([1, -.16, .02])) if kind not in ('air', 'sleep') else unit(np.array([1, -.16, -.10 if kind == 'sleep' else -.12]))
    R = .345
    h = c + face * .20 + up * (.10 if kind != 'air' else -.02)
    if kind == 'sleep':
        h = c + face * .24 + up * .07
    pitch = -math.asin(face[2])
    cheeks = lambda d: mix(mix(np.broadcast_to(HONEY, d.shape), np.broadcast_to(PEACH, d.shape), .15), np.broadcast_to(ROSE, d.shape), .75 * np.exp(-((d[..., 0] - .72) / .16) ** 2 - ((np.abs(d[..., 1]) - .62) / .15) ** 2 - ((d[..., 2] + .30) / .14) ** 2))
    head = ball('headball', h, (R, R * 1.04, R * .98), hide, turn=(0, pitch, math.atan2(face[1], face[0])), paint=cheeks, fine=(64, 48))
    m = head['m']
    shut = {'sleep': .95, 'listen': .95 * smooth(.35, .5, t) * smooth(.98, .86, t)}.get(kind, 0)
    if kind == 'idle':
        shut = float(np.interp(t, [0, .32, .365, .41, 1], [0, 0, 1, 0, 0]))
    gold = skin('gold', color=rgb('E9B44C'), rough=.18, spec=1)
    gold.node_tree.nodes['Principled BSDF'].inputs['Metallic'].default_value = 1
    lid = skin('inko_lid', color=PEACH, rough=.4, sss=.3)
    for q in (1, -1):
        e = h + m @ np.array([.245, .150 * q, .075])
        gaze = m @ np.array([1, .16 * q, .02])
        eye(e, .135, gaze, iris=LEAF, white=True, pupil=.60, wide=1.18, lid=shut, lid_skin=lid)
        # Glasses
        g = unit(gaze)
        o = e + g * .098
        s1 = unit(np.cross((0, 0, 1), g))
        t1 = np.cross(g, s1)
        a = np.linspace(0, TAU, 49)
        ring = np.array([o + (s1 * math.cos(x) + t1 * math.sin(x)) * .165 for x in a])
        tube('rim', ring, .0175, gold, sides=10, up=g)
        tube('arm', sweep([o + s1 * .165 * q, h + m @ np.array([.12, .355 * q, .10]), h + m @ np.array([-.14, .345 * q, .08])], 16), .013, gold, sides=8)
    if kind in ('listen', 'walk', 'air'):
        headphones(h, m, R * 1.08, R * 1.02, back=-.03, size=.98)
    bridge = [h + m @ np.array([.372, .030 * k, .098 + .022 * (1 - abs(k))]) for k in (-1.2, 0, 1.2)]
    tube('bridge', sweep(bridge, 10), .0145, gold, sides=8)
    smile = [h + m @ (unit(np.array([.93, y, -.32 - .06 * (1 - (y / .22) ** 2)])) * R * 1.0) for y in np.linspace(-.22, .22, 9)]
    tube('smile', sweep(smile, 24), .0135, skin('mouth', color=rgb('6B2A0C'), rough=.4), sides=8)
    for q in (1, -1):
        sway = .05 * math.sin(ph * (2 if kind == 'walk' else 1) + q * .6)
        a0 = h + m @ np.array([.03, .13 * q, .30])
        a1 = a0 + m @ np.array([.02 + sway * .5, .05 * q, .15])
        a2 = a0 + m @ np.array([.10 + sway, .10 * q, .28])
        tube('stalk', sweep([a0, a1, a2], 14), .017, feet, sides=10)
        ball('bob', a2, .052, hide, paint=lambda d: np.broadcast_to(ROSE, d.shape), fine=(24, 16))
