#!/usr/bin/env python3
"""Makes assets/books/alice.epub, the book that a new reader can try: the words of 1865, which belong to everybody, with
a cover and a layout of our own.

  tool/alice.py FOLDER [--cover OUT.png]

FOLDER holds chapter-1.xhtml to chapter-12.xhtml and epigraph.xhtml, for example from src/epub/text of
https://github.com/standardebooks/lewis-carroll_alices-adventures-in-wonderland_john-tenniel. Only the words are taken
from them, with their paragraphs, verses and stresses. Needs cairosvg, fonttools and Pillow.
"""
import io, math, re, sys, zipfile
import xml.etree.ElementTree as xml
from pathlib import Path
from xml.sax.saxutils import escape

import cairosvg
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.ttLib import TTFont
from PIL import Image

APP = Path(__file__).resolve().parent.parent
H = '{http://www.w3.org/1999/xhtml}'
TITLE, AUTHOR = 'Alice’s Adventures in Wonderland', 'Lewis Carroll'


# ------------------------------------------------------------------- the words

def clean(s): return re.sub(r'[\u2060\u200a\u202f\u00ad]', '', re.sub(r'[ \t\r\n]+', ' ', s or ''))


def inline(e):
    out = escape(clean(e.text))
    for k in e:
        tag = k.tag.replace(H, '')
        inside = inline(k)
        if tag == 'br': out = out.rstrip() + '<br/>'
        elif tag == 'span':
            step = re.search(r'i(\d)', k.get('class') or '')
            out += '\u2003' * (int(step[1]) if step else 0) + inside.strip()
        elif tag in ('em', 'i'): out += f'<em>{inside}</em>'
        elif tag in ('b', 'strong'): out += f'<strong>{inside}</strong>'
        else: out += inside
        tail = escape(clean(k.tail))
        out += tail.lstrip() if tag == 'br' else tail
    return out


def blocks(e, verse=False):
    for k in e:
        tag = k.tag.replace(H, '')
        if tag in ('hgroup', 'header', 'figure', 'h2', 'h3'): continue
        if tag == 'p': yield f'<p class="verse">{inline(k).strip()}</p>' if verse else f'<p>{inline(k).strip()}</p>'
        else: yield from blocks(k, verse or tag == 'blockquote')


# The tale of the Mouse was printed as a tail, two words to a line. Told aloud it needs its rhymes.
RHYMES = 'That he met|‘Let us|Come, I’ll|We must|For really|I’ve nothing|Said the mouse|‘Such a|With no jury|would be|‘I’ll be judge|said cunning|‘I’ll try|and condemn'


def tale(p):
    text = re.sub(r'\s+', ' ', p.replace('<br/>', ' ').replace('\u2003', ' '))
    for start in RHYMES.split('|'):
        text, n = re.subn(rf' (?=(?:<em>)?{start})', '<br/>', text, count=1, flags=re.I)
        assert n, start
    return text


def chapter(path):
    root = xml.fromstring(path.read_text(encoding='utf-8'))
    section = root.find(f'.//{H}section')
    title = next((clean(''.join(p.itertext())) for p in section.iter(f'{H}p') if 'title' in (p.get('{http://www.idpf.org/2007/ops}type') or '')), '')
    return title, [tale(b) if 'Fury said to' in b else b for b in blocks(section)]


def page(title, body): return f'''<?xml version="1.0" encoding="utf-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml" xml:lang="en-GB" lang="en-GB">
<head><title>{escape(title)}</title><link rel="stylesheet" type="text/css" href="book.css"/></head>
<body>
{body}
</body>
</html>
'''


CSS = '''p { margin: 0; text-indent: 1.4em }
h1 { margin: 1em 0 1.4em; text-align: center }
.number { margin: 2em 0 0; text-indent: 0; text-align: center }
h1 + p, .verse, .end { text-indent: 0 }
.verse { margin: 1em 1.6em }
.end { margin: 2em 0; text-align: center }
'''


# ------------------------------------------------------------------- the cover

def words(text, weight, size, x, y, fill, room=None):
    font = TTFont(APP / f'assets/fonts/RedditSans-{weight}.ttf')
    cmap, glyphs, em = font.getBestCmap(), font.getGlyphSet(), font['head'].unitsPerEm
    wide = sum(glyphs[cmap[ord(c)]].width for c in text) / em
    size = min(size, room / wide) if room else size
    at, out = 0, []
    for c in text:
        pen = SVGPathPen(glyphs)
        glyphs[cmap[ord(c)]].draw(pen)
        out.append(f'<path transform="translate({at})" d="{pen.getCommands()}"/>')
        at += glyphs[cmap[ord(c)]].width
    k = size / em
    return f'<g fill="{fill}" transform="translate({x} {y}) scale({k} {-k})">{"".join(out)}</g>'


