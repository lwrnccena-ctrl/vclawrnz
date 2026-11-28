# Draws every card face and card back as PNG into app/src/main/assets/cards (needs: pkg install python python-pillow)
import math, os, sys
from PIL import Image, ImageDraw, ImageFont
W, H, SS = 272, 381, 4
INK = (0x1B,0x1B,0x1B); RED = (0xB3,0x26,0x1E); GOLD = (0xF2,0xC1,0x4E); CREAM = (0xFB,0xF7,0xEE); EGOLD = (0xFF,0xE9,0x8A)
FONTS = ["/system/fonts/Roboto-Bold.ttf","/system/fonts/RobotoStatic-Bold.ttf","/system/fonts/Roboto-Regular.ttf","/system/fonts/DroidSans-Bold.ttf",
         "/system/fonts/NotoSans-Bold.ttf","/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"]
def font(px):
    for p in FONTS:
        if os.path.exists(p):
            f = ImageFont.truetype(p, int(px))
            try: f.set_variation_by_axes([700])
            except Exception: pass
            return f
    return ImageFont.load_default(int(px))
RANKS = [("ace","A"),("two","2"),("three","3"),("four","4"),("five","5"),("six","6"),("seven","7"),("eight","8"),("nine","9"),("ten","10"),("jack","J"),("queen","Q"),("king","K")]
SUITS = ["spades","hearts","diamonds","clubs"]

def bez(p0, p1, p2, n=24):
    return [((1-t)**2*p0[0]+2*(1-t)*t*p1[0]+t*t*p2[0], (1-t)**2*p0[1]+2*(1-t)*t*p1[1]+t*t*p2[1]) for t in [i/n for i in range(n+1)]]
def rrmask(w, h, r):
    m = Image.new("L", (w, h), 0); ImageDraw.Draw(m).rounded_rectangle([0,0,w-1,h-1], r, fill=255); return m
def mask_to(img, mask):
    img.putalpha(Image.composite(img.getchannel("A"), Image.new("L", img.size, 0), mask))

def arc_pts(p0, p1, r, sweep, n=16):
    # SVG circular arc (small arc) from p0 to p1, radius r, sweep flag 0/1
    (x0, y0), (x1, y1) = p0, p1
    mx, my = (x0+x1)/2, (y0+y1)/2; dx, dy = (x0-x1)/2, (y0-y1)/2
    q = max(0.0, (r*r - dx*dx - dy*dy) / (dx*dx + dy*dy)) ** .5
    sg = 1 if sweep else -1
    cx, cy = mx + sg*q*dy, my - sg*q*dx
    a0, a1 = math.atan2(y0-cy, x0-cx), math.atan2(y1-cy, x1-cx)
    da = a1 - a0
    if sweep and da < 0: da += 2*math.pi
    if not sweep and da > 0: da -= 2*math.pi
    return [(cx + r*math.cos(a0+da*i/n), cy + r*math.sin(a0+da*i/n)) for i in range(n+1)]

def cub(p0, c1, c2, p1, n=20):
    return [tuple((1-t)**3*p0[k]+3*(1-t)**2*t*c1[k]+3*(1-t)*t*t*c2[k]+t**3*p1[k] for k in (0,1)) for t in [i/n for i in range(n+1)]]

SPADE = (cub((12,2),(9,6),(4,9),(4,13)) + arc_pts((4,13),(11,15.5),4,0) + cub((11,15.5),(10.6,18),(9.7,19.7),(8,21))
         + [(16,21)] + cub((16,21),(14.3,19.7),(13.4,18),(13,15.5)) + arc_pts((13,15.5),(20,13),4,0) + cub((20,13),(20,9),(15,6),(12,2)))

def suit(d, name, x, y, s, ink):
    c = ink + (255,)
    def P(a, b): return (x + a*s, y + b*s)
    def disc(a, b, r): d.ellipse([*P(a-r, b-r), *P(a+r, b+r)], fill=c)
    def U(a, b, cy=11.5, k=1.2): return P((12+(a-12)*k)/24.0, (cy+(b-cy)*k)/24.0)   # the 24-unit shapes from the loading screen, filled out to the box
    if name == "hearts":
        disc(.275,.3,.25); disc(.725,.3,.25); d.polygon([P(.04,.4),P(.5,.97),P(.96,.4)], fill=c)
    elif name == "diamonds":
        d.polygon([P(.5,.02),P(.9,.5),P(.5,.98),P(.1,.5)], fill=c)
    elif name == "spades":
        d.polygon([U(a, b) for a, b in SPADE], fill=c)
    else:
        for a, b in [(12,7.5),(7,14),(17,14)]:
            q = U(a, b); r = 4.3*1.2/24.0*s; d.ellipse([q[0]-r, q[1]-r, q[0]+r, q[1]+r], fill=c)
        d.polygon([U(11,14), U(13,14), U(14.5,21), U(9.5,21)], fill=c)

