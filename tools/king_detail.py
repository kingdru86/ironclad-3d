"""Retessellate the same closed section contours at five screen budgets."""
import numpy as np
from scipy.ndimage import map_coordinates


def budgets(parts, target):
    # Weight larger contours by area. Keep the primary silhouette even at LOD4.
    counts = np.array([[len(p[0])//p[4],p[4]] for p in parts])
    size = np.array([np.linalg.norm(np.ptp(p[0],axis=0)) for p in parts])
    strength = np.sqrt(size/np.median(size)).clip(.44,2.1)
    weights = counts * np.sqrt(strength[:,None])
    active = np.ones(len(parts),bool)
    if target<10000:
        active = np.zeros(len(parts),bool)
        active[np.argsort(-size)[:min(145,int(.6*len(parts)))]]=True
        active[np.argmax(size)] = True
        for i in range(3):
            for op in (np.argmax,np.argmin):
                active[op([p[0][:,i][op(p[0][:,i])] for p in parts])]=True
        for material in (1,2):
            active[max((i for i,p in enumerate(parts) if p[3]==material),key=size.__getitem__)]=True
    low, high = .01, 10.
    for _ in range(26):
        ratio = (low+high)/2
        shape = np.maximum([3,4],np.rint(weights*ratio).astype(int))
        if np.sum(2*shape[active].prod(1)-4)>target:
            high=ratio
        else:
            low=ratio
    shape = np.maximum([3,4],np.rint(weights*low).astype(int))
    # Use the remaining budget for long, continuous contours.
    left = target - np.sum(2*shape[active].prod(1)-4)
    for i in np.argsort(-size)[:12]:
        if active[i]:
            extra = min(shape[i,0]//2,left//(2*shape[i,1]))
            shape[i,0]+=extra
            left-=extra*2*shape[i,1]
    shape[~active]=0
    return shape


def refine(part, shape):
    v, _, rgb, hot, sides = part
    rows, cols = shape
    src = v.reshape(-1,sides,3)
    color = rgb.reshape(src.shape)
    # Cubic interpolation wraps around the ring, never along the spine.
    t, a = np.meshgrid(np.linspace(0,len(src)-1,rows),np.arange(cols)*sides/cols,indexing='ij')
    def sample(array):
        padded=np.pad(array,((0,0),(4,4),(0,0)),mode='wrap')
        return np.stack([map_coordinates(ch,[t,a+4],order=3,mode='nearest')
                         for ch in padded.transpose(2,0,1)],axis=-1)
    xyz = sample(src)
    col = np.clip(sample(color),0,1)
    center = xyz.mean(1)
    arc = np.r_[0,np.cumsum(np.linalg.norm(np.diff(center,axis=0),axis=1))]
    perimeter = np.linalg.norm(xyz-np.roll(xyz,1,axis=1),axis=2).sum(1).max()
    repeats = max(1,round(perimeter/3))
    uv = np.stack([a/sides*repeats, np.broadcast_to(arc[:,None]/3,t.shape)],-1)
    idx = np.arange(rows*cols).reshape(rows,cols)
    i,j=idx[:-1].ravel(),np.roll(idx[:-1],-1,axis=1).ravel()
    faces=[np.c_[i,j,i+cols],np.c_[j,j+cols,i+cols]]
    for ring in (idx[0,::-1],idx[-1]):
        faces.append(np.c_[np.full(cols-2,ring[0]),ring[1:-1],ring[2:]])
    return xyz.reshape(-1,3),np.vstack(faces),col.reshape(-1,3),hot,uv.reshape(-1,2),cols


def groom(part, seed, count, bird):
    # Tapered four-sided locks planted on the actual skin. Flow toward the
    # tail and down the cheeks, with an outward curve near the tips.
    v, f, color, _, _, _ = part
    rand=np.random.default_rng(seed)
    a,b,c=v[f].transpose(1,0,2)
    normal=np.cross(b-a,c-a)
    area=np.linalg.norm(normal,axis=1)
    pick=rand.choice(len(f),count,p=area/area.sum())
    q=rand.dirichlet([1,1,1],size=count)
    root=(v[f[pick]]*q[:,:,None]).sum(1)
    shade=(color[f[pick]]*q[:,:,None]).sum(1)
    n=normal[pick]/area[pick,None]
    flow=np.array([-.72,-1.,0.])+rand.normal(0,.16,n.shape)
    side=np.cross(n,flow)
    side/=np.maximum(np.linalg.norm(side,axis=1,keepdims=True),1e-8)
    d=np.cross(side,n)
    length=rand.uniform(.56,1.7,(count,1))*(1.25 if bird else 1.)
    radius=length*(.23 if bird else .13)
    base=root-.08*n
    mid=root+(.54*d+.22*n)*length
    tip=root+(d+.32*n)*length
    pts=np.stack([base-side*radius,base+side*radius,mid-side*radius*.68,
                  mid+side*radius*.68,tip,mid+n*radius*.45],axis=1)
    tri=np.array([[0,1,5],[1,3,5],[3,4,5],[4,2,5],[2,0,5]])
    tri=tri[None,:,:]+np.arange(count)[:,None,None]*6
    col=shade[:,None,:]*np.array([.63,.65,1.,1.12,1.48,1.24])[None,:,None]
    uv=np.tile([[0,0],[.1,0],[0,.3],[.1,.3],[.05,.6],[.05,.3]],(count,1))
    return pts.reshape(-1,3),tri.reshape(-1,3)[:,::-1],col.reshape(-1,3).clip(0,1),False,uv,0
