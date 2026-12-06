import ctypes, os, sys, math
import numpy as np, cv2
from PIL import Image
sys.path.insert(0,os.path.dirname(__file__))
import rig
lib=ctypes.CDLL(os.path.join(os.path.dirname(__file__),'librender.so'))
FP=ctypes.POINTER(ctypes.c_float); IP=ctypes.POINTER(ctypes.c_int)
def fp(a): return a.ctypes.data_as(FP)
def ip(a): return a.ctypes.data_as(IP)
FB='/home/claude/work/fbx/'
def tex(n):
    a=np.asarray(Image.open(FB+n).convert('RGB'),dtype=np.float32)/255.0
    return np.ascontiguousarray(a)
def no_mouth(a):
    # the mouth is two small peach marks painted on the face texture (x 355..670, y 595..655 of 1024): paint them out with the skin colour
    y0,y1,x0,x1=595,655,355,670
    ring=np.concatenate([a[y0-12:y0-2,x0:x1].reshape(-1,3),a[y1+2:y1+12,x0:x1].reshape(-1,3)])
    a=a.copy(); a[y0:y1,x0:x1]=np.median(ring,axis=0); return np.ascontiguousarray(a)
TEX={
 'body':(tex('CT_1024_01_body_Color1.jpeg'),tex('CT_1024_01_body_Color2.jpeg'),tex('CT_1024_01_body_ShadowCT.jpeg')),
 'face':(no_mouth(tex('CT_1024_01_face_Color1.jpeg')),no_mouth(tex('CT_1024_01_face_Color2.jpeg')),None),
 'hair':(tex('CT_1024_01_hair_color1.jpeg'),tex('CT_1024_01_hair_color2.jpeg'),tex('CT_1024_01_hair_ShadowCT.jpeg')),
}
def vnormals(P,tri):
    a=P[tri[:,0]];b=P[tri[:,1]];c=P[tri[:,2]]
    fn=np.cross(b-a,c-a)
    N=np.zeros_like(P)
    for k in range(3): np.add.at(N,tri[:,k],fn)
    l=np.linalg.norm(N,axis=1,keepdims=True); l[l==0]=1
    return (N/l).astype(np.float32)
class Scene:
    def __init__(self):
        self.R=rig.Rig(FB+'mesh.fbx')
        self.M={n:rig.load_mesh(self.R,n) for n in ('body','face','hair')}
        for n,m in self.M.items():
            m.tri32=np.ascontiguousarray(m.tri.astype(np.int32)); m.uv32=np.ascontiguousarray(m.uv.astype(np.float32))
        self.skin=np.array([239/255,226/255,218/255],np.float32)
        self.hide={}      # mesh name -> boolean mask of triangles to skip
        self.flat={}      # mesh name -> uint8 per triangle: 1 = no shadow tone
        # no mouth: every triangle that touches the mouth (the lips are only visible because of their shading) is drawn in plain skin colour
        f=self.M['face']; vs=set()
        for nme,(ii,dv) in f.shapes.items():
            if nme.startswith('mouth_') or nme.startswith('tongue'):
                mv=np.linalg.norm(dv,axis=1)>1e-6; vs.update(ii[mv].tolist())
        vm=np.zeros(len(f.V),bool); vm[list(vs)]=True
        self.flat['face']=np.ascontiguousarray((vm[f.tri].any(1)*2).astype(np.uint8))   # 2 = solid skin colour, no outline
    def render(self,W,H,scale,cx,cy,delta=None,trans=None,shapes=None,yaw=0.0,glob=None,mouth=False,ss=2,light=(-0.35,0.45,0.82),outline=0.22,ocol=(0.23,0.07,0.10),thresh=0.5,order=('body','hair','face')):
        G=rig.pose_mats(self.R,delta,trans,glob)
        Ws,Hs=W*ss,H*ss; rgba=np.zeros((Hs,Ws,4),np.float32); z=np.full((Hs,Ws),1e30,np.float32)
        L=np.array(light,np.float32); L/=np.linalg.norm(L); oc=np.array(ocol,np.float32); tint=np.array([1,1,1],np.float32)
        verts={}
        for n in order:
            m=self.M[n]; P=rig.skin_mesh(self.R,m,G,shapes if n=='face' else None); N=vnormals(P,m.tri)
            if yaw:
                a=math.radians(yaw); c,s_=math.cos(a),math.sin(a); Ry=np.array([[c,0,s_],[0,1,0],[-s_,0,c]],np.float32)
                P=P@Ry.T; N=(N@Ry.T).astype(np.float32)
            verts[n]=(np.ascontiguousarray(P.astype(np.float32)),np.ascontiguousarray(N))
        for mode in (0,1):
            for n in order:
                m=self.M[n]; P,N=verts[n]; t1,t2,t3=TEX[n]
                tri=m.tri32; uv=m.uv32
                if n in self.hide: keep=~self.hide[n]; tri=np.ascontiguousarray(tri[keep]); uv=np.ascontiguousarray(uv[keep])
                idb=ip(self.idbuf) if (getattr(self,'idbuf',None) is not None and n==self.idmesh) else None
                lib.draw_mesh(ctypes.c_int(Ws),ctypes.c_int(Hs),fp(rgba),fp(z),fp(P),fp(N),ctypes.c_int(len(tri)),ip(tri),fp(uv),
                    ctypes.c_float(scale*ss),ctypes.c_float(cx),ctypes.c_float(cy),ctypes.c_int(mode),ctypes.c_float(outline),fp(oc),fp(L),
                    ctypes.c_int(t1.shape[1]),ctypes.c_int(t1.shape[0]),fp(t1),ctypes.c_int(t2.shape[1]),ctypes.c_int(t2.shape[0]),fp(t2),
                    ctypes.c_int(t3.shape[1] if t3 is not None else 0),ctypes.c_int(t3.shape[0] if t3 is not None else 0),fp(t3) if t3 is not None else None,
                    ctypes.c_float(thresh),ctypes.c_int(1 if t3 is not None else 0),ctypes.c_float(-0.0),fp(tint),idb,(self.flat[n].ctypes.data_as(ctypes.POINTER(ctypes.c_ubyte)) if (n in self.flat and not mouth) else None),fp(self.skin))
        # downsample with premultiplied alpha
        a=rgba[...,3:4]; pm=np.concatenate([rgba[...,:3]*a,a],2)
        if ss>1: pm=cv2.resize(pm,(W,H),interpolation=cv2.INTER_AREA)
        A=pm[...,3:4]; rgb=np.where(A>1e-4,pm[...,:3]/np.maximum(A,1e-4),0)
        return np.concatenate([np.clip(rgb,0,1),np.clip(A,0,1)],2)
def save(img,path):
    Image.fromarray((img*255+0.5).astype(np.uint8),'RGBA').save(path)
