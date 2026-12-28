"""Silk, a fluffy jumping spider."""
import math

import numpy as np

from kit import *

PIC = dict(w=300, h=228, span=2.95, ground=.82)

AMBER, GOLD, BROWN, DARK, MILK = rgb('FFAE3D'), rgb('FFCF75'), rgb('9A5518'), rgb('4A260C'), rgb('FFF0D2')

# hip, resting foot, thigh, shin
LEGS = [
    ((.20, .30), (.86, .86), .50, .62),
    ((.06, .32), (.30, 1.00), .46, .58),
    ((-.12, .30), (-.36, .98), .46, .58),
    ((-.26, .22), (-.92, .74), .52, .68),
]


def build(kind, t):
    walk = kind == 'walk'
    ph = t * TAU
    hear = kind == 'listen'
    idle, air, sleep = kind == 'idle', kind == 'air', kind == 'sleep'
    breath = math.sin(ph) * (.5 if idle else 1 if sleep else 0)
    z = .47 + (.018 * math.cos(2 * ph) if walk else .012 * breath) - (.17 if sleep else 0) + (.55 if air else 0)
    pitch = (.03 * math.sin(2 * ph) if walk else .02 * breath) + (.10 if air else 0)
    roll = .035 * math.sin(ph) if walk else 0
    look = .10 * math.sin(ph) if idle else 0
    if hear:
        # Two nods to a loop
        pitch, roll, z = .11 * math.sin(2 * ph), .07 * math.sin(ph), z - .022 * abs(math.sin(ph))

    # Body
    fur = skin('fur', rough=.62, sheen=.5)
    hide = skin('hide', rough=.7)

    def head_paint(d):
        c = mix(np.broadcast_to(AMBER, d.shape), np.broadcast_to(BROWN, d.shape), smooth(.45, .95, d[..., 2]) * smooth(.1, -.5, d[..., 0]))
        face = smooth(.45, .85, d[..., 0]) * smooth(.35, -.35, d[..., 2])
        return mix(c, np.broadcast_to(MILK, d.shape), face)

    head = ball('head', (.20, 0, z + .16), (.46, .47, .42), hide, turn=(roll, -pitch, look), paint=head_paint)
    fuzz_ball(head, 15000, .055, .0045, fur, head_paint, 3, lean=.7, keep=lambda d: ~((d[:, 0] > .52) & (np.abs(d[:, 1]) < .72) & (d[:, 2] > -.28) & (d[:, 2] < .52)))

    def back_paint(d):
        x, y, up = d[..., 0], np.abs(d[..., 1]), d[..., 2]
        c = mix(np.broadcast_to(GOLD, d.shape), np.broadcast_to(AMBER, d.shape), smooth(-.4, .5, up))
        chevron = np.sin((x * 1.0 + y * .55) * 11 + 1.2)
        mark = smooth(.25, .6, chevron) * smooth(.62, .30, y) * smooth(.05, .35, up)
        c = mix(c, np.broadcast_to(DARK * 1.4, d.shape), mark * .9)
        return mix(c, np.broadcast_to(MILK, d.shape), smooth(-.25, -.7, up))

    swell = 1 + .025 * breath
    tail = ball('back', (-.50, .02 * math.sin(ph) if walk else 0, z + .10 + (.02 * math.sin(2 * ph + 1) if walk else 0)), (.45 * swell, .41 * swell, .38 * swell), hide, turn=(roll, .16 - pitch * 1.5, -look * .5), paint=back_paint)
    fuzz_ball(tail, 16000, .072, .0046, fur, back_paint, 5, lean=1.0)

    # Eyes
    f = np.array(head['m'])
    shut = {'sleep': .93, 'listen': .93 * smooth(.35, .5, t) * smooth(.98, .86, t)}.get(kind, 0)
    if idle:
        shut = float(np.interp(t, [0, .60, .645, .69, 1], [0, 0, 1, 0, 0]))
    lid = skin('lid', color=mix(AMBER, BROWN, .25), rough=.7, sheen=.6)
    for s in (1, -1):
        at = head['at'] + f @ np.array([.345, .195 * s, .045])
        eye(at, .188, f @ np.array([1, .14 * s, .06]), iris='B4640F', white=False, pupil=.44, wide=1.2, lid=shut, lid_skin=lid)
        at = head['at'] + f @ np.array([.215, .385 * s, .135])
        eye(at, .090, f @ np.array([.72, .80 * s, .15]), iris='8A4A10', white=False, pupil=.5, wide=1.1, lid=shut, lid_skin=lid)
        at = head['at'] + f @ np.array([-.06, .36 * s, .265])
        eye(at, .040, f @ np.array([.2, .9 * s, .5]), iris='7A3F0C', white=False)

    if not sleep and not idle:
        headphones(head['at'], f, .47, .44, back=-.02, size=1.05)

    # Feelers under the face
    for s in (1, -1):
        wig = .05 * math.sin(ph * (2 if walk else 3) + s) * (0 if sleep else 1)
        a = head['at'] + f @ np.array([.33, .13 * s, -.20])
        p = sweep([a, a + f @ np.array([.11, .05 * s, -.02 + wig]), a + f @ np.array([.14, .04 * s, -.12 + wig]), a + f @ np.array([.10, .015 * s, -.18 + wig])], 14)
        k = tube('feeler', p, lambda u: .048 - .010 * u, hide, paint=lambda U, A: np.broadcast_to(MILK, U.shape + (3,)), sides=14)
        fuzz_tube(k, 1100, .036, .0042, fur, 20 + s)

    # Legs
    for i, (hip, rest, a, b) in enumerate(LEGS):
        for s in (1, -1):
            h = head['at'] + f @ np.array([hip[0] - .14, hip[1] * s, -.22])
            foot = np.array([rest[0], rest[1] * s, 0.0])
            if walk:
                g = (t + (.5 if (i + (s > 0)) % 2 else 0) + i * .06) % 1
                if g < .62:
                    foot[0] += .30 * (1 - 2 * g / .62)
                else:
                    q = (g - .62) / .38
                    foot[0] += .30 * (2 * (q * q * (3 - 2 * q)) - 1)
                    foot[2] = .24 * math.sin(q * math.pi)
            elif idle and i == 0 and s == -1:
                # Lifts a front foot now and then.
                up = float(np.interp(t, [0, .12, .22, .42, .52, 1], [0, 0, 1, 1, 0, 0]))
                foot = foot * (1 - up) + np.array([.62, -.98, .98 + .09 * math.sin(ph * 6)]) * up
            elif hear and i == 0 and s == -1:
                foot[2] = .10 * max(0, math.sin(2 * ph + .6))
            elif air:
                wave = .06 * math.sin(ph + i * 1.7 + s)
                foot = np.array([rest[0] * .74 + .05, rest[1] * .72 * s, z - .36 - .06 * i + wave])
            elif sleep:
                foot = np.array([rest[0] * .66 + (.06 if i < 2 else -.02), rest[1] * .80 * s, 0])
            k = bend(h, foot, a, b, up=(0, .7 * s, 1))
            mid = k + (foot - k) * .55 + np.array([0, .03 * s, .03])
            path = sweep([h, h + (k - h) * .55 + np.array([0, 0, .03]), k, mid, foot + (0, 0, .015)], 34)

            def paint(U, A):
                c = mix(np.broadcast_to(AMBER, U.shape + (3,)), np.broadcast_to(BROWN, U.shape + (3,)), smooth(.34, .40, U) * smooth(.54, .48, U))
                c = mix(c, np.broadcast_to(BROWN, U.shape + (3,)), smooth(.70, .75, U) * smooth(.88, .82, U))
                return mix(c, np.broadcast_to(MILK, U.shape + (3,)), smooth(.88, .93, U))

            thick = 1.18 if i == 0 else 1
            leg = tube('leg', path, lambda u: thick * (.066 - .030 * u + .016 * np.exp(-((u - .43) / .05) ** 2) + .012 * np.exp(-((u - .97) / .05) ** 2)), hide, paint=paint, sides=16)
            fuzz_tube(leg, 2600, .040, .0040, fur, 100 + i * 2 + (s > 0), lean=.9)