def hole(cx, cy, rx, ry, turn, fill):
    """A ring of earth: an ellipse that somebody dug by hand."""
    pts = []
    for i in range(14):
        a = i / 14 * math.tau
        r = 1 + .035 * math.sin(a * 3 + turn) + .022 * math.sin(a * 5 - turn * 2)
        pts.append((cx + math.cos(a) * rx * r, cy + math.sin(a) * ry * r))
    d = f'M{(pts[-1][0] + pts[0][0]) / 2:.1f} {(pts[-1][1] + pts[0][1]) / 2:.1f}'
    for i, (x, y) in enumerate(pts):
        nx, ny = pts[(i + 1) % 14]
        d += f'Q{x:.1f} {y:.1f} {(x + nx) / 2:.1f} {(y + ny) / 2:.1f}'
    return f'<path d="{d}Z" fill="{fill}"/>'


def card(x, y, turn, ink, pip, s=1.0):
    heart = 'M0 14C-20 0 -16 -16 -6 -16C-2 -16 0 -12 0 -10C0 -12 2 -16 6 -16C16 -16 20 0 0 14Z'
    spade = 'M0 -17C-20 -2 -15 9 -7 9C-4 9 -2 8 -1 6L-4 16L4 16L1 6C2 8 4 9 7 9C15 9 20 -2 0 -17Z'
    return f'<g transform="translate({x} {y}) rotate({turn}) scale({s})"><rect x="-32" y="-45" width="64" height="90" rx="9" fill="#FFFFFF"/><path d="{heart if pip == "heart" else spade}" transform="scale(1.15)" fill="{ink}"/></g>'


def cover():
    violet, ink, lilac, amber, gold = '#6E48DB', '#1E1640', '#D9CCFF', '#FFC15C', '#F5A524'
    cx, cy = 300, 640
    # The near edge of the hole hides the rest of the rabbit.
    clip = f'<clipPath id="in"><rect width="600" height="672"/>{hole(cx, cy + 28, 168, 112, 3.8, ink)}</clipPath>'
    rings = ''.join(hole(cx, cy + d, rx, ry, turn, fill) for rx, ry, d, turn, fill in [
        (392, 318, 0, .4, '#7D58E6'), (326, 262, 4, 1.3, '#5636B8'), (264, 210, 10, 2.1, '#432896'), (206, 162, 18, 2.9, '#2F1D66'), (168, 112, 28, 3.8, ink)])
    ear = 'M-24 0C-44 -70 -40 -168 -6 -186C28 -170 34 -76 22 0Z'
    inner = 'M-12 -14C-24 -70 -20 -138 -5 -156C12 -140 16 -72 10 -14Z'
    rabbit = f'''
  <g transform="translate(258 566) rotate(-9)"><path d="{ear}" fill="#FFFFFF"/><path d="{inner}" fill="{lilac}"/></g>
  <g transform="translate(340 566) rotate(17)"><path d="{ear}" fill="#FFFFFF"/><path d="{inner}" fill="{lilac}"/></g>
  <path d="M190 860C190 760 230 716 300 716C370 716 410 760 410 860Z" fill="{amber}"/><path d="M262 716H338L300 800Z" fill="#FFFFFF"/>
  <path d="M300 520C362 520 396 566 396 622C396 690 356 742 300 742C244 742 204 690 204 622C204 566 238 520 300 520Z" fill="#FFFFFF"/>
  <ellipse cx="262" cy="612" rx="17" ry="23" fill="{ink}"/><circle cx="268" cy="603" r="6" fill="#FFFFFF"/>
  <ellipse cx="338" cy="612" rx="17" ry="23" fill="{ink}"/><circle cx="344" cy="603" r="6" fill="#FFFFFF"/>
  <path d="M288 648C288 641 312 641 312 648C312 656 304 660 300 660C296 660 288 656 288 648Z" fill="{violet}"/>
  <path d="M300 660V670M300 670C294 680 280 678 278 670M300 670C306 680 320 678 322 670" fill="none" stroke="{ink}" stroke-width="5" stroke-linecap="round"/>
  <path d="M300 757C284 742 266 740 264 748V768C266 776 284 772 300 757C316 742 334 740 336 748V768C334 776 316 772 300 757Z" fill="{violet}"/>'''
    paws = ''.join(f'<path d="M{x - 34} 742C{x - 36} 704 {x + 36} 704 {x + 34} 742C{x + 34} 768 {x - 34} 768 {x - 34} 742Z" fill="#FFFFFF"/><path d="M{x - 11} 744v14M{x + 11} 744v14" stroke="{lilac}" stroke-width="5" stroke-linecap="round"/>' for x in (214, 386))
    watch = f'''
  <path d="M396 752C420 800 452 782 462 742" fill="none" stroke="{gold}" stroke-width="6" stroke-linecap="round" stroke-dasharray="2 11"/>
  <g transform="translate(474 700) rotate(14)"><rect x="-9" y="-62" width="18" height="16" rx="5" fill="{gold}"/><circle r="47" fill="{gold}"/><circle r="36" fill="#FFFFFF"/>
  <path d="M0 0V-23M0 0L15 9" stroke="{ink}" stroke-width="6" stroke-linecap="round"/><circle r="4.500" fill="{ink}"/></g>'''
    cup = f'<g transform="translate(94 500) rotate(-24)"><path d="M30 -14C54 -20 54 18 24 14" fill="none" stroke="{amber}" stroke-width="9"/><path d="M-38 -26H36C36 14 22 30 -1 30C-24 30 -38 14 -38 -26Z" fill="{amber}"/><ellipse cx="-1" cy="-26" rx="37" ry="9" fill="{gold}"/><ellipse cx="-1" cy="-25" rx="29" ry="5.500" fill="#8A5A0B"/></g>'
    key = f'<g transform="translate(74 634) rotate(38)" fill="none" stroke="{amber}" stroke-width="9" stroke-linecap="round"><circle r="15"/><path d="M15 0H62M48 2V15M60 2V13"/></g>'
    # The library puts its marks into the top corners, so the title begins below them.
    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 600 900"><defs>{clip}</defs><rect width="600" height="900" fill="{violet}"/>{rings}
{card(520, 486, 19, '#D93A40', 'heart')}{card(548, 604, -28, ink, 'spade', .72)}{cup}{key}<g clip-path="url(#in)">{rabbit}</g><g transform="translate(0 14)">{paws}{watch}</g>
{words('Alice’s', 700, 134, 44, 204, '#FFFFFF')}{words('Adventures in', 600, 54, 47, 266, lilac)}{words('Wonderland', 700, 120, 46, 356, '#FFFFFF', 500)}
{words(AUTHOR, 700, 34, 48, 878, '#FFFFFF')}</svg>'''
    big = Image.open(io.BytesIO(cairosvg.svg2png(bytestring=svg.encode(), output_width=1600))).convert('RGB').resize((800, 1200), Image.LANCZOS)
    out = io.BytesIO()
    big.quantize(128, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).save(out, 'PNG', optimize=True)
    return out.getvalue()


# ------------------------------------------------------------------- the book

def main(src):
    parts = []
    for i in range(1, 13):
        title, body = chapter(Path(src) / f'chapter-{i}.xhtml')
        end = '\n<p class="end">The End</p>' if i == 12 else ''
        parts.append((f'chapter-{i:02}', title, f'<p class="number">Chapter {i}</p>\n<h1>{escape(title)}</h1>\n' + '\n'.join(body) + end))
    # The verses that Carroll put before the story stand after it, so that the first page begins with Alice.
    _, poem = chapter(Path(src) / 'epigraph.xhtml')
    parts.append(('verses', 'All in the Golden Afternoon', '<h1>All in the Golden Afternoon</h1>\n' + '\n'.join(poem)))

    files = {
        'META-INF/container.xml': '<?xml version="1.0"?>\n<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="book/book.opf" media-type="application/oebps-package+xml"/></rootfiles></container>\n',
        'book/book.css': CSS,
        'book/cover.png': cover(),
        'book/nav.xhtml': page('Contents', '<nav xmlns:epub="http://www.idpf.org/2007/ops" epub:type="toc"><h1>Contents</h1><ol>\n' + '\n'.join(f'<li><a href="{f}.xhtml">{escape(t)}</a></li>' for f, t, _ in parts) + '\n</ol></nav>'),
        'book/book.opf': f'''<?xml version="1.0" encoding="utf-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id" xml:lang="en-GB">
