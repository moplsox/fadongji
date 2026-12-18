extends RefCounted
## Millimetre-space hard surface lofts. Cross-sections are CCW viewed
## from +Z. Group all rigid pieces of a moving part into one draw call.
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()
var parts := {}
var part_name := ""
var compact := false
var pivot := Vector3.ZERO
var pose := Transform3D.IDENTITY
static var material: ShaderMaterial
static var distant: StandardMaterial3D
var fabric := false
var accent := Color.TRANSPARENT

# Three tileable channels for the machined finish, woven panels, and grain.
# All guns and gloves share a single mipmapped swatch and shader.
static func _finish_material() -> ShaderMaterial:
	var detail := Image.create(128,128,false,Image.FORMAT_RGB8)
	var rand := RandomNumberGenerator.new()
	rand.seed = 187
	for y in 128:
		var line := rand.randf()
		for x in 128:
			var noise := rand.randf()
			var weave := .5+.24*cos((x+y)*PI*.5)+.23*sin((x-y)*PI*.25)
			detail.set_pixel(x,y,Color(.72*line+.28*noise,weave,noise))
	detail.generate_mipmaps()
	var result := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = """shader_type spatial;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 surface_uv;

void vertex() {
	vec3 a = abs(NORMAL);
	surface_uv = vec2(VERTEX.z, (a.x > a.y) ? VERTEX.y : VERTEX.x);
	if (a.z > max(a.x, a.y)) surface_uv = VERTEX.xy;
	surface_uv *= 9.0;
}

void fragment() {
	vec3 base = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) base = pow(base, vec3(2.2));
	vec3 pattern = texture(grain, surface_uv).rgb - vec3(0.5);
	float fabric = step(0.8, COLOR.a);
	float trim = 1.0 - step(0.10, COLOR.a);
	float fleck = mix(pattern.r * 0.20, pattern.g * 0.34, fabric) + pattern.b * 0.11;
	float rim = pow(1.0 - max(0.0, dot(normalize(NORMAL), VIEW)), 3.0);
	ALBEDO = base * (1.0 + fleck);
	ROUGHNESS = clamp(COLOR.a + pattern.b * 0.14 - fleck, 0.25, 0.93);
	METALLIC = (1.0 - fabric) * 0.43;
	EMISSION = base * (0.042 + trim * 0.61) + vec3(0.08,0.12,0.17)*rim;
}"""
	result.shader = shader
	result.set_shader_parameter("grain", ImageTexture.create_from_image(detail))
	return result

func begin(label: String, origin := Vector3.ZERO) -> void:
	if compact and not part_name.is_empty(): return
	finish()
	part_name = label
	pivot = origin

func finish() -> void:
	if vertices.is_empty(): return
	if compact and not distant:
		distant = StandardMaterial3D.new()
		distant.vertex_color_use_as_albedo = true
		distant.vertex_color_is_srgb = true
		distant.roughness = 0.52
		distant.metallic = 0.18
	elif not compact and not material:
		material = _finish_material()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, distant if compact else material)
	parts[part_name] = [mesh, pivot * 0.001]
	vertices = PackedVector3Array()
	normals = PackedVector3Array()
	colors = PackedColorArray()
	indices = PackedInt32Array()

func _face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	var normal := (c-a).cross(b-a).normalized()
	var i := vertices.size()
	var color := tint.darkened(clampf(-normal.y * 0.12, 0, 0.12))
	if not compact:
		color.a = .06 if tint==accent else (.86 if fabric else .54-.17*tint.v)
	for v:Vector3 in [a,b,c,d]:
		vertices.push_back((v-pivot)*0.001)
		normals.push_back(normal)
		colors.push_back(color)
	indices.append_array(PackedInt32Array([i,i+1,i+2,i,i+2,i+3]))

func loft(origin: Vector3, layers: Array, tint: Color, rotation := Basis.IDENTITY, sides := 0, closed := true) -> void:
	# z, width, height, bevel, optional vertical and lateral translation
	var matrix := pose * Transform3D(rotation, origin)
	var rings := []
	for s:Array in layers:
		var shift := Vector3(s[5] if s.size()>5 else 0, s[4] if s.size()>4 else 0, s[0])
		var x := float(s[1])*0.5
		var y := float(s[2])*0.5
		var ring := PackedVector3Array()
		if sides:
			for i in sides:
				var a := TAU * (i + 0.5) / sides
				ring.push_back(matrix * (shift + Vector3(x*cos(a), y*sin(a), 0)))
		else:
			var e := clampf(s[3], 0.01, minf(x,y)*0.97)
			for p:Vector2 in [Vector2(x,y-e),Vector2(x-e,y),Vector2(e-x,y),Vector2(-x,y-e),Vector2(-x,e-y),Vector2(e-x,-y),Vector2(x-e,-y),Vector2(x,e-y)]:
				ring.push_back(matrix * (shift+Vector3(p.x,p.y,0)))
		rings.append(ring)
	var n:int = rings[0].size()
	for j in rings.size()-1:
		var a:PackedVector3Array = rings[j]
		var b:PackedVector3Array = rings[j+1]
		for i in n:
			var k := (i+1)%n
			_face(a[i], b[i], b[k], a[k], tint)
	if not closed: return
	for j in [0,-1]:
		var ring: PackedVector3Array = rings[j]
		if j==-1: ring.reverse()
		for i in range(1,n-1,2):
			_face(ring[0], ring[i], ring[i+1], ring[i+2], tint)

func block(p: Vector3, size: Vector3, tint: Color, edge := 2.0, rot := Basis.IDENTITY) -> void:
	var x:=size.x
	var y:=size.y
	var z:=size.z*0.5
	var b := minf(edge*0.38, minf(z*0.45,minf(x,y)*0.21))
	if b < 0.65 or compact:
		loft(p, [[-z,x,y,edge],[z,x,y,edge]],tint,rot)
	else:
		loft(p, [[-z,x-b*2,y-b*2,edge-b],[b-z,x,y,edge],[z-b,x,y,edge],[z,x-b*2,y-b*2,edge-b]],tint,rot)

func barrel(p: Vector3, diameter: float, length: float, tint: Color, rot := Basis.IDENTITY, sides := 12) -> void:
	loft(p,[[-length*0.5,diameter,diameter],[length*0.5,diameter,diameter]],tint,rot,sides)

func segment(a: Vector3, b: Vector3, width: float, height: float, tint: Color, sides := 8, taper := 0.9) -> void:
	var axis := (a-b).normalized()
	var aim := Basis.looking_at(axis, Vector3.FORWARD if absf(axis.y)>0.9 else Vector3.UP)
	var z := a.distance_to(b)*0.5
	loft((a+b)*0.5,[[-z,width,height,2], [z,width*taper,height*taper,2]],tint,aim,sides)

static func spawn(parts_data: Dictionary, label: String) -> Node3D:
	var result := Node3D.new()
	result.name = label
	for key:String in parts_data:
		var part := MeshInstance3D.new()
		part.name = key
		part.mesh = parts_data[key][0]
		part.position = parts_data[key][1]
		result.add_child(part)
	return result
