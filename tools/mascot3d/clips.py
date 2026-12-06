import sys, os, math
sys.path.insert(0,os.path.dirname(__file__))
import numpy as np
import rig, hands as H, anim
from anim import smooth, catmull, addv, merge, slerp_mat, life
S_=math.sin
def bell(t,a,b,c,d):
    """0 before a, ramps up to 1 at b, stays until c, back to 0 at d (smootherstep)."""
    if t<=a or t>=d: return 0.0
    if t<b: return smooth((t-a)/(b-a))
    if t<=c: return 1.0
    return 1.0-smooth((t-c)/(d-c))
def lerp3(a,b,t): return tuple(np.array(a,float)*(1-t)+np.array(b,float)*t)
def mirror(p): return (-p[0],p[1],p[2])
RIGHT_SIGN={'Left':1.0,'Right':-1.0}

class Clip:
    def __init__(self,name,dur,period=3.0,phase=0.0,loop=False,blinks=(),seed=1):
        self.name=name; self.dur=dur; self.period=period; self.phase=phase; self.loop=loop; self.blinks=list(blinks); self.seed=seed
    def action(self,t,ctx):   # to override: fill ctx.d (bone deltas), ctx.shapes, ctx.tr, ctx.arms[side]=dict(w,target,pole,roll,hand)
        pass
class Ctx:
    def __init__(self): self.d={}; self.tr={}; self.shapes={}; self.arms={}; self.hands={}
REST_ARMS={}
def hand_pose(side,name,w=1.0,rest='soft'):
    a=H.HANDS[rest]; b=H.HANDS[name]; mix={f:tuple(np.array(a[f])*(1-w)+np.array(b[f])*w) for f in H.FING}
    return H.curl_delta(side,mix)
def eval_pose(R,clip,t,sec_deltas=None):
    """Primary pose + secondary deltas -> (delta, trans, glob, shapes) ready for the renderer."""
    ctx=Ctx(); d,tr=life(t,clip.period,clip.phase)
    ctx.d=d; ctx.tr=tr
    for k,v in REST_ARMS.items(): addv(ctx.d,k,v)
    ctx.hands={'Left':hand_pose('Left','soft'),'Right':hand_pose('Right','soft')}
    # blink
    bl=0.0
    for t0 in clip.blinks:
        x=(t-t0)/0.19
        if 0<=x<=1: bl=max(bl,(math.sin(math.pi*x)**0.6))
    ctx.shapes['eye_close_L']=bl; ctx.shapes['eye_close_R']=bl
    clip.action(t,ctx)
    delta=dict(ctx.d)
    for s in ('Left','Right'): merge(delta,ctx.hands[s])
    # arms: always IK. At rest the hands are lightly clasped in front; an action moves the wrists from there to its target (compact paths)
    G0=rig.pose_mats(R,delta,ctx.tr)
    glob={}
    for side in ('Left','Right'):
        sg=1.0 if side=='Left' else -1.0
        rest=dict(w=0.0,target=(sg*6.0,110.0 if sg>0 else 108.5,17.5 if sg>0 else 18.0),pole=(sg*0.8,-0.7,-0.5),roll=sg*75.0)   # hands resting one over the other in front of the waist, relaxed, clear of the dress
        spec=ctx.arms.get(side,rest)
        w=min(max(spec['w'],0.0),1.0)
        tgt=np.array(rest['target'])*(1-w)+np.array(spec['target'])*w
        pole=np.array(rest['pole'])*(1-w)+np.array(spec['pole'])*w
        roll=rest['roll']*(1-w)+spec.get('roll',0.0)*w
        base=G0[R.nidx[side+'Arm']][:3,3]
        g,_,_=rig.arm_ik(R,side,tgt,pole,roll=roll,base=base)
        glob.update(g)
    if sec_deltas: merge(delta,sec_deltas)
    return delta,ctx.tr,glob,ctx.shapes
