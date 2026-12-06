import math, numpy as np
from clips import *
S_=math.sin
class Idle(Clip):
    pass
class Wave(Clip):
    def action(self,t,c):
        w=bell(t,0.0,0.55,2.15,2.85); osc=bell(t,0.45,0.8,2.1,2.5)
        ph=2*math.pi*1.7*(t-0.55)
        tgt=(30+7*S_(ph)*osc,157+1.2*math.cos(ph)*osc,5.0)
        c.arms['Left']=dict(w=w,target=tgt,pole=(1,-0.5,-0.45),roll=20*S_(ph+0.6)*osc-10*w)
        c.hands['Left']=hand_pose('Left','open',smooth(min(1,w*1.4)))
        addv(c.d,'Head',(0,-2*w,5.5*w)); addv(c.d,'Neck',(0,-1*w,2.5*w)); addv(c.d,'Spine2',(0,0,-2.0*w))
        addv(c.d,'LeftShoulder',(0,0,5*w))
        c.shapes['eye_smile_close_L']=0.35*w; c.shapes['eye_smile_close_R']=0.35*w
class Cheer(Clip):
    def action(self,t,c):
        w=bell(t,0.0,0.32,1.05,1.9); hop=max(0,S_(math.pi*(t-0.25)/0.55)) if 0.25<t<0.8 else 0
        for side,sg in (('Left',1),('Right',-1)):
            c.arms[side]=dict(w=w,target=(sg*(20+2*S_(8*t)*w),163+2.0*hop,4),pole=(sg*1,-0.6,-0.3),roll=sg*10)
            c.hands[side]=hand_pose(side,'soft' if t<0.1 else 'open',w)
        c.tr['Hips']=tuple(np.array(c.tr.get('Hips',(0,0,0)))+np.array((0,3.0*hop,0)))
        addv(c.d,'Spine1',(-4*w,0,0)); addv(c.d,'Head',(-6*w,0,0))
        c.shapes['eye_smile_close_L']=1.0*bell(t,0.1,0.35,1.3,1.8); c.shapes['eye_smile_close_R']=c.shapes['eye_smile_close_L']
class Shy(Clip):
    def action(self,t,c):
        w=bell(t,0.0,0.6,2.3,3.0)
        for side,sg in (('Left',1),('Right',-1)):
            c.arms[side]=dict(w=w,target=(sg*(11.5-1*S_(2*math.pi*0.6*t)*w),129.5+0.8*S_(2*math.pi*0.9*t),8.5),pole=(sg*1,-0.7,-0.2),roll=-sg*10)
            c.hands[side]=hand_pose(side,'soft',w)
        addv(c.d,'Head',(11*w,-6*w,-7*w+1.5*w*S_(2*math.pi*0.5*t))); addv(c.d,'Neck',(4*w,0,-2*w)); addv(c.d,'Spine1',(5*w,0,0))
        addv(c.d,'LeftShoulder',(0,0,5*w)); addv(c.d,'RightShoulder',(0,0,-5*w))
        c.shapes['eye_close_L']=max(c.shapes['eye_close_L'],0.35*w); c.shapes['eye_close_R']=c.shapes['eye_close_L']
class Think(Clip):
    def action(self,t,c):
        w=bell(t,0.0,0.7,2.4,3.0)
        c.arms['Left']=dict(w=w,target=(4.5,127.5+0.6*S_(2*math.pi*0.5*t),10.5),pole=(1,-0.9,-0.1),roll=-15)
        c.hands['Left']=hand_pose('Left','soft',w)
        addv(c.d,'Head',(5*w,12*w,8*w)); addv(c.d,'Neck',(2*w,4*w,3*w))
        c.shapes['eyebrows_sad']=0.0
class Surprised(Clip):
    def action(self,t,c):
        jolt=bell(t,0.0,0.14,1.1,1.9); w=bell(t,0.05,0.35,1.2,2.0)
        for side,sg in (('Left',1),('Right',-1)):
            c.arms[side]=dict(w=w,target=(sg*8.5,125.0,11.5),pole=(sg*1,-0.8,-0.2),roll=-sg*8)
            c.hands[side]=hand_pose(side,'soft',w)
        addv(c.d,'Spine',(-5*jolt,0,0)); addv(c.d,'Spine2',(-5*jolt,0,0)); addv(c.d,'Head',(-6*jolt,0,0))
        c.tr['Hips']=tuple(np.array(c.tr.get('Hips',(0,0,0)))+np.array((0,0,-3*jolt)))
        c.shapes['eye_surprise']=jolt; c.shapes['eyebrows_surprise']=jolt
