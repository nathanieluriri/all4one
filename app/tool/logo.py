"""Makes every icon of the app from docs/specs/art/logo. Needs Pillow, numpy and cairosvg.

python3 tool/logo.py            writes them
python3 tool/logo.py --sheet OUT.png   also lays them side by side, at every size and under every mask
"""
import io, math, os, re, struct, sys
import xml.etree.ElementTree as xml
import cairosvg
import numpy as np
from PIL import Image, ImageChops, ImageDraw

APP = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(APP, '../docs/specs/art/logo')
RES = os.path.join(APP, 'android/app/src/main/res')
NS = '{http://www.w3.org/2000/svg}'


def read(name): return open(f'{ART}/{name}.svg').read()
def png(svg, size, box=None):
    if box: svg = re.sub(r'viewBox="[^"]*"', f'viewBox="{box}"', svg, count=1)
    return Image.open(io.BytesIO(cairosvg.svg2png(bytestring=svg.encode(), output_width=size, output_height=size))).convert('RGBA')
def put(path, data):
    os.makedirs(os.path.dirname(f'{APP}/{path}'), exist_ok=True)
    data.save(f'{APP}/{path}', optimize=True) if isinstance(data, Image.Image) else open(f'{APP}/{path}', 'wb' if isinstance(data, bytes) else 'w').write(data)


# ---------------------------------------------------------------- one colour without masks

def split(p, t):
    """The part of a curve before t and the part after it."""
    a, b, c = [p[i] + (p[i + 1] - p[i]) * t for i in range(3)]
    d, e = a + (b - a) * t, b + (c - b) * t
    m = d + (e - d) * t
    return [p[0], a, d, m], [m, e, c, p[3]]


def pen(d):
    out, at, start = [], None, None
    for cmd, args in re.findall(r'([MLCZ])([^MLCZ]*)', d):
        v = [complex(*q) for q in np.array(re.findall(r'-?[\d.]+', args), float).reshape(-1, 2)]
        if cmd == 'M': at = start = v[0]
        elif cmd == 'L': out.append([at, v[0]]); at = v[0]
        elif cmd == 'C': out.append([at, *v]); at = v[2]
        elif abs(at - start) > 1e-6: out.append([at, start])
    return out


def draw(parts):
    n = lambda c: f'{c.real:.2f} {c.imag:.2f}'
    return 'M' + n(parts[0][0]) + ''.join(('C' if len(p) == 4 else 'L') + ' '.join(map(n, p[1:])) for p in parts) + 'Z'


def plain(svg):
    """Cuts by hand what the mask of the one-colour files takes away: the nook and a gap round the ribbon."""
    root = xml.fromstring(svg)
    hole, ribbon = (p.get('d') for p in root.iter(NS + 'mask').__next__().findall(NS + 'path'))
    four, bar = (p.get('d') for g in root.iter(NS + 'g') if g.get('mask') for p in g.findall(NS + 'path'))
    gap = 5.4 / 2
    r = pen(ribbon)
    left, right = min(p[0].real for p in r) - gap, max(p[0].real for p in r) + gap
    # The gap is round where the ribbon is.
    mid = complex(r[0][3].real, r[0][0].imag)
    radius = mid.real - left
    crown, _, _, heel, _ = pen(four)
    _, floor, knee, slant, *_ = pen(hole)
    curve = lambda p, t: p[0] * (1 - t) ** 3 + 3 * p[1] * t * (1 - t) ** 2 + 3 * p[2] * t * t * (1 - t) + p[3] * t ** 3
    crown = split(crown, next(t for t in np.linspace(0, 1, 20001) if abs(curve(crown, t) - mid) < radius))[0]
    a = np.angle(crown[3] - mid)
    arc = [mid + radius * np.exp(1j * q) for q in np.linspace(a, -math.pi, 6)]
    door = slant[0] + (slant[1] - slant[0]) * (left - slant[0].real) / (slant[1] - slant[0]).real
    to = [*arc, door, slant[0]]
    body = [crown, *([p, q] for p, q in zip(to, to[1:])), knee[::-1], *([p, q] for p, q in zip([floor[1], complex(left, floor[1].imag), complex(left, heel[0].imag)], [complex(left, floor[1].imag), complex(left, heel[0].imag), heel[0]])), heel]
    _, up, low, *_ = pen(bar)
    tip = [[complex(right, up[0].imag), up[0]], up, low, [low[3], complex(right, low[3].imag)]]
    fill = '#fff'
    eyes = ''.join(xml.tostring(e, encoding='unicode').replace('ns0:', '').replace(' xmlns:ns0="http://www.w3.org/2000/svg"', '') for e in root.iter(NS + 'ellipse'))
    inner = ''.join(f'<path d="{d}" fill="{fill}"/>' for d in (draw(body), draw(tip), ribbon)) + eyes
    moved = next((g.get('transform') for g in root.iter(NS + 'g') if g.get('transform')), None)
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="108" height="108" viewBox="0 0 108 108">{f"<g transform={chr(34)}{moved}{chr(34)}>{inner}</g>" if moved else inner}</svg>'


