"""Refine the authored Rust Hound without changing its skin or clip layout."""
import json
from pathlib import Path
import struct
import sys
import numpy as np


def normalize(v):
    return v / np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-10)


def refine(source, destination, target):
    src = source.read_bytes()
    length = struct.unpack_from('<I', src, 12)[0]
    doc = json.loads(src[20:20+length])
    data = src[28+length:]
    mesh = doc['meshes'][0]['primitives'][0]
    fields = dict(mesh['attributes'], indices=mesh['indices'])
    arrays = {}
    for key, index in fields.items():
        acc = doc['accessors'][index]
        buf = doc['bufferViews'][acc['bufferView']]
        dtype = {5123:'<u2', 5126:'<f4'}[acc['componentType']]
        arrays[key] = np.frombuffer(data, dtype, buf['byteLength']//np.dtype(dtype).itemsize,
                                    buf['byteOffset']).reshape(acc['count'], -1)
    faces = arrays.pop('indices').reshape(-1,3).astype(int)
    assert len(faces)==10196, 'Supply the original 10,196-triangle RustHound.glb'

    # Bisect the original mesh, then prioritize the longest interior edges.
    # Insert each midpoint only once, including across adjacent triangles.
    for iteration in range(2):
        edges, occurrences = np.unique(np.sort(np.vstack([faces[:,[j,(j+1)%3]]
                                             for j in range(3)])),axis=0,return_counts=True)
        pos, normals = arrays['POSITION'], arrays['NORMAL']
        if iteration:
            edges = edges[occurrences==2]
            distance = np.linalg.norm(pos[edges[:,0]]-pos[edges[:,1]],axis=1)
            edges = edges[np.argsort(-distance,kind='stable')[:(target-len(faces))//2]]
        mid = {tuple(edge): len(pos)+i for i,edge in enumerate(edges)}
        triangles = []
        for a,b,c in faces:
            # Work on subfaces so adjacent split edges share a conforming fan.
            items = [(a,b,c)]
            for u,v in ((a,b),(b,c),(c,a)):
                k = mid.get((min(u,v),max(u,v)))
                if k is None:
                    continue
                for i,face in enumerate(items):
                    if u in face and v in face:
                        w = face[(face.index(v)+1)%3]
                        items[i] = (u,k,w)
                        items.append((k,v,w))
                        break
            triangles.extend(items)
        faces = np.array(triangles)
        left,right = edges.T
        values = {k:(v[left]+v[right])*.5 for k,v in arrays.items()}
        # Tangent-plane projection rounds continuous contours. Keep all
        # boundary/seam edges linear to protect the separate UV islands.
        delta = pos[right]-pos[left]
        correction = sum(n*(delta*n).sum(1,keepdims=True)*sign
                         for n,sign in ((normals[left],-1),(normals[right],1)))
        if not iteration:
            correction[occurrences!=2] = 0
        values['POSITION'] += correction*.105
        values['NORMAL'] = normalize(values['NORMAL'])
        tangent = values['TANGENT']
        tangent[:,:3] = normalize(tangent[:,:3])
        tangent[:,3] = arrays['TANGENT'][left,3]
        # Combine repeated joints before retaining the four strongest.
        joints = arrays['JOINTS_0'][edges].reshape(-1,8)
        weights = arrays['WEIGHTS_0'][edges].reshape(-1,8)
        for i in range(7):
            for j in range(i+1,8):
                same = joints[:,i]==joints[:,j]
                weights[same,i] += weights[same,j]
                weights[same,j] = 0
        top = np.argsort(-weights,axis=1,kind='stable')[:,:4]
        values['JOINTS_0'] = np.take_along_axis(joints,top,axis=1)
        weights = np.take_along_axis(weights,top,axis=1)
        values['WEIGHTS_0'] = weights/weights.sum(1,keepdims=True)
        arrays = {key:np.vstack([v,values[key]]) for key,v in arrays.items()}
    assert len(faces)==target and faces.max()<65536
    arrays['indices'] = faces.reshape(-1,1).astype('<u2')
    # Repack the original, tightly packed buffer views. Clip data stays intact.
    replacements = {}
    for key,index in fields.items():
        acc = doc['accessors'][index]
        v = arrays[key]
        assert np.isfinite(v).all()
        acc.update(count=len(v),min=v.min(0).tolist(),max=v.max(0).tolist())
        replacements[acc['bufferView']] = v.tobytes()
    binary = bytearray()
    for i,view in enumerate(doc['bufferViews']):
        start = view['byteOffset']
        raw = replacements.get(i,data[start:start+view['byteLength']])
        view.update(byteOffset=len(binary),byteLength=len(raw))
        binary.extend(raw)
        binary.extend(bytes(-len(binary)%4))
    doc['buffers'][0]['byteLength'] = len(binary)
    meta = json.dumps(doc,separators=(',',':')).encode()
    meta += b' '*(-len(meta)%4)
    destination.write_bytes(struct.pack('<4sIII4s',b'glTF',2,28+len(meta)+len(binary),len(meta),b'JSON')
                            +meta+struct.pack('<I4s',len(binary),b'BIN\0')+binary)


if __name__=='__main__':
    project = Path(__file__).resolve().parents[1]/'godot/next'
    cap = json.loads((project/'scripts/mesh_budgets.json').read_text())['triangles']['medium'][0]
    refine(Path(sys.argv[1]),project/'modules/actor-motion/RustHound.glb',cap)
