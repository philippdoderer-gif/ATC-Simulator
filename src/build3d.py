import json
d=json.load(open('data/d6_MUC.json'))
M={k:d[k] for k in ['rw','ap','tp','bd','tm','st','lb']}
h=open('tower3d.html').read().replace('/*DATA*/',json.dumps(M,separators=(',',':'))).replace('/*APP*/',open('tower3d.js').read())
open('../tower3d.html','w').write(h)
