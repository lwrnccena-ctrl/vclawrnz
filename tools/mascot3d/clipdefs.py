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
            c.arms[side]=dict(w=w,target=(sg*8.0,119.0,15.5),pole=(sg*1,-0.8,-0.4),roll=-sg*12)
            c.hands[side]=hand_pose(side,'open',w)
        addv(c.d,'Spine',(-5*jolt,0,0)); addv(c.d,'Spine2',(-5*jolt,0,0)); addv(c.d,'Head',(-6*jolt,0,0))
        c.tr['Hips']=tuple(np.array(c.tr.get('Hips',(0,0,0)))+np.array((0,0,-3*jolt)))
        c.shapes['eye_surprise']=jolt; c.shapes['eyebrows_surprise']=jolt
class Happy(Clip):
    def action(self,t,c):
        w=bell(t,0.0,0.5,2.0,2.7); hop=max(0,S_(2*math.pi*1.4*(t-0.5))) if 0.5<t<1.9 else 0
        for side,sg in (('Left',1),('Right',-1)):
            c.arms[side]=dict(w=w,target=(sg*4.5,117.0,17.0),pole=(sg*1,-0.8,-0.4),roll=-sg*20)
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
