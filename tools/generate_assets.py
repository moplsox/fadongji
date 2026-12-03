"""造物场 / Foundry Yard — deterministic Blender asset source.
Run: blender --background --python tools/generate_assets.py -- --output .
All authored positions below use the game's right-handed, Y-up meter coordinates.
"""
import bpy, math, os, sys, json, struct
from mathutils import Vector

argv = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
ROOT = os.path.abspath(argv[argv.index('--output') + 1] if '--output' in argv else os.path.join(os.path.dirname(__file__), '..'))
for directory in ('assets/maps', 'assets/props', 'assets/sources'):
    os.makedirs(os.path.join(ROOT, directory), exist_ok=True)

def xyz(v): return (v[0], -v[2], v[1])
def clear():
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    for dat in list(bpy.data.materials): bpy.data.materials.remove(dat)
    bpy.context.scene.unit_settings.system = 'METRIC'
    bpy.context.scene.unit_settings.scale_length = 1.0

def srgb_to_linear(value):
    # Palette constants are display sRGB; Blender Principled/glTF factors are linear.
    return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4

def mat(name, color, rough=0.65, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = m.node_tree.nodes.get('Principled BSDF')
    p.inputs['Base Color'].default_value = (*(srgb_to_linear(channel) for channel in color), 1)
    p.inputs['Roughness'].default_value = rough
    p.inputs['Metallic'].default_value = metal
    return m

def box(name, pos, size, material=None, bevel=0, collider=False):
    bpy.ops.mesh.primitive_cube_add(size=1, location=xyz(pos))
    o = bpy.context.object; o.name = name
    o.dimensions = (size[0], size[2], size[1])
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if material: o.data.materials.append(material)
    if bevel:
        mod = o.modifiers.new('Soft manufactured edges', 'BEVEL'); mod.width=bevel; mod.segments=2
        bpy.context.view_layer.objects.active=o
        bpy.ops.object.modifier_apply(modifier=mod.name)
        o.modifiers.new('Weighted normals', 'WEIGHTED_NORMAL')
    if collider: box('COLLIDER_'+name, pos, size)
    return o

def wedge(name, x, z0, z1, width, height, material, collider=True):
    vertices = [(x-width/2,0,z0),(x+width/2,0,z0),(x-width/2,0,z1),(x+width/2,0,z1),(x-width/2,height,z1),(x+width/2,height,z1)]
    faces = [(0,2,3,1),(0,1,5,4),(0,4,2),(1,3,5),(2,4,5,3)]
    mesh=bpy.data.meshes.new(name);mesh.from_pydata([xyz(v) for v in vertices],[],faces);mesh.update()
    o=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(o);o.data.materials.append(material)
    # Recalculate outward normals for robust imported triangle collision.
    bpy.context.view_layer.objects.active=o;o.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT');bpy.ops.mesh.select_all(action='SELECT');bpy.ops.mesh.normals_make_consistent(inside=False);bpy.ops.object.mode_set(mode='OBJECT');o.select_set(False)
    if collider:
        c=o.copy();c.data=o.data.copy();c.name='COLLIDER_'+name;bpy.context.collection.objects.link(c)
    return o

def text(name, body, pos, size, material, rotation=(math.pi/2,0,0)):
    curve=bpy.data.curves.new(name,'FONT');curve.body=body;curve.size=size;curve.extrude=0.001
    o=bpy.data.objects.new(name,curve);bpy.context.collection.objects.link(o);o.location=xyz(pos);o.rotation_euler=rotation;o.data.materials.append(material)
    bpy.context.view_layer.objects.active=o;o.select_set(True);bpy.ops.object.convert(target='MESH');o.select_set(False)
    return o

def save_export(name, kind):
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT,'assets/sources',name+'.blend'))
    dest=os.path.join(ROOT,'assets',kind,name+'.glb')
    bpy.ops.export_scene.gltf(filepath=dest,export_format='GLB',export_yup=True,export_apply=True,export_extras=True,export_cameras=False,export_lights=False)
    # Persist author identity independently of file bytes/material changes. Blender's
    # scene extras live on nodes; runtime identity belongs on glTF asset.extras.
    with open(dest, 'rb') as stream: data = stream.read()
    json_size, json_kind = struct.unpack_from('<II', data, 12)
    assert json_kind == 0x4E4F534A
    document = json.loads(data[20:20 + json_size])
    author_id = name + '_v1'
    document.setdefault('asset', {}).setdefault('extras', {})['fieldworks_id'] = author_id
    json_bytes = json.dumps(document, separators=(',', ':'), ensure_ascii=False).encode('utf-8')
    json_bytes += b' ' * (-len(json_bytes) % 4)
    remaining_chunks = data[20 + json_size:]
    total_size = 12 + 8 + len(json_bytes) + len(remaining_chunks)
    with open(dest, 'wb') as stream:
        stream.write(struct.pack('<4sII', b'glTF', 2, total_size))
        stream.write(struct.pack('<II', len(json_bytes), 0x4E4F534A))
        stream.write(json_bytes)
        stream.write(remaining_chunks)
    print('EXPORTED', dest, os.path.getsize(dest), 'fieldworks_id=' + author_id)

