"""Build original, metre-scale Y-up GLBs. Requires numpy and scipy."""
from pathlib import Path
from king_rigs import KOMODO_TAIL, Rig, komodo_leg
from king_detail import budgets, refine, groom
from math import sin, cos, pi
import struct
import json
import numpy as np
from scipy.interpolate import PchipInterpolator

OUT = Path(__file__).resolve().parents[1] / 'godot/next/modules/beast-kings'
A = np.asarray
dark, ivory, gold = '16202a', '@a48455/faf2d4', 'cd8537'
parts = []
rng = np.random.default_rng(713)


def unit(v):
    return v / np.maximum(1e-10, np.linalg.norm(v, axis=-1, keepdims=True))


def sweep(rows, color, n=10, steps=2, axis=(0, 0, 1), grain=.06, skull=False):
    """Sections along a curved spine, with independent depth and breadth."""
    raw = A([(*r, r[-1]) if len(r) == 4 else r for r in rows], float)
    v = PchipInterpolator(np.arange(len(raw)), raw)(np.linspace(0, len(raw)-1, (len(raw)-1)*steps+1))
    path = v[:, :3]
    tangent = unit(np.gradient(path, axis=0))
    if skull:
        # A steep stop before the nasal bridge would fold tangent-aligned
        # rings back into the forehead. Slice skulls in coronal planes.
        tangent[:] = (1,0,0)
    if np.max(abs(tangent @ A(axis))) > .995:
        axis = np.eye(3)[np.argmin(np.max(abs(tangent), axis=0))]
    u = unit(np.cross(axis, tangent))
    w = np.cross(tangent, u)
    a = np.arange(n)*2*pi/n
    rib = (u[:, None, :]*np.cos(a)[None, :, None]*v[:, None, 3:4]
           + w[:, None, :]*np.sin(a)[None, :, None]*v[:, None, 4:5])
    noise = rng.uniform(-grain, grain, (*rib.shape[:2], 1))
    points = path[:, None, :] + rib*(1+noise*.45)
    index = np.arange(len(path)*n).reshape(-1, n)
    i = index[:-1].flatten()
    j = np.roll(index[:-1], -1, 1).flatten()
    triangles = np.vstack([np.c_[i, j, i+n], np.c_[j, j+n, i+n]])
    for ring in [index[0, ::-1], index[-1]]:
        triangles = np.vstack([triangles, [[ring[0], b, c] for b, c in zip(ring[1:-1], ring[2:])]])
    shades = color.lstrip('!@').split('/')
    rgb = A([list(bytes.fromhex(s)) for s in shades])/255
    t = np.linspace(0, 1, len(path))[:, None, None]
    col = np.clip((rgb[0]*(1-t)+rgb[-1]*t)*(1+noise), 0, 1)**1.85
    parts.append((points.reshape(-1, 3), triangles, col.reshape(-1, 3), 2 if color.startswith('@') else int(color.startswith('!')), n))


def oval(x, y, z, a, b, c, color, n=10):
    sweep([(x-a*cos(t), y, z, b*sin(t), c*sin(t)) for t in np.linspace(.05, pi-.05, 7)], color, n, 1)


def spike(start, end, r, color, bend=(0, 0, 0), flat=1, n=6):
    mid = A(start)*.55 + A(end)*.45 + A(bend)
    sweep([(*start, r, r*flat), (*mid, r*.75, r*flat*.75), (*end, r*.025, r*flat*.025)], color, n, 1)


# Author in the original sculpt coordinates. Bake one uniform conversion
# into the geometry, joint translations, inverse binds and animation offsets.
# The standing and quadruped bear use one scale so the skull stays the same size.
SIZES = {'GreatBearReared': (1, 4.95), 'DireWolf': (1, 3.2),
         'ElderKomodo': (0, 7.8), 'WorldSerpent': (2, 4.8)}
bear_scale = None
ROC_CROWN_M = 2.30
ROC_SPAN_M = 6.40


def alert_pose(points, name, wing_ratio):
    if name == "Roc":
        # Keep the deeper chest and skull in proportion. Only the outer wing
        # reach changes relative to the body, preserving the approved wingspan.
        result = points.copy()
        z = result[:,2]
        z += np.sign(z)*np.maximum(np.abs(z)-9,0)*(wing_ratio-1)
        return result
    # Raise the neck between the shoulder girdle and the skull. Keep feet
    # planted, lifting both jaws and the skull together. Values in sculpt space.
    profile = {'GreatBear': (-1, 11, 10, 16, 2.45),
               'DireWolf': (2, 11, 11, 16, 1.82)}
    if name not in profile:
        return points
    start, end, low, high, lift = profile[name]
    def ramp(v):
        t = np.clip(v, 0, 1)
        return t*t*(3-2*t)
    result = points.copy()
    result[:,1] += lift*ramp((points[:,0]-start)/(end-start))*ramp((points[:,1]-low)/(high-low))
    return result


