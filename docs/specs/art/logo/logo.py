"""The one4all mark: a four somebody lives in, with a bookmark for a stem. Writes every SVG the app needs.

python logo.py REDDIT_SANS_700.ttf OUT_DIR
"""
import math, os, sys
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen

C = dict(paper='#FFFFFF', lilac='#D9CCFF', deep='#6E48DB', ray='#7C58E6', dark='#2F1D66', ink='#1E1640', amber='#FFC15C', gold='#F5A524', night='#0B0A0F', day='#F8F7FB', text='#F2F1F6', textDay='#121118')
OUTER = 'M53.6 20.8C57.2 16.6 64 19.1 64 24.7L64 71.5L29.4 71.5C20.4 71.5 15.6 61 21.5 54.2Z'
HOLE = 'M58 34.6L58 58.4L36.3 58.4C34.6 58.4 33.7 56.4 34.8 55.1L54.9 33.3C56 32.1 58 32.9 58 34.6Z'
BAR = 'M29 58.4L83 58.4C86.6 58.4 89.4 61.3 89.4 65C89.4 68.6 86.6 71.5 83 71.5L29 71.5Z'
SHADE = 'M19.4 65.2L89.4 65.2C89.3 68.7 86.5 71.5 83 71.5L29.4 71.5C24.6 71.5 21 68.7 19.4 65.2Z'
RIBBON = 'M57.5 22.8C57.5 20.4 59.5 18.4 61.9 18.4L72.6 18.4C75 18.4 77 20.4 77 22.8L77 88C77 89.6 75.2 90.5 73.9 89.5L67.25 84.2L60.6 89.5C59.3 90.5 57.5 89.6 57.5 88Z'
FOLD = 'M57.5 58.4L77 58.4L77 65.2L57.5 71.5Z'

def p(d, fill, extra=''): return f'<path d="{d}" fill="{fill}" {extra}/>'
def eyes(look=(.8, .2), open_=1.0, dx=0.0, dy=0.0, size=1.0, sclera='#fff', pupil=None):
    o = ''
    for x in (45.4, 53.7):
        x += dx; y = 51.3 + dy; rx, ry = 3.95 * size, 5.1 * size
        o += f'<ellipse cx="{x:.2f}" cy="{y:.2f}" rx="{rx:.2f}" ry="{max(.35, ry * open_):.2f}" fill="{sclera}"/>'
        if open_ > .25: o += f'<ellipse cx="{x + look[0]:.2f}" cy="{y + look[1]:.2f}" rx="{rx * .58:.2f}" ry="{ry * .62 * open_:.2f}" fill="{pupil or C["ink"]}"/><circle cx="{x + look[0] + rx * .24:.2f}" cy="{y + look[1] - ry * .24 * open_:.2f}" r="{rx * .21:.2f}" fill="{sclera}"/>'
    return o
def mark(four=C['paper'], shade=C['lilac'], den=C['ink'], **k):
    return p(OUTER, four) + p(HOLE, den) + p(BAR, four) + p(SHADE, shade) + eyes(**k) + p(RIBBON, C['amber']) + p(FOLD, C['gold'])
def rays(col, n=14, r=92, turn=6):
    out = ''
    for i in range(n):
        a = math.radians(turn + i * 360 / n); w = math.radians(360 / n * (.30 if i % 2 else .18)); out += f'M54 54L{54 + r * math.cos(a - w):.2f} {54 + r * math.sin(a - w):.2f}L{54 + r * math.cos(a + w):.2f} {54 + r * math.sin(a + w):.2f}Z'
    return p(out, col)
def back(): return f'<rect width="108" height="108" fill="{C["deep"]}"/>' + rays(C['ray'])
def fit(s, k, cx=54.4, cy=54.4): return f'<g transform="translate({54 - cx * k:.3f} {54 - cy * k:.3f}) scale({k})">{s}</g>'

# one colour: the ribbon stands clear of the four, the eyes are holes in the den's light
MONO = ('<mask id="m"><rect width="108" height="108" fill="#fff"/><path d="' + HOLE + '" fill="#000"/><path d="' + RIBBON + '" fill="#000" stroke="#000" stroke-width="5.4"/></mask>')
def mono(col='#fff'):
    return f'<defs>{MONO}</defs><g mask="url(#m)">{p(OUTER, col)}{p(BAR, col)}</g>{p(RIBBON, col)}' + ''.join(f'<ellipse cx="{x}" cy="51.4" rx="3.3" ry="4.6" fill="{col}"/>' for x in (43.6, 51.4))

def word(font, text, x, base, size, fill):
    f = TTFont(font); gs = f.getGlyphSet(); cm = f.getBestCmap(); k = size / f['head'].unitsPerEm; d = ''; kern = -1.6
    for ch in text:
        g = cm[ord(ch)]; pen = SVGPathPen(gs, ntos=lambda v: f'{v:.2f}'.rstrip('0').rstrip('.')); gs[g].draw(TransformPen(pen, (k, 0, 0, -k, x, base))); d += pen.getCommands(); x += gs[g].width * k + kern
    return p(d, fill), x
def wordmark(font, fill, **k):
    a, x = word(font, 'one', 1.63, 71.5, 72, fill); s = 1.0; four = f'<g transform="translate({x - 17.2 + 3.5:.2f} 0)">{mark(**k)}</g>'
    b, x2 = word(font, 'all', x - 17.2 + 89.4 + 7.2, 71.5, 72, fill); return a + four + b, x2 + 1

def svg(body, w=108, h=108, box=None): return f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="{box or f"0 0 {w} {h}"}">{body}</svg>\n'
if __name__ == '__main__':
    font, out = sys.argv[1:3]; os.makedirs(out, exist_ok=True); w = lambda n, s: open(f'{out}/{n}.svg', 'w').write(s)
    full = f'<defs><clipPath id="t"><rect width="108" height="108" rx="25"/></clipPath></defs><g clip-path="url(#t)">{back()}{fit(mark(), 1.02)}</g>'
    w('mark', svg(mark())); w('mark-day', svg(mark(four=C['deep'], shade='#5636B8'))); w('icon', svg(full)); w('android-back', svg(back())); w('android-front', svg(fit(mark(), .80))); w('android-mono', svg(fit(mono(), .80))); w('mono', svg(mono()))
    for n, col, kw in (('wordmark-night', C['text'], {}), ('wordmark-day', C['textDay'], dict(four=C['deep'], shade='#5636B8'))):
        s, x = wordmark(font, col, **kw); w(n, svg(s, round(x), 96))
    print(sorted(os.listdir(out)))
