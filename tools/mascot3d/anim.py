# Natural animation for Elisabeth: keyframed curves + arm IK + spring physics for hair/skirt, all driving her real skeleton and face shapes.
import sys, os, math
sys.path.insert(0,os.path.dirname(__file__))
import numpy as np
import rig, hands as H

# ---------------------------------------------------------------- maths helpers
def mat2quat(m):
    t=np.trace(m)
    if t>0: s=math.sqrt(t+1)*2; q=[0.25*s,(m[2,1]-m[1,2])/s,(m[0,2]-m[2,0])/s,(m[1,0]-m[0,1])/s]
    elif m[0,0]>m[1,1] and m[0,0]>m[2,2]: s=math.sqrt(1+m[0,0]-m[1,1]-m[2,2])*2; q=[(m[2,1]-m[1,2])/s,0.25*s,(m[0,1]+m[1,0])/s,(m[0,2]+m[2,0])/s]
    elif m[1,1]>m[2,2]: s=math.sqrt(1+m[1,1]-m[0,0]-m[2,2])*2; q=[(m[0,2]-m[2,0])/s,(m[0,1]+m[1,0])/s,0.25*s,(m[1,2]+m[2,1])/s]
    else: s=math.sqrt(1+m[2,2]-m[0,0]-m[1,1])*2; q=[(m[1,0]-m[0,1])/s,(m[0,2]+m[2,0])/s,(m[1,2]+m[2,1])/s,0.25*s]
    q=np.array(q); return q/np.linalg.norm(q)
def quat2mat(q):
    w,x,y,z=q
    return np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
def slerp_mat(a,b,t):
    qa,qb=mat2quat(a),mat2quat(b)
    d=float(qa@qb)
    if d<0: qb=-qb; d=-d
    if d>0.9995: q=qa+(qb-qa)*t
    else:
        th=math.acos(d); q=(math.sin((1-t)*th)*qa+math.sin(t*th)*qb)/math.sin(th)
    return quat2mat(q/np.linalg.norm(q))
def smooth(x): x=min(max(x,0.0),1.0); return x*x*x*(x*(x*6-15)+10)      # smootherstep
def catmull(keys,t):
    """keys: list of (time, value ndarray/float). Catmull-Rom through the keys, clamped outside."""
    if t<=keys[0][0]: return np.array(keys[0][1],float)
    if t>=keys[-1][0]: return np.array(keys[-1][1],float)
    for i in range(len(keys)-1):
        if keys[i][0]<=t<=keys[i+1][0]: break
    t0,t1=keys[i][0],keys[i+1][0]; u=(t-t0)/(t1-t0)
    p1=np.array(keys[i][1],float); p2=np.array(keys[i+1][1],float)
    p0=np.array(keys[i-1][1],float) if i>0 else p1-(p2-p1)*0.0; p3=np.array(keys[i+2][1],float) if i+2<len(keys) else p2
    # non-uniform: scale tangents by segment duration
    def tan(pa,pb,ta,tb): return (pb-pa)/max(tb-ta,1e-6)
    ta=keys[i-1][0] if i>0 else t0; tb=keys[i+2][0] if i+2<len(keys) else t1
    m1=tan(p0,p2,ta,t1)*(t1-t0) if i>0 else (p2-p1); m2=tan(p1,p3,t0,tb)*(t1-t0) if i+2<len(keys) else (p2-p1)
    h00=2*u**3-3*u**2+1; h10=u**3-2*u**2+u; h01=-2*u**3+3*u**2; h11=u**3-u**2
    return h00*p1+h10*m1+h01*p2+h11*m2
def env(keys,t): return float(catmull([(a,b) for a,b in keys],t))

# ---------------------------------------------------------------- the idle ("life") layer, periodic in `period`
def life(t,period,phase=0.0,sway=1.0):
    """Idle layer: breathing (2 cycles per period) and slow weight shift / head sway (1 cycle per period): closes seamlessly at `period`."""
    w=2*math.pi*t/period; d={}; tr={}
    s=math.sin
    b=2*w; m=w          # b: breathing phase, m: slow sway phase
    d['Spine']=(0.5*s(b+phase)*sway,0.6*s(m+phase),0.0)
    d['Spine1']=(0.9*s(b+phase+0.4)*sway,0,0.5*s(m+1.0+phase))
    d['Spine2']=(1.1*s(b+phase+0.8)*sway,0,0)
    d['Neck']=(-0.7*s(b+phase+1.0),1.2*s(m+phase+0.5),0.5*s(m+phase))
    d['Head']=(-0.5*s(b+phase+1.2)+0.6*s(m+phase),2.2*s(m+phase+0.3),1.2*s(m+phase+1.5))
    d['LeftShoulder']=(0,0,0.7*s(b+phase+0.6)); d['RightShoulder']=(0,0,-0.7*s(b+phase+0.6))
    tr['Hips']=(0.35*s(m+phase),0.12*s(b+phase),0.0)
    return d,tr