clear()
concrete=mat('Yard | blue slate concrete',(0.21,0.31,0.34)); light=mat('Yard | pale mineral',(0.61,0.70,0.68)); dark=mat('Yard | graphite',(0.075,0.13,0.15)); orange=mat('Yard | safety vermilion',(0.96,0.31,0.10)); cream=mat('Yard | ivory markings',(0.91,0.88,0.75)); steel=mat('Yard | brushed teal',(0.13,0.42,0.43),.38,.35)
box('Ground', (0,-0.3,0),(36,.6,30),concrete,collider=True)
# Construction joints and 2 m floor measuring lines, visual only.
for x in range(-16,18,2): box('FloorGridX_%d'%x,(x,.004,0),(.014,.008,28),dark)
for z in range(-14,16,2): box('FloorGridZ_%d'%z,(0,.004,z),(34,.008,.014),dark)
for x in [-17.6,17.6]: box('SideWall',(x,1.8,0),(.8,3.6,30),light,.04,True)
box('BackWall',(0,1.8,-14.6),(36,3.6,.8),light,.04,True)
# Front wall leaves a generous entry opening, useful for wall-contact grabbing tests.
for x in [-11,11]: box('FrontWing',(x,1.2,14.6),(14,2.4,.8),light,.04,True)
box('FrontEntryLeft',(-3.7,1.2,14.6),(.6,2.4,.8),orange,collider=True)
box('FrontEntryRight',(3.7,1.2,14.6),(.6,2.4,.8),orange,collider=True)
# 20.1 degree slope, 2.2 m elevation, flush with platform top.
wedge('AccessRamp',-7,1,-5,4,2.2,steel)
box('HighPlatform',(-7,1.9,-8),(7,.6,6),light,.035,True)
for x in [-10.2,-3.8]:
    box('PlatformEdgeStripe',(x,2.205,-8),(.12,.01,5.6),orange)
# Eight 20 cm risers, 45 cm treads: walkable with the player's step support.
for i in range(8):
    h=(i+1)*.2; z=1.6-i*.45
    box('Step_%02d'%i,(5,h/2,z),(3,h,.45),light,0,True)
    box('StepNose_%02d'%i,(5,h+.004,z+.19),(2.94,.008,.045),orange)
box('StepLanding',(5,1.4,-3.3),(3,.4,3.7),steel,.02,True)
# A 2.8 m doorway through a 3.2 m tall test wall.
box('DoorWallLeft',(4,1.6,-8),(4,3.2,.5),light,.02,True)
box('DoorWallRight',(11.4,1.6,-8),(5.2,3.2,.5),light,.02,True)
box('DoorLintel',(7.4,2.95,-8),(2.8,.5,.5),orange,.02,True)
# Low stacking bench and separate collision test wall.
box('StackBench',(10,.6,5),(6,1.2,3),steel,.04,True)
box('GrabTestWall',(-11,1.4,7),(5,2.8,.5),light,.035,True)
for x in [-13,-12,-11,-10,-9]: box('WallMarker',(x,1.35,7.26),(.32,.06,.012),orange)
# Architectural fascia, signs and route cues are non-blocking decoration.
box('BackFascia',(0,3.45,-14.15),(34,.22,.04),dark)
text('YardIdentity','FIELD / 01',(-4.1,2.2,-14.12),1.0,cream)
text('SlopeLabel','RAMP  /  20.1',(-9.1,.016,3),.28,cream,rotation=(0,0,0))
text('StackLabel','STACK', (7.2,1.23,5.1),.4,cream,rotation=(0,0,0))
for z in [7,5,3]:
    box('Wayfinding',(-2,.012,z),(.1,.015,1.0),orange)
# SpawnPoint is a glTF empty, in Y-up game coordinates (0, 1.1, 10).
spawn=bpy.data.objects.new('SpawnPoint',None);bpy.context.collection.objects.link(spawn);spawn.location=xyz((0,1.1,10));spawn['role']='player_spawn';spawn['units']='meters'
# Deliberately translated parent exercises runtime glTF hierarchy preservation.
ramp_group=bpy.data.objects.new('RampAssembly',None);bpy.context.collection.objects.link(ramp_group)
ramp_group.location=xyz((-7,0,-5));bpy.context.view_layer.update()
for obj in list(bpy.context.scene.objects):
    if obj.name.startswith(('AccessRamp','COLLIDER_AccessRamp','HighPlatform','COLLIDER_HighPlatform','PlatformEdgeStripe')):
        world=obj.matrix_world.copy();obj.parent=ramp_group;obj.matrix_world=world
