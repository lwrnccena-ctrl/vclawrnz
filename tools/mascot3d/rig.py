# Loads Elisabeth's FBX: bones, skin weights, face blend shapes; poses the skeleton; skins the meshes.
import sys, os, math
sys.path.insert(0,os.path.dirname(__file__))
import numpy as np
import fbxparse as F
def nm(n): return n[1][1].split('\x00')[0]
def euler_mat(rx,ry,rz,order='XYZ'):
    def R(axis,a):
        a=math.radians(a); c,s=math.cos(a),math.sin(a)
        if axis=='X': return np.array([[1,0,0],[0,c,-s],[0,s,c]])
        if axis=='Y': return np.array([[c,0,s],[0,1,0],[-s,0,c]])
        return np.array([[c,-s,0],[s,c,0],[0,0,1]])
    d={'X':rx,'Y':ry,'Z':rz}; M=np.eye(3)
    for ax in order: M=R(ax,d[ax])@M       # FBX: rotation applied in the given order (first axis first)
    return M
def prop(model,name,default):
    for c in model[2]:
        if c[0]=='Properties70':
            for p in c[2]:
                if p[1][0]==name: return tuple(p[1][4:])
    return default
ORDERS={0:'XYZ',1:'XZY',2:'YZX',3:'YXZ',4:'ZXY',5:'ZYX'}
class Rig:
    def __init__(self,path):
        ver,nodes=F.read_fbx(path)
        obj=[n for n in nodes if n[0]=='Objects'][0]; conns=[n for n in nodes if n[0]=='Connections'][0]
        self.obj={n[1][0]:n for n in obj[2]}
        models={k:n for k,n in self.obj.items() if n[0]=='Model'}
        self.conn=[c[1] for c in conns[2]]
        parent={}; 
        for t,a,b,*r in self.conn:
            if t=='OO' and a in models and b in models: parent[a]=b
        self.parent=parent
        # bones: LimbNodes in file order => topological sort by parent
        limb=[k for k,n in models.items() if n[1][2]=='LimbNode']
        anc=set()
        for k in limb:
            p=parent.get(k)
            while p is not None and p not in limb:
                anc.add(p); p=parent.get(p)
        limb=list(anc)+limb      # (the Null that holds the unit scale comes first)
        order=[]; seen=set()
        def add(k):
            if k in seen or k not in limb: return
            p=parent.get(k)
            if p in limb: add(p)
            seen.add(k); order.append(k)
        for k in limb: add(k)
        self.bones=order; self.bidx={k:i for i,k in enumerate(order)}
        self.names=[nm(models[k]) for k in order]; self.nidx={n:i for i,n in enumerate(self.names)}
        self.par=[self.bidx.get(parent.get(k),-1) for k in order]
        self.lt=[]; self.lr=[]; self.ls=[]; self.pre=[]
        for k in order:
            m=models[k]
            t=np.array(prop(m,'Lcl Translation',(0,0,0)),float); r=prop(m,'Lcl Rotation',(0,0,0)); pr=prop(m,'PreRotation',(0,0,0))
            ro=ORDERS.get(int(prop(m,'RotationOrder',(0,))[0]),'XYZ')
            self.lt.append(t); self.ls.append(np.array(prop(m,'Lcl Scaling',(1,1,1)),float))
            Rpre=euler_mat(*pr,'XYZ'); Rl=euler_mat(*r,ro)
            self.lr.append(Rpre@Rl)    # bind local rotation (PreRotation * Lcl)
        n=len(order)
        # bind global
        self.Gbind=[None]*n
        for i in range(n):
            L=np.eye(4); L[:3,:3]=self.lr[i]*self.ls[i][None,:]; L[:3,3]=self.lt[i]
            self.Gbind[i]=(self.Gbind[self.par[i]] if self.par[i]>=0 else np.eye(4))@L
        self.models=models
    def meshes(self):
        out={}
        for k,m in self.models.items():
            if m[1][2]!='Mesh': continue
            geo=[b for t,a,b,*r in self.conn if t=='OO' and a in self.obj and self.obj[a][0]=='Geometry' and b==k]
            geo=[a for t,a,b,*r in self.conn if t=='OO' and b==k and a in self.obj and self.obj[a][0]=='Geometry']
            out[nm(m)]=(k,self.obj[geo[0]])
        return out

def mat4(a): return np.array(a,float).reshape(4,4).T      # FBX stores matrices column-major
class Mesh:
    pass