def save(name):
    global bear_scale
    rig = Rig(name, parts)
    wing_ratio = 1.0
    policy = json.loads((OUT.parents[1]/'scripts/mesh_budgets.json').read_text())
    tiers = policy['triangles']['king']
    tiers[0] = policy['king_close'].get(name, tiers[0])
    for level, target in enumerate(tiers):
        locks = [9600,1800,470,0,0][level] if name not in ['WorldSerpent','ElderKomodo'] else 0
        shapes = budgets(parts,target-locks*5, keep_eyes=name in ("GreatBear","GreatBearReared","DireWolf","ElderKomodo"))
        # Keep the tile large enough for the Komodo's granules and the
        # mammal undercoat to survive at third-person camera distances.
        repeat = {'ElderKomodo':10.5,'DireWolf':7.2,'WorldSerpent':7.0,'Roc':6.5}.get(name,7.8)
        refined = [refine(part,shape,repeat) for part,shape in zip(parts,shapes) if shape[0]]
        if locks:
            main = [i for i,part in enumerate(parts) if part[4]>=13 and not part[3]
                    and np.ptp(part[0],axis=0).max()>6]
            lookup = np.cumsum(shapes[:,0]>0)-1
            per_patch, remainder = divmod(locks,len(main))
            for rank,i in enumerate(main):
                count = per_patch + int(level==0 and rank<remainder)
                refined.append(groom(refined[lookup[i]],i+24,count,name))
        if level==0:
            pts = np.concatenate([p[0] for p in refined])
            floor = pts[:,1].min()
            if name == 'Roc':
                # The second sculpt section is the cranium. Primary feather
                # tips can sit above the head and must never set body scale.
                crown = refined[1][0][:,1].max()
                scale = ROC_CROWN_M/(crown-floor)
                wing_ratio = (ROC_SPAN_M/scale-18)/(np.ptp(pts[:,2])-18)
            elif name == 'GreatBear':
                assert bear_scale is not None
                scale = bear_scale
            else:
                axis, size = SIZES[name]
                scale = size/np.ptp(pts[:,axis])
                if name == 'GreatBearReared':
                    bear_scale = scale
            print(name, np.ptp(alert_pose(pts,name,wing_ratio),axis=0)*scale, len(rig.points), 'joints')
        export(name,level,refined,rig,floor,scale,target,wing_ratio)
    parts.clear()


