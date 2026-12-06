import sys, os, time, json
sys.path.insert(0,os.path.dirname(__file__))
import numpy as np
import r3d, driver, clipdefs as D
from PIL import Image
OUT='/home/claude/work/out3d'
SPECS={
 'idle_a':lambda:D.Clip('idle_a',5.0,5.0,0.0,True,(2.3,),11),
 'idle_b':lambda:D.Clip('idle_b',5.0,5.0,2.2,True,(0.9,1.15,3.8),12),
 'wave':lambda:D.Wave('wave',2.85,6.0,0.0,False,(0.2,),2),
 'cheer':lambda:D.Cheer('cheer',1.9,6.0,0.0,False,(),3),
 'shy':lambda:D.Shy('shy',3.0,6.0,0.0,False,(),4),
 'think':lambda:D.Think('think',3.0,6.0,0.0,False,(2.3,),5),
 'surprised':lambda:D.Surprised('surprised',2.0,6.0,0.0,False,(),6),
 'happy':lambda:D.Happy('happy',2.7,6.0,0.0,False,(),7),
 'wink':lambda:D.Wink('wink',2.4,6.0,0.0,False,(),12),
 'peace':lambda:D.Peace('peace',2.5,6.0,0.0,False,(),13),
 'sleepy':lambda:D.Sleepy('sleepy',4.0,4.0,0.0,True,(),14),
 'annoyed':lambda:D.Annoyed('annoyed',2.5,6.0,0.0,False,(),15),
 'petted':lambda:D.Petted('petted',4.0,4.0,0.0,True,(),16),
}
os.makedirs(OUT,exist_ok=True)
S=r3d.Scene()
meta=json.load(open(OUT+'/meta.json')) if os.path.exists(OUT+'/meta.json') else {}
for name in sys.argv[1:]:
    c=SPECS[name](); t=time.time()
    def save(f,img): Image.fromarray((img*255+0.5).astype('uint8'),'RGBA').save(f'{OUT}/{name}_{f:02d}.webp','WEBP',quality=88,method=4,alpha_quality=100)
    fr=driver.run(S,c,ss=2,save=save)
    meta[name]=len(fr); print(name,len(fr),round(time.time()-t,1),flush=True)
json.dump(meta,open(OUT+'/meta.json','w'))
