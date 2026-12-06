# Draws Elisabeth's expression and effect pictures: app/src/main/assets/mascot_fx/*.png  (4 pixels per design unit)
# Face pieces are centred where the game puts them on her face (relative to her tracked mouth centre):
# She has no mouth. Eye pictures are centred on each eye (they cover the painted eye with skin colour first); blush is centred between the cheeks.
import os, sys, math
from PIL import Image, ImageDraw, ImageFilter, ImageFont
U=4; SS=8
SKIN=(239,226,218); LINE=(176,84,96); DARK=(74,30,36)
def canvas(wu,hu): return Image.new('RGBA',(int(wu*U*SS),int(hu*U*SS)),(0,0,0,0))
def fin(img,path):
    img=img.resize((img.width//SS,img.height//SS),Image.LANCZOS); img.save(path,optimize=True)
def P(c,x,y): return (c.width/2+x*U*SS, c.height/2+y*U*SS)
def ell(d,c,cx,cy,rx,ry,fill,outline=None,w=0):
    x0,y0=P(c,cx-rx,cy-ry); x1,y1=P(c,cx+rx,cy+ry); d.ellipse((x0,y0,x1,y1),fill=fill,outline=outline,width=int(w*U*SS))
def feather_cover(c,ells,blur=0.55):
    m=Image.new('L',c.size,0); d=ImageDraw.Draw(m)
    for cx,cy,rx,ry in ells:
        x0,y0=P(c,cx-rx,cy-ry); x1,y1=P(c,cx+rx,cy+ry); d.ellipse((x0,y0,x1,y1),fill=255)
    m=m.filter(ImageFilter.GaussianBlur(blur*U*SS))
    layer=Image.new('RGBA',c.size,SKIN+(255,)); layer.putalpha(m); return layer
def poly(c,pts): return [P(c,x,y) for x,y in pts]
def curve(c,d,pts,col,w):
    d.line(poly(c,pts),fill=col,width=int(w*U*SS),joint='curve')
    for p in (pts[0],pts[-1]):
        x,y=P(c,*p); r=w*U*SS/2; d.ellipse((x-r,y-r,x+r,y+r),fill=col)
def arc_pts(x0,x1,ymid,height,n=30):   # a parabola: height > 0 bulges downward (a smile), < 0 upward
    return [(x0+(x1-x0)*i/n, ymid+height*4*(i/n)*(1-i/n)) for i in range(n+1)]

# ---------------------------------------------------------------- eyes: one picture per eye, centred on that eye
# eye centres in her 440x360 frame (idle_a_00): left (200.0, 77.8), right (238.3, 77.3); the game places them from her tracked face position.
COVER={'L':(9.2,6.6),'R':(8.6,6.2)}
SCL={'L':(7.6,4.0),'R':(7.1,3.9)}      # the white of the eye (half-lidded like the painted eyes)
def eye_canvas(side,cover=True):
    c=canvas(24,16)
    if cover:
        rx,ry=COVER[side]; c=Image.alpha_composite(c,feather_cover(c,[(0,0,rx,ry)],0.4))
    return c
def eye_closed(side,kind):
    c=eye_canvas(side); d=ImageDraw.Draw(c); w=12.4 if side=='L' else 11.8; dirn=-1 if side=='L' else 1
    if kind=='happy':          # ^
        pts=[(-w/2+w*i/30, 1.6-3.4*4*(i/30)*(1-i/30)) for i in range(31)]
        curve(c,d,pts,DARK+(255,),1.5); curve(c,d,[(dirn*w/2,1.5),(dirn*(w/2+1.6),2.4)],DARK+(255,),1.0)
    else:                      # u (sleepy)
        pts=[(-w/2+w*i/30, -1.0+3.0*4*(i/30)*(1-i/30)) for i in range(31)]
        curve(c,d,pts,DARK+(255,),1.3)
        for k in (-1,0,1): curve(c,d,[(k*w*0.28,1.9),(k*w*0.34,3.0)],DARK+(255,),0.55)
    return c
def eye_base(side):
    c=eye_canvas(side); d=ImageDraw.Draw(c); rx,ry=SCL[side]
    ell(d,c,0,0.2,rx,ry,(244,228,224,255))
    shade=Image.new('RGBA',c.size,(0,0,0,0)); sd=ImageDraw.Draw(shade)       # soft shadow under the upper lid
    ell(sd,c,0,-2.9,rx,2.4,(205,150,160,150)); shade=shade.filter(ImageFilter.GaussianBlur(0.8*U*SS))
    mask=Image.new('L',c.size,0); ImageDraw.Draw(mask).ellipse((*P(c,-rx,0.2-ry),*P(c,rx,0.2+ry)),fill=255)
    shade.putalpha(Image.composite(shade.getchannel('A'),Image.new('L',c.size,0),mask))
    return Image.alpha_composite(c,shade)
def eye_lash(side):
    c=canvas(24,16); d=ImageDraw.Draw(c); rx,ry=SCL[side]; dirn=-1 if side=='L' else 1
    pts=[(rx*1.05*math.cos(math.pi*(1-i/40)), 0.2-ry*1.08*math.sin(math.pi*(1-i/40))) for i in range(41)]
    curve(c,d,pts,DARK+(255,),2.1)                                   # thick upper lash line
    curve(c,d,[(dirn*rx*1.02,-0.4),(dirn*(rx+1.9),0.9)],DARK+(255,),1.2)   # outer flick
    low=[(rx*0.95*math.cos(math.pi*i/40), 0.3+ry*0.95*math.sin(math.pi*i/40)) for i in range(6,35)]
    curve(c,d,low,(196,128,132,170),0.4)                             # faint lower lid
    return c
def iris():
    c=canvas(12,12); d=ImageDraw.Draw(c)
    ell(d,c,0,0,4.3,4.7,(58,15,22,255))
    ell(d,c,0,0.3,3.7,4.1,(102,28,38,255))
    ell(d,c,0,1.5,2.9,2.4,(142,50,60,255))     # warm light at the bottom of the iris
    ell(d,c,0,-0.1,1.9,2.3,(28,8,12,255))      # pupil
    ell(d,c,1.2,-1.2,0.95,1.0,(255,255,255,235)); ell(d,c,-1.2,1.6,0.45,0.45,(255,255,255,170))
    return c

def blush(strength=1.0):
    c=canvas(64,24)
    for cx in (-18.4,18.6):
        layer=Image.new('RGBA',c.size,(0,0,0,0)); d=ImageDraw.Draw(layer)
        ell(d,c,cx,0,7.2,3.8,(255,112,138,int(150*strength)))
        layer=layer.filter(ImageFilter.GaussianBlur(1.6*U*SS)); c=Image.alpha_composite(c,layer)
    d=ImageDraw.Draw(c)
    for cx in (-18.4,18.6):                          # little hatch marks
        for k in (-1.6,0,1.6): d.line(poly(c,[(cx+k-0.5,-1.2),(cx+k+0.5,1.4)]),fill=(235,70,100,200),width=int(0.35*U*SS))
    return c

# ---------------------------------------------------------------- effects
def heart():
    c=canvas(18,16); d=ImageDraw.Draw(c)
    pts=[]
    for i in range(0,101):
        t=math.pi*2*i/100; x=16*math.sin(t)**3; y=-(13*math.cos(t)-5*math.cos(2*t)-2*math.cos(3*t)-math.cos(4*t))
        pts.append((x*0.46, y*0.46+0.3))
    d.polygon(poly(c,pts),fill=(255,96,146),outline=(205,48,98),width=int(0.6*U*SS))
    ell(d,c,-2.6,-2.6,1.5,1.0,(255,255,255,200))
    return c
def note():
    c=canvas(14,18); d=ImageDraw.Draw(c); col=(255,238,170); ol=(170,120,30)
    d.line(poly(c,[(1.8,5.2),(1.8,-5.4)]),fill=ol,width=int(1.9*U*SS)); d.line(poly(c,[(1.8,5.2),(1.8,-5.4)]),fill=col,width=int(1.0*U*SS))
    ell(d,c,0,5.6,2.6,1.9,col,ol,0.6)
    d.polygon(poly(c,[(1.8,-5.4),(5.8,-3.0),(5.8,-0.6),(1.8,-3.0)]),fill=col,outline=ol,width=int(0.5*U*SS))
    return c
def exclaim():
    c=canvas(14,24); d=ImageDraw.Draw(c)
    for col,w in (((255,255,255),2.2),((232,48,60),0.0)):
        e=w
        d.rounded_rectangle([*P(c,-2.1-e,-9.8-e),*P(c,2.1+e,2.8+e)],radius=int(2*U*SS),fill=col)
        ell(d,c,0,7.2,2.3+e,2.3+e,col)
    return c
def drop():
    c=canvas(12,16); d=ImageDraw.Draw(c)
    pts=[(0,-6.5)]+[(3.2*math.sin(t),1.6-3.6*math.cos(t)) for t in [math.pi*i/20 for i in range(0,41)]]
    d.polygon(poly(c,pts),fill=(176,224,255),outline=(86,150,214),width=int(0.6*U*SS))
    ell(d,c,-1.0,2.2,0.9,1.3,(255,255,255,210))
    return c
def zed():
    c=canvas(16,16); d=ImageDraw.Draw(c); z=[(-4.5,-4.5),(4.5,-4.5),(-4.5,4.5),(4.5,4.5)]
    d.line(poly(c,z),fill=(40,60,120),width=int(3.2*U*SS),joint='curve'); d.line(poly(c,z),fill=(220,235,255),width=int(1.8*U*SS),joint='curve')
    return c

def anger():
    c=canvas(16,16); d=ImageDraw.Draw(c)
    for col,w in (((120,16,28),3.0),((232,52,62),1.7)):
        for ang in (45,135,225,315):
            a0=math.radians(ang-21); a1=math.radians(ang+21)
            pts=[(5.0*math.cos(a0+(a1-a0)*i/20), 5.0*math.sin(a0+(a1-a0)*i/20)) for i in range(21)]
            d.line(poly(c,pts),fill=col+(255,),width=int(w*U*SS),joint='curve')
    return c
def question():
    c=canvas(14,22); d=ImageDraw.Draw(c)
    RP="/usr/share/fonts/truetype/google-fonts/ofl/roboto/Roboto[wdth,wght].ttf"
    try:
        f=ImageFont.truetype(RP,int(24*U*SS)); vals=[]
        for a in f.get_variation_axes():
            n=a["name"] if isinstance(a["name"],str) else a["name"].decode(); vals.append(900 if "eight" in n else 100)
        f.set_variation_by_axes(vals)
    except Exception:
        f=ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",int(24*U*SS))
    d.text((c.width/2,c.height/2),"?",font=f,fill=(255,244,200,255),anchor="mm",stroke_width=int(1.0*U*SS),stroke_fill=(120,60,30,255))
    return c
def star():
    c=canvas(16,16); d=ImageDraw.Draw(c)
    pts=[]
    for i in range(10):
        r=6.4 if i%2==0 else 2.7; a=math.radians(-90+36*i); pts.append((r*math.cos(a),r*math.sin(a)+0.3))
    d.polygon(poly(c,pts),fill=(255,214,80,255),outline=(190,130,20,255),width=int(0.6*U*SS))
    ell(d,c,-1.2,-1.6,1.1,0.9,(255,255,255,210))
    return c

if __name__=='__main__':
    out=os.path.join(sys.argv[1] if len(sys.argv)>1 else 'app/src/main/assets','mascot_fx'); os.makedirs(out,exist_ok=True)
    for side in ('L','R'):
        fin(eye_base(side),f'{out}/eye{side}_base.png'); fin(eye_lash(side),f'{out}/eye{side}_lash.png')
        fin(eye_closed(side,'happy'),f'{out}/eye{side}_happy.png'); fin(eye_closed(side,'sleep'),f'{out}/eye{side}_sleep.png')
    fin(iris(),f'{out}/iris.png'); fin(blush(1.0),f'{out}/blush.png')
    fin(heart(),f'{out}/fx_heart.png'); fin(note(),f'{out}/fx_note.png'); fin(exclaim(),f'{out}/fx_exclaim.png'); fin(drop(),f'{out}/fx_drop.png'); fin(zed(),f'{out}/fx_z.png'); fin(anger(),f'{out}/fx_anger.png'); fin(question(),f'{out}/fx_question.png'); fin(star(),f'{out}/fx_star.png')
    print('done',sorted(os.listdir(out)))
