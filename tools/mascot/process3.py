# Idle clips for the menu mascot: no mouth, 2x HD, 30 fps (90 frames per clip), rows 0..271 of the frame (the rest is hidden by the bar).
import sys, os, cv2, numpy as np
sys.path.insert(0,os.path.dirname(__file__))
import process as P, smile
from PIL import Image
OUT='/home/claude/work/out_hd'; os.makedirs(OUT,exist_ok=True)
ROWS=272
def hd(pm):
    r=cv2.resize(pm,None,fx=2,fy=2,interpolation=cv2.INTER_LANCZOS4)
    a=np.clip(r[...,3:4],0,1); rgb=np.where(a>1e-3,r[...,:3]/np.maximum(a,1e-3),0); rgb=np.clip(rgb,0,1)
    bil=cv2.bilateralFilter((rgb*255).astype(np.uint8),5,40,3).astype(np.float32)/255
    bl=cv2.GaussianBlur(bil,(0,0),1.0); rgb=np.clip(bil+1.1*(bil-bl),0,1)
    return rgb[:ROWS*2],a[:ROWS*2]
def save(pm,path):
    rgb,a=hd(pm); out=np.dstack([rgb,a])
    Image.fromarray((out*255+0.5).astype(np.uint8),'RGBA').save(path,'WEBP',quality=90,method=4,alpha_quality=100)
faces=[]
for c in sys.argv[1:]:
    raw=[np.asarray(Image.open(f'{P.SRC}/{c}_{i:02d}.webp').convert('RGBA')) for i in range(36)]
    raw,tr=smile.erase_mouth(raw)
    fr=[]
    for a in raw:
        a=a.astype(np.float32)/255; a[...,:3]*=a[...,3:4]; fr.append(a)
    for i in range(36):
        a,b,fab,fba=P.flows(fr[i],fr[(i+1)%36])
        for m in range(5):
            idx=5*i+m
            if idx%2: continue
            img=a if m==0 else P.mid(a,b,fab,fba,m/5)
            save(img,f'{OUT}/{c}_{idx//2:02d}.webp')
            t0=tr[i]; t1=tr[(i+1)%36]; t=m/5
            faces.append(f'{c} {idx//2} {t0[0]+(t1[0]-t0[0])*t:.2f} {t0[1]+(t1[1]-t0[1])*t:.2f}')
    print(c,'done',flush=True)
open('/home/claude/work/face_hd.txt','a').write('\n'.join(faces)+'\n')