# ---------------------------------------------------------------- Android drawables

def round_(e):
    x, y, rx, ry = float(e.get('cx')), float(e.get('cy')), float(e.get('rx') or e.get('r')), float(e.get('ry') or e.get('r'))
    return f'M{x - rx:.2f} {y:.2f}a{rx:.2f} {ry:.2f} 0 1 0 {2 * rx:.2f} 0a{rx:.2f} {ry:.2f} 0 1 0 {-2 * rx:.2f} 0Z'


def colour(c):
    c = c.lstrip('#')
    return '#FF' + (''.join(q * 2 for q in c) if len(c) == 3 else c).upper()


def shapes(e, deep=1):
    out, tab = '', '    ' * deep
    for k in e:
        tag = k.tag.replace(NS, '')
        if tag == 'g':
            m = re.match(r'translate\(([-\d.]+) ([-\d.]+)\) scale\(([-\d.]+)\)', k.get('transform'))
            out += f'{tab}<group android:translateX="{m[1]}" android:translateY="{m[2]}" android:scaleX="{m[3]}" android:scaleY="{m[3]}">\n{shapes(k, deep + 1)}{tab}</group>\n'
        elif tag == 'rect':
            w, h = k.get('width'), k.get('height')
            out += f'{tab}<path android:pathData="M0 0H{w}V{h}H0Z" android:fillColor="{colour(k.get("fill"))}"/>\n'
        else:
            out += f'{tab}<path android:pathData="{k.get("d") or round_(k)}" android:fillColor="{colour(k.get("fill"))}"/>\n'
    return out


def vector(svg, dp=108, box=108, move=0):
    body = shapes(xml.fromstring(svg), 2 if move else 1)
    if move: body = f'    <group android:translateX="{move}" android:translateY="{move}">\n{body}    </group>\n'
    return f'<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="{dp}dp" android:height="{dp}dp" android:viewportWidth="{box}" android:viewportHeight="{box}">\n{body}</vector>\n'


# ---------------------------------------------------------------- all of them

def small(size):
    """Up to 64 pixels the ribbon and the foot of the nook stand on whole pixels. Up to 24 rays and pupils are only noise."""
    svg = read('icon')
    if size > 64: return png(svg, size)
    if size <= 24: svg = re.sub(r'(<path d="M54 54L[^>]*>|<ellipse[^>]*#1E1640[^>]*>|<circle[^>]*>)', '', svg)
    px = 108 / size
    k = {16: 3, 24: 5, 32: 6, 48: 9, 64: 12}[size] * px / 19.5
    x, y = round((54 + (57.5 - 53.4) * k) / px) * px - 57.5 * k, round((54 + (58.4 - 54.4) * k) / px) * px - 58.4 * k
    return png(re.sub(r'translate\([^)]*\) scale\([^)]*\)', f'translate({x:.3f} {y:.3f}) scale({k:.4f})', svg), size * 8).resize((size, size), Image.BOX)