def load_mesh(R,name):
    k,geo=R.meshes()[name]; ch={c[0]:c for c in geo[2]}
    M=Mesh(); M.name=name; M.id=geo[1][0]
    mm=R.models[k]; MG=np.eye(4)
    MG[:3,:3]=euler_mat(*prop(mm,'Lcl Rotation',(0,0,0)),'XYZ')*np.array(prop(mm,'Lcl Scaling',(1,1,1)),float)[None,:]
    MG[:3,3]=prop(mm,'Lcl Translation',(0,0,0)); M.MG=MG
    V=F.arr(ch['Vertices'][1][0]).reshape(-1,3).astype(np.float64); M.V=V
    idx=F.arr(ch['PolygonVertexIndex'][1][0]).astype(np.int64)
    corner_v=np.where(idx<0,~idx,idx)
    # polygons
    ends=np.where(idx<0)[0]; starts=np.concatenate([[0],ends[:-1]+1])
    tris=[]; tri_corners=[]
    for s,e in zip(starts,ends):
        for j in range(s+1,e):
            tri_corners.append((s,j,j+1))
    tc=np.array(tri_corners); M.tri=corner_v[tc]            # (T,3) vertex ids
    uvn=[c for c in geo[2] if c[0]=='LayerElementUV'][0]; sub={c[0]:c for c in uvn[2]}
    uv=F.arr(sub['UV'][1][0]).reshape(-1,2); uvi=F.arr(sub['UVIndex'][1][0]).astype(np.int64)
    M.uv=uv[uvi][tc]                                          # (T,3,2)
    # skin
    M.skin=None
    skin=[a for t,a,b,*r in R.conn if t=='OO' and b==M.id and a in R.obj and R.obj[a][0]=='Deformer' and R.obj[a][1][2]=='Skin']
    if skin:
        cl=[a for t,a,b,*r in R.conn if t=='OO' and b==skin[0] and a in R.obj and R.obj[a][1][2]=='Cluster']
        nV=len(V); W=[[] for _ in range(nV)]; clusters=[]
        for c in cl:
            node=R.obj[c]; cc={x[0]:x for x in node[2]}
            bone=[a for t,a,b,*r in R.conn if t=='OO' and b==c and a in R.bidx]
            if not bone: continue
            bi=R.bidx[bone[0]]
            ind=F.arr(cc['Indexes'][1][0]) if 'Indexes' in cc else np.array([],int); wt=F.arr(cc['Weights'][1][0]) if 'Weights' in cc else np.array([])
            TL=mat4(F.arr(cc['TransformLink'][1][0])); T=mat4(F.arr(cc['Transform'][1][0]))
            clusters.append((bi,np.linalg.inv(TL)@MG))
            for i,w in zip(ind,wt): W[int(i)].append((len(clusters)-1,float(w)))
        K=4; sb=np.zeros((nV,K),np.int32); sw=np.zeros((nV,K),np.float64)
        for i,l in enumerate(W):
            l=sorted(l,key=lambda x:-x[1])[:K]; tot=sum(w for _,w in l) or 1.0
            for j,(ci,w) in enumerate(l): sb[i,j]=ci; sw[i,j]=w/tot
        M.skin=(clusters,sb,sw)
    # blend shapes
    M.shapes={}
    bs=[a for t,a,b,*r in R.conn if t=='OO' and b==M.id and a in R.obj and R.obj[a][0]=='Deformer' and R.obj[a][1][2]=='BlendShape']
    if bs:
        chans=[a for t,a,b,*r in R.conn if t=='OO' and b==bs[0] and a in R.obj]
        for c in chans:
            sh=[a for t,a,b,*r in R.conn if t=='OO' and b==c and a in R.obj and R.obj[a][0]=='Geometry']
            if not sh: continue
            sc={x[0]:x for x in R.obj[sh[0]][2]}
            if 'Indexes' not in sc: continue
            M.shapes[nm(R.obj[c])]=(F.arr(sc['Indexes'][1][0]).astype(np.int64),F.arr(sc['Vertices'][1][0]).reshape(-1,3))
    return M
