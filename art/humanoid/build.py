"""Offline, metre-scale Ironclad humanoid study. Run with Python, NumPy and Pillow."""

import json
import struct
from pathlib import Path

import numpy as np
from PIL import Image


def write(path, data, blob):
    for mesh in data["meshes"]:
        for prim in mesh["primitives"]:
            for group in [prim["attributes"]] + prim.get("targets", []):
                for idx in group.values():
                    data["bufferViews"][data["accessors"][idx]["bufferView"]]["target"] = 34962
            data["bufferViews"][data["accessors"][prim["indices"]]["bufferView"]]["target"] = 34963
    data["buffers"][0]["byteLength"] = len(blob)
    manifest = json.dumps(data, separators=(",", ":")).encode()
    manifest += b" " * (-len(manifest) % 4)
    header = struct.pack(
        "<4sIII4s", b"glTF", 2, 28 + len(manifest) + len(blob), len(manifest), b"JSON"
    )
    path.write_bytes(header + manifest + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


OUT = Path(__file__).resolve().parent
MORPHS = ["morph_gaunt", "morph_bloated", "morph_hunched", "morph_jaw_trauma"]
doc = dict(
    asset=dict(version="2.0", generator="Ironclad humanoid 1"),
    scene=0,
    scenes=[dict(nodes=[])],
    nodes=[],
    meshes=[],
    animations=[],
    materials=[],
    buffers=[{}],
    bufferViews=[],
    accessors=[],
    textures=[],
    images=[],
)
binary = bytearray()


def attribute(values, kind="VEC3", code=5126):
    data = np.asarray(values, dtype={5126: "<f4", 5123: "<u2"}[code])
    view = dict(buffer=0, byteOffset=len(binary), byteLength=data.nbytes)
    doc["bufferViews"].append(view)
    binary.extend(data.tobytes())
    binary.extend(bytes(-len(binary) % 4))
    a = dict(bufferView=len(doc["bufferViews"]) - 1, componentType=code, count=len(data), type=kind)
    if kind in ("SCALAR", "VEC3"):
        a.update(
            min=data.reshape(len(data), -1).min(0).tolist(),
            max=data.reshape(len(data), -1).max(0).tolist(),
        )
    doc["accessors"].append(a)
    return len(doc["accessors"]) - 1


def texture(name, pixels):
    path = OUT / (name + ".png")
    Image.fromarray((np.clip(pixels, 0, 1) * 255).round().astype("uint8")).save(path)
    if name == "trauma_mask":
        return
    data = path.read_bytes()
    doc["bufferViews"].append(dict(buffer=0, byteOffset=len(binary), byteLength=len(data)))
    binary.extend(data)
    binary.extend(bytes(-len(binary) % 4))
    doc["images"].append(
        dict(name=name, bufferView=len(doc["bufferViews"]) - 1, mimeType="image/png")
    )
    doc["textures"].append(dict(source=len(doc["images"]) - 1))


def textiles():
    n = 512
    y, x = np.mgrid[:n, :n] / n
    rng = np.random.default_rng(793)

    def noise(size):
        field = Image.fromarray(rng.normal(size=(size, size)).astype("f"))
        return np.asarray(field.resize((n, n), Image.Resampling.BICUBIC))

    grain = noise(160)
    dirt = noise(7) * 0.46 + noise(22) * 0.28 + grain * 0.14
    bruise = np.maximum(0, noise(7) * 0.41 - 0.25 + grain * 0.037)
    cut = np.zeros_like(x)
    dried = np.zeros_like(x)
    for _ in range(13):
        u, v = rng.uniform(0.08, 0.92, 2)
        dx, dy = x - u, y - v
        a = rng.uniform(-1.2, 1.2)
        r = dx * np.cos(a) + dy * np.sin(a)
        t = dy * np.cos(a) - dx * np.sin(a) + 0.002 * np.sin(105 * r) + grain * 0.001
        cut = np.maximum(cut, np.exp(-((r / 0.043) ** 4) - (t / 0.003) ** 2))
        dried = np.maximum(dried, np.exp(-((r / 0.052) ** 4) - ((t - 0.01) / 0.012) ** 2))
    texture(
        "trauma_mask", np.dstack([cut, dried * (0.71 + 0.24 * dirt), bruise, 0.42 + 0.52 * dirt])
    )
    grain = grain[::2, ::2]
    texture("skin_orm", np.dstack([0.965 + 0.024 * grain, 0.73 + 0.064 * grain, 0.0 * grain]))
    grain = noise(160)
    edge = 0.965 - 0.016 * noise(11) - 0.016 * grain - 0.065 * np.maximum(0, np.cos(x * 81)) ** 9
    wear = (y < edge) & ((noise(26) + grain * 0.18 < 1.49) | (y < 0.48))
    textile = 0.91 + 0.044 * grain + 0.032 * np.cos(706 * x) * np.cos(611 * y)
    texture("cloth_wear", np.dstack([textile, textile, textile, wear])[::2, ::2])
    doc["materials"] = [
        dict(
            name="Base",
            pbrMetallicRoughness=dict(metallicRoughnessTexture=dict(index=0), metallicFactor=0),
            occlusionTexture=dict(index=0),
        ),
        dict(
            name="Workwear",
            pbrMetallicRoughness=dict(
                baseColorTexture=dict(index=1), metallicFactor=0, roughnessFactor=0.86
            ),
            alphaMode="MASK",
            alphaCutoff=0.5,
            doubleSided=True,
        ),
        dict(
            name="Section",
            pbrMetallicRoughness=dict(metallicFactor=0, roughnessFactor=0.82),
            doubleSided=True,
        ),
    ]


joints = {}
centers = {}
parents = {}
cuts = []
SIDES = [("L", -1), ("R", 1)]
# Each section is (height, centre x, centre z, horizontal and sagittal radii).
ARM = [
    (1.449, 0.175, 0, 0.022, 0.026),
    (1.424, 0.19, 0, 0.063, 0.071),
    (1.389, 0.202, 0, 0.076, 0.086),
    (1.35, 0.218, 0, 0.069, 0.074),
    (1.299, 0.241, -0.004, 0.058, 0.067),
    (1.266, 0.248, -0.004, 0.054, 0.062),
    (1.21, 0.254, 0, 0.05, 0.058),
    (1.166, 0.26, 0.008, 0.044, 0.046),
    (1.14, 0.264, 0.011, 0.044, 0.043),
    (1.119, 0.266, 0.009, 0.045, 0.045),
    (1.083, 0.27, -0.002, 0.051, 0.055),
    (1.039, 0.276, -0.013, 0.047, 0.051),
    (0.994, 0.28, -0.027, 0.04, 0.045),
    (0.943, 0.282, -0.04, 0.033, 0.035),
    (0.907, 0.283, -0.054, 0.031, 0.031),
    (0.884, 0.283, -0.058, 0.031, 0.031),
]
LEG = [
    (1.00, 0.084, 0.012, 0.068, 0.079),
    (0.95, 0.092, 0.01, 0.091, 0.109),
    (0.884, 0.095, 0.007, 0.099, 0.115),
    (0.829, 0.1, 0.002, 0.099, 0.113),
    (0.766, 0.102, -0.005, 0.094, 0.11),
    (0.702, 0.103, -0.009, 0.087, 0.098),
    (0.644, 0.105, -0.015, 0.076, 0.091),
    (0.582, 0.106, -0.019, 0.065, 0.077),
    (0.541, 0.106, -0.022, 0.063, 0.072),
    (0.507, 0.106, -0.022, 0.064, 0.069),
    (0.48, 0.106, -0.017, 0.059, 0.062),
    (0.449, 0.107, -0.008, 0.06, 0.063),
    (0.402, 0.108, 0.01, 0.065, 0.077),
    (0.349, 0.108, 0.022, 0.064, 0.078),
    (0.291, 0.109, 0.024, 0.057, 0.064),
    (0.23, 0.11, 0.018, 0.046, 0.052),
    (0.165, 0.11, 0.008, 0.041, 0.045),
    (0.122, 0.11, 0, 0.042, 0.043),
    (0.097, 0.11, 0, 0.043, 0.044),
]


def bone(name, parent, xyz):
    index = len(joints)
    joints[name] = index
    centers[name] = np.array(xyz, float)
    parents[name] = parent
    doc["nodes"].append(
        dict(name=name, translation=(centers[name] - centers.get(parent, 0)).tolist())
    )
    if parent:
        doc["nodes"][joints[parent]].setdefault("children", []).append(index)
    else:
        doc["scenes"][0]["nodes"].append(index)


def skeleton():
    last = None
    for name, y, z in [
        ("Root", 0, 0),
        ("Pelvis", 0.94, 0),
        ("Spine", 1.05, 0),
        ("Chest", 1.226, 0),
        ("Thorax", 1.37, 0),
        ("Neck", 1.485, 0),
        ("Head", 1.625, -0.008),
    ]:
        bone(name, last, [0, y, z])
        last = name
    bone("Jaw", "Head", [0, 1.636, -0.024])
    for side, s in SIDES:
        bone("Eye_" + side, "Head", [s * 0.032, 1.676, -0.095])
        last = "Thorax"
        for key, index in [
            ("Clavicle", None),
            ("Arm", 2),
            ("Elbow", 8),
            ("forearm_twist", 12),
            ("Hand", 15),
        ]:
            y, x, z = (1.398, 0.058, 0) if index is None else ARM[index][:3]
            name = key + "_" + side
            bone(name, last, [s * x, y, z])
            last = name
        for i in range(5):
            last = "Hand_" + side
            for k in range(3):
                name = f"Finger{i}_{k}_{side}"
                bone(name, last, finger(side, i, k))
                last = name
        last = "Pelvis"
        for key, pivot in [
            ("Thigh", (0.095, 0.94, 0)),
            ("Knee", (0.106, 0.507, -0.022)),
            ("calf_twist", (0.109, 0.291, 0.024)),
            ("Ankle", (0.11, 0.097, 0)),
            ("Ball", (0.11, 0.042, -0.118)),
            ("Toe", (0.11, 0.038, -0.176)),
        ]:
            name = key + "_" + side
            x, y, z = pivot
            bone(name, last, [x * s, y, z])
            last = name
    bind = np.tile(np.eye(4), (len(joints), 1, 1))
    bind[:, 3, :3] = -np.array(list(centers.values()))
    doc["skins"] = [
        dict(
            name="Humanoid",
            skeleton=0,
            joints=list(range(len(joints))),
            inverseBindMatrices=attribute(bind.reshape(-1, 16), "MAT4"),
        )
    ]


def finger(side, i, k):
    s = -1 if side == "L" else 1
    if i == 0:
        return [s * (0.277 - 0.01 * k), 0.851 - 0.022 * k, -0.09 - 0.011 * k]
    length = [0, 0.076, 0.084, 0.079, 0.065][i]
    return [
        s * (0.282 - 0.003 * k * k),
        0.808 - length * k / 3,
        -0.066 + (i - 2.5) * 0.021 + 0.003 * k,
    ]


def tint(c):
    return (np.array(list(bytes.fromhex(c))) / 255) ** 2.2


class Surface:
    def __init__(self):
        self.points = []
        self.quads = []
        self.uv = []
        self.color = []
        self.groups = []
        self.tags = []

    def loft(self, sections, color, driver, n=20, tag=(0, 0), sculpt=None, closed=True):
        # Quad strips plus quad fans on the end rings. Duplicate only UV seams.
        assert n % 2 == 0
        rows = sorted(sections)
        start = len(self.points)
        if not hasattr(self, "islands"):
            self.islands = []
        self.islands.append(start)
        for j, (y, x, z, w, d) in enumerate(rows):
            for i in range(n + 1):
                u = i / n
                a = u * np.pi * 2
                p = np.array([x + w * np.cos(a), y, z + d * np.sin(a)])
                if sculpt:
                    sculpt(p, a)
                self.points.append(p)
                self.color.append(tint(color) if isinstance(color, str) else color(j, a))
                self.groups.append(driver if isinstance(driver, str) else driver(y))
                self.uv.append((u, 1 - j / (len(rows) - 1)))
                self.tags.append(tag)
            if j:
                for i in range(n):
                    k = start + (j - 1) * (n + 1) + i
                    self.quads.append([k, k + n + 1, k + n + 2, k + 1])
        if closed:
            for top, index in [(False, start), (True, start + (len(rows) - 1) * (n + 1))]:
                if closed == "top" and not top or closed == "bottom" and top:
                    continue
                c = len(self.points)
                self.points.append(np.mean(self.points[index : index + n], axis=0))
                self.uv.append((0.5, 0.5))
                self.groups.append(self.groups[index])
                self.tags.append(tag)
                self.color.append(self.color[index])
                for i in range(0, n, 2):
                    q = [index + i, index + i + 1, index + i + 2, c]
                    self.quads.append(q[::-1] if top else q)

    def oval(self, center, radii, col, driver, n=12, m=6, tag=(0, 0), tilt=0):
        x, y, z = center
        a, b, c = radii
        rows = [
            (y + b * np.sin(t), x + a * tilt * np.sin(t), z, a * np.cos(t), c * np.cos(t))
            for t in np.linspace(-1.46, 1.46, m)
        ]
        self.loft(rows, col, driver, n, tag)

    def emit(self, name, material, skinned=True, parent=None, offset=None):
        pos = np.array(self.points)
        assert len(pos) < 65536
        faces = np.asarray(self.quads)[:, [0, 1, 2, 0, 2, 3]].reshape(-1, 3)
        a, b, c = pos[faces].transpose(1, 0, 2)
        norms = np.zeros_like(pos)
        for col in faces.T:
            np.add.at(norms, col, np.cross(b - a, c - a))
        _, idx = np.unique(pos.round(6), axis=0, return_inverse=True)
        idx = idx.ravel()
        merged = np.zeros_like(norms)
        np.add.at(merged, idx, norms)
        norms = merged[idx]
        norms /= np.maximum(1e-10, np.linalg.norm(norms, axis=1, keepdims=True))
        if name == "Body":
            # Pack each closed or ring-bounded piece separately, without mirrored UVs.
            # Two strips for garment wear remain independent of this body atlas.
            regions = []
            for start, end in zip(self.islands, self.islands[1:] + [len(pos)]):
                span = np.ptp(pos[start:end], axis=0)
                regions.append((np.prod(np.sort(span)[1:]), start, end))
            # Largest 16 patches get 3x3 tiles in a 16x16 grid.
            tiles = [(i % 4 * 3, i // 4 * 3, 3) for i in range(16)]
            tiles.extend((x, y, 1) for y in range(16) for x in range(16) if x >= 12 or y >= 12)
            assert len(regions) <= len(tiles)
            for (_, first, end), (x, y, size) in zip(sorted(regions, reverse=True), tiles):
                for j in range(first, end):
                    u, v = self.uv[j]
                    self.uv[j] = (
                        (x + 0.07 + u * (size - 0.14)) / 16,
                        (y + 0.07 + v * (size - 0.14)) / 16,
                    )
        attrs = dict(
            POSITION=attribute(pos),
            NORMAL=attribute(norms),
            COLOR_0=attribute(self.color),
            TEXCOORD_0=attribute(self.uv, "VEC2"),
        )
        if skinned:
            js = np.zeros((len(pos), 4), int)
            ws = np.zeros((len(pos), 4))
            for i, group in enumerate(self.groups):
                weights = {group: 1.0} if isinstance(group, str) else group
                weights = {key: w for key, w in weights.items() if w > 0}
                for k, (joint, w) in enumerate(weights.items()):
                    js[i, k], ws[i, k] = joints[joint], w
            attrs.update(
                JOINTS_0=attribute(js, "VEC4", 5123),
                WEIGHTS_0=attribute(ws, "VEC4"),
                TEXCOORD_1=attribute(np.array(self.tags) / 4, "VEC2"),
            )
        primitive = dict(
            attributes=attrs, indices=attribute(faces.flatten(), "SCALAR", 5123), material=material
        )
        mesh = dict(name=name, primitives=[primitive])
        if skinned:
            primitive["targets"] = [
                dict(POSITION=attribute(delta)) for delta in shapes(pos, self.tags)
            ]
            mesh.update(weights=[0.0] * 4, extras=dict(targetNames=MORPHS))
        node = dict(name=name, mesh=len(doc["meshes"]))
        if skinned:
            node["skin"] = 0
        if parent:
            node["translation"] = (offset - centers[parent]).tolist()
            node["extras"] = dict(default_visible=False)
            doc["nodes"][joints[parent]].setdefault("children", []).append(len(doc["nodes"]))
        else:
            doc["scenes"][0]["nodes"].append(len(doc["nodes"]))
        doc["nodes"].append(node)
        doc["meshes"].append(mesh)
        print(name, len(faces))


def shapes(pos, tags):
    x, y, z = pos.T
    center = np.array(tags)[:, 0] == 0
    torso = center & (y > 0.94) & (y < 1.47)
    cheek = np.exp(-(((y - 1.648) / 0.034) ** 2)) * (y > 1.609) * (z < -0.038)
    waist = np.exp(-(((y - 1.145) / 0.129) ** 2)) * torso
    jaw = (
        np.clip((1.666 - y) / 0.075, 0, 1)
        * np.clip((-z - 0.058) / 0.045, 0, 1)
        * np.clip((y - 1.533) / 0.027, 0, 1)
    )
    zero = 0 * x
    h = np.clip((y - 1.15) / 0.47, 0, 1)
    h *= np.where(center, 1.0, np.clip((y - 1.30) / 0.10, 0, 1))
    yield np.c_[-x * (0.15 * waist + 0.086 * cheek), zero, -z * 0.18 * waist]
    yield np.c_[x * 0.116 * waist, zero, -0.052 * waist * np.clip(-z / 0.087, 0, 1)]
    yield np.c_[zero, -0.055 * h * h, -0.125 * h * h]
    yield np.c_[0.016 * jaw, -0.019 * jaw * (1 + 0.45 * np.tanh(x * 43)), 0.003 * jaw]


def blend(stops):
    stops = sorted(stops)

    def weight(y):
        if y <= stops[0][0]:
            return stops[0][1]
        for (a, p), (b, q) in zip(stops, stops[1:]):
            if y <= b:
                if p == q:
                    return p
                t = (y - a) / (b - a)
                return {p: 1 - t, q: t}
        return stops[-1][1]

    return weight


def profile(rows):
    return [(y, 0, z, w, d) for y, w, d, z in rows]


SKIN = "ae7353"
HAIR = "352a27"
PANTS = "4b463f"
BOOT = "423329"
SHIRT = "465e61"
body = Surface()
coat = Surface()
pants = Surface()


def trunk():
    spine = blend([(0.96, "Pelvis"), (1.08, "Spine"), (1.245, "Chest"), (1.39, "Thorax")])
    rows = profile(
        [
            (0.875, 0.109, 0.075, 0.015),
            (0.91, 0.16, 0.116, 0.02),
            (0.97, 0.171, 0.121, 0.016),
            (1.015, 0.161, 0.105, 0.004),
            (1.07, 0.147, 0.099, 0),
            (1.13, 0.151, 0.103, -0.004),
            (1.2, 0.168, 0.111, -0.003),
            (1.255, 0.184, 0.12, -0.005),
            (1.316, 0.192, 0.123, -0.009),
            (1.36, 0.195, 0.111, -0.002),
            (1.403, 0.201, 0.091, 0),
            (1.436, 0.173, 0.088, 0.005),
            (1.462, 0.115, 0.080, 0.006),
            (1.492, 0.065, 0.066, 0.006),
        ]
    )
    body.loft(rows, lambda j, a: tint(PANTS if j < 4 else "786f5d"), spine, 36)
    coat.loft(
        [(y, x, z, w + 0.008, d + 0.009) for y, x, z, w, d in rows[3:]],
        SHIRT,
        spine,
        36,
        closed=False,
    )
    # Placket, rolled collar and fasteners.
    coat.loft(
        [(y, 0, z - d - 0.009, 0.014, 0.0035) for y, x, z, w, d in rows[4:-1]], "394d50", spine, 8
    )
    for y, x, z, w, d in rows[5:-1:2]:
        body.oval((0, y, z - d - 0.013), (0.005, 0.005, 0.003), "af9667", spine, 8, 4)

    def collar(p, a):
        p[1] += 0.008 * np.sin(a)

    coat.loft(
        profile(
            [
                (1.451, 0.108, 0.089, 0.005),
                (1.486, 0.089, 0.085, 0.003),
                (1.509, 0.070, 0.074, 0.002),
            ]
        ),
        "34484a",
        "Thorax",
        24,
        sculpt=collar,
        closed=False,
    )
    # Reinforced work pockets on the removable shirt.
    for side, s in SIDES:
        pocket = [
            (1.195, 0.023, -0.106),
            (1.212, 0.042, -0.107),
            (1.268, 0.042, -0.116),
            (1.274, 0.045, -0.12),
            (1.29, 0.045, -0.119),
        ]

        def wrap(p, a):
            p[2] += (abs(p[0]) - 0.088) * 0.37

        coat.loft(
            [(y, s * 0.088, z, w, 0.006) for y, w, z in pocket],
            lambda j, a: tint("40595c" if j < 3 else "354c4f"),
            spine,
            16,
            sculpt=wrap,
        )
    body.loft(
        profile(
            [
                (0.992, 0.174, 0.125, 0.008),
                (1.0, 0.176, 0.125, 0.008),
                (1.041, 0.169, 0.119, 0.003),
                (1.046, 0.166, 0.116, 0.003),
            ]
        ),
        BOOT,
        "Pelvis",
        32,
    )
    body.loft(
        profile(
            [
                (1.0, 0.035, 0.01, -0.117),
                (1.004, 0.04, 0.013, -0.117),
                (1.035, 0.04, 0.013, -0.117),
                (1.039, 0.035, 0.01, -0.117),
            ]
        ),
        "a18a64",
        "Pelvis",
        12,
    )


def face():
    # Anatomical sections in mm. Each row gives the height at the lips,
    # lateral radius, front and rear Z, and lift at the side of the jaw.
    # Run a single surface from the shirt through the throat to the skull.
    rings = [
        (1443, 87, -72, 79, 0),
        (1470, 76, -68, 78, 1),
        (1495, 65, -62, 75, 4),
        (1517, 59, -62, 70, 4),
        (1534, 57, -67, 66, 5),
        (1545, 56, -72, 64, 8),
        (1551, 56, -83, 63, 11),
        (1552, 58, -100, 62, 16),
        (1555, 61, -112, 62, 22),
        (1561, 63, -117, 62, 22),
        (1570, 66, -118, 64, 20),
        (1580, 68, -116, 66, 17),
        (1587, 69, -113, 69, 15),
        (1592, 69, -115, 71, 13),
        (1597, 70, -118, 73, 11),
        (1600, 70, -119, 74, 10),
        (1602, 70, -118, 75, 9),
        (1604, 70, -120, 76, 8),
        (1608, 70, -119, 77, 7),
        (1612, 70, -116, 78, 6),
        (1619, 71, -115, 79, 4),
        (1625, 71, -115, 80, 3),
        (1629, 72, -114, 81, 2),
        (1633, 73, -114, 82, 1),
        (1638, 74, -113, 83, 0),
        (1643, 75, -113, 84, 0),
        (1650, 77, -112, 85, 0),
        (1658, 78, -111, 86, 0),
        (1665, 78, -111, 87, 0),
        (1671, 77, -110, 88, 0),
        (1677, 76, -109, 88, 0),
        (1683, 76, -110, 88, 0),
        (1689, 76, -113, 88, 0),
        (1695, 77, -115, 88, 0),
        (1703, 78, -114, 87, 0),
        (1714, 79, -112, 85, 0),
        (1728, 80, -108, 82, 0),
        (1741, 79, -102, 78, 0),
        (1754, 76, -94, 72, 0),
        (1766, 70, -85, 64, 0),
        (1778, 62, -73, 54, 0),
        (1788, 48, -58, 41, 0),
        (1795, 32, -42, 27, 0),
        (1799, 15, -26, 9, 0),
        (1800, 6, -17, -2, 0),
    ]
    n = 44
    first = len(body.points)
    body.loft(
        profile(
            [
                (y / 1000, w / 1000, (back - front) / 2000, (back + front) / 2000)
                for y, w, front, back, lift in rings
            ]
        ),
        SKIN,
        "Head",
        n,
    )
    neck = blend([(1.44, "Thorax"), (1.51, "Neck"), (1.602, "Head")])

    def g(x, scale):
        return np.exp(-((x / scale) ** 2))

    def ramp(t):
        t = np.clip(t, 0, 1)
        return t * t * (3 - 2 * t)

    def mix(a, b, r):
        return (1 - r) * a + r * b

    for j, (y, w, front, back, lift) in enumerate(rings):
        for i in range(n + 1):
            index = first + j * (n + 1) + i
            a = i * 2 * np.pi / n
            # More samples across the eyes, mouth and nose than the occiput.
            a -= 0.59 * np.cos(a)
            f = -np.sin(a)
            x = w * np.cos(a)
            u = abs(x)
            h = y + lift * (1 - max(f, 0) ** 3)
            z = (back + front - (back - front) * f) * 0.5
            # Suppress lip detail outside the mouth, smoothing the cheek plane.
            if 1580 <= y <= 1619:
                z += (front * -1 - 116) * ramp((u - 18) / 14) * (0.5 + 0.5 * f) * g(y - 1602, 14)
            col = tint(SKIN)
            if y < 1561:
                # Oblique paired sternocleidomastoids and laryngeal prominence.
                ridge = g(f - (0.86 - 0.006 * (y - 1480)), 0.18) * g(y - 1522, 54)
                x *= 1 + 0.065 * ridge
                z -= 3 * ridge + 4.1 * g(u, 12) * g(y - 1529, 10) * max(f, 0)
            if f > 0 and y >= 1551:
                # Mandibular plane and submental curve.
                z -= 9 * g(y - 1582, 32) * g(u - 47, 19) * ramp(f / 0.45)
                z += 2 * g(y - 1568, 17) * g(u - 31, 14)
                # Zygomatic arch, hollow of cheek, orbit, brow and glabella.
                z -= 8 * g(u - 46, 22) * g(y - 1654, 19) + 6 * g(u - 38, 20) * g(y - 1695, 10)
                z += 4 * g(u - 32, 20) * g(y - 1676, 11) + 1.5 * g(u - 48, 15) * g(y - 1623, 17)
                z -= 4 * g(u, 14) * g(y - 1693, 13)
                # Bridge, tip, alae and philtrum.
                z -= 18 * g(u, 9) * g(y - 1655, 32) + 12 * g(u, 12) * g(y - 1639, 10)
                z -= 14 * g(u - 13, 7) * g(y - 1634, 6)
                z += 2.1 * g(u, 3.5) * g(y - 1618, 7)
                z += 2.1 * g(u - 26, 6) * g(y - 1614, 16)
                # Keep the vermilion edge and lip corners in the facial surface.
                h += g(y - 1604, 12) * (1 * g(u - 6, 4) - 2.4 * g(u - 24, 6))
                lip = ramp((27 - u) / 10)
                z -= 2.4 * lip * (g(y - 1598, 3.4) + g(y - 1606, 3.4))
                z += 3.3 * g(y - 1602, 1.6) * lip
                stubble = ramp((1632 - h) / 24) * ramp((h - 1542) / 16)
                stubble = max(stubble, g(u - 57, 22) * g(y - 1614, 40), 0.88 * g(y - 1617, 5) * lip)
                col = mix(col, tint("43332b"), 0.70 * stubble * ramp(f / 0.36))
                col = mix(col, tint("955041"), lip * g(y - 1602, 6))
                col = mix(col, tint("46261e"), lip * g(y - 1602, 1.5))
                col = mix(col, tint("784735"), 0.46 * g(y - 1676, 13) * g(u - 32, 22))
            # Close-cut scalp follows the cranium and tapers above the ears.
            line = np.interp(
                f,
                [-1, -0.46, 0, 0.18, 0.36, 0.56, 0.77, 1],
                [1614, 1644, 1689, 1688, 1710, 1729, 1739, 1744],
            )
            line += 1.2 * np.sin(7 * a) + 0.7 * np.sin(13 * a)
            # The fade spans several rows where the hairline crosses the temple.
            if f < 0.78 and y > 1580:
                # Gentle fade behind ear and at temple, with no separate shell.
                fade = 42 + 10 * g(f - 0.48, 0.3)
            else:
                fade = 24
            hair = ramp((h - line + fade * 0.57) / fade)
            col = mix(col, tint(HAIR) * (0.94 + 0.085 * np.sin(16 * a + j * 0.3)), hair)
            body.points[index] = np.array([x, h, z]) * 0.001
            body.color[index] = col
            mandible = ramp((f - 0.26) / 0.59) * ramp((h - 1546) / 18) * ramp((1631 - h) / 32)
            if mandible > 0:
                body.groups[index] = {"Jaw": mandible, "Head": 1 - mandible}
            else:
                body.groups[index] = neck(h * 0.001)
    # Relax the closely spaced lip rings at the sides and back. Keep the
    # mouth, nose and eye sockets fixed while smoothing the cheek surface.
    strip = np.array(body.points[first:-2]).reshape(len(rings), n + 1, 3)
    x, y, z = strip[1:-1].transpose(2, 0, 1)
    amount = ramp((np.abs(x) - 0.020) / 0.022) + ramp((z + 0.06) / 0.045)
    amount = np.minimum(1, amount) * ramp((y - 1.54) / 0.032) * ramp((1.671 - y) / 0.04)
    for _ in range(6):
        midpoint = (strip[:-2] + strip[2:]) * 0.5
        strip[1:-1] += (midpoint - strip[1:-1]) * (0.66 * amount[:, :, None])
    body.points[first:-2] = list(strip.reshape(-1, 3))
    body.groups[-2] = "Thorax"
    body.color[-1] = tint(HAIR)
    for side, s in SIDES:
        # A recessed concha surrounded by the helix, facing out and slightly forward.
        start = len(body.points)
        body.loft(
            [
                (0.0, 0, 0, 0.012, 0.024),
                (0.009, 0, 0, 0.014, 0.030),
                (0.014, 0, 0, 0.013, 0.029),
                (0.017, 0, 0, 0.010, 0.023),
                (0.020, 0, 0, 0.006, 0.014),
                (0.021, 0, 0, 0.002, 0.007),
            ],
            lambda j, a: tint(["996048", SKIN, "b57956", "a5684d", "713e31", "965740"][j]),
            "Head",
            16,
        )
        for p in body.points[start:]:
            u, d, v = p
            p[:] = [
                s * (0.071 + min(d, 0.016) - max(0, d - 0.016) * 1.8 + 0.14 * v + 0.15 * s * u),
                1.651 + v,
                -0.012 + s * u + 0.22 * v,
            ]
        # Almond-shaped lid loops and curved sclera.
        start = len(body.points)
        body.loft(
            [
                (-0.007, 0, 0, 0.014, 0.0047),
                (-0.005, 0, 0, 0.016, 0.0057),
                (-0.003, 0, 0, 0.018, 0.008),
                (0.0, 0, 0, 0.021, 0.011),
                (0.009, 0, 0, 0.024, 0.015),
            ],
            lambda j, a: tint(["694134", "a36549", "b67754", "a4674a", SKIN][j]),
            "Head",
            20,
            closed=False,
        )
        for p in body.points[start:]:
            u, d, v = p
            p[:] = [
                s * 0.032 + u,
                1.676 - v + 0.08 * s * u,
                -0.1 + d + 0.52 * s * u + 0.005 * (u / 0.025) ** 2,
            ]
        eye = "Eye_" + side
        start = len(body.points)
        body.oval((s * 0.032, 1.676, -0.095), (0.015, 0.0051, 0.010), "ab9685", eye, 14, 6)
        body.oval((s * 0.032, 1.676, -0.105), (0.0056, 0.0048, 0.001), "38291e", eye, 12, 5)
        body.oval((s * 0.032, 1.676, -0.106), (0.003, 0.003, 0.00065), "201d19", eye, 8, 4)
        for p in body.points[start:]:
            p[2] += 0.46 * (abs(p[0]) - 0.032)
        # Tapered brow and nostril.
        start = len(body.points)
        body.loft(
            [
                (u * 0.001, 0, 0, r * 0.001, 0.002)
                for u, r in [
                    (12, 1.4),
                    (17, 3.2),
                    (27, 3.3),
                    (37, 3),
                    (46, 2.4),
                    (52, 1.5),
                    (57, 0.4),
                ]
            ],
            HAIR,
            "Head",
            8,
        )
        for p in body.points[start:]:
            v, u, d = p
            p[:] = [
                s * u,
                1.693 - s * v + 0.004 * g(u - 0.036, 0.014) - 0.005 * g(u - 0.057, 0.007),
                d
                + 0.001
                * np.interp(
                    u * 1000,
                    [12, 17, 27, 37, 46, 52, 57],
                    [-118, -116.5, -113, -109, -101, -93, -84],
                ),
            ]
        body.oval((s * 0.0108, 1.630, -0.128), (0.0042, 0.0015, 0.002), "513029", "Head", 8, 4)


def cap(id_, idx, label, ring, parent):
    y, x, z, w, d = ring
    section = Surface()

    def layer(rows, color, n=16, closed=False):
        section.loft([(h, 0, 0, r * w, r * d) for h, r in rows], color, parent, n, closed=closed)

    layer([(-0.003, 0.87), (0.0, 0.999), (0.005, 0.97)], SKIN, 24)
    layer([(-0.007, 0.51), (-0.004, 0.86), (0.002, 0.92)], "71382e", 16, True)
    layer([(-0.012, 0.16), (-0.01, 0.22), (-0.005, 0.25)], "beab89", 12, True)

    def fray(p, a):
        p[1] -= 0.003 * (1 + np.cos(7 * a)) if p[1] < 0 else 0

    section.loft(
        [
            (-0.004, 0, 0, w + 0.003, d + 0.003),
            (0, 0, 0, w + 0.008, d + 0.008),
            (0.008, 0, 0, w + 0.005, d + 0.005),
        ],
        SHIRT if id_ < 3 else PANTS,
        parent,
        24,
        sculpt=fray,
        closed=False,
    )
    center = np.array([x, y, z])
    section.emit(label, 2, False, parent, center)
    cuts.append(
        dict(
            cap=label,
            parent=parent,
            limb=id_,
            remove_from=idx,
            center_m=center.tolist(),
            radii_m=[w, d],
        )
    )


def extremities():
    for side, s in SIDES:
        for is_arm in (True, False):
            id_ = (1 if is_arm else 3) + int(s > 0)

            def local(stops):
                return blend([(h, n if n == "Pelvis" else n + "_" + side) for h, n in stops])

            if is_arm:
                rings = ARM
                ends = [4, 12, 15]
                labels = ["Humerus", "Forearm", "Wrist"]
                anchors = ["Arm", "forearm_twist", "forearm_twist"]
                driver = local(
                    [
                        (1.46, "Clavicle"),
                        (1.38, "Arm"),
                        (1.175, "Arm"),
                        (1.105, "Elbow"),
                        (1.064, "Elbow"),
                        (0.994, "forearm_twist"),
                    ]
                )
            else:
                rings = LEG
                ends = [5, 14, 17]
                labels = ["Femur", "Tibia", "Ankle"]
                anchors = ["Thigh", "calf_twist", "calf_twist"]
                driver = local(
                    [
                        (1.0, "Pelvis"),
                        (0.85, "Thigh"),
                        (0.546, "Thigh"),
                        (0.47, "Knee"),
                        (0.39, "Knee"),
                        (0.291, "calf_twist"),
                    ]
                )
            mirrored = [(y, s * x, z, w, d) for y, x, z, w, d in rings]
            start = 0
            for i, end in enumerate(ends):
                piece = mirrored[start : end + 1]
                # Extra loops around compressed bends, not flat panels.
                dense = [piece[0]]
                for left, right in zip(piece, piece[1:]):
                    if (is_arm and 1.03 < left[0] < 1.4) or (not is_arm and 0.32 < left[0] < 0.83):
                        mid = (np.array(left) + right) * 0.5
                        mid[3:] *= 1.009
                        dense.append(tuple(mid))
                    dense.append(right)
                body.loft(dense, SKIN, driver, 32, (id_, i), closed="top" if i == 0 else False)
                cloth = [(y, x, z, w + 0.008, d + 0.008) for y, x, z, w, d in piece]
                garment = coat if is_arm else pants
                first = len(garment.uv)
                garment.loft(
                    cloth,
                    SHIRT if is_arm else PANTS,
                    driver,
                    22,
                    (id_, i),
                    closed="top" if i == 0 else False,
                )
                for j in range(first, len(garment.uv)):
                    u, v = garment.uv[j]
                    garment.uv[j] = (
                        (u + id_ * 0.21),
                        (rings[0][0] - garment.points[j][1]) / (rings[0][0] - rings[ends[-1]][0]),
                    )
                cap(id_, i + 1, "Cap_" + labels[i] + "_" + side, piece[-1], anchors[i] + "_" + side)
                start = end
            tag = (id_, 3)
            if is_arm:
                hand = "Hand_" + side
                body.loft(
                    [
                        mirrored[-1],
                        (0.857, s * 0.282, -0.062, 0.029, 0.04),
                        (0.823, s * 0.282, -0.063, 0.023, 0.046),
                        (0.808, s * 0.282, -0.065, 0.018, 0.044),
                        (0.797, s * 0.282, -0.065, 0.013, 0.04),
                    ],
                    SKIN,
                    local([(0.884, "forearm_twist"), (0.855, "Hand")]),
                    32,
                    tag,
                    closed="bottom",
                )
                for i in range(5):
                    rows = []
                    for k in range(7):
                        x, y, z = finger(side, i, k / 2)
                        r = (
                            (0.012 if i == 0 else 0.0105)
                            * (1 - 0.025 * k)
                            * (0.65 if k == 6 else 1)
                        )
                        rows.append((y, x, z, r, r))
                    grip = blend(
                        [(finger(side, i, k)[1], f"Finger{i}_{k}_{side}") for k in range(3)]
                    )
                    body.loft(rows, SKIN, grip, 14, tag)
            else:
                foot = local([(0.122, "calf_twist"), (0.097, "Ankle")])
                body.loft(
                    [mirrored[17], mirrored[18], (0.064, s * 0.11, 0.004, 0.044, 0.047)],
                    SKIN,
                    foot,
                    32,
                    tag,
                    closed="bottom",
                )
                for j in range(3):
                    y = 0.076 + j * 0.011
                    body.oval(
                        (s * 0.11, y, -0.113 + 0.016 * j),
                        (0.033, 0.003, 0.006),
                        "8b755c",
                        "Ankle_" + side,
                        10,
                        4,
                        tag,
                    )

                def boot(y):
                    return "Ankle_" + side if y <= 0.097 else foot(y)

                rows = [
                    (0, 0.058, 0.13, -0.065),
                    (0.009, 0.062, 0.138, -0.065),
                    (0.024, 0.062, 0.139, -0.065),
                    (0.031, 0.061, 0.138, -0.065),
                    (0.051, 0.059, 0.135, -0.063),
                    (0.062, 0.057, 0.123, -0.053),
                    (0.075, 0.055, 0.092, -0.03),
                    (0.092, 0.054, 0.067, -0.009),
                    (0.112, 0.051, 0.054, 0.001),
                    (0.120, 0.05, 0.052, 0.002),
                ]
                body.loft(
                    [(y, s * 0.11, z, w, d) for y, w, d, z in rows],
                    lambda j, a: tint("292622" if j < 3 else BOOT),
                    boot,
                    24,
                    tag,
                )


def build():
    textiles()
    skeleton()
    trunk()
    face()
    extremities()
    body.emit("Body", 0)
    coat.emit("Overshirt", 1)
    pants.emit("Trousers", 1)
    animate()
    write(OUT / "Humanoid.glb", doc, binary)
    totals = {
        m["name"]: doc["accessors"][m["primitives"][0]["indices"]]["count"] // 3
        for m in doc["meshes"]
    }
    print(sum(totals.values()), len(joints))
    info = dict(triangles=totals, bones=len(joints), cuts=cuts, clips=clips)
    (OUT / "handoff.json").write_text(json.dumps(info, indent=2) + "\n")


clips = {}


def stride(phase, travel, stance, clearance):
    # Positive local Z movement cancels the character's forward travel.
    if phase <= stance:
        return travel * (phase - stance / 2), 0.0
    t = (phase - stance) / (1 - stance)
    return travel * stance * 0.5 * np.cos(np.pi * t), clearance * np.sin(np.pi * t) ** 2


def solve_leg(z, h):
    a, b = np.hypot(0.433, 0.022), np.hypot(0.410, 0.022)
    c = (h * h + z * z - a * a - b * b) / (2 * a * b)
    assert -1 <= c <= 1, (z, h, c)
    flex = np.arccos(c)
    hip = (
        np.arctan2(-z, h)
        + np.arctan2(b * np.sin(flex), a + b * np.cos(flex))
        - np.arctan2(0.022, 0.433)
    )
    knee = -flex + np.arctan2(0.022, 0.433) + np.arctan2(0.022, 0.410)
    return hip, knee, -hip - knee


def motion(name, duration, speed, duty, base, lift, swing, lean):
    clip = dict(name=name, samplers=[], channels=[])
    phases = np.unique(np.round(np.r_[np.linspace(0, 1, 49), duty, (duty + 0.5) % 1], 6))
    times = attribute(phases * duration, "SCALAR")
    clips[name] = dict(
        duration_s=duration,
        speed_m_s=speed,
        stride_m=round(duration * speed, 5),
        stance_fraction=duty,
        phase_offset=dict(L=0.0, R=0.5),
    )
    tracks = {}

    def pose(name, angle):
        tracks.setdefault((name, "rotation"), []).append(
            [np.sin(angle / 2), 0, 0, np.cos(angle / 2)]
        )

    for t in phases:
        cycle = 2 * np.pi * t
        wave = np.sin(cycle)
        height = base
        if name == "Crawl":
            height += 0.009 * wave
            pose("Pelvis", -1.26)
            pose("Neck", 0.38)
            pose("Head", 0.58)
        else:
            interval = t % 0.5
            if duty < 0.5:
                if interval > duty:
                    flight = (interval - duty) * duration
                    height += 0.5 * 9.81 * flight * ((0.5 - duty) * duration - flight)
                else:
                    height -= 0.027 * np.sin(np.pi * interval / duty)
            elif name != "Idle":
                height += 0.032 * np.sin(cycle * 2 - 0.27)
            if name == "Limp":
                height -= 0.035 * max(0.0, wave)
            pose("Spine", -lean * 0.57)
            pose("Chest", -lean * 0.43 + 0.012 * wave)
            pose("Head", lean * 0.7 - 0.012 * wave)
        tracks.setdefault(("Pelvis", "translation"), []).append([0, height, 0])
        for side, s in SIDES:
            phase = (t + (0.5 if s > 0 else 0)) % 1

            def joint(key, angle):
                pose(key + "_" + side, angle)

            if name == "Crawl":
                # Low belly crawl, recovering the forearms in alternation.
                z, up = stride(phase, speed * duration, duty, 0.057)
                reach = 0.303 - z
                depth = height + 0.449 * np.cos(1.26) - 0.06185 - up
                a, b = np.hypot(0.249, 0.011), np.hypot(0.256, 0.069)
                elbow = np.arccos((reach**2 + depth**2 - a * a - b * b) / (2 * a * b))
                angle = np.arctan2(reach, depth) - np.arctan2(
                    b * np.sin(elbow), a + b * np.cos(elbow)
                )
                joint("Arm", 1.26 + angle + np.arctan2(0.011, 0.249))
                joint("Elbow", elbow - np.arctan2(0.069, 0.256) - np.arctan2(0.011, 0.249))
                joint("Hand", 1.398 + np.arctan2(0.069, 0.256) - angle - elbow)
                joint("Thigh", -0.086 + 0.021 * wave)
                joint("Knee", -0.504 - 0.029 * wave - 0.022 * s * wave)
                joint("Ankle", 0.14)
                continue
            if name == "Idle":
                continue
            z, up = stride(phase, duration * speed, duty, lift)
            if name == "Drag" and side == "L":
                z, up = 0.32 + 0.019 * wave, 0.008
            if name == "Limp" and side == "L":
                up *= 0.35
            for key, angle in zip(("Thigh", "Knee", "Ankle"), solve_leg(z, height - 0.097 - up)):
                joint(key, angle)
            sweep = -swing * np.cos(2 * np.pi * phase - 0.18)
            if name in ("Drag", "Limp") and side == "L":
                sweep = 0.1 + 0.035 * wave
            joint("Arm", sweep - 0.37 * swing)
            joint("Elbow", 1.39 * swing + 0.06 * np.cos(2 * np.pi * phase))
    for (key, path), values in tracks.items():
        values[-1] = values[0]
        output = attribute(values, "VEC4" if path == "rotation" else "VEC3")
        clip["channels"].append(
            dict(sampler=len(clip["samplers"]), target=dict(node=joints[key], path=path))
        )
        clip["samplers"].append(dict(input=times, output=output, interpolation="LINEAR"))
    doc["animations"].append(clip)


def animate():
    # Duration, travel speed, stance ratio, pelvis height, foot clearance, arm arc and trunk lean.
    motion("Idle", 3.2, 0, 1, 0.94, 0, 0, 0)
    motion("Walk", 0.96, 1.4, 0.55, 0.834, 0.093, 0.30, 0.061)
    motion("Jog", 0.68, 3.1, 0.34, 0.841, 0.196, 0.54, 0.17)
    motion("Sprint", 0.54, 6.8, 0.21, 0.817, 0.272, 0.78, 0.30)
    motion("Limp", 1.16, 0.75, 0.61, 0.84, 0.069, 0.16, 0.19)
    motion("Drag", 1.42, 0.40, 0.78, 0.81, 0.05, 0.18, 0.30)
    motion("Crawl", 1.52, 0.32, 0.53, 0.195, 0.057, 0, 0)


if __name__ == "__main__":
    build()
