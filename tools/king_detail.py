"""Retessellate the same closed section contours at five screen budgets."""
import numpy as np
from scipy.ndimage import map_coordinates


def budgets(parts, target, keep_eyes=False):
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
        if keep_eyes:
            active |= np.array([p[3]==1 for p in parts])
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


def refine(part, shape, repeat_m=3):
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
    # Follow surface distance around a rounded snout instead of squashing
    # the last several rings into the length of their centre line.
    travel = np.linalg.norm(np.diff(xyz,axis=0),axis=-1).mean(1)
    arc = np.r_[0,np.cumsum(travel)]
    perimeter = np.linalg.norm(xyz-np.roll(xyz,1,axis=1),axis=2).sum(1).max()
    repeats = max(1,round(perimeter/repeat_m))
    uv = np.stack([a/sides*repeats, np.broadcast_to(arc[:,None]/repeat_m,t.shape)],-1)
    idx = np.arange(rows*cols).reshape(rows,cols)
    i,j=idx[:-1].ravel(),np.roll(idx[:-1],-1,axis=1).ravel()
    faces=[np.c_[i,j,i+cols],np.c_[j,j+cols,i+cols]]
    for ring in (idx[0,::-1],idx[-1]):
        faces.append(np.c_[np.full(cols-2,ring[0]),ring[1:-1],ring[2:]])
    return xyz.reshape(-1,3),np.vstack(faces),col.reshape(-1,3),hot,uv.reshape(-1,2),cols


def groom(part, seed, count, species):
    # Use the same five triangles per lock. Finer tips follow the coat
    # tangent and disperse into the underlying texture at their roots.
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
    x,y,z=root.T
    bird=species=='Roc'
    wolf=species=='DireWolf'
    # Less downward flow along the spine. Guard hairs fan outward on the cheeks.
    flow=np.tile([-.85,-.96,0.],(count,1))
    length=rand.uniform(.52,1.42,(count,1))
    if wolf:
        collar=np.exp(-((x-10)/5.0)**2-((y-19)/6.4)**2)
        flow[:,0]=-1.05+.64*(y<13)
        flow[:,1]=-.38-.72*(y<15)-.26*collar
        flow[:,2]=.22*np.sign(z)*collar
        length[:,0]*=(.62+.63*collar)*np.clip((20-x)/5,.12,1)
    flow+=rand.normal(0,.12,n.shape)
    side=np.cross(n,flow)
    side/=np.maximum(np.linalg.norm(side,axis=1,keepdims=True),1e-8)
    d=np.cross(side,n)
    radius=length*(.21 if bird else .065)
    base=root-.034*n
    mid=root+(.49*d+.113*n)*length
    tip=root+(d+.155*n)*length
    pts=np.stack([base-side*radius,base+side*radius,mid-side*radius*.54,
                  mid+side*radius*.54,tip,mid+n*radius*.17],axis=1)
    tri=np.array([[0,1,5],[1,3,5],[3,4,5],[4,2,5],[2,0,5]])
    tri=tri[None,:,:]+np.arange(count)[:,None,None]*6
    col=shade[:,None,:]*np.array([.86,.91,.98,1.03,1.18,1.07])[None,:,None]
    uv=np.array([[0,0],[.032,0],[.007,.13],[.025,.13],[.016,.27],[.016,.13]])
    uv=(uv[None]+rand.random((count,1,2))).reshape(-1,2)
    return pts.reshape(-1,3),tri.reshape(-1,3)[:,::-1],col.reshape(-1,3).clip(0,1),False,uv,0
