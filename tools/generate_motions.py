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


def quaternion(euler):
    x, y, z = [math.radians(v) / 2 for v in euler]
    cx, cy, cz = map(math.cos, (x, y, z))
    sx, sy, sz = map(math.sin, (x, y, z))
    return (sx*cy*cz - cx*sy*sz, cx*sy*cz + sx*cy*sz,
            cx*cy*sz - sx*sy*cz, cx*cy*cz + sx*sy*sz)


def multiply(a, b):
    """Compose rotations in glTF's (x, y, z, w) quaternion order."""
    x, y, z, w = a
    u, v, t, h = b
    return (w*u + x*h + y*t - z*v, w*v - x*t + y*h + z*u,
            w*t + x*v - y*u + z*h, w*h - x*u - y*v - z*t)


def cyclic_angle(keys, phase):
    """Interpolate the contact, support and recovery poses across the seam."""
    sample = phase * len(keys)
    i = int(sample)
    t = sample - i
    a, b, c, d = (keys[j % len(keys)] for j in range(i - 1, i + 3))
    return b + .5*t*(c-a + t*(2*a-5*b+4*c-d + t*(3*(b-c)+d-a)))


def brisk_walk(bones, frames):
    # Facing +Z, the left heel lands at phase zero. The other leg and
    # arm repeat the same motion half a cycle later.
    offsets = {bone: offset for bone, _, offset in bones}
    thigh = [-28, -23, -11, 1, 11, 16, 9, -10, -26, -32]
    knee = [8, 16, 12, 6, 4, 11, 36, 56, 46, 23]
    tracks = {}

    def add(bone, rotation):
        tracks.setdefault(bone, []).append(rotation)

    for sample in range(frames + 1):
        phase = (sample % frames) * math.tau / frames
        add("Spine", quaternion((4.4 + math.sin(2*phase-.45), 6*math.cos(phase-.21),
                                 -1.7*math.sin(phase-.15))))
        for side, outward in [("L", 1), ("R", -1)]:
            stride = ((sample + (frames//2 if side == "R" else 0)) % frames) / frames
            add("Leg." + side, quaternion((cyclic_angle(thigh, stride), 0, 0)))
            add("Knee." + side, quaternion((cyclic_angle(knee, stride), 0, 0)))
            # The forearm trails each reversal. Leave room for the sleeve
            # as it passes the hip, then bring the wrist in on the upswing.
            t = stride * math.tau
            back = math.cos(t-.16)
            passing = math.sin(t-.24)**2
            pitch = 9 + 28*back + 1.8*math.sin(2*t-.52)
            flex = 25 - 11*math.cos(t-.64)

            def link_rotation(child, lean, angle):
                x, y, _ = offsets[child + "." + side]
                bind_lean = math.degrees(math.atan2(x, -y))
                return multiply(quaternion((angle, 0, 0)),
                                quaternion((0, 0, lean * outward - bind_lean)))
            upper = link_rotation("Forearm", 27.5 + 2*passing, pitch)
            lower = link_rotation("Hand", 14 + 1.6*passing + back, pitch - flex)
            upper_inverse = (-upper[0], -upper[1], -upper[2], upper[3])
            add("Arm." + side, upper)
            add("Forearm." + side, multiply(upper_inverse, lower))
    return tracks


def export(name, times, tracks, bones):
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

    nodes = [{"name": bone, "translation": offset} for bone, _, offset in bones]
    ids = {bone: i for i, (bone, _, _) in enumerate(bones)}
    absolute = {}
    binds = []
    for i, (bone, parent, offset) in enumerate(bones):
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
    for bone, rotations in tracks.items():
        assert len(times) == len(rotations)
        output = accessor(rotations, "VEC4")
        channels.append({"sampler": len(samplers), "target": {"node": ids[bone], "path": "rotation"}})
        samplers.append({"input": input_times, "output": output, "interpolation": "LINEAR"})
    doc = {"asset": {"version": "2.0", "generator": "Fieldworks motion author"},
           "scene": 0, "scenes": [{"nodes": [0,len(nodes)-1]}], "nodes": nodes,
           "skins": [{"joints": list(range(len(bones))), "skeleton": 0, "inverseBindMatrices": inverse}],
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
    wave = {bone: [quaternion(a) for a in angles] for bone, angles in WAVE.items()}
    export("idle_wave", [0, .58, .88, 1.15, 1.42, 1.7, 2.36], wave, BONES)
    walk_bones = BONES + [("Hand.L", "Forearm.L", (.24, -.09, 0))]
    frames = 40
    times = [.8 * i / frames for i in range(frames + 1)]
    export("walk_brisk", times, brisk_walk(walk_bones, frames), walk_bones)
