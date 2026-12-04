import sys, os, numpy as np
sys.path.insert(0,os.path.dirname(__file__))
import process as P, smile
from PIL import Image
P.MASK=np.ones((P.H,P.W),np.float32)          # no edge fading
out='/home/claude/work/out_idle'; os.makedirs(out,exist_ok=True); P.DST=out
for c in sys.argv[1:]:
    raw=[np.asarray(Image.open(f'{P.SRC}/{c}_{i:02d}.webp').convert('RGBA')) for i in range(36)]
    raw=smile.smile_clip(raw)
    fr=[]
    for a in raw:
        a=a.astype(np.float32)/255; a[...,:3]*=a[...,3:4]; fr.append(a)
    K=5
    for i in range(36):
        a,b,fab,fba=P.flows(fr[i],fr[(i+1)%36])
        P.save(a,f'{out}/{c}_{K*i:02d}.webp')
        for m in range(1,K): P.save(P.mid(a,b,fab,fba,m/K),f'{out}/{c}_{K*i+m:02d}.webp')
    print(c,'done',flush=True)