bpy.context.scene['asset_id']='map.test_yard.v1';bpy.context.scene['description']='Foundry Yard: ramp, doorway, stairs and stacking bench'
save_export('test_yard','maps')

clear()
wood=mat('Crate | warm birch',(0.58,.35,.16));end=mat('Crate | end grain',(.75,.50,.24));band=mat('Crate | ink teal',(.08,.25,.26),.5,.15)
box('CrateBody',(0,0,0),(1.08,1.08,1.08),wood,.025)
# Recess-like seams and bands retain a square external silhouette for stacking.
for x in [-.33,0,.33]:
    box('BoardSeam',(x,0,.542),(.012,1.00,.008),end)
    box('BoardSeam',(x,0,-.542),(.012,1.00,.008),end)
for y in [-.39,.39]:
    box('CrateBand',(0,y,0),(1.10,.075,1.10),band,.006)
box('CrateStamp',(0,.02,.55),(.36,.24,.005),end)
save_export('crate','props')

clear()
ball=mat('Sphere | ceramic jade',(.12,.58,.52),.3,.05); stripe=mat('Sphere | warm chalk',(.93,.85,.64),.42)
bpy.ops.mesh.primitive_uv_sphere_add(segments=32,ring_count=20,radius=.525,location=(0,0,0))
o=bpy.context.object;o.name='CeramicBall';o.data.materials.append(ball);o.data.materials.append(stripe)
for poly in o.data.polygons:
    poly.use_smooth=True
    if abs(poly.center.z)<.08:poly.material_index=1
save_export('sphere','props')

clear()
wood=mat('Plank | honey laminated wood',(.68,.43,.19));dark=mat('Plank | dark end grain',(.28,.18,.09));ink=mat('Plank | assembly orange',(.92,.26,.08))
box('LongPlank',(0,0,0),(3.6,.18,.55),wood,.014)
for x in [-1.62,1.62]:box('ConnectionMarker',(x,.094,0),(.11,.007,.50),ink)
for z in [-.15,0,.15]:box('Lamination',(0,.093,z),(3.5,.004,.012),dark)
save_export('plank','props')

clear()
metal=mat('Cylinder | enamel teal',(.10,.40,.42),.35,.35);cap=mat('Cylinder | ivory end cap',(.85,.83,.69),.4,.25);orange=mat('Cylinder | axle orange',(.95,.28,.08),.42,.1)
bpy.ops.mesh.primitive_cylinder_add(vertices=32,radius=.36,depth=1.4,location=(0,0,0));o=bpy.context.object;o.name='CylinderShell';o.data.materials.append(metal);o.data.materials.append(cap)
for p in o.data.polygons:
    p.use_smooth=len(p.vertices)==4
    if len(p.vertices)>4:p.material_index=1
bevel=o.modifiers.new('Rolled edge','BEVEL');bevel.width=.015;bevel.segments=2;bpy.context.view_layer.objects.active=o;bpy.ops.object.modifier_apply(modifier=bevel.name)
for y in [-.53,.53]:
    bpy.ops.mesh.primitive_torus_add(major_radius=.36,minor_radius=.009,major_segments=32,minor_segments=8,location=xyz((0,y,0)));bpy.context.object.name='Rim';bpy.context.object.data.materials.append(orange)
save_export('cylinder','props')

manifest={'units':'meter','up_axis':'Y','map':{'path':'maps/test_yard.glb','author_id':'test_yard_v1','spawn':[0,1.1,10],'ramp':{'x':-7,'z_bottom':1,'z_top':-5,'height':2.2,'width':4},'platform':{'center':[-7,1.9,-8],'top':2.2},'door':{'x':7.4,'z':-8,'width':2.8,'clearance':2.7}},'props':[{'path':'props/crate.glb','author_id':'crate_v1','size':[1.10,1.08,1.10],'collision':'box'},{'path':'props/sphere.glb','author_id':'sphere_v1','size':[1.05,1.05,1.05],'collision':'convex'},{'path':'props/plank.glb','author_id':'plank_v1','size':[3.6,.198,.55],'collision':'box','connection_points':[[-1.62,0,0],[1.62,0,0]]},{'path':'props/cylinder.glb','author_id':'cylinder_v1','size':[.738,1.4,.738],'collision':'convex','connection_points':[[0,-.7,0],[0,.7,0]]}]}
with open(os.path.join(ROOT,'assets/manifest.json'),'w') as f:json.dump(manifest,f,indent=2)
print('Foundry Yard asset pipeline complete.')
