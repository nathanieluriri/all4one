"""Paints the sound words and traces them into the word format of the effects library.

python letters.py words.tsv FONT.ttf JAPANESE_FONT.ttf OUT_DIR [lang,lang] [originals.json]

Writes OUT_DIR/<lang>.json, one [width, height, path] for every key, 520 wide.
"""
import csv, json, math, os, random, re, subprocess, sys, unicodedata, zlib
from concurrent.futures import ProcessPoolExecutor
import numpy as np
from scipy import ndimage
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops

EM = 300
FAT = int(os.environ.get('FAT', '9'))
MOODS = {
    #          grow  tilt  bounce slant  gap  bang
    'heavy':  (.34, 5, .02, .16, 7, 1.18),
    'crisp':  (.10, 3, .03, .14, 9, 1.0),
    'soft':   (.12, 8, .09, .06, 11, .95),
    'fast':   (.20, 2, .00, .42, 9, 1.0),
    'zap':    (.16, 6, .05, .18, 11, 1.05),
    'spark':  (.16, 4, .03, .20, 9, 1.05),
    'splash': (.16, 4, .04, .10, 9, 1.0),
    'rumble': (.20, 8, .07, .12, 7, 1.05),
    'word':   (.10, 1.5, .01, .22, 9, 1.15),
}

def blank(w, h): return Image.new('L', (int(w), int(h)), 0)

def wedge(d, x0, y0, x1, y1, a, b):
    """A brush stroke from one point to another that is a wide at the start and b at the end."""
    k = math.hypot(x1 - x0, y1 - y0) or 1; nx, ny = -(y1 - y0) / k, (x1 - x0) / k
    d.polygon([(x0 + nx * a / 2, y0 + ny * a / 2), (x1 + nx * b / 2, y1 + ny * b / 2), (x1 - nx * b / 2, y1 - ny * b / 2), (x0 - nx * a / 2, y0 - ny * a / 2)], fill=255)

def bang(rnd, size, down=False):
    h = int(EM * 1.02 * size); w = int(EM * .5 * size); m = blank(w, h); d = ImageDraw.Draw(m)
    top, tip = w * .60, w * .36
    d.polygon([(top - w * .27, h * .02), (top + w * .30, 0), (top + w * .20, h * .22), (tip + w * .09, h * .70), (tip - w * .07, h * .70), (top - w * .20, h * .26)], fill=255)
    c, r = (tip - w * .02, h * .865), w * .19
    d.polygon([(c[0] - r * 1.1, c[1] - r * .1), (c[0] + r * .05, c[1] - r * 1.05), (c[0] + r * 1.12, c[1] + r * .05), (c[0] - r * .02, c[1] + r * 1.1)], fill=255)
    m = m.filter(ImageFilter.GaussianBlur(3)).point(lambda v: 255 if v > 118 else 0)
    return m.rotate(180) if down else m

HOOK = {'Ɓ': 'B', 'Ɗ': 'D', 'Ƙ': 'K', 'Ƴ': 'Y'}

def letter(font, ch):
    base, marks = ch, ''
    if ch in HOOK: base = HOOK[ch]; marks = 'hook'
    else:
        n = unicodedata.normalize('NFD', ch); base, marks = (n[0], n[1:]) if ch < '\u2e80' else (ch, '')
    box = font.getbbox(base); up, down = int(EM * .42), int(EM * .30)
    w, h = box[2] - box[0] + 180, int(EM * .80)
    m = blank(w, h + up + down); d = ImageDraw.Draw(m)
    cap = font.getbbox('H'); d.text((90 - box[0], up - cap[1]), base, font=font, fill=255)
    a = np.array(m); ys, xs = np.where(a > 128); l, r, t, b = xs.min(), xs.max(), ys.min(), ys.max(); cx = (l + r) / 2; s = EM
    if '\u0300' in marks: wedge(d, cx - s * .20, t - s * .25, cx + s * .08, t - s * .06, s * .15, s * .05)
    if '\u0301' in marks: wedge(d, cx + s * .22, t - s * .27, cx - s * .05, t - s * .06, s * .16, s * .05)
    if '\u0303' in marks:
        for x0, y0, x1, y1 in ((-.24, -.08, -.10, -.18), (-.10, -.18, .08, -.09), (.08, -.09, .26, -.21)): wedge(d, cx + s * x0, t + s * y0, cx + s * x1, t + s * y1, s * .085, s * .085)
    if '\u0308' in marks:
        for x in (-.13, .15): d.ellipse([cx + s * x - s * .075, t - s * .21, cx + s * x + s * .075, t - s * .06], fill=255)
    if '\u0323' in marks: d.ellipse([cx - s * .09, b + s * .065, cx + s * .085, b + s * .225], fill=255)
    if '\u0327' in marks: wedge(d, cx + s * .01, b - 4, cx + s * .06, b + s * .10, s * .07, s * .09); wedge(d, cx + s * .08, b + s * .08, cx - s * .10, b + s * .18, s * .10, s * .03)
    if marks == 'hook':
        w0 = s * .115; head = ys < t + s * .16; l, r = xs[head].min(), xs[head].max(); ty = ys[xs > r - s * .05].min()
        if ch in 'ƁƊ': pts = [(l + s * .16, t + s * .055), (l - s * .05, t + s * .035), (l - s * .15, t + s * .10), (l - s * .165, t + s * .24)]
        else: pts = [(r - s * .09, ty + s * .10), (r + s * .01, ty - s * .03), (r + s * .12, ty - s * .02), (r + s * .15, ty + s * .12)]
        for i in range(3):
            q = w0 * (1 - .22 * i); wedge(d, *pts[i], *pts[i + 1], q, q * .8); d.ellipse([pts[i + 1][0] - q * .42, pts[i + 1][1] - q * .42, pts[i + 1][0] + q * .42, pts[i + 1][1] + q * .42], fill=255)
    return m, up