def export(name,level,geometry,rig,floor,scale,target,wing_ratio):
    doc = dict(asset=dict(version="2.0", generator="Sharktooth / Beast Kings"),
               scene=0, scenes=[dict(nodes=[0,1])], nodes=[dict(name=name, mesh=0,skin=0)],
               meshes=[dict(name=name, primitives=[])], materials=[], bufferViews=[], accessors=[])
    data = bytearray()

    def field(arr, fmt, code, kind):
        start = len(data)
        data.extend(arr.astype(fmt).tobytes())
        doc['bufferViews'].append(dict(buffer=0, byteOffset=start, byteLength=len(data)-start))
        data.extend(bytes(-len(data) % 4))
        rec = dict(bufferView=len(doc['bufferViews'])-1, count=len(arr), type=kind, componentType=code)
        if code == 5126 and kind!='MAT4':
            rec.update(min=arr.min(0).tolist(), max=arr.max(0).tolist())
        elif code == 5121:
            rec['normalized'] = True
        doc['accessors'].append(rec)
        return len(doc['accessors'])-1

    joints = (alert_pose(rig.points,name,wing_ratio)-[0,floor,0])*scale
    bind = np.tile(np.eye(4),(len(joints),1,1))
    bind[:,3,:3] = -joints
    doc['skins'] = [dict(name='Armature',skeleton=1,joints=list(range(1,len(joints)+1)),
                         inverseBindMatrices=field(bind.reshape(-1,16),'<f4',5126,'MAT4'))]
    for i,(point,parent) in enumerate(zip(joints,rig.parents)):
        translation = point if parent<0 else point-joints[parent]
        doc['nodes'].append(dict(name=rig.names[i], translation=translation.tolist()))
        if parent>=0:
            doc['nodes'][parent+1].setdefault('children',[]).append(i+1)
    # Slow rest cycle for rig review. No locomotion or combat state changes.
    times = field(np.arange(5)*1.5,'<f4',5126,'SCALAR')
    anim = dict(name='Breathe', channels=[], samplers=[])
    for joint,axis,amplitude in [('Skull' if not rig.snake else 'Skull0',2,.046),
                                  ('Jaw0',2,-.055),('WingL0',0,-.025),('WingR0',0,.025),
                                  ('Spine3',2,.015),('Coil34',2,.035)]:
        if joint not in rig.names:
            continue
        angles = np.array([0,1,0,-1,0])*amplitude/2
        rot = np.zeros((5,4))
        rot[:,axis],rot[:,3]=np.sin(angles),np.cos(angles)
        anim['channels'].append(dict(sampler=len(anim['samplers']),target=dict(node=1+rig.names.index(joint),path='rotation')))
        anim['samplers'].append(dict(input=times,output=field(rot,'<f4',5126,'VEC4')))
    flex_times = field(np.linspace(0,6,9),'<f4',5126,'SCALAR')
    for index, offsets in rig.flex.items():
        rest = joints[index]-joints[rig.parents[index]]
        anim['channels'].append(dict(sampler=len(anim['samplers']),target=dict(node=index+1,path='translation')))
        anim['samplers'].append(dict(input=flex_times,output=field(rest+offsets*scale,'<f4',5126,'VEC3')))
    doc['animations'] = [anim]
    total = 0
    used = set()
    for glow in range(3):
        vertices, faces, colors, tex = [], [], [], []
        tufts = []
        offset = 0
        for points, tris, col, hot, uv, sides in geometry:
            if hot != glow:
                continue
            # Split the UV wrap while keeping the geometric normal continuous.
            if rig.monitor and points is geometry[1][0]:
                # The Komodo's upper jaw is capped at the nose. Unroll its
                # cross sections as concentric circles to avoid a UV starburst.
                angle = np.arange(sides)*2*pi/sides
                rings = points.reshape(-1,sides,3)
                lengths = np.linalg.norm(np.diff(rings,axis=0),axis=2).mean(1)
                radii = .18 + np.cumsum(np.r_[lengths,0][::-1])[::-1]
                uv = (radii[:,None,None]*np.c_[np.cos(angle),np.sin(angle)]/10.5).reshape(-1,2)
            elif sides:
                seam = np.arange(0,len(points),sides)
                mask = np.ptp(tris%sides,axis=1)>sides/2
                edge = tris[mask]
                tris[mask] = np.where(edge%sides==0,len(points)+edge//sides,edge)
                uv = np.vstack([uv,uv[seam]+[round(uv[:,0].max()*sides/(sides-1)),0]])
                points = np.vstack([points,points[seam]])
                col = np.vstack([col,col[seam]])
            else:
                # Smooth each tapered lock in the same direction
                # as the underlying pelt. Never faceted like a crystal.
                locks = points.reshape(-1,6,3)
                side = locks[:,1]-locks[:,0]
                direction = locks[:,4]-locks[:,5]
                n = unit(np.cross(direction,side)/scale)
                tufts.append((offset,np.repeat(n,6,axis=0)))
            tex.append(uv)
            vertices.append((points-[0, floor, 0])*scale)
            colors.append(col)
            faces.append(tris+offset)
            offset += len(points)
        if not vertices:
            continue
        v, f = np.vstack(vertices), np.vstack(faces)
        indices, weights = rig.weights(v/scale+[0,floor,0])
        if name in ("GreatBear","DireWolf","Roc"):
            v = (alert_pose(v/scale+[0,floor,0],name,wing_ratio)-[0,floor,0])*scale
        used.update(np.unique(indices[weights>.0001]))
        total += len(f)
        normals = np.zeros_like(v)
        a, b, c = v[f].transpose(1, 0, 2)
        for col in f.T:
            np.add.at(normals, col, unit(np.cross(b-a, c-a)))
        _, inverse = np.unique(v,axis=0,return_inverse=True)
        inverse = inverse.ravel()
        merged = np.zeros_like(v)
        np.add.at(merged,inverse,normals)
        normals = merged[inverse]
        normals[np.linalg.norm(normals,axis=1)<1e-8]=[0,1,0]
        for start, normal in tufts:
            normals[start:start+len(normal)] = normal
        rgb = np.vstack(colors)
        material = dict(name=['Hide', 'Pigment', 'Enamel'][glow],
                        pbrMetallicRoughness=dict(metallicFactor=0, roughnessFactor=[.90, .76, .24][glow]))
        if glow == 1:
            rgb = .53*rgb + .31*rgb.mean(axis=1, keepdims=True)
        doc['materials'].append(material)
        attrs = dict(POSITION=field(v, '<f4', 5126, 'VEC3'), NORMAL=field(unit(normals), '<f4', 5126, 'VEC3'),
                     COLOR_0=field(np.c_[np.rint(rgb*255), np.full(len(rgb),255)], 'u1', 5121, 'VEC4'))
        attrs.update(TEXCOORD_0=field(np.vstack(tex),'<f4',5126,'VEC2'),
                     JOINTS_0=field(indices,'<u2',5123,'VEC4'),
                     WEIGHTS_0=field(weights,'<f4',5126,'VEC4'))
        doc['meshes'][0]['primitives'].append(dict(attributes=attrs, indices=field(f.flatten(), '<u4', 5125, 'SCALAR'), material=int(glow)))
    doc['buffers'] = [dict(byteLength=len(data))]
    meta = json.dumps(doc, separators=(',', ':')).encode()
    meta += b' '*(-len(meta) % 4)
    header = struct.pack('<4sIII4s', b'glTF', 2, 28+len(meta)+len(data), len(meta), b'JSON')
    suffix = '' if not level else '_L'+str(level)
    (OUT/(name+suffix+'.glb')).write_bytes(header+meta+struct.pack('<I4s',len(data),b'BIN\0')+data)
    print(name,level,total,'triangles',len(used),'weighted',flush=True)
    assert abs(total-target)<target*.04
    if not level:
        assert 150000<=total<=200000 and len(used)==len(joints)


def paw(x, y, z, r, fur, toes=4):
    oval(x, y, z, 1.28*r, .84*r, r, fur)
    for i in range(toes):
        dz = (i-(toes-1)/2)*1.65*r/toes
        front = x+(.99-.32*abs(dz)/r)*r
        oval(front, y-.27*r, z+dz, .58*r, .55*r, .31*r, fur, 7)
        spike((front+.32*r, y-.25*r, z+dz), (front+.96*r, y-.73*r, z+dz), .16*r, '634836/e7d6ad', (0, .14*r, 0))


def eye(x, y, z, side, glow, slit=False):
    # The cornea, pupil and catchlight sit on the outward-facing iris.
    oval(x, y, z*side, .72, .51, .47, glow, 12)
    oval(x+.27, y, (z+.37)*side, .13 if slit else .33, .45 if slit else .36, .16, '@090b13', 12)
    oval(x+.39, y+.16, (z+.48)*side, .082, .083, .068, '@f9ffff', 8)
    for lid in [-1, 1]:
        sweep([(x-.83,y+.11,(z-.09)*side,.09),
               (x-.25,y+lid*.47,(z+.18)*side,.14),
               (x+.32,y+lid*.41,(z+.25)*side,.12),
               (x+.76,y-.09,(z+.02)*side,.055)], '241e21/111820', 8)


def mammal(wolf=False, upright=False):
    fur = '514f4d/a69d90' if wolf else '392e2a/73503b'
    bib = 'e0eff0' if wolf else 'b28a59'
    mane = '615c56/c1bcb2' if wolf else '52392b/947044'
    glow = '!42dfff' if wolf else '!ff971a'
    # Shoulder hump, pelvis and haunches
    if upright:
        sweep([(-10, 7, 0, 2), (-8, 14, 0, 8), (-7, 25, 0, 8.5), (-5, 34, 0, 9, 10),
               (-4, 40, 0, 7), (0, 44, 0, 5)], fur, 22, 4)
        oval(1, 31, 0, 4.1, 10, 7, '73513b')
    else:
        sweep([(-17, 15, 0, 1), (-14, 16, 0, 5.2), (-10, 16, 0, 6.5, 6),
               (-3, 17, 0, 5 if wolf else 8, 5 if wolf else 8),
               (5, 16.5, 0, 7.4, 6), (10, 17, 0, 5.7), (13, 19, 0, 3)], fur, 22, 4)
    if wolf:
        sweep([(-13,18,0,1.2),(-18,16,0,2.3),(-21,10,1,2.7),(-24,7,2,1.91),
               (-28,6,3,.06)],'3b566b/c3dce8',17,4)
    for s in [-1, 1]:
        r = 2.4 if wolf else 3.25
        z = s*(4.6 if wolf else 5.2)
        sweep([(-10,20,z,1.5),(-10.4,16,z,r*1.63,r*1.43),
               (-9.7,13,z,r*1.74,r*1.29),(-8.3,10,z,r*1.15,r*.92),
               (-10.6,7.6,z,r*.93,r*.73),(-12,5.8,z,r*.72),(-11.7,4,z,r*.48),(-11,2,z,r*.62)], fur, 13, 3)
        sweep([(-11,10,z,.87),(-12.6,7,z,.49),(-12.87,5.7,z,.65),(-12,4,z,.27)],mane,9)
        sweep([(-12,18,z,.75),(-11.6,14,z+s*r*.89,r*.92,r*.64),
               (-9.4,10,z+s*r*.7,r*.64,r*.41),(-9.1,9,z+s*r*.46,.28)],fur,10)
        paw(-10.2, 2, z, r*.83, fur)
        if upright:
            sweep([(-6, 39, 8*s, 4), (-1, 33, 10*s, 4), (4, 31, 11*s, 3.6),
                   (11, 34, 12*s, 2.3)], fur, 14, 3)
            paw(12, 34, 12*s, 3.1, fur, 5)
        else:
            x = 8+s*1.8
            sweep([(5.5,22,z,1.5),(6.5,19,z,r*1.32,r*.99),
                   (7,16,z,r*1.53,r*1.17),(5.6,12,z,r*1.03,r*.81),
                   (6,10,z,r*.87),(x,5.4,z,r*.48),(x,4,z,r*.55), (x, 2, z, r*.7)], fur, 14, 3)
            paw(x+.5, 2, z, r*.84, fur, 5 if not wolf else 4)
    if wolf:
        wolf_head()
    else:
        bear_head(upright,fur,bib,mane,glow)
    # Continuous scapular mantle, with no overlaid stone or ice.
    save('DireWolf' if wolf else ('GreatBearReared' if upright else 'GreatBear'))


def wolf_head():
    # Collar, cranial vault, stop, nasal bridge and whisker pads. The
    # taper is continuous across the face, without a seam at the muzzle.
    sweep([(3,17,0,4.9,4.35),(6,18.4,0,6.78,5.84),(9,19.68,0,7.26,6.38),
           (12,20.2,0,6.1,5.64),(15,20.92,0,4.65,4.69),(17.6,20.9,0,3.53,3.98),
           (19.0,20.32,0,2.48,3.16),(21.0,20.09,0,2.06,2.73),
           (23.15,19.86,0,1.7,2.37),(24.21,19.82,0,1.26,1.84),(24.73,19.8,0,.51,.73)],
          '4b677d/8499ac',32,5,grain=.015,skull=True)
    v,_,col,_,_=parts[-1]
    x,y,z=v.T
    # Taper the mane into a pale bib. A charcoal cap flows into the bridge.
    t=np.clip((20.4-y+.9*np.cos(.91*x)+.32*np.sin(x*2.4+z))*.44,0,1)
    mask=np.exp(-((x-18.32)/1.78)**2-((y-21.42)/1.47)**2)
    pale=np.clip(.5+.45*np.tanh(x-18)+t*.57,0,1)
    frost=np.clip((1.9-abs(y-19.4))*.45,0,1)*np.clip(x-18,0,1)
    col[:]=col*(1-.48*mask[:,None])*(1-.36*np.clip((y-21)/4,0,1)[:,None])
    col[:]+=np.array([.47,.50,.49])*(t*pale+.24*frost)[:,None]
    # Underjaw curves back up into the neck behind the lip.
    sweep([(12,17.2,0,2.28,2.9),(15.8,17.46,0,1.67,3.36),
           (19,17.42,0,1.22,2.52),(22.2,17.23,0,.83,1.87),
           (23.95,17.4,0,.44,1.26),(24.28,17.55,0,.17,.42)],'98afbe/d6dadd',16,3)
    sweep([(15.6,18.36,0,.45,2.6),(18,18.47,0,.77,2.76),
           (21.6,18.1,0,.58,2.09),(23.77,18.13,0,.39,1.56),
           (24.25,18.4,0,.15,.45)],'221e29/241a21',14,3)
    sweep([(22.96,20.48,0,.55,1.37),(23.75,20.61,0,1.04,1.94),
           (24.52,20.52,0,1.03,1.72),(25.04,20.3,0,.68,1.27),
           (25.2,20,0,.23,.67)],'@393c45/141720',18,3,grain=.027)
    for s in [-1,1]:
        # Ear shell and recessed warmer inner ear.
        sweep([(12.9,23.66,3.11*s,1.91,2.12),(12.42,25.43,3.59*s,1.44,1.84),
               (11.91,27.4,4.14*s,.85,1.23),(11.58,29.45,4.7*s,.36,.57),
               (11.56,30.1,4.9*s,.054,.10)],'59768c/253545',16,3,grain=.024)
        sweep([(14.18,24.39,3.79*s,.37,1.07),(13.64,25.75,3.9*s,.30,1.24),
               (12.47,27.8,4.34*s,.21,.69),(11.92,29.28,4.7*s,.038,.12)],'6a5861/282434',11,3)
        # Place a narrow socket and curved lids along the sloping temple.
        sweep([(16.37,22.1,4.1*s,.16),(17.78,21.70,3.74*s,.67,.34),
               (18.66,21.3,3.42*s,.49,.24),(19.42,20.5,2.86*s,.07)],'263542/1e2632',12)
        oval(18.08,21.64,4.00*s,.62,.43,.41,'!54e6fc',13)
        oval(18.3,21.61,4.31*s,.202,.315,.123,'@08101a',11)
        oval(18.5,21.74,4.4*s,.059,.071,.048,'@ebfeff',8)
        for sign in [-1,1]:
            sweep([(17.28,21.84,4.02*s,.056),(17.89,21.71+sign*.41,4.23*s,.115),
                   (18.42,21.58+sign*.38,4.19*s,.109),(18.78,21.31,3.73*s,.062)],
                  '233444/162433',9)
        sweep([(15.2,22.44,s*4.25,.25),(16.87,22.68,s*4.03,.52,.42),
               (18.14,22.32,s*3.77,.3,.28),(19.4,21.74,s*2.83,.042)],
              '71899a/b4cad6',11,3)
        oval(24.82,20.56,s*1.21,.29,.29,.32,'@070a0d',11)
        sweep([(16.45,18.98,s*3.28,.087),(18.3,18.62,s*2.91,.154),
               (20.28,18.42,s*2.21,.132),(22.96,18.27,s*1.78,.11),
               (24.01,18.35,s*1,.044)],'201b1f/30212a',8)
        spike((22.1,18.77,s*1.88),(21.92,17.04,s*1.91),.314,ivory,(.12,0,0))
        for k in range(8):
            a=21.08+1.6*((k*.37)%1)
            h=19.28+.31*sin(k*2.17)
            sweep([(a,h,2.05*s,.019),(a+.18,h+.06,(2.9+.11*cos(k))*s,.013),
                   (a-1.8+.17*k,h-.19-.091*k,(4.31+.41*sin(k))*s,.004)],'675b53/bdb6a2',5)


def bear_head(upright,fur,bib,mane,glow):
    x, y = (2, 45) if upright else (14, 21)
    oval(x-4, y-2, 0, 8, 7.6, 6.6, fur, 18)
    oval(x-.6, y-4.4, 0, 5.5, 5.4, 4.6, bib, 14)
    for s in [-1, 1]:
        for j in range(5):
            for k in range(5):
                origin = A([x-7+j*1.8, y+2-k*1.75, s*(5.8-.18*(j-2)**2-.21*(k-2)**2)])
                spike(origin, origin+[-2.1+rng.random(), -1.87-k*.18+sin(j*5+k), s*(.67+.21*cos(j+k))], .58, mane, bend=(0,-.23,s*.56), flat=.65)
    oval(x, y, 0, 5.8, 5.1, 5, fur, 18)
    sn = 8.2
    sweep([(x+2, y, 0, 3, 3.9), (x+5, y-.9, 0, 2.3, 3),
           (x+sn, y-1.2, 0, 1.45, 2.1)], bib, 12, 3)
    sweep([(x+sn-.87,y-.6,0,.82,1.6),(x+sn+.13,y-.68,0,1.04,1.93),
           (x+sn+.89,y-.87,0,.81,1.32),(x+sn+1.13,y-.98,0,.44,.5)], '@33323a/18151b', 16, 3, grain=.018)
    oval(x+5, y-3, 0, sn*.45, 1.1, 2.35, '30161c')
    oval(x+5, y-4, 0, sn*.45, .94, 2.45, fur)
    for s in [-1, 1]:
        oval(x+sn+.79,y-.68,s*1.13,.24,.31,.57,'@070507',12)
        oval(x+sn-1.6,y-1.58,s*1.48,1.94,1.16,1.11,bib,12)
        for i in range(7):
            a = x+sn-1.55+.54*sin(i*2.4)
            h = y-1.92+.12*i
            sweep([(a,h,2.38*s,.061),(a+.33,h+.06,2.9*s,.037),
                   (a-.35*i,h-.15-.12*i,(3.6+.15*i)*s,.008)],'645345/efe0ca',5)
        oval(x-1, y+4, s*3.7, 1.5, 1.8, 1.6, '4a3126')
        oval(x+.13,y+4.23,s*3.8,.46,1.23,1.09,'392325/24191b')
        oval(x+4, y+.85, s*3.37, 1.2, .92, .79, dark)
        eye(x+4.6, y+.86, 3.79, s, glow)
        sweep([(x+5.3,y+1.2,s*2.7,.23),(x+4,y+1.68,s*3.63,.67),
               (x+2,y+2.04,s*4.4,.54),(x-.7,y+1.85,s*5.12,.14)],mane,11)
        sweep([(x+2,y-2.37,s*2.97,.17),(x+5,y-2.49,s*2.35,.32),
               (x+sn-1,y-2.5,s*2.02,.21),(x+sn,y-2.12,s*1.38,.08)],'@1b1012/372024',9)
        for k in range(4):
            spike((x+sn-1-k, y-2, s*2), (x+sn-1.3-k, y-(4 if k==0 else 3), s*2), .43, ivory)


def serpent_head(x, y, scale):
    # Viper profile with broad venom glands, a narrow neck, and one line
    # between upper and lower labials. Leave horns and external teeth off.
    start = len(parts)
    sweep([(-6.5,-.18,0,1.77,1.9),(-5.1,0,0,2.48,2.64),
           (-3.1,.29,0,2.32,3.45),(-1,.46,0,2.24,4.36),
           (1.1,.47,0,2.08,4.07),(3.1,.25,0,1.89,3.32),
           (5.25,.08,0,1.52,2.68),(6.48,.02,0,1.13,2.12),
           (6.96,-.25,0,.54,1.31),(7,-.37,0,.17,.6)],
          '16414b/3c8278',24,3,grain=.012,skull=True)
    # A dark ocular stripe follows the upper jaw, with a pale lip below it.
    vertices,_,paint,_,_=parts[-1]
    xx,yy,zz=vertices.T
    temple=np.exp(-((yy-.49-.15*xx)/.46)**2)*np.clip((4-xx)/2,0,1)
    paint *= 1-.82*temple[:,None]
    lip=np.clip((-yy-.26)*1.75,0,1)*np.clip((xx+4)/2,0,1)
    paint[:]=paint*(1-lip[:,None])+lip[:,None]*[.51,.68,.50]
    sweep([(-4,-.86,0,.5,1.8),(-1,-1.15,0,1.11,3.94),
           (2,-1.30,0,1,3.52),(5,-1.26,0,.72,2.53),
           (6.55,-1,0,.36,1.82),(6.86,-.78,0,.14,.7)],
          '386572/b7cca1',20,3,grain=.012,skull=True)
    for s in [-1,1]:
        # Glossy slit pupils and nostrils recessed into the scales.
        oval(2.25,1.02,s*3.55,.99,.78,.42,'0d2026',12)
        eye(2.38,1.02,3.78,s,'!3ce5bd',True)
        oval(5.97,.66,1.89*s,.42,.28,.3,'3d7264')
        oval(6.15,.74,2.04*s,.22,.15,.19,'@071315')
        sweep([(-2.9,-.70,3.16*s,.028),(-1,-.99,3.98*s,.117),
               (1.2,-1.11,3.87*s,.105),(3.4,-1.12,3.14*s,.092),
               (5.5,-1.02,2.44*s,.077),(6.55,-.82,1.71*s,.088),
               (6.85,-.69,.83*s,.09),(6.93,-.66,0,.085)],
              '09151b',7,3,grain=0)
    # A sensing tongue projects beyond the 12 m skull.
    sweep([(6.65,-.68,0,.10,.22),(8.7,-.84,0,.105,.21),
           (10.3,-1.28,0,.082,.18)],'@3a112d/ae4660',9,3,grain=0)
    for s in [-1,1]:
        sweep([(10.18,-1.25,.074*s,.096),(11.4,-1.53,.43*s,.069),
               (12.7,-1.46,1.03*s,.012)],'@a43f56/e58988',7,3,grain=0)
    for v, *_ in parts[start:]:
        v[:] = v*scale+[x, y, 0]


def komodo_head():
    start = len(parts)
    # Swept brow, flat crown, deep jaw hinge and blunt, narrowing snout.
    # The eyelids and lips are separate contours so that the jaw can flex.
    skin='786d59/a29479'
    sweep([(13,8.3,0,1.14,1.71),(16,9.2,0,3.22,3.69),(18,9.57,0,2.91,3.84),
           (20,9.71,0,2.44,3.51),(22,9.44,0,1.87,2.9),(24.5,9.22,0,1.55,2.42),
           (25.8,9.06,0,1.18,1.89),(26.36,8.96,0,.77,1.07),
           (26.57,8.92,0,.28,.22)],skin,28,4,grain=.018,skull=True)
    v,_,pigment,_,_=parts[-1]
    x,y,z=v.T
    y-=.33*np.maximum(y-11,0)
    # Flatten the maxilla below the eye, expanding the cheek into the
    # lip. Keep the jaw hinge and folds continuous with the surrounding skin.
    lip=np.clip((9.7-y)*.72,0,1)*np.clip((x-16)*.45,0,1)
    z*=1+.21*lip
    y+=lip*(np.maximum(7.77-y,0)+.07*np.cos(x*2.04))
    pigment*=1+.32*lip[:,None]
    pigment*=1+.15*np.sin(x*1.52+y*2.45+np.cos(z*4))[:,None]

    sweep([(15,7.65,0,1.27,2.74),(18,7.5,0,.82,3.27),(21,7.55,0,.60,2.77),
           (24.4,7.55,0,.42,1.98),(26,7.64,0,.24,1.24),(26.41,7.82,0,.08,.25)],
          '271a1b/321f1c',20,3)
    sweep([(14,7.45,0,1.48,2.42),(17.6,7.11,0,1.57,3.46),(20,7.06,0,1.22,3.24),
           (22,7.03,0,.87,2.71),(24.3,6.97,0,.68,2.12),(25.75,7.21,0,.41,1.32),
           (26.1,7.31,0,.21,.39)],'776449/baa078',22,4,grain=.021)
    for s in [-1,1]:
        # Dark ear canal, a recessed amber iris, and hooded orbital ridges.
        oval(16.86,9.62,s*3.68,.38,.5,.12,'241d19',10)
        oval(20.86,10.47,s*2.96,.91,.56,.43,'2d241f',14)
        oval(21.07,10.51,s*3.17,.47,.336,.297,'!b48040',14)
        oval(21.21,10.50,s*3.422,.238,.235,.113,'@110e0b',10)
        oval(21.34,10.59,s*3.503,.055,.05,.047,'@fff7ce',8)
        for lid in [-1,1]:
            sweep([(19.95,10.43,s*3.37,.045),(20.62,10.49+lid*.34,s*3.39,.122),
                   (21.23,10.49+lid*.37,s*3.33,.108),(21.83,10.51,s*3,.038)],'34291f/675540',9)
        sweep([(17.43,10.77,s*3.0,.21),(19.6,11.13,s*2.89,.49),
               (20.85,11.04,s*2.96,.33),(22.23,10.54,s*2.46,.12)],skin,12)
        oval(25.08,9.83,s*1.89,.47,.26,.18,'8d7654',10)
        oval(25.22,9.89,s*2.012,.295,.142,.114,'241a14',10)
    # The small serrated teeth are enclosed by the lips in this pose.
    sweep([(24.6,7.59,0,.14,.33),(26.52,7.6,0,.12,.25),(29.1,7.39,0,.09,.18)],
          '@b58c86/d6aaa1',10)
    for s in [-1,1]:
        spike((29,7.4,0),(31.03,7.01,s*.74),.091,'@c99a93',bend=(0,-.13,s*.05),flat=.7)
    # The Komodo has a broad, low wedge-shaped skull. Keep the tongue, lips,
    # eyelids and mandible on the same local transform as the cranium.
    # Scale the cranium and the free tip of the tongue independently.
    # The tongue is outside the snout-to-vent measurement.
    for points, *_ in parts[start:]:
        extension = np.maximum(points[:,0]-26.57,0)
        points[:] = (points-[26.57,6.3,0])*[.529,.493,.471]+[22.4,6.54,0]
        points[:,0] += extension*(.79-.529)


def komodo_limb(s, fore, skin):
    base, bend, wrist, palm = komodo_leg(s,fore)
    # A receding elbow opposes a forward knee. The forearm returns
    # forwards and the hind ankle folds back against the long metatarsus.
    upper = .5*(base+bend)+[.1,.34,.24*s]
    lower = .57*bend+.43*wrist+[.03,.08,.28*s]
    bulk = 1 if fore else 1.18
    sweep([(*base,.98*bulk,.92*bulk), (*upper,1.46*bulk,1.34*bulk),
           (*bend,1.06,1.11), (*lower,1.15,1.08), (*wrist,.69,.65),
           (*palm,.4,.48)],skin,16,4,axis=(1,0,0))
    oval(*palm,.96,.42,.86,skin,14)
    # Digit IV is longest. A wider fan on the rear foot carries the weight.
    for toe, length in enumerate([1.54,2.12,2.59,2.84,1.84]):
        a = (toe-2)*.31+(.16 if fore else .66)
        d = A([cos(a),0,s*sin(a)])
        root = palm+[.36,-.08,(toe-2)*.27*s]
        tip = root+.735*length*d
        tip[1] = .26
        knuckle = root*.41+tip*.59
        knuckle[1] = .33
        sweep([(*root,.28),(*knuckle,.211),(*tip,.142)], skin,9,3,axis=(0,1,0))
        spike(tip-d*.064,tip+d*.44-[0,.22,0],.145,'@483b2d/201f1b',(0,.14,0))


def komodo():
    rng.bit_generator.state = np.random.default_rng(713).bit_generator.state
    skin='635a4c/8a7a63'
    # Varanus komodoensis. The pelvis feeds into a muscular, laterally
    # compressed tail. A low rib cage hangs between the splayed limbs.
    sweep([*reversed(KOMODO_TAIL),
           (-6.9,4.57,0,2.75,2.84),(-4.6,4.75,0,3.21,3.12),
           (-1,4.73,0,3.74,3.97),(2,4.72,0,3.88,4.12),
           (5.4,4.91,0,3.67,3.94),(7.48,5.18,0,3.36,3.57),
           (9.4,5.53,0,3.04,3.14),(11.5,6.16,0,2.41,2.43),
           (14,7.06,0,2.09,1.91),(16.2,7.61,0,1.92,1.68),
           (17.83,7.75,0,1.25,1.32)],skin,40,8,grain=.021,skull=True)
    body=parts[0][0].reshape(-1,40,3)
    rgb=parts[0][2].reshape(body.shape)
    x,y,z=body.transpose(2,0,1)
    # With +X as the spine tangent and +Z as the sweep reference, the
    # first vertex of each ring lies on the ventral surface.
    dorsal=-np.cos(np.arange(40)*pi/20)
    bands=np.sin(x*1.32+1.43*np.sin(z*.68)+.38*y)
    rgb*=np.clip(1-.31*dorsal+.11*bands+.09*np.sin(4*x+y*3+z),.55,1.56)[:,:,None]
    neck=np.exp(-((x-13.06)/2.55)**2)
    fold=np.sin(3.25*x+1.4*y+.38*np.cos(2*y)+.34*z)
    # Two curved creases under the jaw blend into the throat sac.
    throat=np.exp(-((x-14.96)/1.84)**2)
    ventral=np.clip(-dorsal,0,1)
    z*=1+.039*neck*fold+.065*throat*np.sin(4.8*y-2.3*x)*ventral
    y-=throat*ventral**3*(.6+.11*np.cos(z*5.4))
    y-=np.clip(-dorsal,0,1)**2*neck*(.32+.094*fold)
    rgb*=1+(.082*neck*fold-.18*throat)[:,:,None]
    flank=np.exp(-((x+.6)/8.1)**2-((y-4.3)/.98)**2)
    z*=1+.031*flank*np.sin(y*5.14+.45*x)
    # Round the haunches and shoulder girdle into the upper limb roots.
    for at, high in [(-6.84,4.6),(9.4,5.3)]:
        z*=1+.072*np.exp(-((x-at)/1.68)**2-((y-high)/1.65)**2)
    # Let the rib cage narrow between the two girdles.
    z*=1-.085*np.exp(-((x+4.62)/1.7)**2)
    komodo_head()
    for side in [-1,1]:
        for fore in (False,True):
            komodo_limb(side,fore,skin)
    save('ElderKomodo')


def roc():
    rng.bit_generator.state = np.random.default_rng(713).bit_generator.state
    sweep([(-13, 7, 0, .5), (-8, 11, 0, 5), (-1, 16, 0, 8, 7),
           (4, 22, 0, 6), (6, 27, 0, 4.5)], '182238/506085', 18, 4)
    oval(7, 28, 0, 6, 5.1, 5, 'b5cee1', 18)
    sweep([(10, 28, 0, 2.7, 3.7), (14, 28, 0, 2.1, 2.4), (16, 27, 0, 1.2),
           (16, 24, 0, .1)], '@f2be5b/473021', 12, 3)
    for i in range(-5, 6):
        spike((-5, 13, i*.7), (-27+abs(i)*1.3, 5, i*2.6), 2.2, '182032/71809e', flat=1.4)
    for s in [-1, 1]:
        # Paired breast muscles and opposing hallux.
        sweep([(-4,11,2*s,1.3),(1,14,3.2*s,4,3.7),(4,18,3.1*s,4.6,3.5),
               (5,22,3*s,2.6),(4,24,2.2*s,.7)],'273354/526c92',14,3)
        sweep([(3,2,5*s,.96),(.3,1.7,5.8*s,.76),(-1,1.26,6*s,.53),
               (-1.5,.5,6*s,.29),(-1.1,.15,6*s,.06)],'ce8d44/121426',10)
        oval(10, 29, s*3.9, 1.26, 1, .67, dark)
        eye(10.54,28.9,4.58,s,'!ffae32')
        oval(13.32,28.77,s*2.43,.72,.4,.3,'@d7a249')
        oval(13.49,28.8,s*2.63,.46,.21,.17,'@261a19')
        sweep([(10,27,3.1*s,.08),(13,26.95,2.52*s,.18),
               (15.2,26.35,1.55*s,.13),(16,25.2,.68*s,.04)],'@311c1c',9)
        spike((12, 29.74, 3.56*s), (-1, 33, s*6), .92, 'edf5ff/8296bc')
        for j in range(7):
            spike((5, 28-j*1.3, s*3.5), (-5, 24-j*1.7, s*8), 2.1, 'deebfa/819abb')
        sweep([(1, 14, s*4, 3.8), (2, 9, s*4, 2.55), (0, 6, s*4, 1.4),
               (3, 2, s*5, 1.1)], '414258/d59a40', 11, 3)
        for j in range(6):
            for k in range(4):
                y = 23-1.7*j
                x = 9-.83*j-.36*k
                spike((x, y, s*(.9+1.4*k)), (x-1, y-4, s*(1.6+1.5*k)), 1.54,
                      '778fb0/c8d9e6' if j<2 else '303957/557194')
        for i in range(-1, 2):
            spike((3, 2, 5*s), (9-abs(i), .1, 5*s+i*3), 1.13, 'e8a63f/191621', (1, 1, 0))
        sweep([(0, 20, 4*s, 4, 6), (-3, 23, 16*s, 3, 6), (3, 26, 30*s, 2.4, 5),
               (-3, 30, 46*s, .5, 2)], '283451/6a80a6', 12, 4, axis=(1, 0, 0))
        # Layered primaries, secondaries and coverts with a pale rachis.
        for layer in range(3):
            for j in range(23):
                t = j/22
                z = 5+t*37
                x = -2+5*sin(t*pi)
                y = 20+t*10+layer*1.42
                start = A([x, y, z*s])
                tip = start+[-(24-8*t-layer*6), -7+12*t+layer, s*(4+17*t**4)*(1-.23*layer)]
                bend = A([1, 1, s*1.7])
                mid = (start+tip)/2+bend
                sweep([(*start, .82, 1.6), (*mid, .76, 2.5), (*tip, .06, .12)],
                      ['211e1b/544944','473c35/938774','796d63/d6c9b6'][layer], 7, 2, (0, 1, 0))
                if (j+layer)%3==0:
                    sweep([(*(start+[0,.8,0]), .13), (*(mid+[0,.88,0]), .22), (*tip, .025)],
                          '!8c8070', 5, 2, (0, 1, 0))
    save('Roc')


def serpent():
    # Make a standalone export byte-identical to the full pack.
    rng.bit_generator.state = np.random.default_rng(1808).bit_generator.state
    # 168 sculpt units along the coil plus 12 for the skull. The mouth faces +X.
    t = np.linspace(0, 1, 161)
    angle = 9.4*t
    r = 26-18*t
    path = np.c_[-r*np.sin(angle), 4+19*np.exp(-(t*10)**2)+.34*np.sin(3*angle)-3.45*np.clip((t-.75)*4,0,1), r*np.cos(angle)-26]
    path -= path[0]
    path *= 168/np.linalg.norm(np.diff(path, axis=0), axis=1).sum()
    radius = 4*np.minimum(1, (1-t)*4+.01)
    radius[:11] = np.linspace(2.35, 4, 11)
    assert np.isclose(np.linalg.norm(np.diff(path, axis=0), axis=1).sum()+12, 180)
    assert radius.max()*2 == 8
    sweep(np.c_[path, radius], '183c4d/16606a', 20, 1, (0, 1, 0), 0)
    # Flatten the belly inside the 8-unit envelope, retaining the axial path.
    rings = parts[0][0].reshape(-1,20,3)
    axial = unit(np.gradient(path,axis=0))
    dorsal = unit(np.cross(axial,unit(np.cross([0,1,0],axial))))
    radial = rings-path[:,None,:]
    height = (radial*dorsal[:,None,:]).sum(2)/radius[:,None]
    radial *= (1-.094*np.maximum(-height,0)**6-.044*np.maximum(height,0)**20)[:,:,None]
    rings[:] = path[:,None,:]+radial
    assert np.max(np.linalg.norm(radial,axis=2)) <= 4.00001
    # Pigment follows arc length, so the patterned saddles remain attached
    # to the moving spine at every LOD. Keep the pale belly unpatterned.
    arc = np.r_[0,np.cumsum(np.linalg.norm(np.diff(path,axis=0),axis=1))][:,None]
    h = height
    phase = arc*.58 + .41*np.sin(arc*.23) + 2.9*(1-h)+.27*np.sin(arc*1.6+4*h)
    mask = np.clip((np.cos(phase)+.26)*2.3,0,1)
    edge = np.exp(-((np.cos(phase)+.30)*3.4)**2)
    belly = np.clip((-h-.36)*3.1,0,1)
    jade = np.array([.049,.263,.236])
    deep = np.array([.014,.063,.084])
    coat = jade+(deep-jade)*mask[:,:,None]
    coat += edge[:,:,None]*[.077,.115,.033]
    coat *= (1-.28*np.maximum(h,0)[:,:,None])
    paint = parts[0][2].reshape(rings.shape)
    # Irregular flank ocelli and wider, transverse belly scutes.
    spots = np.exp(-10*(h-.19)**2)*np.maximum(0,np.cos(1.9*phase+h))**2
    coat += spots[:,:,None]*[.12,.19,.11]
    ventral = 1-.17*np.maximum(0,np.cos(arc*2.5))**3
    paint[:] = coat*(1-belly[:,:,None])+(belly*ventral)[:,:,None]*[.43,.59,.46]
    serpent_head(5, 0, 1)
    # Small lateral pigment spots, recessed in the hide. Preserve the dark
    # water affinity without a saw-toothed silhouette.
    side = unit(np.cross([0,1,0],axial))
    for j in range(6,146,5):
        for sign in [-1,1]:
            out = side[j]*sign*.95106+dorsal[j]*.30902
            p = path[j]+out*radius[j]*.973
            r = radius[j]*.044
            sweep([(*(p-axial[j]*r*1.9),.03),(*p,r),(*(p+axial[j]*r*1.9),.03)],
                  '!166470/23beaa',6,1,grain=0)
    save('WorldSerpent')


if __name__ == '__main__':
    mammal(upright=True)
    mammal()
    mammal(wolf=True)
    komodo()
    roc()
    serpent()
