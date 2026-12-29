#!/usr/bin/env python3
"""Cuts the letters that our fonts lack for the twelve languages out of Noto Sans.

  tool/letters.py FOLDER     with NotoSans[wdth,wght].ttf, NotoSans-Italic[wdth,wght].ttf and OFL.txt from
                             https://github.com/google/fonts/tree/main/ofl/notosans

Writes assets/fonts/NotoLetters-*.ttf and its licence. Needs fonttools. The letters are drawn as high as those of
Reddit Sans, and lines keep its height, so that a fallback letter doesn't move its line.
"""
import glob, shutil, sys, unicodedata
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.ttLib.scaleUpem import scale_upem
from fontTools.varLib.instancer import instantiateVariableFont

# Every letter beyond a to z that one of the languages writes, and the marks that Yorùbá and Igbo put on them.
LETTERS = 'ɓɗƙƴ' 'ẹọṣ' 'ịụṅ' 'àáèéìíòóùú' 'āēīōū' 'ńǹḿ' 'âêîôûçœæëïüÿ' 'ñ¿¡' 'ãõäößẞ' 'ŋ' 'ʼ₦€£'
MARKS = '\u0300\u0301\u0304\u0307\u0323'
BASES = 'aeiounms'

root = Path(__file__).resolve().parent.parent
fonts = root / 'assets/fonts'


def main(src):
    want = {c for l in LETTERS for c in (l, l.upper()) if len(c) == 1} | set(MARKS)
    lack = set()
    for f in glob.glob(str(fonts / '*.ttf')):
        if 'NotoLetters' not in f:
            lack |= want - {chr(c) for c in TTFont(f).getBestCmap()}
    # A letter and its marks always come from one font.
    keep = lack | set(MARKS) | set(BASES) | set(BASES.upper()) | {'ı'}
    keep |= {unicodedata.normalize('NFC', b + m) for b in BASES + BASES.upper() for m in MARKS if len(unicodedata.normalize('NFC', b + m)) == 1}
    print('lacking:', ''.join(sorted(lack - set(MARKS))), [hex(ord(c)) for c in sorted(lack & set(MARKS))])

    like = TTFont(fonts / 'RedditSans-400.ttf')
    for slant, file, weights in (('', 'NotoSans[wdth,wght].ttf', (400, 500, 600, 700, 800)), ('Italic-', 'NotoSans-Italic[wdth,wght].ttf', (400, 700))):
        for w in weights:
            f = instantiateVariableFont(TTFont(Path(src) / file), {'wght': w, 'wdth': 100})
            o = subset.Options(layout_features=['mark', 'mkmk', 'ccmp', 'kern', 'locl'], name_IDs=[0, 1, 2, 13, 14], hinting=False, notdef_outline=True)
            s = subset.Subsetter(o)
            s.populate(unicodes=[ord(c) for c in keep])
            s.subset(f)
            em = f['head'].unitsPerEm
            by = like['OS/2'].sxHeight / like['head'].unitsPerEm / (f['OS/2'].sxHeight / em)
            scale_upem(f, round(em * by))
            f['head'].unitsPerEm = em
            for table, names in (('hhea', ('ascent', 'descent', 'lineGap')), ('OS/2', ('sTypoAscender', 'sTypoDescender', 'sTypoLineGap', 'usWinAscent', 'usWinDescent'))):
                for n in names:
                    setattr(f[table], n, round(getattr(like[table], n) * em / like['head'].unitsPerEm))
            f['OS/2'].fsSelection = f['OS/2'].fsSelection & ~128 | like['OS/2'].fsSelection & 128
            out = fonts / f'NotoLetters-{slant}{w}.ttf'
            f.save(out)
            print(out.name, out.stat().st_size, len(f.getBestCmap()))
    shutil.copy(Path(src) / 'OFL.txt', fonts / 'OFL-NotoLetters.txt')


main(sys.argv[1])
