"""Write two original, rotation-only humanoid animations as self-contained GLB files.

Run with Python 3 from any directory. The tiny skinned triangle makes the skeleton
portable between glTF importers. Only rotation tracks are copied onto the actor.
"""
from pathlib import Path
import json
import math
import struct

OUT = Path(__file__).resolve().parents[1] / "samples" / "motions"
# Bones have identity local orientations, and metric translations from their parent.
BONES = [
    ("Hips", None, (0, .82, 0)), ("Spine", "Hips", (0, .22, 0)),
    ("Head", "Spine", (0, .42, 0)),
    ("Arm.R", "Spine", (-.17, .26, 0)), ("Forearm.R", "Arm.R", (-.27, -.11, 0)),
    ("Hand.R", "Forearm.R", (-.24, -.09, 0)),
    ("Arm.L", "Spine", (.17, .26, 0)), ("Forearm.L", "Arm.L", (.27, -.11, 0)),
    ("Leg.R", "Hips", (-.10, 0, 0)), ("Knee.R", "Leg.R", (0, -.39, .01)),
    ("Leg.L", "Hips", (.10, 0, 0)), ("Knee.L", "Leg.L", (0, -.39, .01)),
]
# Each list follows the shared key times. All angles are intrinsic XYZ degrees.
WAVE = {
    "Spine": [(0,0,0), (0,-5,-2), (0,-7,-3), (0,-5,-2), (0,-7,-3), (0,-5,-2), (0,0,0)],
    "Head": [(0,0,0), (-3,5,3), (-4,7,5), (-3,5,3), (-4,7,5), (-3,5,3), (0,0,0)],
    "Arm.R": [(0,0,0), (-17,5,-60), (-22,8,-66), (-20,8,-63), (-22,8,-66), (-17,5,-60), (0,0,0)],
    "Forearm.R": [(0,0,0), (-12,2,-38), (-15,2,-70), (-12,2,-32), (-15,2,-70), (-12,2,-38), (0,0,0)],
    "Hand.R": [(0,0,0), (0,0,0), (5,0,-12), (-5,0,12), (5,0,-12), (0,0,0), (0,0,0)],
}
BRISK = {
    "Leg.L": [(-27,0,0), (-4,0,0), (29,0,0), (2,0,0), (-27,0,0)],
    "Leg.R": [(29,0,0), (2,0,0), (-27,0,0), (-4,0,0), (29,0,0)],
    "Knee.L": [(15,0,0), (4,0,0), (8,0,0), (36,0,0), (15,0,0)],
    "Knee.R": [(8,0,0), (36,0,0), (15,0,0), (4,0,0), (8,0,0)],
    "Arm.L": [(16,0,0), (0,0,0), (-16,0,0), (0,0,0), (16,0,0)],
    "Arm.R": [(-16,0,0), (0,0,0), (16,0,0), (0,0,0), (-16,0,0)],
    "Spine": [(3,5,0), (4,0,0), (3,-5,0), (4,0,0), (3,5,0)],
}


def quaternion(euler):
    x, y, z = [math.radians(v) / 2 for v in euler]
    cx, cy, cz = map(math.cos, (x, y, z))
    sx, sy, sz = map(math.sin, (x, y, z))
    return (sx*cy*cz - cx*sy*sz, cx*sy*cz + sx*cy*sz,
            cx*cy*sz - sx*sy*cz, cx*cy*cz + sx*sy*sz)


def export(name, times, tracks):
    buffer = bytearray()
    views, accessors = [], []

    def accessor(rows, kind, fmt="f", component=5126, limits=False):
        buffer.extend(b"\0" * (-len(buffer) % 4))
        packed = b"".join(struct.pack("<" + fmt*len(row), *row) for row in rows)
        views.append({"buffer": 0, "byteOffset": len(buffer), "byteLength": len(packed)})
        buffer.extend(packed)
        spec = {"bufferView": len(views)-1, "componentType": component,
                "count": len(rows), "type": kind}
        if limits:
            spec.update(min=list(map(min, zip(*rows))), max=list(map(max, zip(*rows))))
        accessors.append(spec)
        return len(accessors)-1

    nodes = [{"name": bone, "translation": offset} for bone, _, offset in BONES]
    ids = {bone: i for i, (bone, _, _) in enumerate(BONES)}
    absolute = {}
    binds = []
    for i, (bone, parent, offset) in enumerate(BONES):
        base = (0, 0, 0)
        if parent:
            nodes[ids[parent]].setdefault("children", []).append(i)
            base = absolute[parent]
        x, y, z = absolute[bone] = tuple(a+b for a, b in zip(base, offset))
        binds.append((1,0,0,0, 0,1,0,0, 0,0,1,0, -x,-y,-z,1))
    inverse = accessor(binds, "MAT4")
    carrier = {
        "POSITION": accessor([(0,.8,0), (.01,.8,0), (0,.81,0)], "VEC3", limits=True),
        "JOINTS_0": accessor([(0,0,0,0)]*3, "VEC4", "H", 5123),
        "WEIGHTS_0": accessor([(1,0,0,0)]*3, "VEC4"),
    }
    nodes.append({"name": "RigCarrier", "mesh": 0, "skin": 0})
    input_times = accessor([(t,) for t in times], "SCALAR", limits=True)
    samplers, channels = [], []
    for bone, angles in tracks.items():
        assert len(times) == len(angles)
        output = accessor([quaternion(degrees) for degrees in angles], "VEC4")
        channels.append({"sampler": len(samplers), "target": {"node": ids[bone], "path": "rotation"}})
        samplers.append({"input": input_times, "output": output, "interpolation": "LINEAR"})
    doc = {"asset": {"version": "2.0", "generator": "Fieldworks motion author"},
           "scene": 0, "scenes": [{"nodes": [0,len(nodes)-1]}], "nodes": nodes,
           "skins": [{"joints": list(range(len(BONES))), "skeleton": 0, "inverseBindMatrices": inverse}],
           "meshes": [{"primitives": [{"attributes": carrier}]}],
           "animations": [{"name": name, "channels": channels, "samplers": samplers}],
           "buffers": [{"byteLength": len(buffer)}], "bufferViews": views, "accessors": accessors}
    meta = json.dumps(doc, separators=(",", ":")).encode()
    meta += b" " * (-len(meta) % 4)
    buffer.extend(b"\0" * (-len(buffer) % 4))
    total = 28 + len(meta) + len(buffer)
    blob = (struct.pack("<4sII", b"glTF", 2, total)
            + struct.pack("<I4s", len(meta), b"JSON") + meta
            + struct.pack("<I4s", len(buffer), b"BIN\0") + buffer)
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / (name + ".glb")).write_bytes(blob)


if __name__ == "__main__":
    export("idle_wave", [0, .58, .88, 1.15, 1.42, 1.7, 2.36], WAVE)
    export("walk_brisk", [0, .20, .40, .60, .80], BRISK)
