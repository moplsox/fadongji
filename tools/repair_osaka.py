#!/usr/bin/env python3
"""Bake the calibrated Osaka avatar without changing the original texture or UVs."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

import numpy as np

from repair_glb import read_glb, require, write_glb

ROOT = Path(__file__).resolve().parents[1]
SOURCE = "33f9fbc479ef6d2b8a0bb94e1e381974ba9c188871c66bda1201bb7857816765"


def bake(unit, uv):
    with TemporaryDirectory() as temp:
        folder = Path(temp)
        (folder / "mesh.bin").write_bytes(unit.tobytes() + uv.tobytes())
        subprocess.run([os.environ.get("GODOT_BIN", "godot"), "--headless", "--path", str(ROOT),
                        "--script", "res://tools/osaka_weights.gd", "--", temp], check=True, timeout=90)
        names, parents = json.loads((folder / "bones.json").read_text())
        data = (folder / "rig.bin").read_bytes()
    offset = 12 * len(names)
    joints = np.frombuffer(data, "<f4", 3*len(names)).reshape(-1, 3) * 1.7
    bones = np.frombuffer(data, "<i4", len(unit)*4, offset).reshape(-1, 4)
    raw = np.frombuffer(data, "<f4", offset=offset+bones.nbytes).reshape(-1, 4)
    require(np.allclose(raw.sum(1), 1), "Unweighted vertex")
    indices = np.zeros(bones.shape, dtype="<u2")
    weights = np.zeros(raw.shape, dtype="<f4")
    # Export each nonzero joint once, as required by glTF.
    for i in range(len(unit)):
        influences = {}
        for bone, w in zip(bones[i], raw[i]):
            if w > 0:
                influences[bone] = influences.get(bone, 0) + w
        for k, (bone, w) in enumerate(sorted(influences.items(), key=lambda pair: -pair[1])):
            indices[i, k], weights[i, k] = bone, w
    weights /= weights.sum(1)[:, None]
    return names, parents, joints, indices, weights


def repair(source, output):
    require(hashlib.sha256(source.read_bytes()).hexdigest() == SOURCE, "Expected the original Osaka GLB")
    doc, data = read_glb(source)
    buf = bytearray(data)
    attrs = doc["meshes"][0]["primitives"][0]["attributes"]

    def values(name, width):
        accessor = doc["accessors"][attrs[name]]
        view = doc["bufferViews"][accessor["bufferView"]]
        offset = view.get("byteOffset", 0) + accessor.get("byteOffset", 0)
        return np.frombuffer(buf, "<f4", accessor["count"]*width, offset).reshape(-1, width)

    positions = values("POSITION", 3)
    normals = values("NORMAL", 3)
    rotation = np.array([[-1, 0, 0], [0, 0, 1], [0, 1, 0]], dtype="<f4")
    p = positions @ rotation
    center = (p.min(0) + p.max(0)) * .5
    center[1] = p[:, 1].min()
    unit = (p-center) / np.ptp(p[:, 1])
    names, parents, joints, indices, weights = bake(unit, values("TEXCOORD_0", 2))
    positions[:] = unit * 1.7
    normals[:] = normals @ rotation
    normals[:] /= np.linalg.norm(normals, axis=1, keepdims=True)
    for key, arr in (("POSITION", positions), ("NORMAL", normals)):
        doc["accessors"][attrs[key]].update(min=arr.min(0).tolist(), max=arr.max(0).tolist())
    doc["scenes"] = [dict(name="Osaka", nodes=[0, 1])]
    nodes = [dict(mesh=0, skin=0, name="Osaka")]
    for i, (name, parent) in enumerate(zip(names, parents)):
        pos = joints[i].copy()
        if parent != -1:
            pos -= joints[parent]
        node = dict(name=name, translation=pos.tolist())
        children = [k+1 for k, r in enumerate(parents) if r == i]
        if children:
            node["children"] = children
        nodes.append(node)
    doc["nodes"] = nodes
    # The arrays above refer to the existing buffer. Append to a new copy.
    buf = bytearray(buf)

    def append(arr, dtype, layout):
        view = dict(buffer=0, byteOffset=len(buf), byteLength=arr.nbytes)
        if layout == "VEC4":
            view.update(target=34962)
        doc["bufferViews"].append(view)
        doc["accessors"].append(dict(bufferView=len(doc["bufferViews"])-1, componentType=dtype,
                                     count=len(arr), type=layout))
        buf.extend(arr.tobytes())
        return len(doc["accessors"])-1

    inverse = np.repeat(np.eye(4, dtype="<f4")[None, ...], len(names), axis=0)
    inverse[:, 3, :3] = -joints
    attrs.update(JOINTS_0=append(indices, 5123, "VEC4"), WEIGHTS_0=append(weights, 5126, "VEC4"))
    doc["skins"] = [dict(name="OsakaRig", skeleton=1, joints=list(range(1, len(names)+1)),
                         inverseBindMatrices=append(inverse, 5126, "MAT4"))]
    doc["buffers"][0]["byteLength"] = len(buf)
    doc["asset"]["extras"].update(fieldworks_id="osaka_fixed_v1", changes=(
        "Original geometry and texture retained. Reoriented to +Z, set to 1.7 m, added 15 bone skin using Fieldworks."))
    doc["asset"]["generator"] = "Fieldworks / Godot 4.7.2 / glTF 2.0"
    write_glb(output, doc, buf)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    repair(args.original, args.output)