class Happy(Clip):
    def action(self,t,c):
        w=bell(t,0.0,0.5,2.0,2.7); hop=max(0,S_(2*math.pi*1.4*(t-0.5))) if 0.5<t<1.9 else 0
        for side,sg in (('Left',1),('Right',-1)):
            c.arms[side]=dict(w=w,target=(sg*5.0,115.5 if sg>0 else 114.5,17.0),pole=(sg*0.8,-0.7,-0.4),roll=sg*75)
            c.hands[side]=hand_pose(side,'soft',w)
        c.tr['Hips']=tuple(np.array(c.tr.get('Hips',(0,0,0)))+np.array((0,1.6*hop,0)))
        addv(c.d,'Head',(2*w,0,-7*w)); addv(c.d,'Spine1',(2*w,0,0))
        e=bell(t,0.2,0.5,2.1,2.6); c.shapes['eye_smile_close_L']=e; c.shapes['eye_smile_close_R']=e
        c.shapes['cheek_red']=0.0

class Wink(Clip):
    def action(self,t,c):
        w=bell(t,0.0,0.55,1.75,2.4); k=bell(t,0.45,0.62,1.35,1.6)
        c.arms['Right']=dict(w=w,target=(-12.5,131.5,10.5),pole=(-1,-0.7,-0.2),roll=14)
        c.hands['Right']=hand_pose('Right','point',w)
        addv(c.d,'Head',(2*w,-5*w,-9*w)); addv(c.d,'Neck',(0,-2*w,-3*w)); addv(c.d,'RightShoulder',(0,0,-5*w)); addv(c.d,'Spine2',(0,0,-2*w))
        c.shapes['eye_close_R']=max(c.shapes.get('eye_close_R',0),k); c.shapes['eye_close_L']=c.shapes.get('eye_close_L',0)*0
        c.shapes['cheek_red']=0.35*w
class Peace(Clip):
    def action(self,t,c):
        w=bell(t,0.0,0.6,1.85,2.5); k=bell(t,0.5,0.68,1.5,1.8)
        c.arms['Right']=dict(w=w,target=(-17.0,135.0,9.0),pole=(-1,-0.6,-0.3),roll=-8)
        c.hands['Right']=hand_pose('Right','peace',w)
        addv(c.d,'Head',(0,-4*w,-8*w)); addv(c.d,'Neck',(0,-2*w,-3*w)); addv(c.d,'RightShoulder',(0,0,-4*w))
        e=bell(t,0.45,0.7,1.7,2.1)*0.0
        c.shapes['eye_close_R']=max(c.shapes.get('eye_close_R',0),k)
        c.shapes['cheek_red']=0.25*w
class Sleepy(Clip):
    def action(self,t,c):
        d=smooth(t/1.4)
        nod=6*S_(2*math.pi*t/self.period)
        addv(c.d,'Head',(10*d+nod*d,0,3*d)); addv(c.d,'Neck',(4*d,0,0)); addv(c.d,'Spine1',(3*d,0,0))
        c.shapes['eye_close_L']=d; c.shapes['eye_close_R']=d; c.shapes['eye_half_close']=0.0
class Annoyed(Clip):
    def action(self,t,c):
        w=bell(t,0.0,0.4,1.9,2.5)
        for side,sg in (('Left',1),('Right',-1)):
            c.arms[side]=dict(w=w,target=(sg*19.0,108.0,2.0),pole=(sg*1,-0.1,-0.8),roll=sg*5)
            c.hands[side]=hand_pose(side,'fist',w*0.7)
        addv(c.d,'Head',(-3*w,-20*w,3*w+0.8*w*S_(2*math.pi*5*t))); addv(c.d,'Neck',(0,-6*w,0)); addv(c.d,'Spine2',(0,-3*w,0))
        c.shapes['eyebrows_angry']=w; c.shapes['eye_anger']=0.7*w; c.shapes['cheek_red']=0.3*w