def star(d, cx, cy, r, color, ratio=.4):
    d.polygon([(cx + (r if i%2==0 else r*ratio)*math.cos(math.radians(-90+i*36)), cy + (r if i%2==0 else r*ratio)*math.sin(math.radians(-90+i*36))) for i in range(10)], fill=color)

def jester(d, x, y, size, ink):
    s = size/70.0
    def P(a, b): return (x+a*s, y+b*s)
    def horn(x0, cx, tx, ty, x1):
        return [P(x0,52)] + [P(*q) for q in bez((x0,52),(cx,ty+16),(tx,ty))] + [P(*q) for q in bez((tx,ty),(x1-8,ty+22),(x1,52))]
    for i, h in enumerate([horn(6,2,5,14,28), horn(22,26,35,4,48), horn(42,52,65,14,64)]):
        d.polygon(h, fill=(GOLD if i == 1 else ink) + (255,)); d.line(h+[h[0]], fill=ink+(255,), width=int(2.5*s), joint="curve")
    for a, b in [(5,14),(35,4),(65,14)]:
        c = P(a, b); r = 5*s; d.ellipse([c[0]-r,c[1]-r,c[0]+r,c[1]+r], fill=GOLD+(255,), outline=ink+(255,), width=int(2*s))
    d.rounded_rectangle([*P(6,50), *P(64,62)], 5*s, fill=ink+(255,)); d.rounded_rectangle([*P(10,54), *P(60,58)], 2*s, fill=GOLD+(255,))

def figure(img, x, y, fw, fh, ink):
    layer = Image.new("RGBA", img.size, (0,0,0,0)); d = ImageDraw.Draw(layer)
    s = fw/70.0
    def P(a, b): return (x+a*s, y+b*s)
    c = P(35,40); r = 14*s
    d.ellipse([c[0]-r,c[1]-r,c[0]+r,c[1]+r], fill=(0xF3,0xD9,0xB1,255), outline=ink+(255,), width=int(3*s))
    crown = [P(14,26),P(20,8),P(28,20),P(35,4),P(42,20),P(50,8),P(56,26)]
    d.polygon(crown, fill=GOLD+(255,)); d.line(crown+[crown[0]], fill=ink+(255,), width=int(3*s), joint="curve")
    d.polygon([P(8,84)] + [P(*q) for q in bez((8,84),(35,52),(62,84))] + [P(62,84)], fill=ink+(255,))
    clip = Image.new("L", img.size, 0); ImageDraw.Draw(clip).rectangle([x, y, x+fw, y+fh], fill=255)
    mask_to(layer, clip); img.alpha_composite(layer)

def face(rank, label, sname, blank=False):
    w, h = W*SS, H*SS
    img = Image.new("RGBA", (w, h), (0,0,0,0)); d = ImageDraw.Draw(img)
    ink = RED if sname in ("hearts","diamonds") else INK
    corner = w*.09
    sheen = Image.new("RGBA", (w, h), (0,0,0,0)); sd = ImageDraw.Draw(sheen)
    for yy in range(h):
        t = yy/(h-1)
        sd.line([(0,yy),(w,yy)], fill=(255,255,255,int(0x30*(1-t/.5))) if t < .5 else (0,0,0,int(0x14*((t-.5)/.5))))
    mask_to(sheen, rrmask(w, h, corner)); img.alpha_composite(sheen)
    k = int(W/136.0*SS)
    d.rounded_rectangle([k/2,k/2,w-k/2,h-k/2], corner-k/2, outline=(0,0,0,0x22), width=k)
    if rank == "joker":
        star(d, w*.09+w*.1, w*.06+w*.1, w*.1, ink+(255,), ratio=.4545)
        if not blank:
            f = font(w*.15); lh = w*.16
            for i, ch in enumerate("JOKER"): d.text((w*.1+w*.04, w*.29+i*lh+lh/2), ch, font=f, fill=ink+(255,), anchor="mm")
        jester(d, (w-w*.62)/2, (h-w*.62)/2, w*.62, ink)
    else:
        f = font(w*.22); rw = d.textlength(label, font=f); colw = max(rw, w*.2)
        cx = w*.08 + colw/2
        d.text((cx, h*0+w*.04+w*.23/2), label, font=f, fill=ink+(255,), anchor="mm")
        suit(d, sname, cx - w*.1, w*.04+w*.25, w*.2, ink)
        if rank in ("jack","queen","king"):
            fw, fh = w*.5, w*.6; figure(img, (w-fw)/2, (h-fh)/2, fw, fh, ink)
        else:
            suit(d, sname, w/2 - w*.22, h/2 - w*.22, w*.44, ink)
    return img.resize((W, H), Image.LANCZOS)