def ico(sizes):
    pics = []
    for s in sizes:
        out = io.BytesIO(); small(s).save(out, 'PNG'); pics.append(out.getvalue())
    head, at = struct.pack('<3H', 0, 1, len(sizes)), 6 + 16 * len(sizes)
    for s, p in zip(sizes, pics):
        head += struct.pack('<4B2H2I', s % 256, s % 256, 0, 0, 1, 32, len(p), at); at += len(p)
    return head + b''.join(pics)


def splash(night, move):
    """The mark on the system's own splash, 2.2 dp for each unit as in lib/ui/splash.dart, eyes shut. With [move] they open, look round and blink."""
    svg = read('mark' if night else 'mark-day')
    root = xml.fromstring(svg)
    den = [k for k in root if k.tag != NS + 'path']
    base = {k: f'<path d="{k.get("d")}" fill="{k.get("fill")}"/>' for k in root if k.tag == NS + 'path'}
    back, front = list(base.values())[:4], list(base.values())[4:]
    part = lambda items, tab: ''.join(f'{" " * tab}<path android:pathData="{round_(k)}" android:fillColor="{colour(k.get("fill"))}"/>\n' for k in items)
    whites, pupils = [k for i, k in enumerate(den) if i % 3 == 0], [k for i, k in enumerate(den) if i % 3]
    flat = lambda ps: shapes(xml.fromstring('<svg xmlns="http://www.w3.org/2000/svg">' + ''.join(ps) + '</svg>'), 2)
    k = 2.2 * 108 / 288
    looks = part(whites, 12) + (f'            <group android:name="look">\n{part(pupils, 16)}            </group>\n' if move else '')
    body = f'''<vector{'' if move else ' xmlns:android="http://schemas.android.com/apk/res/android"'} android:width="288dp" android:height="288dp" android:viewportWidth="108" android:viewportHeight="108">
    <group android:translateX="{54 - 54.4 * k:.3f}" android:translateY="{54 - 54.4 * k:.3f}" android:scaleX="{k:.3f}" android:scaleY="{k:.3f}">
{flat(back)}        <group android:name="eyes" android:pivotY="51.3" android:scaleY=".08">
{looks}        </group>
{flat(front)}    </group>
</vector>
'''
    if not move: return body
    def acts(name, prop, steps):
        one = ''.join(f'                <objectAnimator android:propertyName="{prop}" android:startOffset="{at}" android:duration="{long}" android:valueFrom="{a}" android:valueTo="{b}" android:valueType="floatType"/>\n' for at, long, a, b in steps)
        return f'    <target android:name="{name}">\n        <aapt:attr name="android:animation">\n            <set>\n{one}            </set>\n        </aapt:attr>\n    </target>\n'
    return ('<animated-vector xmlns:android="http://schemas.android.com/apk/res/android" xmlns:aapt="http://schemas.android.com/aapt">\n    <aapt:attr name="android:drawable">\n' + body + '    </aapt:attr>\n'
            + acts('eyes', 'scaleY', [(60, 110, .08, 1), (700, 50, 1, .08), (770, 90, .08, 1)]) + acts('look', 'translateX', [(230, 90, 0, -2), (480, 90, -2, .2)]) + '</animated-vector>\n')


def make():
    res = 'android/app/src/main/res'
    mono = plain(read('mono'))
    put(f'{res}/drawable/ic_launcher_back.xml', vector(read('android-back')))
    put(f'{res}/drawable/ic_launcher_front.xml', vector(read('android-front')))
    put(f'{res}/drawable/ic_launcher_mono.xml', vector(plain(read('android-mono'))))
    put(f'{res}/drawable/ic_logo.xml', vector(mono, 24, 78, -15.4))
    for night, name in ((True, 'splash_night'), (False, 'splash_day')):
        put(f'{res}/drawable/{name}.xml', splash(night, False))
        put(f'{res}/drawable-v31/{name}.xml', splash(night, True))
    for name, k in dict(mdpi=1, hdpi=1.5, xhdpi=2, xxhdpi=3, xxxhdpi=4).items():
        size, edge = round(48 * k), round(2 * k)
        pic = Image.new('RGBA', (size, size)); pic.paste(png(read('icon'), size - edge * 2), (edge, edge))
        put(f'{res}/mipmap-{name}/ic_launcher.png', pic)
    put('windows/runner/resources/app_icon.ico', ico([16, 24, 32, 48, 64, 128, 256]))
    put('linux/packaging/all4one.png', png(read('icon'), 512))


