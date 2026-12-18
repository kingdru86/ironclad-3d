"""Check the exported binary independently of the authoring arrays. Run without -O."""

import json
from pathlib import Path
import struct

import numpy as np
from PIL import Image

root = Path(__file__).resolve().parent
info = json.loads((root / "handoff.json").read_text())
raw = (root / "Humanoid.glb").read_bytes()
magic, version, total, n, kind = struct.unpack_from("<4sIII4s", raw)
assert (magic, version, total, kind) == (b"glTF", 2, len(raw), b"JSON")
doc = json.loads(raw[20 : 20 + n])
nodes = doc["nodes"]
blob = raw[28 + n :]
assert len(blob) == doc["buffers"][0]["byteLength"]
ids = {node["name"]: i for i, node in enumerate(nodes)}
assert len(ids) == len(nodes)
(skin,) = doc["skins"]
assert 60 <= len(skin["joints"]) == info["bones"] <= 75
assert all(node.get("scale", [1] * 3) == [1] * 3 for node in nodes)
parents = {child: i for i, node in enumerate(nodes) for child in node.get("children", [])}
for bone in ("calf_twist", "forearm_twist"):
    assert all(ids[bone + "_" + side] in skin["joints"] for side in "LR")


def values(i):
    a = doc["accessors"][i]
    view = doc["bufferViews"][a["bufferView"]]
    size = dict(SCALAR=1, VEC2=2, VEC3=3, VEC4=4, MAT4=16)[a["type"]]
    data = np.ndarray(
        (a["count"], size), {5126: "<f4", 5123: "<u2"}[a["componentType"]], blob, view["byteOffset"]
    )
    assert np.isfinite(data).all()
    return data


def transforms(pose):
    # Rebuild FK in export space. All rotation tracks in this study are sagittal.
    world = []
    for i, node in enumerate(nodes):
        t = pose.get((i, "translation"), node.get("translation", [0] * 3))
        x, y, z, w = pose.get((i, "rotation"), [0, 0, 0, 1])
        assert y == z == 0 and abs(x * x + w * w - 1) < 1e-5
        m = np.eye(4)
        m[:3, 3] = t
        m[1:3, 1:3] = [[1 - 2 * x * x, -2 * x * w], [2 * x * w, 1 - 2 * x * x]]
        world.append(world[parents[i]] @ m if i in parents else m)
    return np.array(world)


