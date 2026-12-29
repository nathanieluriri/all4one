import sys, re, glob, os
sys.path.insert(0, sys.argv[1])
import sherpa_onnx as s, numpy as np, soundfile as sf
base, kind, d, sid, how, out = sys.argv[2:8]
sid = int(sid)
text = [l.strip() for l in open(sys.argv[8]) if l.strip()]
sounds = [l.strip() for l in open(sys.argv[9]) if l.strip()]
def espeak(x):
    x = re.sub('ˈi', 'ˈiː', x); x = re.sub('ˌi', 'ˌiː', x)
    for a, b in (('ɜɹ','ɜː'),('əɹ','ɚ'),('A','eɪ'),('I','aɪ'),('W','aʊ'),('Y','ɔɪ'),('O','oʊ'),('Q','əʊ'),('ʤ','dʒ'),('ʧ','tʃ'),('ᵊ','ə'),('T','ɾ'),('ɑ','ɑː'),('ɔɹ','ɔːɹ')): x = x.replace(a, b)
    x = re.sub(r'ɔ(?![ɪː])', 'ɔː', x)
    x = re.sub(r'([ˈˌ])u(?!ː)', r'\1uː', x)
    return x
r = (glob.glob(f'{base}/{d}/*/tokens.txt') + glob.glob(f'{base}/{d}/*/tts.json'))[0].rsplit('/', 1)[0]
one = lambda p: glob.glob(f'{r}/{p}')[0]
mk = dict(num_threads=1)
if kind == 'kokoro': mk['kokoro'] = s.OfflineTtsKokoroModelConfig(model=one('model*.onnx'), voices=f'{r}/voices.bin', tokens=f'{r}/tokens.txt', lexicon=f'{r}/lexicon-us-en.txt')
if kind == 'kitten': mk['kitten'] = s.OfflineTtsKittenModelConfig(model=one('model*.onnx'), voices=f'{r}/voices.bin', tokens=f'{r}/tokens.txt')
if kind == 'super': mk['supertonic'] = s.OfflineTtsSupertonicModelConfig(duration_predictor=one('duration_predictor*'), text_encoder=one('text_encoder*'), vector_estimator=one('vector_estimator*'), vocoder=one('vocoder*'), tts_json=f'{r}/tts.json', unicode_indexer=f'{r}/unicode_indexer.bin', voice_style=f'{r}/voice.bin')
tts = s.OfflineTts(s.OfflineTtsConfig(model=s.OfflineTtsModelConfig(**mk)))
e = glob.glob(f'{out}/../ears/*/')[0]
rec = s.OfflineRecognizer.from_transducer(encoder=glob.glob(e+'encoder*.int8.onnx')[0], decoder=e+'decoder-epoch-99-avg-1.onnx', joiner=glob.glob(e+'joiner*.int8.onnx')[0], tokens=e+'tokens.txt', num_threads=1)
ONES = 'zero one two three four five six seven eight nine'.split()
def norm(t):
    t = t.lower().replace('mr.', 'mister').replace('1815', 'eighteen fifteen').replace(' m. ', ' m ').replace('21st', 'twenty first').replace('chapter 4', 'chapter four')
    # A quote mark at the edge of a word is not a letter of it.
    return [w for w in (w.strip("'") for w in re.sub(r"[^a-z' ]", ' ', t).split()) if w]
def dist(a, b):
    p = list(range(len(b)+1))
    for i, x in enumerate(a, 1):
        q = [i]
        for j, y in enumerate(b, 1): q.append(min(p[j]+1, q[j-1]+1, p[j-1]+(x != y)))
        p = q
    return p[-1]
bad = n = 0; dur = 0; misses = []
for i, (t, so) in enumerate(zip(text, sounds)):
    g = s.GenerationConfig(); g.sid = sid; g.speed = 1.0
    if kind == 'super': g.num_steps = int(how); g.extra = {'lang': 'en'}; a = tts.generate(t, g)
    else: g.phoneme_codepoints = [[ord(c) for c in (espeak(so) if how == 'espeak' else so)]]; a = tts.generate('', g)
    x = np.array(a.samples, dtype=np.float32); dur += len(x)/a.sample_rate
    if len(x) == 0: bad += len(norm(t)); n += len(norm(t)); misses.append('(silence)'); continue
    if i in (1, 3): sf.write(f'{out}/{d[2:12]}-{sid}-{how}-{i}.wav', x, a.sample_rate)
    st = rec.create_stream(); st.accept_waveform(a.sample_rate, x); rec.decode_stream(st)
    h = norm(st.result.text); w = norm(t); k = dist(w, h); bad += k; n += len(w)
    if k: misses.append(' '.join(h))
print(f'{d[2:]:45s} voice={sid:2d} {how:7s} word errors {bad:3d}/{n} = {100*bad/n:4.1f}%   {dur:5.1f}s of speech', flush=True)
if len(sys.argv) > 10: print('\n'.join('   ' + m for m in misses))
