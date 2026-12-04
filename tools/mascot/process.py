import cv2, numpy as np, glob, os, sys
from PIL import Image
SRC='/home/claude/work/vclawrnz-7.54/app/src/main/assets/mascot'
DST='/home/claude/work/out_mascot'
os.makedirs(DST,exist_ok=True)
CLIPS=['idle_a','idle_b','wave','peace','wink','laugh','shy','kiss']
W,H=440,360
FX,FT,FB=72,22,40   # feather widths: sides, top, bottom (px)
def ss(x): x=np.clip(x,0,1); return x*x*(3-2*x)
xs=np.arange(W,dtype=np.float32)+0.5; ys=np.arange(H,dtype=np.float32)+0.5
mx=ss(xs/FX)*ss((W-xs)/FX); my=ss(ys/FT)*ss((H-ys)/FB)
MASK=(my[:,None]*mx[None,:]).astype(np.float32)
def load(p):
    a=np.asarray(Image.open(p).convert('RGBA')).astype(np.float32)/255
    a[...,:3]*=a[...,3:4]          # premultiply
    return a
def flows(a,b):
    # warp both toward time t using Farneback flow on premultiplied RGBA (4 channels -> use gray of rgb + alpha)
    ga=cv2.cvtColor((a[...,:3]*255).astype(np.uint8),cv2.COLOR_RGB2GRAY); gb=cv2.cvtColor((b[...,:3]*255).astype(np.uint8),cv2.COLOR_RGB2GRAY)
    ga=np.dstack([ga,(a[...,3]*255).astype(np.uint8)]); gb=np.dstack([gb,(b[...,3]*255).astype(np.uint8)])
    dis=cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM)
    dis.setFinestScale(0); dis.setPatchSize(12); dis.setPatchStride(4); dis.setVariationalRefinementIterations(8)
    def fl(p,q):
        # luminance of the premultiplied picture over mid-grey, plus alpha as a second guide
        def prep(x): return (x[...,0].astype(np.float32)*0.6+x[...,1].astype(np.float32)*0.4).astype(np.uint8)
        f=dis.calc(prep(p),prep(q),None)
        return cv2.medianBlur(f.astype(np.float32),5) if False else f
    fab=fl(ga,gb); fba=fl(gb,ga)
    return a,b,fab,fba
def mid(a,b,fab,fba,t):
    gx,gy=np.meshgrid(np.arange(W,dtype=np.float32),np.arange(H,dtype=np.float32))
    def samp(img,f,s):
        return cv2.remap(img,gx+f[...,0]*s,gy+f[...,1]*s,cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)
    A1=samp(a,fab,-t); B1=samp(b,fab,1-t)
    A2=samp(a,fba,t);  B2=samp(b,fba,-(1-t))
    return (1-t)*(A1+A2)/2+t*(B1+B2)/2
def save(img,path):
    img=np.clip(img,0,1)
    al=img[...,3:4]
    rgb=np.where(al>1e-4,img[...,:3]/np.maximum(al,1e-4),0)
    al=al*MASK[...,None]
    out=np.dstack([np.clip(rgb,0,1),al])
    Image.fromarray((out*255+0.5).astype(np.uint8),'RGBA').save(path,'WEBP',quality=88,method=4,alpha_quality=100)
if __name__=='__main__':
    clips=sys.argv[1:] or CLIPS
    for c in clips:
        fr=[load(f'{SRC}/{c}_{i:02d}.webp') for i in range(36)]
        K=5   # 12 fps source -> 60 fps
        for i in range(36):
            a,b,fab,fba=flows(fr[i],fr[(i+1)%36])
            save(a,f'{DST}/{c}_{K*i:02d}.webp')
            for m in range(1,K):
                save(mid(a,b,fab,fba,m/K),f'{DST}/{c}_{K*i+m:02d}.webp')
        print(c,'done',flush=True)