def holes(m, grow):
    """The closed counters of the letters, opened up a little so small words still read."""
    a = np.array(m) > 128
    return Image.fromarray(((ndimage.binary_fill_holes(a) & ~a) * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(grow))

def warp(m, f):
    a = np.array(m); h, w = a.shape; yy, xx = np.mgrid[0:h, 0:w].astype(np.float32); sx, sy = f(xx, yy, w, h)
    sx = np.clip(np.rint(sx), 0, w - 1).astype(int); sy = np.clip(np.rint(sy), 0, h - 1).astype(int); return Image.fromarray(a[sy, sx])

def paint(text, mood, font, seed, japanese=False):
    rnd = random.Random(seed); grow, tilt, bounce, slant, gap, big = MOODS[mood]
    chars = [c for c in unicodedata.normalize('NFC', text)]
    joined = []
    for c in chars:
        if unicodedata.combining(c) and joined: joined[-1] += c
        else: joined.append(c)
    body = [c for c in joined if c not in '!¡']; n = max(1, len(body) - 1)
    W = blank(EM * (len(joined) + 3) * 1.6, EM * 3.2); base = int(EM * 1.9); x = EM * .8; i = 0; edge = None
    for c in joined:
        if c == ' ': x += EM * .24; edge = None; i += 1; continue
        if c in '!¡':
            m = bang(rnd, big * (.92 if japanese else 1) * (1 + grow * .8) * (1 + .10 * rnd.random()), c == '¡').rotate(-rnd.uniform(3, 9) if c == '!' else 4, expand=True, resample=Image.BICUBIC); up = m.height - (0 if c == '!' else int(EM * .22))
        else:
            k = 1 + grow * (i / n if mood != 'word' else .5 - abs(i / n - .5))
            if mood == 'rumble': k *= 1.10 if i % 2 else .92
            m, up = letter(font, c); ink = up + EM * .72
            m = m.resize((int(m.width * k), int(m.height * k)), Image.LANCZOS); a = rnd.uniform(-tilt, tilt)
            before = m.height; m = m.rotate(a, expand=True, resample=Image.BICUBIC); up = ink * k + (m.height - before) / 2; i += 1
        a = np.array(m) > 128; cols = np.where(a.any(0))[0]; rows = np.where(a.any(1))[0]
        if not len(cols): x += EM * .3; continue
        m = m.crop((cols[0], 0, cols[-1] + 1, m.height)); a = a[:, cols[0]:cols[-1] + 1]
        y = int(base - up + rnd.uniform(-bounce, bounce) * EM)
        H = W.height; left = np.full(H, 10**6); has = a.any(1); first = a.argmax(1)
        for r in np.where(has)[0]:
            if 0 <= y + r < H: left[y + r] = first[r]
        if edge is not None:
            near = np.convolve(np.where(left < 10**6, 1, 0), np.ones(41), 'same') > 0
            pad = left.copy()
            for s in range(1, 14, 3): pad = np.minimum(pad, np.minimum(np.roll(left, s), np.roll(left, -s)))
            both = (edge > -10**6) & (pad < 10**6)
            x = (edge[both] - pad[both]).max() + gap * EM / 100 if both.any() else edge.max() + gap * EM / 100
        W.paste(255, (int(x), y), m)
        right = np.full(H, -10**6); last = a.shape[1] - 1 - a[:, ::-1].argmax(1)
        for r in np.where(has)[0]:
            if 0 <= y + r < H: right[y + r] = int(x) + last[r]
        edge = right
        for s in range(1, 14, 3): edge = np.maximum(edge, np.maximum(np.roll(right, s), np.roll(right, -s)))
        x = int(x) + a.shape[1]
    m = W.crop(W.getbbox()); m = m.filter(ImageFilter.MaxFilter(FAT)) if japanese and FAT > 1 else m; m = ImageChops.subtract(m, holes(m, 9)); pad = EM; big_ = blank(m.width + pad * 2, m.height + pad * 2); big_.paste(m, (pad, pad)); m = big_
    m = warp(m, lambda X, Y, w, h: (X + (Y - h / 2) * slant, Y))
    if mood == 'zap': m = warp(m, lambda X, Y, w, h: (X + EM * .05 * (2 * np.abs(((Y / (EM * .52)) % 1) * 2 - 1) - 1), Y))
    if mood == 'soft' and not japanese: open_ = holes(m, 13); m = ImageChops.subtract(m.filter(ImageFilter.GaussianBlur(EM * .045)).point(lambda v: 255 if v > 112 else 0), open_)
    if mood == 'rumble':
        rs = np.random.RandomState(seed); n1 = Image.fromarray((rs.rand(max(2, m.height // 26), max(2, m.width // 26)) * 255).astype(np.uint8)).resize(m.size, Image.BICUBIC); q = np.array(n1).astype(np.float32) / 255 - .5
        m = warp(m, lambda X, Y, w, h: (X + q * EM * .055, Y + q * EM * .035))
    a = np.array(m) > 128; ys, xs = np.where(a); d = ImageDraw.Draw(m); L, R, T, B = xs.min(), xs.max(), ys.min(), ys.max()
    if mood in ('heavy', 'fast', 'word', 'rumble'):
        cuts = {'heavy': 9, 'fast': 11, 'word': 8, 'rumble': 6}[mood]; ang = math.radians(-9 if mood == 'fast' else -28); cut = blank(*m.size); e = ImageDraw.Draw(cut)
        for _ in range(cuts * 6):
            if cuts <= 0: break
            k = rnd.randrange(len(xs)); px, py = xs[k], ys[k]
            if py < T + (B - T) * .35 and mood != 'fast': continue
            run = a[py, max(0, px - 200):px + 200].sum(); q = px
            while q < R and a[py, q]: q += 1
            if q - px > EM * .5: continue
            ln = rnd.uniform(.16, .34) * EM; wd = rnd.uniform(.012, .024) * EM; wedge(e, q + 8, py - 8 * math.tan(ang), q - ln * math.cos(ang), py - ln * math.sin(ang), wd * 1.7, .5); cuts -= 1
        m = ImageChops.subtract(m, cut); d = ImageDraw.Draw(m)
    if mood == 'fast':
        for _ in range(7):
            py = int(rnd.uniform(T + (B - T) * .12, B - (B - T) * .08)); row = np.where(a[py])[0]
            if len(row): wedge(d, row[0] + EM * .10, py, row[0] - EM * rnd.uniform(.22, .62), py + EM * .02, EM * rnd.uniform(.022, .05), .6)
    if mood == 'splash':
        # Paint runs only from the feet of the letters, and beside them nothing touches them, so every letter keeps its shape.
        parts, count = ndimage.label(a); feet = []
        for i in range(1, count + 1):
            own = parts == i; cols = np.where(own.any(0))[0]; low = own.shape[0] - 1 - own[::-1].argmax(0); high = np.where(own.any(1))[0]
            if high[-1] - high[0] < EM * .5 or not japanese and cols[-1] > R - EM * .12: continue
            foot = cols[low[cols] > high[-1] - EM * .09]; runs = np.split(foot, np.where(np.diff(foot) > 1)[0] + 1); run = max(runs, key=len); px = int(run.mean()); feet.append((px, low[px], len(run)))
        # Under a round letter a run would be a cedilla.
        rnd.shuffle(feet); feet = [f for f in feet if f[2] < EM * .3] or feet; long, ends = 1, []
        for px, py, room in feet[:max(2, (len(feet) + 2) // 2)]:
            ln = EM * rnd.uniform(.17, .22) * long; r = EM * .042; long = .62 if long == 1 else 1
            if a[py + 6:int(py + ln + r * 3), px - int(r * 2.5):px + int(r * 2.5)].any(): continue
            wedge(d, px, py - EM * .05, px, py + ln * .5, min(room * .8, r * 4.4), r * 1.15); wedge(d, px, py + ln * .4, px, py + ln, r * 1.15, r * 1.5); d.ellipse([px - r, py + ln - r, px + r, py + ln + r * 1.4], fill=255); ends.append((px, py + ln))
        falls = [(px - EM * .02, py + EM * .25, .062) for px, py in ends[:1]] + [(R - EM * .22, B + EM * .03, .072), (R - EM * .02, B - EM * .14, .055)]
        for px, py, r in falls:
            q = EM * r
            d.ellipse([px - q, py - q * 1.15, px + q, py + q * 1.15], fill=255)
    if mood == 'spark':
        cx, cy, r = R + EM * .10, T + EM * .02, EM * .26; pts = []
        for k in range(8):
            q = r if k % 2 == 0 else r * .17; t = k * math.pi / 4; pts.append((cx + math.sin(t) * q * (.72 if k in (2, 6) else 1), cy - math.cos(t) * q))
        d.polygon(pts, fill=255)
    return m.crop(m.getbbox())

def trace(m):
    m = m.resize((m.width * 2 // 3, m.height * 2 // 3), Image.LANCZOS).filter(ImageFilter.GaussianBlur(2.2)); w, h = m.size
    raw = b'P4\n%d %d\n' % (w, h) + m.point(lambda v: 255 if v > 128 else 0).convert('1', dither=0).tobytes()
    svg = subprocess.run(['potrace', '-s', '-t', '30', '-a', '1.15', '-O', '1.2', '-u', '1', '-o', '-', '-'], input=raw, capture_output=True, check=True).stdout.decode()
    k = 520 / w; out = []; at = (0, 0)
    put = lambda *v: ''.join(('' if i == 0 or n < 0 else ' ') + str(n) for i, n in enumerate(v))
    for p in re.findall(r'<path d="([^"]+)"', svg):
        x = y = 0
        for cmd, args in re.findall(r'([MmLlCcZz])([^MmLlCcZz]*)', p):
            v = [float(t) for t in args.split()]
            if cmd in 'Zz': out.append('z'); continue
            step = 6 if cmd in 'Cc' else 2
            for j in range(0, len(v), step):
                q = v[j:j + step]; pts = []
                for t in range(0, step, 2):
                    px, py = (q[t], q[t + 1]) if cmd.isupper() else (x + q[t], y + q[t + 1]); pts.append((px, py))
                x, y = pts[-1]; ints = [(round(a * k), round((h - b) * k)) for a, b in pts]
                if cmd in 'Mm' and j == 0: out.append('M' + put(*ints[0]))
                else: out.append(('c' if step == 6 else 'l') + put(*[n for a, b in ints for n in (a - at[0], b - at[1])]))
                at = ints[-1]
    return [520, round(h * k), ''.join(out)]

def job(a):
    lang, key, mood, text, fonts = a; f = ImageFont.truetype(fonts[1] if lang == 'ja' else fonts[0], EM)
    return lang, key, trace(paint(text, mood, f, zlib.crc32(f'{key}|{text}'.encode()), lang == 'ja'))

if __name__ == '__main__':
    table, latin, kana, out = sys.argv[1:5]; rows = list(csv.DictReader(open(table, encoding='utf8'), delimiter='\t', quoting=csv.QUOTE_NONE)); langs = [k for k in rows[0] if k not in ('key', 'mood', 'meaning')]
    if len(sys.argv) > 5 and sys.argv[5] != 'all': langs = sys.argv[5].split(',')
    kept = json.load(open(sys.argv[6])) if len(sys.argv) > 6 else {}
    jobs = [(l, r['key'], r['mood'], r[l], (latin, kana)) for l in langs for r in rows if not (l == 'ja' and r['key'] in kept)]
    done = {l: ({k: kept[k] for r in rows if (k := r['key']) in kept} if l == 'ja' else {}) for l in langs}
    with ProcessPoolExecutor(4) as ex:
        for l, k, w in ex.map(job, jobs, chunksize=4): done[l][k] = w
    os.makedirs(out, exist_ok=True)
    for l, w in done.items(): json.dump({r['key']: w[r['key']] for r in rows}, open(f'{out}/{l}.json', 'w'), separators=(',', ':'))
    print({l: f'{sum(len(json.dumps(v)) for v in w.values()) // 1024} KB' for l, w in done.items()})
