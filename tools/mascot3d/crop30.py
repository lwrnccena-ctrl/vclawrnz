import glob, re, json, os, collections, numpy as np
from PIL import Image
D='/home/claude/work/out3d30/'; O='/home/claude/work/out_final/'; os.makedirs(O,exist_ok=True)
import sys
ONLY=set(sys.argv[1:])
clips=collections.defaultdict(list)
for f in glob.glob(D+'*.webp'):
    m=re.match(r'(.*)_(\d+)\.webp$',f.split('/')[-1])
    if ONLY and m.group(1) not in ONLY: continue
    clips[m.group(1)].append((int(m.group(2)),f))
boxes={}
for c,fl in clips.items():
    fl.sort(); x0=y0=10**9; x1=y1=0
    for i,f in fl[::3]:
        a=np.asarray(Image.open(f).convert('RGBA'))[...,3]; ys,xs=np.nonzero(a>6)
        if len(xs): x0=min(x0,xs.min()); x1=max(x1,xs.max()); y0=min(y0,ys.min()); y1=max(y1,ys.max())
    pad=14; x0=max(0,x0-pad); y0=max(0,y0-pad); x1=min(839,x1+pad); y1=599
    x0-=x0%2; y0-=y0%2; w=(x1-x0+1)+((x1-x0+1)%2); h=(y1-y0+1)+((y1-y0+1)%2)
    boxes[c]=(int(x0),int(y0),int(min(w,840-x0)),int(min(h,600-y0)))
    x,y,w,h=boxes[c]
    for i,f in fl:
        a=np.asarray(Image.open(f).convert('RGBA'))[y:y+h,x:x+w]
        Image.fromarray(a,'RGBA').save(f'{O}{c}_{i:02d}.webp','WEBP',quality=78,method=6,alpha_quality=90)
    print(c,len(fl),boxes[c],flush=True)
old=json.load(open('/home/claude/work/crops30.json')) if (ONLY and os.path.exists('/home/claude/work/crops30.json')) else {}
old.update(boxes); json.dump(old,open('/home/claude/work/crops30.json','w'))