def mask(pic, kind):
    n, m = pic.width, Image.new('L', (pic.width * 4,) * 2)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, n * 4 - 1, n * 4 - 1), {'circle': n * 2, 'squircle': n * 1.2, 'square': n * .3}[kind], fill=255)
    pic = pic.copy(); pic.putalpha(ImageChops.multiply(pic.getchannel('A'), m.resize((n, n), Image.LANCZOS))); return pic


def sheet(out):
    pic = Image.new('RGB', (1760, 1130), '#2A2833'); draw_ = ImageDraw.Draw(pic); x = 24
    say = lambda x, y, s: draw_.text((x, y), s, fill='#B4B1C2')
    def lay(p, x, y): pic.paste(p, (x, y), p)
    say(24, 8, 'icon.svg, the Linux picture (512) and the seven of the Windows .ico, at their real size')
    lay(Image.open(f'{APP}/linux/packaging/all4one.png'), 24, 28); x = 556
    icon = Image.open(f'{APP}/windows/runner/resources/app_icon.ico')
    for s in (256, 128, 64, 48, 32, 24, 16):
        lay(icon.ico.getimage((s, s)).convert('RGBA'), x, 28); say(x, 32 + s, str(s)); x += s + 20
    say(556, 320, 'the small ones, 8 times as large'); x = 556
    for s in (16, 24, 32): lay(icon.ico.getimage((s, s)).convert('RGBA').resize((s * 8 // (2 if s == 32 else 1),) * 2, Image.NEAREST), x, 340); x += s * 8 // (2 if s == 32 else 1) + 20
    y = 570; say(24, y, 'Android 8 and later: both layers under the masks of phones (the middle 72 of 108), then themed, light and dark, then at 48')
    size = 200; full = round(size * 108 / 72); at = (full - size) // 2; crop = (at, at, at + size, at + size)
    both = png(read('android-back'), full); both.alpha_composite(png(read('android-front'), full)); both = both.crop(crop); x = 24
    for kind in ('circle', 'squircle', 'square'): lay(mask(both, kind), x, y + 20); x += size + 16
    for back, fore in (('#D3E8D3', '#1F3A26'), ('#253528', '#CFE9CF')):
        for kind in ('circle', 'squircle'):
            t = Image.new('RGBA', (size, size), back); m = png(plain(read('android-mono')), full).crop(crop); t.paste(Image.new('RGBA', (size, size), fore), (0, 0), m); lay(mask(t, kind), x, y + 20); x += size + 16
    x = 24
    for kind in ('circle', 'squircle', 'square'): lay(mask(both.resize((48, 48), Image.LANCZOS), kind), x, y + 236); x += 64
    y = 880; say(24, y, 'Android 7: 48, 72, 96, 144, 192'); x = 24
    for d in ('mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi'): p = Image.open(f'{RES}/mipmap-{d}/ic_launcher.png'); lay(p, x, y + 20); x += p.width + 14
    say(700, y, 'notification, white on dark and dark on light: 96, 48, 24 px, and 24 px 6 times as large'); m = plain(read('mono')); box = '15.4 15.4 78 78'
    for row, (back, fore) in enumerate((('#0B0A0F', '#FFFFFF'), ('#F8F7FB', '#3D3A4B'))):
        draw_.rectangle((700 + row * 420, y + 20, 1100 + row * 420, y + 210), fill=back); x = 716 + row * 420
        for s, k in ((96, 1), (48, 1), (24, 1), (24, 6)):
            q = png(m, s, box); t = Image.new('RGBA', (s, s), fore); t.putalpha(q.getchannel('A')); lay(t.resize((s * k, s * k), Image.NEAREST), x, y + 40); x += s * k + 16
    pic.save(out)


if __name__ == '__main__':
    make()
    if '--sheet' in sys.argv: sheet(sys.argv[sys.argv.index('--sheet') + 1])
