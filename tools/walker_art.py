"""Bake the shared raider/walker master from the f677563 ScrapRaider GLB."""
import json
import sys
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from mobile_skins import read, write, ROOT, array

OUT = ROOT/'actor-motion'
SHAPES = ['Necrosis','Gauntness','Bloating','Trauma']
# Plane, cross-section centre Z, lateral radius, depth, controlling joint.
ARM = [(1.23,0,.099,.099,'ArmRoll'),(.969,.013,.082,.083,'Forearm'),
       (.859,.026,.062,.062,'Hand')]
LEG = [(.712,.015,.106,.106,'ThighRoll'),(.31,.012,.096,.096,'Shin'),
       (.132,0,.079,.08,'Ankle')]


def bake(src):
    doc,blob=read(src)
    mesh=doc['meshes'][0]
    prim=mesh['primitives'][0]
    assert 'targets' not in prim
    names=[doc['nodes'][n]['name'] for n in doc['skins'][0]['joints']]
    buffers=[array(doc,blob,i).copy() for i in range(8)]
    pos=buffers[0]
    scale=1.80/float(np.ptp(pos[:,1]))
    floor=float(pos[:,1].min())
    for n in doc['nodes']:
        if 'translation' in n:
            n['translation']=(np.array(n['translation'])*scale).tolist()
    for idx in {clip['samplers'][c['sampler']]['output'] for clip in doc['animations']
                for c in clip['channels'] if c['target']['path']=='translation'}:
        v=array(doc,blob,idx)
        v*=scale
        doc['accessors'][idx].update(min=v.min(0).tolist(),max=v.max(0).tolist())
    array(doc,blob,8)[:,12:15]*=scale
    # Classify by skeleton ancestry. Never cut through an overlapping pouch or weapon.
    groups={}
    rings=[]
    for group,(side,planes) in enumerate([('L',ARM),('R',ARM),('L',LEG),('R',LEG)]):
        for j,n in enumerate(names):
            if n[0]!=side: continue
            if planes==ARM and n[1:].startswith(('Arm','Elbow','Forearm','Hand','Finger')):
                groups[j]=group
            if planes==LEG and n[1:].startswith(('Thigh','Knee','Shin','Ankle','Foot','Toe')):
                groups[j]=group
        for y,z,w,d,b in planes:
            x=(.27 if planes==ARM else .112)*(1 if side=='L' else -1)
            rings.append(dict(bone=side+b,center=[x*scale,(y-floor)*scale,z*scale],
                              radius=[w*scale,d*scale]))
    groups[names.index('Blade')]=1
    vertices=[]; faces=[]; indices={}
    def put(v,group,level):
        key=(group,level,v)
        if key in indices: return indices[key]
        a,b,t=v
        vals=[r[a]*(1-t)+r[b]*t for r in buffers[:7]]
        vals[2]=buffers[2][a if t<=.5 else b]
        xyz=vals[0]
        if group>=0:
            for j in range(3):
                r=rings[group*3+j]
                if abs(xyz[1]-(r['center'][1]/scale+floor))<1e-5:
                    # Both copies of the rim use identical bind-space positions.
                    unit=(xyz[[0,2]]-np.array(r['center'])[[0,2]]/scale)/r['radius']
                    unit/=max(1e-6,np.linalg.norm(unit))
                    xyz[[0,2]]=(np.array(r['center'])[[0,2]]+unit*r['radius'])/scale
                    vals[2]=[names.index(r['bone']),0,0,0]
        xyz[1]-=floor
        xyz*=scale
        vals[4]/=max(1e-6,np.linalg.norm(vals[4]))
        vals[5][:3]/=max(1e-6,np.linalg.norm(vals[5][:3]))
        vals.append([(group+1)/4,level/4])
        indices[key]=len(vertices)
        vertices.append(vals)
        return len(vertices)-1
    def face(poly,g,level):
        ids=[put(v,g,level) for v in poly]
        for i in range(2,len(ids)):
            if len({ids[0],ids[i-1],ids[i]})==3:
                faces.append((ids[0],ids[i-1],ids[i]))
    for tri in buffers[7].reshape(-1,3):
        js=buffers[2][tri,0]
        g=groups.get(js[0],-1)
        assert all(groups.get(j,-1)==g for j in js), js
        poly=[(i,i,0.) for i in tri]
        if g<0:
            face(poly,-1,0)
            continue
        if all(names[j]=='Blade' for j in js):
            face(poly,g,3)
            continue
        planes=ARM if g<2 else LEG
        heights=pos[tri,1]
        cuts=[k for k,(y,*_) in enumerate(planes) if heights.min()<y<heights.max()]
        if not cuts:
            face(poly,g,sum(heights.mean()<y for y,*_ in planes))
            continue
        assert len(cuts)==1
        k=cuts[0]
        y=planes[k][0]
        for upper in (True,False):
            clipped=[]
            for a,b in zip(tri,np.roll(tri,-1)):
                ya,yb=pos[a,1],pos[b,1]
                if (ya>=y if upper else ya<=y): clipped.append((a,a,0.))
                if min(ya,yb)<y<max(ya,yb):
                    i,j=sorted((a,b))
                    clipped.append((i,j,float((y-pos[i,1])/(pos[j,1]-pos[i,1]))))
            face(clipped,g,k+int(not upper))
    def add(values,idx=None,dtype='<f4'):
        data=np.asarray(values,dtype=dtype)
        start=len(blob)
        blob.extend(data.tobytes())
        blob.extend(bytes(-len(blob)%4))
        view=dict(buffer=0,byteOffset=start,byteLength=data.nbytes)
        doc['bufferViews'].append(view)
        if idx is None:
            idx=len(doc['accessors'])
            doc['accessors'].append({})
        doc['accessors'][idx]=dict(bufferView=len(doc['bufferViews'])-1,
            componentType=5126 if dtype=='<f4' else 5123,count=len(data),
            type={1:'SCALAR',2:'VEC2',3:'VEC3',4:'VEC4'}[data.shape[1]],
            min=data.min(0).tolist(),max=data.max(0).tolist())
        return idx
    rows=list(zip(*vertices))
    assert len(vertices)<65536
    for i in range(7): add(rows[i],i,'<u2' if i==2 else '<f4')
    add(np.array(faces).reshape(-1,1),7,'<u2')
    prim['attributes']['TEXCOORD_1']=add(rows[7])
    # Keep cuts invariant under all four shapes, restrict changes to fleshy regions.
    p=np.array(rows[0])
    x,y,z=p.T
    deform=np.array([names[j[0]] in ('Head','Jaw','Neck','Chest','UpperChest','Spine','Pelvis') for j in rows[2]])
    cheek=np.exp(-((y-1.56)/.085)**2-((abs(x)-.081)/.05)**2)
    belly=np.exp(-((y-1.025)/.176)**2)
    rib=np.exp(-((y-1.19)/.16)**2)
    zero=0*x
    deltas=[(-x*.19*cheek,-.01*cheek,-.021*cheek),(-x*.19*rib,zero,-z*.25*rib),
            (x*.17*belly,zero,np.maximum(z,0)*.4*belly),
            (-.024*cheek*(x>0),-.027*cheek*(x>0),-.016*cheek*(x>0))]
    prim['targets']=[dict(POSITION=add(np.column_stack(d)*deform[:,None])) for d in deltas]
    mesh.update(weights=[0.]*4,extras=dict(targetNames=SHAPES))
    write(OUT/'ScrapRaider.glb',doc,blob)
    (OUT/'cut_rings.json').write_text(json.dumps(rings,indent=2)+'\n')
    print(len(vertices),len(faces),np.ptp(y),len(rings))


def textures():
    rng=np.random.default_rng(745)
    def noise(radius):
        v=gaussian_filter(rng.normal(size=(256,256)),radius,mode='wrap')
        return v/v.std()
    x,y=np.indices((256,256))
    grime=noise(4)
    cuts=np.clip((1-abs(noise(11)) * 8)*np.clip(noise(19)+.36,0,1),0,1)
    blood=gaussian_filter(cuts,1.3,mode='wrap')*3+.06*grime
    mask=np.stack((cuts,blood,noise(15)*.28-.09,.36+.22*grime+.1*noise(.8)),axis=2)
    orm=np.stack((.93+.026*grime,.8+.048*noise(2),x*0),axis=2)
    for label,values in [('trauma',mask),('skin_orm',orm)]:
        Image.fromarray((np.clip(values,0,1)*255).astype('uint8')).save(OUT/(label+'.png'))


if __name__=='__main__':
    bake(Path(sys.argv[1]))
    textures()
