import cv2, numpy as np
from PIL import Image, ImageDraw
X0,X1,Y0,Y1=205,233,97,112      # where the mouth lives in the 440x360 idle frames
def find_mouth(rgba):
    rgb=rgba[...,:3].astype(np.int16)
    box=rgb[Y0:Y1,X0:X1]; al=rgba[Y0:Y1,X0:X1,3]
    bright=box.sum(2)
    skin=np.median(box[(bright>600)&(al>250)],axis=0)
    d=np.abs(box-skin).max(2)
    m=((d>26)&(al>250)).astype(np.uint8)
    return m,skin
def repaint(rgba,cx,cy,mask):
    out=rgba.copy()
    full=np.zeros(rgba.shape[:2],np.uint8); full[Y0:Y1,X0:X1]=mask
    full=cv2.dilate(full,np.ones((3,3),np.uint8),iterations=1)
    rgb=cv2.inpaint(np.ascontiguousarray(rgba[...,:3]),full,3,cv2.INPAINT_TELEA)
    out[...,:3]=rgb
    S=10; pw,ph=48,32; px0=int(round(cx))-pw//2; py0=int(round(cy))-ph//2
    ox=(cx-px0)*S; oy=(cy-py0)*S
    img=Image.new('RGBA',(pw*S,ph*S),(0,0,0,0)); dr=ImageDraw.Draw(img)
    # small, soft closed mouth like her official art: about 6 px wide, a faint upward curve, a tiny pink lower lip
    pts=[]
    for k in range(25):
        t=k/24; x=ox+(t-0.5)*6.4*S; y=oy-0.3*S+1.1*S*4*t*(1-t)
        pts.append((x,y))
    lx,ly=ox,oy+1.3*S
    dr.ellipse((lx-1.9*S,ly-0.65*S,lx+1.9*S,ly+0.75*S),fill=(226,140,142,170))
    dr.line(pts,fill=(176,84,96,235),width=int(0.95*S),joint='curve')
    for p in (pts[0],pts[-1]):
        r=0.42*S; dr.ellipse((p[0]-r,p[1]-r,p[0]+r,p[1]+r),fill=(176,84,96,235))
    img=img.resize((pw,ph),Image.LANCZOS)
    base=Image.fromarray(out,'RGBA'); base.alpha_composite(img,(px0,py0))
    return np.asarray(base)
def track(frames):
    """Smoothed mouth centre (x, y) for every frame, in 440x360 frame pixels."""
    info=[]
    for f in frames:
        m,_=find_mouth(f); ys,xs=np.nonzero(m)
        info.append((X0+xs.mean(),Y0+ys.mean()) if len(xs)>=6 else None)
    good=[p for p in info if p]; mx=np.mean([p[0] for p in good]); my=np.mean([p[1] for p in good])
    pos=[p if p else (mx,my) for p in info]; n=len(pos); sm=[]
    for i in range(n):
        w=[pos[(i+k)%n] for k in range(-3,4)]
        sm.append((float(np.mean([p[0] for p in w])),float(np.mean([p[1] for p in w]))))
    return sm
def smile_clip(frames):
    """frames: list of RGBA uint8. Returns list with the base mouth replaced by a gentle smile (position smoothed over time)."""
    info=[]
    for f in frames:
        m,_=find_mouth(f); ys,xs=np.nonzero(m)
        if len(xs)<6: info.append(None); continue
        info.append((X0+xs.mean(),Y0+ys.mean(),m))
    pos=[(i[0],i[1]) if i else None for i in info]
    good=[p for p in pos if p]; mx=np.mean([p[0] for p in good]); my=np.mean([p[1] for p in good])
    pos=[p if p else (mx,my) for p in pos]
    n=len(pos); sm=[]
    for i in range(n):
        w=[pos[(i+k)%n] for k in range(-3,4)]
        sm.append((np.mean([p[0] for p in w]),np.mean([p[1] for p in w])))
    out=[]
    for f,inf,(cx,cy) in zip(frames,info,sm):
        m=inf[2] if inf else np.zeros((Y1-Y0,X1-X0),np.uint8)
        out.append(repaint(f,cx,cy,m))
    return out

def erase_mouth(frames):
    """Remove the baked-in mouth completely (she has no mouth). Returns the frames and the smoothed mouth track."""
    tr=track(frames); out=[]
    for f in frames:
        m,_=find_mouth(f)
        full=np.zeros(f.shape[:2],np.uint8); full[Y0:Y1,X0:X1]=m
        full=cv2.dilate(full,np.ones((3,3),np.uint8),iterations=1)
        o=f.copy(); o[...,:3]=cv2.inpaint(np.ascontiguousarray(f[...,:3]),full,3,cv2.INPAINT_TELEA); out.append(o)
    return out,tr
