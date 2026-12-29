import sherpa_onnx as s, time, sys, glob, os, struct
# Same pronunciation for every model, so only the engine differs.
SAY = ['ɪt wʌz ɐ bɹˈaɪt kˈoʊld dˈeɪ ɪn ˈeɪpɹəl, ænd ðə klˈɑːks wɜː stɹˈaɪkɪŋ θˈɜːtiːn.',
       'ʃiː klˈoʊzd ðə bˈʊk, lˈʊkt ˈaʊt ʌv ðə wˈɪndoʊ, ænd wˈʌndɚd hˌaʊ lˈɑːŋ ðə ɹˈeɪn hæd bˌɪn fˈɔːlɪŋ ɔn ðɪ ˈoʊld tˈaʊn bᵻlˈoʊ.']
TEXT = ['It was a bright cold day in April, and the clocks were striking thirteen.',
        'She closed the book, looked out of the window, and wondered how long the rain had been falling on the old town below.']
base = sys.argv[1]
def make(kind, d, threads):
    r = (glob.glob(f'{base}/{d}/*/tokens.txt') + glob.glob(f'{base}/{d}/*/tts.json'))[0].rsplit('/', 1)[0]
    one = lambda pat: glob.glob(f'{r}/{pat}')[0]
    mk = dict(num_threads=threads, debug=False)
    if kind == 'kokoro': mk['kokoro'] = s.OfflineTtsKokoroModelConfig(model=one('model*.onnx'), voices=f'{r}/voices.bin', tokens=f'{r}/tokens.txt', lexicon=f'{r}/lexicon-us-en.txt')
    if kind == 'kitten': mk['kitten'] = s.OfflineTtsKittenModelConfig(model=one('model*.onnx'), voices=f'{r}/voices.bin', tokens=f'{r}/tokens.txt')
    if kind == 'vits': mk['vits'] = s.OfflineTtsVitsModelConfig(model=one('*.onnx'), tokens=f'{r}/tokens.txt')
    if kind == 'super': mk['supertonic'] = s.OfflineTtsSupertonicModelConfig(duration_predictor=one('duration_predictor*'), text_encoder=one('text_encoder*'), vector_estimator=one('vector_estimator*'), vocoder=one('vocoder*'), tts_json=f'{r}/tts.json', unicode_indexer=f'{r}/unicode_indexer.bin', voice_style=f'{r}/voice.bin')
    return s.OfflineTts(s.OfflineTtsConfig(model=s.OfflineTtsModelConfig(**mk)))
def say(tts, kind, i, steps):
    g = s.GenerationConfig(); g.sid = 0; g.speed = 1.0
    if kind == 'super': g.num_steps = steps; g.extra = {'lang': 'en'}; return tts.generate(TEXT[i], g)
    g.phoneme_codepoints = [[ord(c) for c in SAY[i]]]
    return tts.generate('', g)
for line in open(sys.argv[2]):
    kind, d, threads, *st = line.split()
    try:
        t = time.time(); tts = make(kind, d, int(threads)); load = time.time() - t
        say(tts, kind, 0, int(st[0]) if st else 0)
        dt = dur = 0
        for i in (0, 1):
            t = time.time(); a = say(tts, kind, i, int(st[0]) if st else 0); dt += time.time() - t; dur += len(a.samples) / a.sample_rate
        print(f'{d[2:]:46s} threads={threads} load={load:5.2f}s hz={a.sample_rate} voices={tts.num_speakers} speech={dur:5.1f}s in {dt:6.2f}s  rtf={dt/dur:.3f}' + (f' steps={st[0]}' if st else ''), flush=True)
    except Exception as e: print(d, 'failed', repr(e)[:200], flush=True)