<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
<dc:identifier id="id">urn:all4one:alice</dc:identifier>
<dc:title>{TITLE}</dc:title>
<dc:creator>{AUTHOR}</dc:creator>
<dc:language>en-GB</dc:language>
<dc:date>1865</dc:date>
<dc:rights>Public domain</dc:rights>
<meta property="dcterms:modified">2026-01-01T00:00:00Z</meta>
<meta name="cover" content="cover"/>
</metadata>
<manifest>
<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
<item id="css" href="book.css" media-type="text/css"/>
<item id="cover" href="cover.png" media-type="image/png" properties="cover-image"/>
''' + '\n'.join(f'<item id="{f}" href="{f}.xhtml" media-type="application/xhtml+xml"/>' for f, _, _ in parts) + '\n</manifest>\n<spine>\n' + '\n'.join(f'<itemref idref="{f}"/>' for f, _, _ in parts) + '\n</spine>\n</package>\n',
    } | {f'book/{f}.xhtml': page(t, b) for f, t, b in parts}
    out = APP / 'assets/books/alice.epub'
    out.parent.mkdir(exist_ok=True)
    with zipfile.ZipFile(out, 'w') as z:
        # The kind of file comes first and as it is, as the format asks.
        for name, data in [('mimetype', 'application/epub+zip'), *files.items()]:
            z.writestr(zipfile.ZipInfo(name, (2026, 1, 1, 0, 0, 0)), data, zipfile.ZIP_STORED if name == 'mimetype' else zipfile.ZIP_DEFLATED, 9)
    print(out, out.stat().st_size, 'bytes,', len(files['book/cover.png']), 'of them the cover')


if '--cover' in sys.argv: Path(sys.argv[sys.argv.index('--cover') + 1]).write_bytes(cover())
else: main(sys.argv[1])
