extends RefCounted
## One vertex-painted surface per articulated segment. Profiles use metres;
## the alpha channel encodes finish instead of transparency.

var surface := SurfaceTool.new()
static var paint: ShaderMaterial
static var palette := {}

func _init() -> void:
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	if paint == null:
		paint = ShaderMaterial.new()
		paint.shader = Shader.new()
		paint.shader.code = """shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
void fragment() {
	vec3 c = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) c = pow(c,vec3(2.2));
	float glow = 1.0 - smoothstep(0.01,0.08,COLOR.a);
	ALBEDO = c;
	ROUGHNESS = mix(0.23,0.74,COLOR.a);
	METALLIC = (1.0-COLOR.a) * 0.43;
	EMISSION = c * (glow * 1.45 + 0.028);
}"""
	surface.set_material(paint)

func finish() -> ArrayMesh:
	surface.index()
	return surface.commit()

func _p(p: Vector3, n: Vector3, c: Color) -> void:
	surface.set_normal(n)
	surface.set_color(c)
	surface.add_vertex(p)

func tri(a: Vector3,b: Vector3,c: Vector3,tint: Color) -> void:
	var n := (c-a).cross(b-a).normalized()
	_p(a,n,tint)
	_p(b,n,tint)
	_p(c,n,tint)

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color) -> void:
	tri(a,b,c,tint)
	tri(a,c,d,tint)

## Each row is [height, X radius, Z radius, Z shift, X shift].
func loft(rows: Array, tint: Color, count := 10, expn := 1.0, pose := Transform3D.IDENTITY) -> void:
	var prev := PackedVector3Array()
	for j in rows.size():
		var r: Array = rows[j]
		var center := Vector3(r[4] if r.size()>4 else 0.0,r[0],r[3] if r.size()>3 else 0.0)
		var ring := PackedVector3Array()
		for i in count:
			var theta := (float(i)+0.5) * TAU / count
			var u := cos(theta)
			var v := sin(theta)
			ring.append(pose*(center+Vector3(r[1]*signf(u)*pow(absf(u),expn),0,r[2]*signf(v)*pow(absf(v),expn))))
		for i in count:
			var k := (i+1)%count
			if j == 0:
				tri(pose*center,ring[k],ring[i],tint)
			else:
				quad(prev[i],prev[k],ring[k],ring[i],tint)
			if j == rows.size()-1:
				tri(pose*center,ring[i],ring[k],tint)
		prev = ring

func plate(p: Vector3,size: Vector3,tint: Color,rot := Vector3.ZERO,edge := 0.0) -> void:
	var b := Basis.from_euler(rot)
	var h := size*0.5
	if edge > 0.0001:
		var d := minf(h.x,minf(h.y,h.z))*minf(edge,0.9)
		loft([[-h.y,h.x-d,h.z-d],[-h.y+d,h.x,h.z],[h.y-d,h.x,h.z],[h.y,h.x-d,h.z-d]],tint,8,0.24,Transform3D(b,p))
		return
	var x := b.x*h.x
	var y := b.y*h.y
	var z := b.z*h.z
	var a := p-x-y-z
	var e := p-x-y+z
	var f := p+x-y+z
	var g := p+x+y+z
	var hh := p-x+y+z
	var bb := p+x-y-z
	var c := p+x+y-z
	var dd := p-x+y-z
	quad(a,bb,c,dd,tint)
	quad(e,hh,g,f,tint)
	quad(a,dd,hh,e,tint)
	quad(bb,f,g,c,tint)
	quad(a,e,f,bb,tint)
	quad(dd,c,g,hh,tint)

func pipe(a:Vector3,b:Vector3,r:float,tint:Color,end_r := -1.0,sides := 8) -> void:
	var dir := b-a
	var y := dir.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z)<0.9 else Vector3.UP).normalized()
	var tip := r if end_r<0 else end_r
	loft([[0,r,r],[dir.length(),tip,tip]],tint,sides,1,Transform3D(Basis(x,y,x.cross(y)),a))

func badge(p:Vector3,size:float,tint:Color,front := true) -> void:
	var b := Vector3(0,0.34*size,0)
	for s in [-1.0,1.0]:
		plate(p+b+Vector3(s*0.32*size,0,0),Vector3(size*0.8,size*0.21,0.003),tint,Vector3(0,0,s*0.50))
		plate(p-b+Vector3(s*0.32*size,0,0),Vector3(size*0.8,size*0.21,0.003),tint,Vector3(0,0,s*0.50))