class Petted(Clip):
    def action(self,t,c):
        w=smooth(t/0.5)
        bob=S_(2*math.pi*t/self.period*2)
        addv(c.d,'Head',(9*w+1.5*bob*w,0,9*w)); addv(c.d,'Neck',(3*w,0,3*w)); addv(c.d,'LeftShoulder',(0,0,4*w)); addv(c.d,'RightShoulder',(0,0,-4*w))
        c.shapes['eye_smile_close_L']=w; c.shapes['eye_smile_close_R']=w; c.shapes['cheek_red']=0.8*w
        c.shapes['eye_close_L']=0; c.shapes['eye_close_R']=0

# ---------------------------------------------------------------- talking: her own A E I O U mouth shapes, in time with syllables
VIS={'A':'mouth_A','E':'mouth_E','I':'mouth_I','O':'mouth_O','U':'mouth_U','M':'mouth_center_close'}
def mouth_weights(t,seq,smile=0.28):
    w={}
    for t0,dur,v,s in seq:
        a=0.05; r=0.07; x=t-t0
        if -a<=x<=dur+r:
            e=smooth((x+a)/a) if x<0 else (1.0 if x<=dur else 1-smooth((x-dur)/r))
            w[v]=max(w.get(v,0.0),e*s)
    tot=sum(w.values())
    if tot>1: w={k:v/tot for k,v in w.items()}
    out={VIS[k]:v for k,v in w.items()}
    talking=max(0.0,min(1.0,sum(w.values())))
    out['mouth_smile']=smile*(1-0.8*talking)
    return out
class Talk(Clip):
    """Base for talking clips: `seq` = [(start, duration, viseme, strength)]; subclasses add their own gesture in gesture()."""
    mouth=True
    seq=[]
    def action(self,t,c):
        c.shapes.update(mouth_weights(t,self.seq))
        # a little nod on every strong syllable
        beat=0.0
        for t0,dur,v,s in self.seq:
            if s>=0.7: beat+=bell(t,t0-0.08,t0,t0+0.02,t0+0.22)
        addv(c.d,'Head',(2.4*min(beat,1.0),0,0)); addv(c.d,'Neck',(1.0*min(beat,1.0),0,0))
        self.gesture(t,c)
    def gesture(self,t,c): pass
class Hello(Talk):
    seq=[(0.40,0.10,'E',0.55),(0.55,0.34,'O',0.95)]
    def gesture(self,t,c):
        w=bell(t,0.0,0.5,1.6,2.1); osc=bell(t,0.35,0.6,1.5,1.9); ph=2*math.pi*1.7*(t-0.4)
        c.arms['Left']=dict(w=w,target=(26+5*S_(ph)*osc,141+1.0*math.cos(ph)*osc,7.0),pole=(1,-0.6,-0.4),roll=15*S_(ph+0.5)*osc-8*w)
        c.hands['Left']=hand_pose('Left','open',smooth(min(1,w*1.4)))
        addv(c.d,'Head',(0,-2*w,5*w)); addv(c.d,'Neck',(0,-1*w,2*w)); addv(c.d,'LeftShoulder',(0,0,4*w))
        c.shapes['eye_smile_close_L']=0.3*w; c.shapes['eye_smile_close_R']=0.3*w
class LetsPlay(Talk):
    seq=[(0.40,0.09,'E',0.6),(0.51,0.07,'I',0.35),(0.66,0.06,'M',0.8),(0.74,0.12,'A',0.95),(0.88,0.18,'I',0.7)]
    def gesture(self,t,c):
        w=bell(t,0.2,0.7,1.5,2.1); pump=bell(t,0.6,0.75,0.95,1.15)
        c.arms['Right']=dict(w=w,target=(-13.5,121.5+3.5*pump,14.0),pole=(-1,-0.8,-0.4),roll=-20)
        c.hands['Right']=hand_pose('Right','fist',w)
        addv(c.d,'Spine1',(5*w,0,0)); addv(c.d,'Head',(-2*w,0,-4*w)); addv(c.d,'RightShoulder',(0,0,-3*w))
        c.shapes['eye_smile_close_L']=0.25*w; c.shapes['eye_smile_close_R']=0.25*w; c.shapes['eyebrows_up']=0.4*w
