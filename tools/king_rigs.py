"""Rest-space joints for the Five Beast Kings. +X forward, +Y up."""
import numpy as np
from scipy.spatial import cKDTree


class Rig:
    def add(self, name, p, parent=-1):
        self.names.append(name)
        self.points.append(np.asarray(p, float))
        self.parents.append(parent)
        return len(self.names)-1

    def chain(self, name, path, parent, count):
        lengths = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]
        points = np.stack([np.interp(np.linspace(0, lengths[-1], count), lengths, a)
                           for a in np.asarray(path).T], axis=1)
        ids = []
        for i, p in enumerate(points):
            parent = self.add(name+str(i), p, parent)
            ids.append(parent)
        return ids

    def __init__(self, name, parts):
        self.names, self.points, self.parents = [], [], []
        self.flex = {}
        self.snake = name == 'WorldSerpent'
        self.monitor = name == 'ElderKomodo'
        reared = name == 'GreatBearReared'
        if self.snake:
            spine = parts[0][0].reshape(-1, 20, 3).mean(1)
            self.chain('Coil', spine[::-1], -1, 288)
            # Differential translations keep the head and tail stationary.
            prev = np.zeros((9,3))
            for i in range(213,280):
                t = (i-213)/66
                lateral = np.cross(self.points[i+1]-self.points[i-1],[0,1,0])
                lateral /= np.linalg.norm(lateral)
                wave = np.sin(np.linspace(0,2*np.pi,9)-5*t)-np.sin(-5*t)
                shift = .38*np.sin(np.pi*t)**2 * wave[:,None]*lateral
                self.flex[i] = shift-prev
                prev = shift
            self.chain('Skull', [(1, 0, 0), (6, .6, 0), (11, .6, 0)], 287, 5)
            self.chain('Jaw', [(4, -1.6, 0), (10, -1.6, 0)], 290, 3)
            for s, side in [(-1,'R'), (1,'L')]:
                self.add('Eye'+side, (7.3, 1.9, 4.3*s), 290)
                self.add('Crest'+side, (2, 2, 5*s), 289)
            assert len(self.points)==300
        else:
            if name=='Roc':
                target = 250
                spine = self.chain('Spine', [(-9,10,0), (1,18,0), (6,26,0)], -1, 13)
                head = (7,28,0)
                for s, side in [(-1,'R'),(1,'L')]:
                    wing = self.chain('Wing'+side, [(0,20,s*4), (-3,23,s*16), (3,26,s*30),
                                                    (-3,30,s*46)], spine[7], 19)
                    leg = self.chain('Leg'+side, [(1,14,s*4), (2,9,s*4), (0,6,s*4), (3,2,s*5)], spine[3], 8)
                    for i in range(-1,2):
                        self.add('Talon'+side+str(i+1),(6,1,s*5+i*2),leg[-1])
                    for part in parts:
                        if part[4] != 7 or len(part[0])!=35 or part[0][:,2].mean()*s<=0:
                            continue
                        rings = part[0].reshape(5,7,3).mean(1)
                        parent = min(wing, key=lambda k: np.linalg.norm(self.points[k]-rings[0]))
                        self.add('Feather'+side+str(len(self.names)), rings[2], parent)
            elif name=='ElderKomodo':
                target = 180
                spine = self.chain('Spine', [(-6,5,0),(6,6,0),(16,8,0)],-1,18)
                self.chain('Tail',[(-7,5,0),(-22,2,-2),(-30,1,2),(-36,1,4)],0,32)
                head=(19,8,0)
                for s,side in [(-1,'R'),(1,'L')]:
                    for e,label in [(-1,'Hind'),(1,'Fore')]:
                        x=2+e*7
                        self.chain(label+side,[(x,6,s*3),(x-2*e,4,s*8),(x-2*e,2,s*9),
                                               (x+2,1,s*9)],spine[1 if e<0 else 12],10)
            else:
                target = 150
                path = [(-9,14,0),(-7,25,0),(-5,36,0),(0,44,0)] if reared else [
                    (-11,16,0),(-4,17,0),(7,17,0),(12,20,0)]
                spine=self.chain('Spine',path,-1,18)
                head=(2,45,0) if reared else (14,21,0)
                if name=='DireWolf':
                    self.chain('Tail',[(-13,18,0),(-18,16,0),(-21,10,1),(-28,6,3)],0,13)
                for s,side in [(-1,'R'),(1,'L')]:
                    z=s*(4.6 if name=='DireWolf' else 5.2)
                    self.chain('Hind'+side,[(-10,16,z),(-8,10,z),(-12,6,z),(-10,2,z),(-7,1,z)],0,10)
                    x=8+s*1.8
                    fore=[(-6,39,8*s),(-1,33,10*s),(4,31,11*s),(12,34,12*s)] if reared else [
                        (7,19,z),(6,10,z),(x,4,z),(x,2,z),(x+3,1,z)]
                    self.chain('Fore'+side,fore,spine[12],10)
                    self.add('Ear'+side,np.array(head)+[-1,4,3.5*s],spine[-1])
            skull=self.add('Skull',head,spine[-1])
            self.chain('Muzzle',[np.array(head)+[2,0,0],np.array(head)+[7,0,0]],skull,4)
            self.chain('Jaw',[np.array(head)+[2,-2,0],np.array(head)+[6,-2,0]],skull,3)
            # Secondary mantle, haunch and plate controls. Place each on a distinct
            # patch of the sculpt, parented to its nearest anatomical driver.
            primary = cKDTree(self.points)
            # Paired sliding anchors share the existing secondary joint budget.
            zones = {
                'Roc': [('Keel',(5,16,3),(.19,-.16,.32)),('Pectoral',(2,20,6),(.11,.14,.31))],
                'ElderKomodo': [('Rib',(3,6,5.8),(0,-.05,.28)),('Shoulder',(9,5,5),(.13,.09,.19)),
                                ('Thigh',(-4,5,6),(-.08,.08,.13))],
                'GreatBearReared': [('Rib',(-3,31,8),(.24,0,.38)),('Shoulder',(-4,37,10),(.13,.24,.24)),
                                    ('Thigh',(-10,14,9),(-.1,.08,.16))]
            }.get(name,[('Rib',(2,16,6),(.06,-.19,.32)),('Shoulder',(7,17,8),(.22,.19,.24)),
                        ('Thigh',(-10,14,8),(-.09,.12,.15))])
            for j,(label,at,delta) in enumerate(zones):
                for sign, side in [(-1,'R'),(1,'L')]:
                    mirror = np.array([1,1,sign])
                    p = np.array(at)*mirror
                    index = self.add(label+side,p,int(primary.query(p)[1]))
                    lag = .34*j
                    pulse = np.sin(np.linspace(0,2*np.pi,9)-lag)+np.sin(lag)
                    self.flex[index] = pulse[:,None]*np.array(delta)*mirror
            candidates = np.concatenate([p[0][::3] for p in parts if not p[3]])
            dist = cKDTree(self.points).query(candidates)[0]
            while len(self.points)<target:
                k = np.argmax(dist)
                p = candidates[k]
                self.add('Surface'+str(len(self.points)), p, int(primary.query(p)[1]))
                dist=np.minimum(dist,np.linalg.norm(candidates-p,axis=1))
            assert len(self.points)==target
        self.points=np.array(self.points)
        self.tree=cKDTree(self.points)

    def weights(self, vertices):
        dist, indices = self.tree.query(vertices,k=5)
        if self.monitor:
            # The loose hide sits far above the central joints. Include the
            # closest axial driver in the thorax blend under the dorsal plates.
            axial = np.arange(19)  # spine and base of the tail
            mask = (vertices[:,0]>-10)&(vertices[:,0]<14)&(abs(vertices[:,2])<3.5)
            d,j = cKDTree(self.points[axial]).query(vertices[mask])
            d *= .56
            chosen = indices[mask]
            scores = dist[mask]
            same = chosen==j[:,None]
            scores[same] *= .56
            absent = ~same.any(axis=1)
            scores[absent,-1] = np.minimum(d[absent],scores[absent,-1])
            chosen[absent,-1] = np.where(d[absent]<dist[mask][absent,-1],j[absent],chosen[absent,-1])
            order = scores.argsort(axis=1)
            indices[mask] = np.take_along_axis(chosen,order,axis=1)
            dist[mask] = np.take_along_axis(scores,order,axis=1)
        w = np.maximum(0,1-dist[:,:4]/np.maximum(dist[:,4:],1e-8))**2
        w[:,0]+=1e-5
        return indices[:,:4], w / w.sum(axis=1,keepdims=True)
