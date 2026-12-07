# Draws the speech card as pictures (2 px per design unit): assets/mascot_fx/bubble_card.png (card, suits, dots to her mouth; no words)
# and bubble_text_<clip>.png (only the words, same canvas). The game draws them as textures, so it never lays out or draws text for the bubble.
import os, sys, math
from PIL import Image, ImageDraw, ImageFont
U=2; SS=4
CW,CH=330,235                      # canvas in design units; the card sits at (70,10), 250 x 150
CX,CY,BW,BH=70,10,250,150
RP='/usr/share/fonts/truetype/google-fonts/ofl/roboto/Roboto[wdth,wght].ttf'
DJ='/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
WHITE=(250,247,240); INK=(40,24,30); PLUM=(58,22,34); RED=(200,40,60); GOLD=(242,193,78)
def font(px,w=900):
    f=ImageFont.truetype(RP,int(px)); vals=[]
    for a in f.get_variation_axes():
        n=a['name'] if isinstance(a['name'],str) else a['name'].decode(); vals.append(w if 'eight' in n else 100)
    f.set_variation_by_axes(vals); return f
def canvas(): return Image.new('RGBA',(CW*U*SS,CH*U*SS),(0,0,0,0))
def P(x,y): return (x*U*SS,y*U*SS)
def fin(im,path): im.resize((CW*U,CH*U),Image.LANCZOS).save(path,optimize=True)
PIV=P(CX+BW/2,CY+BH/2)
def card():
    c=canvas(); d=ImageDraw.Draw(c)
    d.rounded_rectangle((P(CX,CY),P(CX+BW,CY+BH)),radius=16*U*SS,fill=WHITE,outline=INK,width=3*U*SS)
    d.rounded_rectangle((P(CX+9,CY+9),P(CX+BW-9,CY+BH-9)),radius=10*U*SS,outline=GOLD,width=int(2.4*U*SS))
    sf=ImageFont.truetype(DJ,int(34*U*SS))
    d.text(P(CX+16,CY+8),'♠',font=sf,fill=INK); d.text(P(CX+BW-52,CY+8),'♦',font=sf,fill=RED)
    d.text(P(CX+16,CY+BH-52),'♣',font=sf,fill=INK); d.text(P(CX+BW-52,CY+BH-52),'♥',font=sf,fill=RED)
    c=c.rotate(-4,resample=Image.BICUBIC,center=PIV)
    d=ImageDraw.Draw(c)
    sx,sy=CX+62,CY+158; ex,ey=CX-62,CY+205            # the trail of dots down to her mouth
    for t,r in ((0.12,9),(0.45,7),(0.78,5.5)):
        px=sx+(ex-sx)*t; py=sy+(ey-sy)*t; x,y=P(px,py); rr=r*U*SS
        d.ellipse((x-rr,y-rr,x+rr,y+rr),fill=WHITE,outline=INK,width=2*U*SS)
    return c
def words(txt):
    c=canvas(); d=ImageDraw.Draw(c)
    lines=txt.split('\n'); size=32 if len(lines)>1 else 40
    f=font(size*U*SS,900); lh=size*1.12*U*SS
    cx,cy=CX+BW/2,CY+BH/2
    y=cy*U*SS-lh*len(lines)/2
    for ln in lines:
        w=sum(d.textlength(ch,font=f) for ch in ln)
        bb=f.getbbox('H'); yy=y+lh/2-(bb[1]+bb[3])/2
        d.text((cx*U*SS-w/2,yy),ln,font=f,fill=PLUM)
        y+=lh
    return c.rotate(-4,resample=Image.BICUBIC,center=PIV)
TEXT={'hello':'Hello!','lets_play':"Let's play!",'how_is_your_day':"How's your\nday?",'welcome_back':'Welcome\nback!','good_luck':'Good luck!','nice_to_meet_you':'Nice to\nmeet you!'}
if __name__=='__main__':
    out=os.path.join(sys.argv[1] if len(sys.argv)>1 else 'app/src/main/assets','mascot_fx'); os.makedirs(out,exist_ok=True)
    fin(card(),f'{out}/bubble_card.png')
    for k,t in TEXT.items(): fin(words(t),f'{out}/bubble_text_{k}.png')
    print('done')
