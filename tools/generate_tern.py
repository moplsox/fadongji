"""Make the unrigged Tern service pilot in an A-pose. Blender 4.3+, metres."""
from math import cos, pi, sin
from pathlib import Path
import json
import struct

import bpy
from mathutils import Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.unit_settings.system = "METRIC"
bpy.context.scene.unit_settings.scale_length = 1.0
path = Path(__file__).resolve().parents[1]/"samples"/"models"/"tern_unrigged.glb"


def paint(name, rgb, metallic=0.0, rough=0.45):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    shader = m.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*rgb, 1)
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = rough
    return m


bone = paint("Alabaster", (0.79, 0.83, 0.79), 0.24, 0.30)
dark = paint("Ballistic fabric", (0.018, 0.038, 0.064), 0.12)
orange = paint("Signal coral", (0.92, 0.135, 0.05), 0.32)
cyan = paint("Turquoise", (0.014, 0.82, 0.77), 0.2)
steel = paint("Brushed graphite", (0.074, 0.12, 0.155), 0.73)
visor = paint("Coated glass", (0.005, 0.036, 0.056), 0.56, 0.15)


def finish(obj, name, m):
    obj.name = name
    obj.data.materials.append(m)


def shell(name, center, radii, m, segments=24):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=14, location=center)
    obj = bpy.context.object
    obj.scale = radii
    for f in obj.data.polygons:
        f.use_smooth = True
    finish(obj, name, m)


def block(name, center, size, bevel, m, tilt=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=center)
    obj = bpy.context.object
    obj.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    edge = obj.modifiers.new("Trim", "BEVEL")
    edge.width = bevel
    edge.segments = 3
    obj.rotation_euler.y = tilt
    finish(obj, name, m)


def sleeve(name, start, end, widths, m, n=16):
    vertices = []
    faces = []
    direction = Vector(end) - Vector(start)
    for j, (t, rx, ry) in enumerate(widths):
        for i in range(n):
            a = 2 * pi * i / n
            vertices.append((rx*cos(a), ry*sin(a), direction.length*t))
            p = j*n + i
            q = j*n + (i+1) % n
            if j:
                faces.append((p-n, q-n, q, p))
    faces.append(tuple(reversed(range(n))))
    faces.append(tuple(range(len(vertices)-n, len(vertices))))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    for f in mesh.polygons:
        f.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    obj.location = start
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = direction.to_track_quat("Z","Y")
    bpy.context.collection.objects.link(obj)
    finish(obj, name, m)


def panel(name, a, b, r, s, m, lo=0.08, hi=0.95):
    sleeve(name, a, b, [(lo,0.87*r,0.87*r), (lo+0.043,r,r),
                        (hi-0.043,s,s), (hi,s*0.88,s*0.88)], m)


sleeve("Ribbing", (0,0,.751), (0,0,1.38),
       [(0,.138,.086), (.11,.192,.119), (.22,.18,.13), (.36,.136,.109),
        (.65,.161,.102), (.83,.19,.108), (1,.122,.089)], dark)
sleeve("Chest", (0,0,1.052), (0,0,1.404),
       [(0,.144,.111), (.08,.157,.121), (.53,.199,.142), (.85,.194,.111), (1,.101,.095)], bone)
block("Powerpack", (0,.11,1.219), (.222,.11,.305),.033,steel)
block("Panel", (0,.166,1.24), (.15,.012,.146),.01,orange)
for z in [1.191, 1.232, 1.273]:
    block("Vane", (0,.176,z), (.104,.012,.013),.004,dark)
panel("Belt", (0,0,.90), (0,0,.99), .165,.156,steel)
block("Buckle",(0,-.158,.945),(.078,.023,.058),.006,orange)
panel("Collar", (0,0,1.36),(0,0,1.51),.096,.085,dark)
shell("Helmet",(0,.01,1.561),(.153,.146,.161),bone)
shell("Cowl",(0,-.061,1.565),(.155,.112,.115),orange)
shell("Visor",(0,-.07,1.564),(.15,.116,.099),visor)
for k in [-1,1]:
    label = "Left" if k == 1 else "Right"
    shell("Iris",(.054*k,-.180,1.57),(.011,.008,.022),cyan)
    shell("Comm",(.15*k,.01,1.561),(.025,.064,.067),steel)
    shell("LED",(.174*k,.01,1.561),(.006,.034,.034),cyan)
    block("Mark",(.045*k,-.136,1.228),(.11,.023,.039),.007,orange,-.45*k)
    shoulder = Vector((k*.20,0,1.332))
    elbow = Vector((k*.39,0,1.131))
    wrist = Vector((k*.565,-.022,.939))
    shell(label+" shoulder",shoulder,(.088,.083,.087),dark)
    panel("Mail",shoulder,elbow,.075,.061,steel)
    panel("Pauldron",shoulder,elbow,.092,.086,orange,-.07,.42)
    panel("Trim",shoulder,elbow,.082,.08,bone,.438,.573)
    shell(label+" elbow",elbow,(.059,.06,.056),dark)
    panel("Vambrace",elbow,wrist,.076,.055,bone)
    panel("Band",elbow,wrist,.06,.058,cyan,.794,.915)
    shell("Glove",wrist.lerp(elbow,-.162),(.064,.055,.078),dark)
    shell("Thumb",wrist.lerp(elbow,-.13)+Vector((-.019*k,-.044,.005)),(.025,.032,.053),steel)
    hip = Vector((k*.092,0,.839))
    knee = Vector((k*.109,-.018,.464))
    ankle = Vector((k*.12,0,.091))
    panel("Thigh",hip,knee,.092,.077,steel,-.132,.96)
    panel("Wrap",hip,knee,.097,.09,bone,.178,.569)
    panel("Binding",hip,knee,.092,.09,orange,.578,.722)
    shell(label+" knee",knee,(.073,.089,.078),dark)
    block("Kneepad",knee+Vector((0,-.068,0)),(.093,.067,.12),.021,orange)
    panel("Shin",knee,ankle,.085,.055,bone)
    block("Calf",knee.lerp(ankle,.391)+Vector((0,.066,0)),(.068,.038,.145),.012,steel)
    panel("Cuff",knee,ankle,.064,.066,steel,.705,.978)
    block("Boot", (ankle.x,-.036,.069),(.145,.24,.119),.039,dark)
    block("Sole", (ankle.x,-.036,.017),(.153,.246,.034),.011,steel)
    block("Toe", (ankle.x,-.143,.048),(.087,.034,.021),.007,orange)

bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_apply=True,
                          export_skins=False, export_animations=False, export_yup=True)
data = path.read_bytes()
size, = struct.unpack_from("<I", data, 12)
gltf = json.loads(data[20:20+size])
assert not gltf.get("skins") and not gltf.get("animations")
gltf["asset"].setdefault("extras", {})["fieldworks_id"] = "tern_unrigged"
header = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
header += b" " * (-len(header) % 4)
payload = struct.pack("<I4s", len(header), b"JSON") + header + data[20+size:]
data = struct.pack("<4sII", b"glTF", 2, len(payload)+12) + payload
path.write_bytes(data)
print("Unrigged Tern GLB", len(gltf["meshes"]), "meshes", len(data), "bytes")
