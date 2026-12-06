import glob, re, json, sys, os, numpy as np, cv2
from PIL import Image
D='/home/claude/work/out3d60/'; OC='/home/claude/work/out_crop/'; OL='/home/claude/work/out_lo/'
os.makedirs(OC,exist_ok=True); os.makedirs(OL,exist_ok=True)
boxes=json.load(open('/home/claude/work/crops.json'))
for c in sys.argv[1:]:
    x,y,w,h=boxes[c]
    fl=sorted(glob.glob(D+c+'_*.webp'),key=lambda f:int(re.search(r'_(\d+)\.webp$',f).group(1)))
    for f in fl:
        i=int(re.search(r'_(\d+)\.webp$',f).group(1))
        im=Image.open(f).convert('RGBA'); a=np.asarray(im)[y:y+h,x:x+w]
        Image.fromarray(a,'RGBA').save(f'{OC}{c}_{i:02d}.webp','WEBP',quality=90,method=4,alpha_quality=100)
        if i%2==0:
            pm=a.astype(np.float32)/255; pm[...,:3]*=pm[...,3:4]
            sm=cv2.resize(pm,(w//2,h//2),interpolation=cv2.INTER_AREA)
            al=sm[...,3:4]; rgb=np.where(al>1e-4,sm[...,:3]/np.maximum(al,1e-4),0)
            Image.fromarray((np.dstack([np.clip(rgb,0,1),np.clip(al,0,1)])*255+0.5).astype(np.uint8),'RGBA').save(f'{OL}{c}_{i//2:02d}.webp','WEBP',quality=86,method=4,alpha_quality=100)
    print(c,len(fl),flush=True)
