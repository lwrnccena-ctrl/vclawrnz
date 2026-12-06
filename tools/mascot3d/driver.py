import sys, os, math, time
sys.path.insert(0,os.path.dirname(__file__))
import numpy as np
import rig, anim, clips as C, r3d, frame as FR
FPS=30
def run(S,clip,frames=None,pre=None,ss=2,every=1,save=None):
    """Simulate secondary motion (60 Hz) and render the clip. Yields (frame index, image)."""
    R=S.R; sec=anim.Secondary(R,seed=clip.seed)
    N=int(round(clip.dur*FPS)) if frames is None else frames
    pre_t=(clip.period if clip.loop or clip.name.startswith('idle') else 0.8) if pre is None else pre
    dt=1/60.0; t=-pre_t
    out=[]
    t_end=N/FPS
    while t<t_end-1e-9:
        # one 60 Hz step of physics using the primary pose at time t
        delta,tr,glob,sh=C.eval_pose(R,clip,t % clip.period if (clip.loop or clip.name.startswith('idle')) and t<0 else t)
        G=rig.pose_mats(R,delta,tr,glob)
        sec.step(G,dt,t)
        t+=dt
        fi=t*FPS
        if t>=-1e-9 and abs(fi-round(fi))<1e-6 and int(round(fi))<N and int(round(fi))%every==0:
            f=int(round(fi))
            delta,tr,glob,sh=C.eval_pose(R,clip,t,sec.deltas())
            img=FR.frame_glob(S,delta,tr,sh,glob,ss=ss,mouth=getattr(clip,'mouth',False))
            if save: save(f,img); out.append(f)
            else: out.append((f,img))
    return out
