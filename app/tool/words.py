"""Packs docs/specs/data/words/*.json into assets/words/*.bin, which are smaller and read without parsing text.

    python3 tool/words.py

A file holds, for each word: its name (length, letters), width, height and the height of the Japanese word at the same
width (16 bits each), the length of its outline, and the outline: M, L, C and Z as 0 to 3 in the lowest two bits of a
byte with the number of repeats above them, then the steps from the last point, one byte each or -128 and 16 bits.
"""
import json, re, struct, pathlib, gzip

app = pathlib.Path(__file__).resolve().parent.parent
src = app.parent / 'docs/specs/data/words'
ARGS = {'M': 2, 'L': 2, 'C': 6, 'Z': 0}


def outline(d):
    tok = re.findall(r'[A-Za-z]|-?\d*\.?\d+', d)
    x = y = sx = sy = i = 0
    cmd, ops = '', []
    while i < len(tok):
        if tok[i].isalpha():
            cmd, i = tok[i], i + 1
        up = cmd.upper()
        n = [round(float(v)) for v in tok[i:i + ARGS[up]]]
        i += ARGS[up]
        if up == 'Z':
            ops.append((3, []))
            x, y = sx, sy
            continue
        if cmd.islower():
            n = [v + (y if k % 2 else x) for k, v in enumerate(n)]
        ops.append(('MLC'.index(up), [v - (y if k % 2 else x) for k, v in enumerate(n)]))
        x, y = n[-2:]
        if up == 'M':
            sx, sy, cmd = x, y, 'l' if cmd == 'm' else 'L'
    out, i = bytearray(), 0
    while i < len(ops):
        n = 1
        while i + n < len(ops) and n < 63 and ops[i + n][0] == ops[i][0]:
            n += 1
        out.append(n << 2 | ops[i][0])
        for _, a in ops[i:i + n]:
            for v in a:
                out += struct.pack('b', v) if -128 < v < 128 else struct.pack('>bh', -128, v)
        i += n
    return bytes(out)


ja = json.loads((src / 'ja.json').read_text())
for f in sorted(src.glob('*.json')):
    out = bytearray()
    for key, (w, h, d) in json.loads(f.read_text()).items():
        line = outline(d)
        out += bytes([len(key)]) + key.encode() + struct.pack('>HHHH', w, h, round(ja[key][1] * w / ja[key][0]), len(line)) + line
    (app / 'assets/words' / (f.stem + '.bin')).write_bytes(out)
    print(f.stem, f.stat().st_size, '->', len(out), 'packed', len(gzip.compress(out, 9)))
