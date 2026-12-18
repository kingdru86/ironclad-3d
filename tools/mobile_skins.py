"""Rebuild the horse and hound from their 75-joint masters (commit f677563).
Pass a directory with BayHorse.glb and RustHound.glb to preserve the masters.
Only leaf subtrees are removed. Surviving rest matrices and clips stay in place.
"""
import json
import struct
import sys
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parents[1]/'godot/next/modules'


def read(path):
    with path.open('rb') as f:
        header = f.read(20)
        assert header[:4] == b'glTF'
        doc = json.loads(f.read(struct.unpack_from('<I', header, 12)[0]))
        n, tag = struct.unpack('<I4s', f.read(8))
        assert tag == b'BIN\0'
        return doc, bytearray(f.read(n))


def write(path, doc, blob):
    doc['buffers'][0]['byteLength'] = len(blob)
    meta = json.dumps(doc, separators=(',', ':')).encode()
    meta += b' '*(-len(meta)%4)
    with path.open('wb') as f:
        f.write(struct.pack('<4sIII4s', b'glTF', 2, 28+len(meta)+len(blob), len(meta), b'JSON'))
        f.write(meta)
        f.write(struct.pack('<I4s',len(blob),b'BIN\0'))
        f.write(blob)


def array(doc, blob, idx):
    a = doc['accessors'][idx]
    v = doc['bufferViews'][a['bufferView']]
    cols = dict(SCALAR=1,VEC2=2,VEC3=3,VEC4=4,MAT4=16)[a['type']]
    dtype = {5123:'<u2',5126:'<f4',5125:'<u4'}[a['componentType']]
    stride = cols*np.dtype(dtype).itemsize
    assert v.get('byteStride',stride) == stride
    return np.ndarray((a['count'],cols),dtype,blob,v['byteOffset']+a.get('byteOffset',0))


def reduce_skin(src, dst, horse):
    doc, blob = read(src)
    nodes = doc['nodes']
    skin = doc['skins'][0]
    joints = skin['joints']
    assert len(joints)==75
    def keep(name):
        if name.startswith('Tail'):
            return int(name[4:]) < (2 if horse else 5)
        if horse:
            return not name.startswith('Mane')
        return 'PawToe' not in name and not name.startswith(('Ridge','Tip'))
    parents = {child:i for i,n in enumerate(nodes) for child in n.get('children',[])}
    kept = [i for i in joints if keep(nodes[i]['name'])]
    assert len(kept)==45
    def driver(i):
        while i not in kept:
            i = parents[i]
        return kept.index(i)
    indices = array(doc,blob,2)
    indices[:] = np.array([driver(i) for i in joints])[indices]
    doc['accessors'][2].update(min=indices.min(0).tolist(),max=indices.max(0).tolist())
    bind = array(doc,blob,skin['inverseBindMatrices'])
    bind[:len(kept)] = bind[[joints.index(i) for i in kept]]
    doc['accessors'][skin['inverseBindMatrices']]['count'] = len(kept)
    ids = [i for i in range(len(nodes)) if i not in joints or i in kept]
    mapping = {old:new for new,old in enumerate(ids)}
    doc['nodes'] = [nodes[i] for i in ids]
    for i in ids:
        assert i not in parents or parents[i] in mapping
        children = [mapping[j] for j in nodes[i].pop('children',[]) if j in mapping]
        if children:
            nodes[i]['children'] = children
    for scene in doc['scenes']:
        scene['nodes'] = [mapping[i] for i in scene['nodes']]
    skin.update(joints=[mapping[i] for i in kept],skeleton=mapping[skin['skeleton']])
    for clip in doc['animations']:
        channels = [c for c in clip['channels'] if c['target']['node'] in mapping]
        samplers = [clip['samplers'][c['sampler']] for c in channels]
        for j,c in enumerate(channels):
            c['sampler'] = j
            c['target']['node'] = mapping[c['target']['node']]
        clip.update(channels=channels,samplers=samplers)
        assert channels
    write(dst,doc,blob)


if __name__ == '__main__':
    for folder, name in [('foundry-west','BayHorse'), ('actor-motion','RustHound')]:
        filename = name+'.glb'
        reduce_skin(Path(sys.argv[1])/filename,ROOT/folder/filename,name=='BayHorse')
