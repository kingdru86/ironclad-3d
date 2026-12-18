"""Rest-space joints for the Five Beast Kings. +X forward, +Y up."""
import numpy as np
from scipy.spatial import cKDTree


def komodo_leg(s, fore):
    """Shared shoulder/hip, elbow/knee, wrist/ankle and palm centres."""
    if fore:
        return np.array([(9.4,5.38,2.41*s), (7.86+.79*s,3.19,5.27*s),
                         (10.46+1.73*s,1.13,6.28*s), (11.37+1.73*s,.53,6.57*s)])
    return np.array([(-6.84,4.56,2.23*s), (-4.59-.79*s,3.16,5.25*s),
                     (-7.39-1.62*s,1.23,5.94*s), (-6.89-1.62*s,.56,6.48*s)])


# Tail base at the vent, followed by section centres and vertical/lateral
# radii. The skin and tail chain must follow the same curved centreline.
KOMODO_TAIL = [
    (-9,4.32,-.13,2.29,1.99), (-12,3.5,-.49,2.02,1.76),
    (-17,2.52,-1.66,1.81,1.52), (-21,1.94,-2.26,1.64,1.35),
    (-25,1.50,-2.03,1.44,1.12), (-29,1.16,-.66,1.09,.86),
    (-33,.84,1.61,.79,.62), (-37,.5,3.68,.46,.35), (-40.4,.18,5,.154,.13)
]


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
        if count == len(path):
            points = path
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
            self.chain('Coil', spine[::-1], -1, 37)
            # Differential translations keep the head and tail stationary.
            prev = np.zeros((9,3))
            for i in range(26,36):
                t = (i-26)/9
                lateral = np.cross(self.points[i+1]-self.points[i-1],[0,1,0])
                lateral /= np.linalg.norm(lateral)
                wave = np.sin(np.linspace(0,2*np.pi,9)-5*t)-np.sin(-5*t)
                shift = .38*np.sin(np.pi*t)**2 * wave[:,None]*lateral
                self.flex[i] = shift-prev
                prev = shift
            self.chain('Skull', [(1, 0, 0), (6, .6, 0), (11, .6, 0)], 36, 3)
            self.chain('Jaw', [(4, -1.6, 0), (10, -1.6, 0)], 38, 2)
            for s, side in [(-1,'R'), (1,'L')]:
                self.add('Eye'+side, (7.3, 1.9, 4.3*s), 38)

        else:
            if name=='Roc':
                spine = self.chain('Spine', [(-9,10,0), (1,18,0), (6,26,0)], -1, 7)
                head = (7,28,0)
                for s, side in [(-1,'R'),(1,'L')]:
                    wing = self.chain('Wing'+side, [(0,20,s*4), (-3,23,s*16), (3,26,s*30),
                                                    (-3,30,s*46)], spine[3], 7)
                    leg = self.chain('Leg'+side, [(1,14,s*4), (2,9,s*4), (0,6,s*4), (3,2,s*5)], spine[1], 4)
                    for i in range(-1,2):
                        self.add('Talon'+side+str(i+1),(6,1,s*5+i*2),leg[-1])
            elif name=='ElderKomodo':
                spine = self.chain('Spine', [(-6.8,4.63,0),(-1.4,4.75,0),(4.2,4.87,0),(9.4,5.56,0),
                                            (11.72,6.18,0),(14,6.97,0),(15.8,7.45,0)],-1,7)
                self.chain('Tail',[p[:3] for p in KOMODO_TAIL],0,8)
                head=(16.74,7.63,0)
                for s,side in [(-1,'R'),(1,'L')]:
                    for fore,label in [(False,'Hind'),(True,'Fore')]:
                        self.chain(label+side,komodo_leg(s,fore),spine[3 if fore else 0],4)
            else:
                path = [(-9,14,0),(-7,25,0),(-5,36,0),(0,44,0)] if reared else [
                    (-11,16,0),(-4,17,0),(7,17,0),(12,20,0)]
                spine=self.chain('Spine',path,-1,7)
                head=(2,45,0) if reared else (14,21,0)
                if name=='DireWolf':
                    self.chain('Tail',[(-13,18,0),(-18,16,0),(-21,10,1),(-28,6,3)],0,5)
                for s,side in [(-1,'R'),(1,'L')]:
                    z=s*(4.6 if name=='DireWolf' else 5.2)
                    self.chain('Hind'+side,[(-10,16,z),(-8,10,z),(-12,6,z),(-10,2,z),(-7,1,z)],0,5)
                    x=8+s*1.8
                    fore=[(-6,39,8*s),(-1,33,10*s),(4,31,11*s),(12,34,12*s)] if reared else [
                        (7,19,z),(6,10,z),(x,4,z),(x,2,z),(x+3,1,z)]
                    self.chain('Fore'+side,fore,spine[5],5)
                    self.add('Ear'+side,np.array(head)+[-1,4,3.5*s],spine[-1])
            skull=self.add('Skull',head,spine[-1])
            if self.monitor:
                self.chain('Muzzle',[(18.95,7.92,0),(21.85,7.78,0)],skull,2)
                self.chain('Jaw',[(17.25,7.18,0),(21.1,7.05,0)],skull,2)
            else:
                self.chain('Muzzle',[np.array(head)+[2,0,0],np.array(head)+[7,0,0]],skull,2)
                self.chain('Jaw',[np.array(head)+[2,-2,0],np.array(head)+[6,-2,0]],skull,2)
            # Secondary rib, shoulder and haunch controls. Place each on a distinct
            # patch of the sculpt, parented to its nearest anatomical driver.
            primary = cKDTree(self.points)
            # Paired sliding anchors share the existing secondary joint budget.
            zones = {
                'Roc': [('Keel',(5,16,3),(.19,-.16,.32)),('Pectoral',(2,20,6),(.11,.14,.31))],
                'ElderKomodo': [('Rib',(2,4.84,3.91),(0,-.04,.16)),('Shoulder',(9.46,5.41,3.07),(.09,.06,.12)),
                                ('Thigh',(-5.5,3.54,4.21),(-.06,.06,.1))],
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
        assert 25 <= len(self.points) <= 45
        self.points=np.array(self.points)
        self.tree=cKDTree(self.points)

    def weights(self, vertices):
        dist, indices = self.tree.query(vertices,k=5)
        if self.monitor:
            # The loose hide sits far above the central joints. Include the
            # closest axial driver in the thorax blend below the dorsal ridge.
            axial = np.arange(8)  # spine and base of the tail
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