def emblem(d, stake, u, cx, cy):
    cr = CREAM+(255,); gd = EGOLD+(255,)
    def disc(x, y, r, c): d.ellipse([x-r,y-r,x+r,y+r], fill=c)
    if stake == 100: star(d, cx, cy, u*.22, cr)
    elif stake == 200: disc(cx, cy, u*.2, cr)
    elif stake == 1000:
        r = u*.2; sw = int(u*.05); d.arc([cx-r+sw/2,cy-r+sw/2,cx+r-sw/2,cy+r-sw/2], 120, 420, fill=cr, width=sw)
        for i in range(5):
            a = math.radians(-150+i*30); star(d, cx+u*.34*math.cos(a), cy+u*.34*math.sin(a), u*.06, cr)
    elif stake == 5000:
        t = [(cx,cy-u*.25),(cx+u*.12,cy+u*.22),(cx-u*.12,cy+u*.22)]; d.line(t+[t[0]], fill=cr, width=int(u*.025), joint="curve"); d.line([(cx-u*.09,cy),(cx+u*.09,cy)], fill=cr, width=int(u*.025))
    elif stake == 10000:
        for i, c in enumerate([(0x1B,0x7F,0x3B), CREAM, (0x11,0x11,0x11)]): d.rectangle([cx-u*.2, cy-u*.15+i*u*.1, cx+u*.2, cy-u*.15+i*u*.1+u*.08], fill=c+(255,))
    elif stake == 100000:
        for i, c in enumerate([(0x1B,0x7F,0x3B), CREAM, (0xD3,0x2F,0x2F)]): d.rectangle([cx-u*.15+i*u*.1, cy-u*.22, cx-u*.15+i*u*.1+u*.1, cy+u*.22], fill=c+(255,))
    elif stake == 500000:
        star(d, cx-u*.12, cy-u*.12, u*.13, gd)
        for a, b in [(.08,-.2),(.16,-.1),(.16,.02),(.08,.12)]: star(d, cx+u*a, cy+u*b, u*.045, gd)
    elif stake == 50000000:
        box = [cx-u*.2,cy-u*.2,cx+u*.2,cy+u*.2]; d.pieslice(box, 180, 360, fill=(0xCD,0x2E,0x3A,255)); d.pieslice(box, 0, 180, fill=(0x00,0x47,0xA0,255))
    else:
        disc(cx, cy-u*.1, u*.11, gd)
        for k in range(8):
            a = math.radians(k*45); d.line([(cx+u*.16*math.cos(a), cy-u*.1+u*.16*math.sin(a)), (cx+u*.26*math.cos(a), cy-u*.1+u*.26*math.sin(a))], fill=gd, width=int(u*.03))
        for x in (-.18, 0, .18): star(d, cx+u*x, cy+u*.26, u*.07, gd)

def back(stake):
    w, h = W*SS, H*SS; t = int(24.0*W/136.0*SS)
    img = Image.new("RGBA", (w, h), (0x8C,0x1A,0x14,255)); d = ImageDraw.Draw(img)
    for c in range(0, w+h, 2*t): d.polygon([(c,0),(c+t,0),(0,c+t),(0,c)], fill=(0xB3,0x26,0x1E,255))
    emblem(d, stake, w, w/2, h/2); mask_to(img, rrmask(w, h, w*.09))
    return img.resize((W, H), Image.LANCZOS)

out = sys.argv[1]; os.makedirs(out, exist_ok=True)
for s in SUITS:
    for n, l in RANKS: face(n, l, s).save(f"{out}/{n}_{s}.png", optimize=True)
for s in ("spades","hearts"):
    face("joker", "", s).save(f"{out}/joker_{s}.png", optimize=True)
    face("joker", "", s, blank=True).save(f"{out}/joker_{s}_blank.png", optimize=True)
for st in (100,200,1000,5000,10000,100000,500000,1000000,50000000): back(st).save(f"{out}/back_{st}.png", optimize=True)
print("cards drawn:", len(os.listdir(out)))
