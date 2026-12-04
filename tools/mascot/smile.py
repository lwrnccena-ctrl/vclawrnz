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
    pts=[]; low=[]
    for i in range(41):
        t=i/40; x=ox+(t-0.5)*13.6*S; y=oy-1.0*S+3.4*S*4*t*(1-t)
        pts.append((x,y)); low.append((x,y+ (1.0+2.2*4*t*(1-t))*S*0.9))
    # soft lower lip between the smile line and a slightly deeper curve (only the middle part)
    lip=[p for p in pts[8:33]]+[q for q in low[8:33]][::-1]
    dr.polygon(lip,fill=(236,160,158,150))
    dr.line(pts,fill=(150,66,78,255),width=int(1.25*S),joint='curve')
    for p in (pts[0],pts[-1]):
        r=0.62*S; dr.ellipse((p[0]-r,p[1]-r,p[0]+r,p[1]+r),fill=(150,66,78,255))
    img=img.resize((pw,ph),Image.LANCZOS)
    base=Image.fromarray(out,'RGBA'); base.alpha_composite(img,(px0,py0))
    return np.asarray(base)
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