def blink_curve(t,times,dur=0.17):
    v=0.0
    for t0 in times:
        x=(t-t0)/dur
        if 0<=x<=1: v=max(v,math.sin(math.pi*x)**0.7 if x<0.45 else (math.sin(math.pi*min(1,(x-0.45)/0.55*0.5+0.5)))**0.9*0+ (1-smooth((x-0.4)/0.6)))
    return v
def addv(d,k,v):
    d[k]=tuple(np.array(d.get(k,(0,0,0)),float)+np.array(v,float))
def merge(a,b):
    for k,v in b.items(): addv(a,k,v)
    return a

# ---------------------------------------------------------------- secondary motion (hair, skirt, necklace, chest bows)
CHAINS={}
def build_chains(R):
    for n in R.names:
        if n.startswith('X_') and n[-2:].isdigit():
            CHAINS.setdefault(n[:-2],[]).append(n)
    for k in CHAINS: CHAINS[k].sort()
class Secondary:
    def __init__(self,R,seed=0):
        if not CHAINS: build_chains(R)
        self.R=R; self.rng=np.random.RandomState(seed)
        self.ang={}; self.vel={}
        self.cfg={}
        for ch,bones in CHAINS.items():
            kind='skirt' if 'Skirt' in ch else ('hair' if 'Hair' in ch else 'other')
            if kind=='other' and 'Necklace' not in ch: continue
            for j,b in enumerate(bones):
                self.ang[b]=np.zeros(2); self.vel[b]=np.zeros(2)
                if kind=='hair': k=(2*math.pi*(2.6-0.25*j))**2; gain=0.020*(1+0.5*j); z=0.22; wind=0.9*(1+0.3*j)
                elif kind=='skirt': k=(2*math.pi*(1.9-0.15*j))**2; gain=0.012*(1+0.35*j); z=0.30; wind=0.35
                else: k=(2*math.pi*3.0)**2; gain=0.02; z=0.25; wind=0.3
                self.cfg[b]=(k,2*z*math.sqrt(k),gain,wind,self.rng.uniform(0,6.28),self.rng.uniform(0.6,1.2))
        self.prev=None; self.prev_v=None
    def step(self,G,dt,t):
        """G: global matrices of the primary pose. Head drives hair/necklace, Hips drives the skirt."""
        R=self.R; head=G[R.nidx['Head']][:3,3].copy(); hips=G[R.nidx['Hips']][:3,3].copy()
        cur=np.concatenate([head,hips])
        if self.prev is None: self.prev=cur; self.prev_v=np.zeros(6); acc=np.zeros(6)
        else:
            v=(cur-self.prev)/dt; acc=(v-self.prev_v)/dt; self.prev_v=v; self.prev=cur
        acc=np.clip(acc,-900,900)
        for ch,bones in CHAINS.items():
            if not any(b in self.ang for b in bones): continue
            a=acc[3:6] if 'Skirt' in ch else acc[0:3]
            for b in bones:
                if b not in self.ang: continue
                k,c,gain,wind,ph,fr=self.cfg[b]
                # forces: lag behind the root motion + a tiny breeze
                fx=gain*a[2]*1.0; fz=-gain*a[0]*1.0
                fx+=wind*0.20*math.sin(2*math.pi*0.45*fr*t+ph); fz+=wind*0.28*math.sin(2*math.pi*0.37*fr*t+ph*1.7)
                x=self.ang[b]; v=self.vel[b]
                # angles in degrees: theta'' = -k theta - c theta' + force*k (steady deflection = force)
                acc_t=-k*x-c*v+k*np.array([fx,fz])
                v+=acc_t*dt; x+=v*dt
                x=np.clip(x,-11,11); self.ang[b]=x; self.vel[b]=v
    def deltas(self):
        d={}
        for b,x in self.ang.items(): d[b]=(x[0],0.0,x[1])
        return d
