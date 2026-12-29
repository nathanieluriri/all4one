import json, re, sys
B='./'
src=open(B+'ref/pal.py').read(); ns={}
exec(src[src.index('P={'):src.index("s=json.load")], ns); PAL=ns['P']
base=json.load(open(B+'ref/sakuga.json')); orig=json.load(open(B+'proof/letters/orig.json'))
def setup(pal, lang):
    q=PAL[pal]; vs=';'.join(f"r.setProperty('{a}','{b}')" for a,b in q['v'].items()); words={k:v for k,v in json.load(open(f'{B}proof/letters/out/{lang}.json')).items() if k in orig}
    grow={k:max(1,min(1.45,((orig[k][1]/orig[k][0])/(v[1]/v[0]))**.5)) for k,v in words.items()} if lang!='ja' else {}
    return f"""(()=>{{const r=document.documentElement.style;{vs};document.documentElement.style.background='{q['bg']}';document.body.style.background='{q['bg']}';document.body.style.setProperty('--page','{q['bg']}');r.setProperty('--page','{q['bg']}');r.setProperty('--text','{q['text']}');Object.assign(SakugaFX.P,{json.dumps(q['P'])});
    const W={json.dumps(words,ensure_ascii=False)},G={json.dumps(grow)};const styles=[{{}},SakugaFX.hollow(),SakugaFX.dotted()];SakugaFX.registerWords(W);for(const k in G){{for(const s of styles)SakugaFX.paint(k,s);SakugaFX.words[k]=[W[k][0]/G[k],W[k][1],W[k][2]]}}}})()"""
def spec(out, pal, lang, names, lanes=2, tag='', times=None):
    shots=[dict(x, name=tag+x['name'], **({'times':times} if times else {})) for x in base['shots'] if x['name'] in names]
    json.dump(dict(base, lanes=lanes, setup=setup(pal,lang), shots=shots), open(out,'w'))
allc=[x['name'] for x in base['shots']]
spec('w-en1.json','read-night','en',allc[:15]); spec('w-en2.json','read-night','en',allc[15:])
for l in 'pcm yo ig ha sw fr es pt de id ja'.split(): spec(f'w-{l}.json', {'yo':'listen-night','ha':'read-day','fr':'read-day','pt':'listen-night','id':'read-day','ig':'read-night'}.get(l,'read-night'), l, ['button'], 1, l+'-', [0.15,0.35,0.55])
spec('w-day.json','read-day','en',['button','slider','progress','dialog','otp','swipe-deck','notify-stack','accordion'],2,'day-')
spec('w-amber.json','listen-night','en',['dial','slider','progress','toggle','hold-button','stepper','star-rating','composer'],2,'amber-')
