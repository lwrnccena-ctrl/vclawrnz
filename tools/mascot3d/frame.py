import numpy as np
from PIL import Image
# the mascot frame: 840 x 600 px at 8 px/cm, x centred on her, y from 175 cm (top) down to 100 cm
FW,FH,FS=840,600,8.0   # (width 105 cm, so a raised arm must stay within +-52 cm)
FCX,FCY=0.0,175.0-FH/2/FS
def frame(S,delta=None,trans=None,shapes=None,ss=2,**kw):
    return S.render(FW,FH,FS,FCX,FCY,delta=delta,trans=trans,shapes=shapes,ss=ss,**kw)
def on_bg(img,col=(60,90,110)):
    bg=Image.new('RGBA',(img.shape[1],img.shape[0]),col+(255,)); bg.alpha_composite(Image.fromarray((img*255).astype('uint8'),'RGBA')); return bg.convert('RGB')
def sheet(imgs,cols,tw=420):
    th=int(tw*imgs[0].height/imgs[0].width); rows=(len(imgs)+cols-1)//cols
    s=Image.new('RGB',(cols*tw,rows*th))
    for i,im in enumerate(imgs): s.paste(im.resize((tw,th),Image.LANCZOS),((i%cols)*tw,(i//cols)*th))
    return s

def frame_glob(S,delta,trans,shapes,glob,ss=2,**kw):
    return S.render(FW,FH,FS,FCX,FCY,delta=delta,trans=trans,shapes=shapes,glob=glob,ss=ss,**kw)
