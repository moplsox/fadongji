extends RefCounted
## Street kit builder. Local +Z is the outward normal of a shopfront.
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
var frame := Transform3D.IDENTITY
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var tints := PackedColorArray()
var finishes := PackedVector2Array()
var indices := PackedInt32Array()

func facing(center: Vector3, outward: Vector3) -> void:
	frame = Transform3D(Basis(Y.cross(outward),Y,outward),center)

func reset() -> void:
	frame = Transform3D.IDENTITY

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,color: Color,kind := 2) -> void:
	var k := vertices.size()
	var n := frame.basis*((b-a).cross(c-a)).normalized()
	var finish := Vector2(kind,0)
	vertices.append_array([frame*a,frame*b,frame*c,frame*d])
	normals.append_array([n,n,n,n])
	tints.append_array([color,color,color,color])
	finishes.append_array([finish,finish,finish,finish])
	indices.append_array([k,k+2,k+1,k,k+3,k+2])

func face(p: Vector3,w: Vector3,h: Vector3,c: Color,kind := 2) -> void:
	quad(p-w-h,p+w-h,p+w+h,p-w+h,c,kind)

func box(p: Vector3,size: Vector3,c: Color,kind := 2,rot := Basis.IDENTITY) -> void:
	var x := rot.x*size.x*.5
	var y := rot.y*size.y*.5
	var z := rot.z*size.z*.5
	face(p+x,-z,y,c,kind)
	face(p-x,z,y,c,kind)
	face(p+z,x,y,c,kind)
	face(p-z,-x,y,c,kind)
	face(p+y,x,-z,c,kind)
	face(p-y,x,z,c.darkened(.18),kind)

func beam(a: Vector3,b: Vector3,r: float,c: Color,kind := 2) -> void:
	var d := (b-a).normalized()
	var w := (Z if absf(d.y)>.94 else Y).cross(d).normalized()
	box((a+b)*.5,Vector3(r,r,a.distance_to(b)),c,kind,Basis(w,d.cross(w),d))

func round_pipe(a: Vector3,b: Vector3,r: float,c: Color,steps := 10,kind := 2,taper := 1.) -> void:
	var d := (b-a).normalized()
	var w := (Z if absf(d.y)>.94 else Y).cross(d).normalized()*r
	var v := d.cross(w)
	var prev := w
	for j in steps:
		var angle := TAU*(j+1)/steps
		var next := w*cos(angle)+v*sin(angle)
		quad(a+prev,a+next,b+next*taper,b+prev*taper,c,kind)
		quad(b,b+prev*taper,b+next*taper,b,c,kind)
		quad(a,a+next,a+prev,a,c,kind)
		prev = next

func cable(a: Vector3,b: Vector3,slack: float,r: float,c: Color) -> void:
	var prev := a
	for i in range(1,11):
		var t := i*.1
		var p := a.lerp(b,t)-Y*4*slack*t*(1.-t)
		beam(prev,p,r,c)
		prev = p

func stroke(a: Vector3,b: Vector3,r: float,c: Color,kind := 4,normal := Z) -> void:
	var axis := (b-a).normalized()
	face((a+b)*.5,(b-a)*.5+axis*r*.4,normal.cross(axis)*r*.5,c,kind)

# Original single-line stencil alphabet. Coordinates run from the top left,
# on a 4 by 6 unit cap grid. Whitespace splits the strokes.
const FONT := {
	"A":"060110304146 0343","B":"060030414223034344453606","C":"401001051646",
	"D":"06003041453606","E":"40000646 0333","F":"400006 0333","G":"401001051636454323",
	"H":"0006 4046 0343","I":"0040 2026 0646","J":"40451605","K":"0006 40033646",
	"L":"000646","M":"0600234046","N":"06004640","O":"100105163645413010",
	"P":"06003041423303","Q":"100105163645413010 2446","R":"06003041423303 2346",
	"S":"40100102133344453606","T":"0040 2026","U":"000516364540","V":"002640",
	"W":"0016233640","X":"0046 4006","Y":"002340 2326","Z":"00400646",
	"0":"100105163645413010 0541","1":"012026 0646","2":"01103041420646","3":"0040233344453606",
	"4":"000343 3036","5":"4000033344453606","6":"40100105163645443303","7":"004016",
	"8":"1001021342413010 133344453616050413","9":"43130201103041453606",
	"-":"0343","/":"0640","+":"0343 2125",">":"004306","<":"400346"
}

func text(p: Vector3,word: String,height: float,c: Color,kind := 4,flat := false) -> void:
	var step := height/6.
	var normal := Y if flat else Z
	var down := Z if flat else -Y
	for i in word.length():
		var center := p+X*(i-(word.length()-1)*.5)*height
		var code: String = FONT.get(word[i],"")
		for line in code.split(" ",false):
			var prev := Vector3.ZERO
			for j in range(0,line.length()-1,2):
				var pt := center+(X*(int(line[j])-2)+down*(int(line[j+1])-3))*step
				if j: stroke(prev,pt,step*.94,c,kind,normal)
				prev = pt

func install(parent: Node,material: Material,label: String) -> MeshInstance3D:
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_COLOR] = tints
	data[Mesh.ARRAY_TEX_UV2] = finishes
	data[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	mesh.surface_set_material(0,material)
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	parent.add_child(instance)
	return instance
