#!/usr/bin/env python3
"""Rebind the four parts of the Blender-exported Samantha GLB to one armature.

Requires Python 3.10+ and NumPy. Run with the original and a NEW output path.
No source assets are bundled or fetched. Vertex weights, morph shapes, textures,
materials and attribution are retained. Only joint tables and the neck link change.
"""
import argparse
from copy import deepcopy
from pathlib import Path

import numpy as np

from repair_glb import read_glb, require, write_glb


def world_matrices(nodes):
    parents = {child: i for i, n in enumerate(nodes) for child in n.get("children", [])}
    cache = {}

    def world(i):
        if i in cache:
            return cache[i]
        n = nodes[i]
        if "matrix" in n:
            m = np.array(n["matrix"]).reshape(4, 4).T
        else:
            q = np.asarray(n.get("rotation", [0, 0, 0, 1]), dtype=float)
            x, y, z, w = q / np.linalg.norm(q)
            cross = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
            m = np.eye(4)
            m[:3, :3] = (np.eye(3) + 2*(w*cross + cross@cross)) @ np.diag(n.get("scale", [1]*3))
            m[:3, 3] = n.get("translation", [0]*3)
        cache[i] = world(parents[i]) @ m if i in parents else m
        return cache[i]

    return np.stack([world(i) for i in range(len(nodes))])


def dense(doc, data, index):
    a = doc["accessors"][index]
    v = doc["bufferViews"][a["bufferView"]]
    dtype = {5121: "u1", 5123: "<u2", 5126: "<f4"}[a["componentType"]]
    width = {"VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
    require("sparse" not in a and "byteStride" not in v, "Unexpected joint or weight buffer format")
    return np.frombuffer(data, dtype, a["count"]*width, v.get("byteOffset", 0)+a.get("byteOffset", 0)).reshape(-1, width)


def repair(doc, data):
    nodes, skins = doc["nodes"], doc["skins"]
    require([len(s["joints"]) for s in skins] == [287, 15, 148, 281] and len(doc["meshes"]) == 4
            and not doc.get("animations") and len(doc["scenes"]) == 1,
            "Expected Samantha's original four-armature Blender export")
    world = world_matrices(nodes)
    names = [[nodes[j]["name"] for j in skin["joints"]] for skin in skins]
    # Only headRoot and its descendants are unique facial joints. Facial
    # weights on the shoulders, neckRoot and chest must follow the torso.
    face_index = names[2].index("headRoot")
    neck = skins[0]["joints"][names[0].index("neck")]
    face = skins[2]["joints"][face_index]
    chosen = skins[0]["joints"] + skins[2]["joints"][face_index:]
    palette = {nodes[j]["name"]: i for i, j in enumerate(chosen)}
    require(len(palette) == len(chosen) == 405, "Unexpected joint names")
    selected = deepcopy([nodes[j] for j in chosen])
    node_map = {old: new for new, old in enumerate(chosen)}
    for item in selected:
        if "children" in item:
            item["children"] = [node_map[k] for k in item["children"]]
    selected[node_map[neck]].setdefault("children", []).append(node_map[face])
    # Keep the face in place despite its pivot differing from the body's neck.
    local = np.linalg.solve(world[neck], world[face])
    u, _, vt = np.linalg.svd(local[:3, :3])
    require(np.max(np.abs(local[:3, :3] - u@vt)) < 1e-5, "Incompatible head scale")
    local[:3, :3] = u @ vt
    head = selected[node_map[face]]
    for key in ("rotation", "translation", "scale"):
        head.pop(key, None)
    head["matrix"] = local.T.ravel().tolist()
    # This export uses identity mesh frames. Recompute the whole inverse
    # palette against the final hierarchy, using glTF column-major order.
    rest = world_matrices(selected)
    require(np.max(np.abs(rest - world[chosen])) < 1e-5, "Rest pose changed")
    inv = np.linalg.inv(rest).astype("<f4")
    replacements = {}
    ibm = skins[0]["inverseBindMatrices"]
    matrices = doc["accessors"][ibm]
    matrices["count"] = len(chosen)
    replacements[matrices["bufferView"]] = inv.transpose(0, 2, 1).tobytes()
    vertex_count = 0
    for i, skin in enumerate(skins):
        # Unused padding slots can reference non-deforming helper nodes.
        remap = np.array([palette.get(name, -1) for name in names[i]], dtype=int)
        for p in doc["meshes"][i]["primitives"]:
            attrs = p["attributes"]
            require("JOINTS_1" not in attrs, "Unexpected additional set of weights")
            ji = attrs["JOINTS_0"]
            a = doc["accessors"][ji]
            joints = dense(doc, data, ji)
            weights = dense(doc, data, attrs["WEIGHTS_0"])
            mapped = remap[joints]
            require(np.all(mapped[weights > 0] >= 0), "Missing a weighted joint")
            mapped[weights == 0] = 0
            require(not a.get("byteOffset") and a["bufferView"] not in replacements,
                    "Expected a dedicated joint buffer")
            # Facial palette indices exceed the 255 limit of the source.
            a["componentType"] = 5123
            replacements[a["bufferView"]] = mapped.astype("<u2").tobytes()
            vertex_count += len(joints)
    for skin_id in range(4):
        mesh, = [n for n, entry in enumerate(nodes) if entry.get("skin") == skin_id]
        require(nodes[mesh]["mesh"] == skin_id and np.allclose(world[mesh], np.eye(4)),
                "Unexpected mesh transform or skin association")
        selected.append(dict(nodes[mesh], skin=0))
    root, = [n for n in nodes if n.get("name") == skins[0]["name"]]
    selected.append(dict(root, children=[0, *range(len(chosen), len(selected))]))
    doc["nodes"] = selected
    doc["scenes"][0]["nodes"] = [len(selected)-1]
    doc["skins"] = [dict(skins[0], skeleton=0, joints=list(range(len(chosen))))]
    # Repack only the replaced views. All other binary streams, including
    # sparse morph-target values and indices, copy byte-for-byte.
    output = bytearray()
    for i, view in enumerate(doc["bufferViews"]):
        begin = view.get("byteOffset", 0)
        raw = replacements[i] if i in replacements else memoryview(data)[begin:begin+view["byteLength"]]
        view.update(byteOffset=len(output), byteLength=len(raw))
        output.extend(raw)
        output.extend(b"\0" * (-len(output) % 4))
    doc["buffers"][0]["byteLength"] = len(output)
    print(f"Rebound {vertex_count} vertices to {len(chosen)} joints")
    return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("original", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    doc, data = read_glb(args.original)
    binary = repair(doc, data)
    write_glb(args.output, doc, binary)


if __name__ == "__main__":
    main()
