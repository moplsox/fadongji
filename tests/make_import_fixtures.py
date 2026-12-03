import json,struct,math,pathlib
root=pathlib.Path('/tmp/fieldworks_import_fixtures');root.mkdir(exist_ok=True)
def write(name,obj,binary=b''):
    js=json.dumps(obj,separators=(',',':')).encode();js+=b' '*((-len(js))%4)
    chunks=struct.pack('<II',len(js),0x4e4f534a)+js
    if binary:
        binary+=b'\0'*((-len(binary))%4)
        chunks+=struct.pack('<II',len(binary),0x004e4942)+binary
    (root/name).write_bytes(struct.pack('<III',0x46546c67,2,12+len(chunks))+chunks)
raw=(pathlib.Path(__file__).resolve().parents[1] / 'assets/props/crate.glb').read_bytes();n=struct.unpack_from('<I',raw,12)[0];obj=json.loads(raw[20:20+n]);binary=raw[28+n:]
obj['asset']['extras']={'fieldworks_id':'fixture_crate_v1'}
write('revision_a.glb',obj,binary)
obj['materials'][0]['pbrMetallicRoughness']['baseColorFactor']=[.1,.65,.8,1]
write('revision_b.glb',obj,binary)
obj['asset']['extras']['fieldworks_id']='../../outside'
write('invalid_author.glb',obj,binary)
write('no_mesh.glb',{'asset':{'version':'2.0'},'scene':0,'scenes':[{'nodes':[0]}],'nodes':[{'name':'EmptyOnly'}]})
verts=[(-.5,-.5,-.5),(.5,-.5,-.5),(.5,.5,-.5),(-.5,.5,-.5),(-.5,-.5,.5),(.5,-.5,.5),(.5,.5,.5),(-.5,.5,.5)]
indices=[0,2,1,0,3,2,4,5,6,4,6,7,0,1,5,0,5,4,3,7,6,3,6,2,1,2,6,1,6,5,0,4,7,0,7,3]
binary=b''.join(struct.pack('<3f',*p) for p in verts)+struct.pack('<36H',*indices)
base={'asset':{'version':'2.0'},'scene':0,'scenes':[{'nodes':[0]}], 'buffers':[{'byteLength':len(binary)}], 'bufferViews':[{'buffer':0,'byteOffset':0,'byteLength':96},{'buffer':0,'byteOffset':96,'byteLength':72}], 'accessors':[{'bufferView':0,'componentType':5126,'count':8,'type':'VEC3','min':[-.5,-.5,-.5],'max':[.5,.5,.5]},{'bufferView':1,'componentType':5123,'count':36,'type':'SCALAR'}],'meshes':[{'primitives':[{'attributes':{'POSITION':0},'indices':1}]}]}
base['nodes']=[{'name':'Parent','translation':[2,1,3],'scale':[2,3,.5],'rotation':[0,math.sqrt(.5),0,math.sqrt(.5)],'children':[1]},{'name':'VisibleCube','mesh':0,'translation':[1,.5,-2],'scale':[-1,.4,2]}]
write('nested_no_collider.glb',base,binary)
# A nondegenerate 2D mesh is valid with a thickened box, but cannot form a convex volume.
base['nodes']=[{'name':'Plane','mesh':0}];base['scenes']=[{'nodes':[0]}]
flat=b''.join(struct.pack('<3f',p[0],0,p[2]) for p in verts)+struct.pack('<36H',*indices)
base['accessors'][0]['min']=[-.5,0,-.5];base['accessors'][0]['max']=[.5,0,.5]
write('flat.glb',base,flat)
print(root)