class HowIsYourDay(Talk):
    seq=[(0.35,0.11,'A',0.85),(0.47,0.12,'U',0.7),(0.68,0.09,'I',0.6),(0.84,0.06,'I',0.3),(0.91,0.14,'O',0.85),(1.16,0.05,'E',0.4),(1.22,0.12,'A',0.95),(1.36,0.16,'I',0.7)]
    def gesture(self,t,c):
        w=bell(t,0.1,0.6,2.2,2.9); out=smooth((t-1.1)/0.4) if t>1.1 else 0.0
        c.arms['Left']=dict(w=w,target=(23.5+4*out,113.5,16.5),pole=(1,-0.8,-0.3),roll=-30)
        c.hands['Left']=hand_pose('Left','open',w*0.8)
        addv(c.d,'Head',(-1*w,0,7*w*(1-0.4*out))); addv(c.d,'Neck',(0,0,2.5*w)); addv(c.d,'Spine2',(0,0,-2*w))
        c.shapes['eyebrows_up']=0.55*smooth((t-1.1)/0.35)*bell(t,0,1,2.3,2.9)
class WelcomeBack(Talk):
    seq=[(0.40,0.06,'U',0.55),(0.47,0.10,'E',0.8),(0.68,0.10,'U',0.8),(0.80,0.07,'M',0.9),(1.02,0.05,'M',0.9),(1.09,0.14,'A',0.95),(1.25,0.06,'E',0.5)]
    def gesture(self,t,c):
        w=bell(t,0.0,0.55,1.9,2.5)
        for side,sg in (('Left',1),('Right',-1)):
            c.arms[side]=dict(w=w,target=(sg*22.0,114.0,15.0),pole=(sg*1,-0.8,-0.3),roll=-sg*30)
            c.hands[side]=hand_pose(side,'open',w*0.8)
        addv(c.d,'Spine1',(6*w,0,0)); addv(c.d,'Head',(5*w,0,0)); addv(c.d,'Neck',(2*w,0,0))
        c.shapes['eye_smile_close_L']=0.35*w; c.shapes['eye_smile_close_R']=0.35*w
class GoodLuck(Talk):
    seq=[(0.40,0.14,'U',0.9),(0.56,0.04,'E',0.3),(0.78,0.05,'E',0.4),(0.84,0.11,'A',0.7),(0.96,0.07,'E',0.5)]
    def gesture(self,t,c):
        w=bell(t,0.2,0.7,1.5,2.1); pump=bell(t,0.8,0.95,1.15,1.35)
        for side,sg in (('Left',1),('Right',-1)):
            c.arms[side]=dict(w=w,target=(sg*10.0,119.0+2.5*pump,15.5),pole=(sg*1,-0.8,-0.3),roll=sg*40)
            c.hands[side]=hand_pose(side,'fist',w)
        addv(c.d,'Head',(-3*w,0,4*w)); addv(c.d,'Spine1',(3*w,0,0))
        c.shapes['eye_smile_close_L']=0.4*w; c.shapes['eye_smile_close_R']=0.4*w
class NiceToMeetYou(Talk):
    seq=[(0.40,0.08,'A',0.8),(0.50,0.10,'I',0.7),(0.74,0.05,'E',0.4),(0.80,0.08,'U',0.6),(0.98,0.06,'M',0.9),(1.06,0.16,'I',0.8),(1.36,0.05,'I',0.4),(1.42,0.18,'U',0.9)]
    def gesture(self,t,c):
        w=bell(t,0.0,0.5,2.2,2.8); bow=bell(t,1.5,1.85,2.0,2.5)
        addv(c.d,'Spine',(5*bow,0,0)); addv(c.d,'Spine1',(7*bow,0,0)); addv(c.d,'Head',(6*bow-1*w,0,3*w)); addv(c.d,'Neck',(3*bow,0,0))
        c.shapes['eye_smile_close_L']=0.3*w+0.45*bow; c.shapes['eye_smile_close_R']=c.shapes['eye_smile_close_L']