def pose_mats(R,delta=None,trans=None,glob=None):
    """Global matrices of all bones for a pose. delta: {bone name: (rx,ry,rz) degrees about world axes of the bind pose}"""
    n=len(R.bones); G=[None]*n; delta=delta or {}; trans=trans or {}
    for i in range(n):
        Rl=R.lr[i].copy()
        g=(glob or {}).get(R.names[i])
        if g is not None:
            Pm=G[R.par[i]][:3,:3] if R.par[i]>=0 else np.eye(3); Pm=Pm/np.linalg.norm(Pm,axis=0,keepdims=True)
            Rl=Pm.T@g
        d=delta.get(R.names[i])
        if d is not None:
            Rg=R.Gbind[i][:3,:3]; Rg=Rg/np.linalg.norm(Rg,axis=0,keepdims=True); D=rig_euler(d)
            Rl=Rl@(Rg.T@D@Rg)
        L=np.eye(4); L[:3,:3]=Rl*R.ls[i][None,:]; L[:3,3]=R.lt[i]+np.array(trans.get(R.names[i],(0,0,0)))/100.0   # trans is in cm; the rig's local units are metres
        G[i]=(G[R.par[i]] if R.par[i]>=0 else np.eye(4))@L
    return G
def rig_euler(d): return euler_mat(d[0],d[1],d[2],'XYZ')
def skin_mesh(R,M,G,shape_w=None):
    V=M.V.copy()
    if shape_w and M.shapes:
        for name,w in shape_w.items():
            if name in M.shapes and w:
                ii,dv=M.shapes[name]; V[ii]+=w*dv
    if M.skin is None: return V
    clusters,sb,sw=M.skin
    mats=np.array([G[bi]@m for bi,m in clusters])             # (C,4,4)
    Vh=np.concatenate([V,np.ones((len(V),1))],1)
    out=np.zeros_like(V)
    for j in range(sb.shape[1]):
        m=mats[sb[:,j]]                                       # (N,4,4)
        out+=sw[:,j:j+1]*np.einsum('nij,nj->ni',m[:,:3,:],Vh)
    return out

def align(a,b):
    """Rotation matrix taking unit vector a to unit vector b by the shortest arc."""
    a=a/np.linalg.norm(a); b=b/np.linalg.norm(b); v=np.cross(a,b); c=float(a@b)
    if c<-0.999999:
        ax=np.cross(a,[1,0,0]); 
        if np.linalg.norm(ax)<1e-6: ax=np.cross(a,[0,1,0])
        ax/=np.linalg.norm(ax); K=np.array([[0,-ax[2],ax[1]],[ax[2],0,-ax[0]],[-ax[1],ax[0],0]]); return np.eye(3)+2*K@K
    K=np.array([[0,-v[2],v[1]],[v[2],0,-v[0]],[-v[1],v[0],0]]); return np.eye(3)+K+K@K/(1+c)
def axis_rot(ax,deg):
    ax=np.asarray(ax,float); ax/=np.linalg.norm(ax); a=math.radians(deg); K=np.array([[0,-ax[2],ax[1]],[ax[2],0,-ax[0]],[-ax[1],ax[0],0]])
    return np.eye(3)+math.sin(a)*K+(1-math.cos(a))*K@K
def arm_ik(R,side,target,pole,roll=0.0,base=None):
    """Two-bone IK for the arm: returns global rotations for <side>Arm and <side>ForeArm that put the wrist at `target` (cm).
    pole: direction the elbow should point to. `base` = optional world position offset of the shoulder (when the spine moved)."""
    ia=R.nidx[side+'Arm']; ie=R.nidx[side+'ForeArm']; iw=R.nidx[side+'Hand']
    S=R.Gbind[ia][:3,3].copy(); E=R.Gbind[ie][:3,3]; W=R.Gbind[iw][:3,3]
    if base is not None: S=np.asarray(base,float)
    l1=np.linalg.norm(E-S0) if False else np.linalg.norm(E-R.Gbind[ia][:3,3]); l2=np.linalg.norm(W-E)
    T=np.asarray(target,float); d=np.linalg.norm(T-S); d=min(max(d,abs(l1-l2)+0.5),l1+l2-0.3)
    u=(T-S)/np.linalg.norm(T-S); a=(l1*l1-l2*l2+d*d)/(2*d); h=math.sqrt(max(l1*l1-a*a,0.0))
    p=np.asarray(pole,float); p=p-(p@u)*u; p/=np.linalg.norm(p)
    En=S+a*u+h*p; Wn=S+u*d
    d1b=(E-R.Gbind[ia][:3,3]); d2b=(W-E)
    def rg(i): m=R.Gbind[i][:3,:3]; return m/np.linalg.norm(m,axis=0,keepdims=True)
    R1=align(d1b,En-S)@rg(ia); R2=align(d2b,Wn-En)@rg(ie)
    if roll: R2=axis_rot(Wn-En,roll)@R2
    return {side+'Arm':R1,side+'ForeArm':R2,side+'Hand':R2}, En, Wn
