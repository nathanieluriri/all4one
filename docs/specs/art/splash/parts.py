import json, sys
sys.argv=['x']; import logo as L
font='../../../../app/assets/fonts/RedditSans-700.ttf'
import re
a,x=L.word(font,'all',2,71.5,72,'#000'); b,x2=L.word(font,'one',x-17.2+89.4+7.2,71.5,72,'#000')
g=lambda s: re.search(r'd="([^"]+)"',s)[1]
J=dict(all=g(a),one=g(b),four=x-17.2+3.5,width=x2+1,OUTER=L.OUTER,HOLE=L.HOLE,BAR=L.BAR,SHADE=L.SHADE,RIBBON=L.RIBBON,FOLD=L.FOLD,C=L.C,silk=json.load(open('../../../../app/assets/buddies/inko.json')))
sys.path.insert(0,'.'); W=json.load(open('../letters/out/en.json')); J['words']={k:W[k] for k in ('don','kira','shu','zuza','pon','hyun')}
open('parts.js','w').write('const D='+json.dumps(J)+';'); print(round(J['four'],2), round(J['width'],2))