bind = transforms({})
ibm = values(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
assert np.allclose(bind[skin["joints"]] @ ibm, np.eye(4), atol=1e-6)
assert len(info["cuts"]) == 12
assert len({(cut["limb"], cut["remove_from"]) for cut in info["cuts"]}) == 12
totals = {}
for mesh in doc["meshes"]:
    name = mesh["name"]
    (prim,) = mesh["primitives"]
    ids3 = values(prim["indices"]).reshape(-1, 3)
    totals[name] = len(ids3)
    attr = {k: values(i) for k, i in prim["attributes"].items()}
    xyz = attr["POSITION"]
    assert ids3.max() < len(xyz)
    a, b, c = xyz[ids3].transpose(1, 0, 2)
    assert np.linalg.norm(np.cross(b - a, c - a), axis=1).min() > 1e-12, name
    assert np.allclose(np.linalg.norm(attr["NORMAL"], axis=1), 1, atol=0.0001), name
    if name.startswith("Cap_"):
        assert len(ids3) < 500
        assert nodes[ids[name]]["extras"]["default_visible"] is False
        continue
    assert nodes[ids[name]]["skin"] == 0
    assert mesh["extras"]["targetNames"] == [
        "morph_gaunt",
        "morph_bloated",
        "morph_hunched",
        "morph_jaw_trauma",
    ]
    assert mesh["weights"] == [0] * 4
    assert np.allclose(attr["WEIGHTS_0"].sum(1), 1)
    assert attr["WEIGHTS_0"].min() >= 0 and attr["JOINTS_0"].max() < len(ibm)
    tags = 4 * attr["TEXCOORD_1"]
    deltas = np.array([values(t["POSITION"]) for t in prim["targets"]])
    assert (xyz[:, 1] + np.maximum(deltas[:, :, 1], 0).sum(0)).max() <= 1.800001
    if name == "Body":
        assert np.isclose(xyz[:, 1].max(), 1.80) and np.isclose(xyz[:, 1].min(), 0.0)
        assert 18000 <= len(ids3) <= 35000
        # The crown and the chin must stay connected to the same neck
        # surface. Separate facial features can have their own islands.
        crown = int(xyz[:, 1].argmax())
        neighbors = {}
        for a, b, c in ids3[xyz[ids3, 1].min(axis=1) > 1.43]:
            for index in (a, b, c):
                neighbors.setdefault(index, set()).update((a, b, c))
        seen = {crown}
        pending = [crown]
        while pending:
            for other in neighbors[pending.pop()] - seen:
                seen.add(other)
                pending.append(other)
        continuous = xyz[list(seen)]
        assert continuous[:, 1].min() < 1.45
        assert continuous[:, 2].min() < -0.13
        eye_l, eye_r = (bind[ids["Eye_" + side], :3, 3] for side in "LR")
        assert np.isclose(eye_r[0] - eye_l[0], 0.064)
        assert np.allclose([eye_l[1], eye_r[1]], 1.676)
    for cut in info["cuts"]:
        limb, index = cut["limb"], cut["remove_from"]
        if (name == "Trousers" and limb <= 2) or (name == "Overshirt" and limb > 2):
            continue
        cap = ids[cut["cap"]]
        assert parents[cap] == ids[cut["parent"]]
        assert np.allclose(bind[cap, :3, 3], cut["center_m"])
        on_loop = (tags[:, 0] == limb) & np.isclose(xyz[:, 1], cut["center_m"][1], atol=1e-6)
        assert np.all(deltas[:, on_loop, :] == 0)
        anchors = (attr["JOINTS_0"][on_loop] == parents[cap]) * attr["WEIGHTS_0"][on_loop]
        assert np.allclose(anchors.sum(1), 1), cut
        if name == "Body":
            ends = [xyz[on_loop & (tags[:, 1] == i)] for i in [index - 1, index]]
            assert len(ends[0]) == 33 and np.allclose(*ends), cut
assert totals == info["triangles"] and sum(totals.values()) <= 35000
mask = Image.open(root / "trauma_mask.png")
assert mask.mode == "RGBA" and all(lo < hi for lo, hi in mask.getextrema())
assert doc["materials"][1]["alphaMode"] == "MASK"
print("GLB, weights, rings, shapes, caps and maps passed.", sum(totals.values()), "triangles")
assert (
    {a["name"] for a in doc["animations"]}
    == set(info["clips"])
    == {"Idle", "Walk", "Jog", "Sprint", "Limp", "Drag", "Crawl"}
)
for clip in doc["animations"]:
    name = clip["name"]
    spec = info["clips"][name]
    speed = spec["speed_m_s"]
    tracks = {}
    for ch in clip["channels"]:
        samp = clip["samplers"][ch["sampler"]]
        time = values(samp["input"]).ravel()
        data = values(samp["output"])
        assert np.array_equal(data[0], data[-1]) and len(time) == len(data)
        assert np.all(np.diff(time) > 0) and abs(time[-1] - spec["duration_s"]) < 1e-5
        tracks[ch["target"]["node"], ch["target"]["path"]] = data
    max_error = 0.0
    layers = []
    for mesh in doc["meshes"]:
        if mesh["name"].startswith("Cap_"):
            continue
        at = {k: values(i) for k, i in mesh["primitives"][0]["attributes"].items()}
        v = np.c_[at["POSITION"], np.ones(len(at["POSITION"]))]
        layers.append((v, at["JOINTS_0"], at["WEIGHTS_0"]))
    for frame, t in enumerate(time):
        world = transforms({k: v[frame] for k, v in tracks.items()})
        skinning = world[skin["joints"]] @ ibm
        for v, bones, weights in layers:
            y = np.einsum("ijk,ij,ik->i", skinning[bones, 1, :], weights, v)
            assert y.min() > -0.0001, (name, frame, y.min())
        for side, phase0 in spec["phase_offset"].items():
            if name == "Crawl":
                phase = (float(t) / spec["duration_s"] + phase0 + 1e-6) % 1 - 1e-6
                if phase <= spec["stance_fraction"] + 1e-6:
                    hand = world[ids["Hand_" + side]]
                    z = (phase - spec["stance_fraction"] / 2) * spec["stride_m"]
                    target = -0.449 * np.sin(1.26) - 0.303 + z
                    assert np.allclose(hand[1:3, 3], [0.06185, target], atol=1e-6)
                continue
            if name in ("Idle", "Crawl") or (name == "Drag" and side == "L"):
                continue
            phase = (float(t) / spec["duration_s"] + phase0 + 1e-6) % 1 - 1e-6
            if phase > spec["stance_fraction"] + 1e-6:
                continue
            z = (phase - spec["stance_fraction"] / 2) * spec["stride_m"]
            ankle = world[ids["Ankle_" + side]]
            assert np.allclose(ankle[:3, :3], np.eye(3), atol=1e-6)
            max_error = max(max_error, np.linalg.norm(ankle[1:3, 3] - [0.097, z]))
    assert max_error < 1e-5, (name, max_error)
    print(
        name,
        len(time),
        "keys per track, loop closed",
        round(max_error * 1000, 6) if name not in ("Idle", "Crawl") else "n/a",
        "mm planted ankle error at keys",
    )
