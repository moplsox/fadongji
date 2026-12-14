extends Node3D
## Distant skyline, working port and a row of palms along the waterfront.
## All solid trees lie within the playable district; other scenery is beyond it.
## Positions are in the map's metre frame. +X is east, −Z faces the harbour.

const SUN := Vector3(0.615,0.399,-0.732)
const SKY := preload("res://assets/harbor/afternoon.gdshader")
const WATER := preload("res://assets/harbor/estuary.gdshader")
const WINDOWS := preload("res://assets/harbor/glass.gdshader")
const R := Vector3.RIGHT
const U := Vector3.UP
const Z := Vector3.BACK

var _world: WorldEnvironment
var _sun: DirectionalLight3D
var _old_environment: Environment
var _old_sun := {}
var _rng := RandomNumberGenerator.new()
var _traffic: MultiMesh
var _lanes: Array[Vector3] = []

# Batch static geometry by material; the hundreds of window grids need one draw.
class Batch:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color, uv := Vector2.ONE) -> void:
		var i := points.size()
		var normal := (b-a).cross(d-a).normalized()
		points.append_array([a,b,c,d])
		uvs.append_array([Vector2.ZERO,Vector2(uv.x,0),uv,Vector2(0,uv.y)])
		for j in 4:
			normals.append(normal)
			colors.append(tint)
		indices.append_array([i,i+2,i+1,i,i+3,i+2])

	func face(p: Vector3, h: Vector3, v: Vector3, tint: Color, uv := Vector2.ONE) -> void:
		quad(p-h-v,p+h-v,p+h+v,p-h+v,tint,uv)

	func block(p: Vector3, size: Vector3, tint: Color) -> void:
		var x := R * size.x * 0.5
		var y := U * size.y * 0.5
		var z := Z * size.z * 0.5
		face(p+x,-z,y,tint)
		face(p-x,z,y,tint)
		face(p+z,x,y,tint)
		face(p-z,-x,y,tint)
		face(p+y,x,-z,tint)
		face(p-y,x,z,tint.darkened(0.23))

	func beam(a: Vector3, b: Vector3, radius: float, tint: Color, taper := 1.0) -> void:
		var axis := (b-a).normalized()
		var side := axis.cross(U if absf(axis.y) < 0.98 else Z).normalized()*radius
		var up := axis.cross(side)
		var v := [up,side,-up,-side]
		for j in 4:
			var n: Vector3 = v[j]
			var m: Vector3 = v[(j+1)%4]
			quad(a+m,a+n,b+n*taper,b+m*taper,tint)

	func mesh(mat: Material) -> ArrayMesh:
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = points
		data[Mesh.ARRAY_NORMAL] = normals
		data[Mesh.ARRAY_COLOR] = colors
		data[Mesh.ARRAY_TEX_UV] = uvs
		data[Mesh.ARRAY_INDEX] = indices
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
		result.surface_set_material(0,mat)
		return result

func build(host: Node) -> void:
	_plant_quay()
	if DisplayServer.get_name() == "headless": return
	_rng.seed = 104723
	for child in host.get_children():
		if child is WorldEnvironment: _world = child
		if child is DirectionalLight3D: _sun = child
	var noise := FastNoiseLite.new()
	noise.seed = 341
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 5
	noise.frequency = 0.024
	var image := noise.get_seamless_image(512,512)
	image.generate_mipmaps()
	var weather := ImageTexture.create_from_image(image)
	_light(weather)
	var waves := ShaderMaterial.new()
	waves.shader = WATER
	waves.set_shader_parameter("swell",weather)
	waves.set_shader_parameter("toward_sun",SUN.normalized())
	var bay := Batch.new()
	bay.face(Vector3(0,-1.78,-254),R*620,-Z*228,Color.WHITE)
	_add_mesh("Estuary",bay.mesh(waves))
	var port := Batch.new()
	_coast(port)
	_bridge(port)
	_crossing()
	_terminals(port)
	_add_mesh("Port",port.mesh(_mat()))
	var city := Batch.new()
	var fronts := Batch.new()
	_district(city,fronts)
	var glass := ShaderMaterial.new()
	glass.shader = WINDOWS
	_add_mesh("Glass",fronts.mesh(glass))
	_add_mesh("Roofs",city.mesh(_mat()))
	_plantings()

func cleanup() -> void:
	if is_instance_valid(_world):
		_world.environment = _old_environment
	if is_instance_valid(_sun):
		for key in _old_sun: _sun.set(key,_old_sun[key])
	_sun = null
	_world = null

func _exit_tree() -> void:
	cleanup()

func _light(weather: Texture2D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = SKY
	mat.set_shader_parameter("weather",weather)
	mat.set_shader_parameter("toward_sun",SUN.normalized())
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.sky_material = mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c2dbfb")
	env.ambient_light_energy = 0.49
	env.fog_enabled = true
	env.fog_light_color = Color("aac0da")
	env.fog_sky_affect = 0.0
	env.fog_density = 0.0022
	env.fog_sun_scatter = 0.09
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	if is_instance_valid(_world):
		_old_environment = _world.environment
		_world.environment = env
	if is_instance_valid(_sun):
		for key in ["basis","light_color","light_energy","shadow_enabled","directional_shadow_max_distance","shadow_blur"]:
			_old_sun[key] = _sun.get(key)
		_sun.basis = Basis.looking_at(-SUN, U)
		_sun.light_color = Color("ffdaab")
		_sun.light_energy = 0.835
		_sun.shadow_enabled = true
		_sun.directional_shadow_max_distance = 60.0
		_sun.shadow_blur = 1.45

func _mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.84
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _add_mesh(label: String, data: Mesh) -> void:
	var inst := MeshInstance3D.new()
	inst.name = label
	inst.mesh = data
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)

func _rand(lo: float, hi: float) -> float:
	return _rng.randf_range(lo,hi)

func _coast(port: Batch) -> void:
	# Three mountain silhouettes recede into the sea mist.
	for row in 3:
		var dist := 315.0 + row * 95.0
		var peak := Vector3.ZERO
		for i in 221:
			var x := (i-110.0)*dist*0.024
			var h := 33.0 + 11.0*row + sin(i*0.147+row)*14.0 + cos(i*0.34-row)*7.0 + _rand(-2,2)
			var next := Vector3(x,h,-dist)
			if i > 0:
				port.quad(Vector3(peak.x,-2,-dist),Vector3(x,-2,-dist),next,peak,Color("415768"))
			peak = next
	# South bank and the continuation of the quays meet the map at its
	# outside retaining walls. No raised surfaces under the stadium or roads.
	port.block(Vector3(6,-2.55,273.0),Vector3(620,5,238),Color("646967"))
	port.block(Vector3(2,-2,-289),Vector3(640,6,66),Color("485558"))
	for side in [-1,1]:
		var edge := 142.0 if side > 0 else -130.0
		port.block(Vector3(edge+side*105,-2.55,-41),Vector3(210,5,390),Color("73716a"))
		port.block(Vector3(edge+side*4.2,-0.12,64),Vector3(8.4,0.22,180),Color("647350"))
		for j in 28:
			port.block(Vector3(edge+side*14.5,-0.065,6*j-22),Vector3(0.14,0.06,3),Color("d8ceac"))
		# The outer dock edges are reinforced with sheet piles and bumpers.
		for j in 30:
			var p := Vector3(edge,0,-31-6.0*j)
			port.block(p-U*1.18,Vector3(0.5,2.65,0.58),Color("3e4341"))
			port.block(p+U*0.18,Vector3(0.66,0.32,0.72),Color("cb9651"))
		port.block(Vector3(edge+side*1.9,0.25,-124),Vector3(4,0.52,196),Color("828074"))

func _bridge(port: Batch) -> void:
	var concrete := Color("d8d4c9")
	var girder := Color("3d5467")
	# Nearer cable plane stands out against the darker portal beams.
	var z := -171.0
	port.block(Vector3(0,12.6,z),Vector3(340,2.2,13),girder)
	port.block(Vector3(0,13.9,z),Vector3(340,0.7,14),concrete)
	port.block(Vector3(0,15.1,z+6.85),Vector3(340,0.31,0.27),concrete)
	for j in 86:
		var x := j*4-170
		port.block(Vector3(x,14.59,z+6.8),Vector3(0.24,1.24,0.24),girder)
		if j%3 == 0: port.block(Vector3(x,12.73,z+6.6),Vector3(0.22,2.13,0.28),concrete)
	for x in [-142,-106,-75,-29,50,96,128,158]:
		port.block(Vector3(x,4.4,z),Vector3(3,15,10),girder)
		port.block(Vector3(x,10.8,z),Vector3(4,1.8,13),concrete)
	for x in [-29,50]:
		var foot := Vector3(x,-1,z)
		port.block(foot,Vector3(8,4,24),girder)
		for side in [-1,1]:
			var base: Vector3 = foot + Z*side*8.6
			var tip := Vector3(x,61,z+3.7*side)
			var knee := Vector3(x,14,z+7.25*side)
			port.beam(base,knee,3.2,concrete,0.8)
			port.beam(knee,tip,2.65,concrete,0.57)
			port.beam(knee+Z*2.47,tip+Z*1.42,0.37,girder,0.66)
			port.block(tip,Vector3(2.2,0.75,2.2),Color("de634b"))
			if side < 0: continue
			for j in range(1,11):
				for direction in [-1,1]:
					var anchor := Vector3(x+direction*(4.8+3.36*j),14.2,z+6.1)
					port.beam(anchor,tip-U*(1.0+1.8*(10-j)),0.16,Color("937f6b"))
		port.block(Vector3(x,51.5,z),Vector3(2.5,2.1,10),concrete)
	for i in range(-12,13):
		var base := Vector3(12*i,14,z+5)
		port.beam(base,base+U*3.6,0.106,girder)

		port.beam(base+U*3.6,base+Vector3(0,4.1,-1.04),0.092,girder)
		port.block(base+Vector3(0,4.1,-1.04),Vector3(0.45,0.22,0.94),concrete)

func _crossing() -> void:
	# Two columns of traffic are rendered as one mesh. The opposing banks
	# hide lane ends from street level and the active town stays pedestrian.
	var coach := Batch.new()
	coach.block(Vector3(0,0.68,0),Vector3(9,1.08,2.25),Color("d96a3e"))
	coach.block(Vector3(0,1.93,0),Vector3(8.95,1.38,2.23),Color("273f57"))
	coach.block(Vector3(0,2.72,0),Vector3(9,0.23,2.27),Color("eee7cc"))
	coach.block(Vector3(-1.4,2.92,0),Vector3(3.95,0.21,1.8),Color("adacae"))
	for i in [-1,1]:
		for k in 7:
			coach.block(Vector3(1.28*k-4.28,1.87,i*1.12),Vector3(0.13,1.45,0.07),Color("c7bdad"))
		coach.block(Vector3(2.7*i,0.1,0),Vector3(1.1,0.67,2.35),Color("24272b"))
	_traffic = MultiMesh.new()
	_traffic.transform_format = MultiMesh.TRANSFORM_3D
	_traffic.mesh = coach.mesh(_mat())
	for k in 2:
		var x := -140.0
		while x < 155:
			_lanes.append(Vector3(x,14.58,-168.8 if k==0 else -173.2))
			x += _rand(44,100)
	_traffic.instance_count = _lanes.size()
	var vehicles := MultiMeshInstance3D.new()
	vehicles.multimesh = _traffic
	vehicles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(vehicles)
	_advance_lanes(0.0)

func _process(delta: float) -> void:
	if _traffic: _advance_lanes(delta)

func _advance_lanes(delta: float) -> void:
	for i in _lanes.size():
		var lane := _lanes[i]
		lane.x = wrapf(lane.x+delta*(10.7 if lane.z < -171 else -12.8),-165,165)
		_lanes[i] = lane
		var frame := Basis.IDENTITY if i%3==0 else Basis.from_scale(Vector3(0.56,0.61,0.81))
		_traffic.set_instance_transform(i,Transform3D(frame,lane))

func _terminals(port: Batch) -> void:
	var steel := Color("be5935")
	var metal := Color("353e45")
	var bone := Color("ede1d0")
	for x in [-120,-99,-78]:
		var base := Vector3(x,0,-104.0 + x * 0.18)
		port.block(base - U*0.8,Vector3(92,4,20),Color("525a5b"))
		var h := _rand(23,35)
		var hinge := base + U*h
		var top := hinge + U*12
		var end := hinge + Vector3(27,_rand(1,16),0)
		for side in [-1,1]:
			var foot: Vector3 = base+Z*side*3
			var apex: Vector3 = hinge+Z*side*1.4
			port.beam(foot-R*6,apex,1.25,steel,0.48)
			port.beam(foot+R*4,apex,1.25,steel,0.48)
			port.beam(apex,top,0.64,steel)
			port.beam(foot+Vector3(-4,10,0),foot+Vector3(2.8,10,0),0.45,metal)
		port.beam(hinge-R*8,end,0.84,steel)
		port.beam(top,hinge-R*8,0.20,metal)
		port.beam(top,end,0.2,metal)
		port.beam(top,hinge.lerp(end,0.51),0.16,metal)
		port.block(hinge-R*6,Vector3(6,3.4,4.2),bone)
		port.beam(end,end-U*10,0.1,metal)
		port.block(end-U*10,Vector3(2,0.7,1),metal)
	# Feeder vessel and its stacks of containers.
	var ship := Vector3(-52,0,-89)
	port.block(ship,Vector3(57,4.2,10),metal)
	port.block(ship-U*1.2,Vector3(57.3,1.4,10.3),Color("af4832"))
	for j in 2:
		var z := 5 if j == 0 else -5
		port.quad(ship+Vector3(28,-2,z),ship+Vector3(33,-2,0),ship+Vector3(36,2.35,0),ship+Vector3(28,2.35,z),metal)
	port.block(ship+U*2.1,Vector3(57,0.6,10),steel)
	port.block(ship+Vector3(-24,6,0),Vector3(5,10,8),bone)
	port.block(ship+Vector3(-24,11,0),Vector3(6.5,1.5,9),metal)
	port.block(ship+Vector3(-24,11.9,0),Vector3(6.9,0.55,9.4),bone)
	port.beam(ship-R*24+U*12,ship-R*24+U*16,0.23,metal)
	port.beam(ship-R*25+U*15,ship-R*23+U*15,0.19,metal)
	for i in 7:
		for j in _rng.randi_range(1,3):
			var tint := [Color("44727b"),Color("aa5238"),Color("ac8357"),Color("edefea")]
			var finish: Color = tint[_rng.randi()%4]
			var center := ship+Vector3(i*6.3-15,3.6+j*2.36,0)
			port.block(center,Vector3(6.1,2.27,7.4),finish)
			for rib in 10:
				port.face(center+Vector3(rib*0.58-2.65,0,3.725),R*0.075,U*0.92,finish.darkened(0.15))
	for j in range(-2,3):
		var post := ship + Vector3(-24+j*1.1,11.16,4.52)
		port.block(post,Vector3(0.11,1.5,0.08),bone)
	for j in 22:
		var rail := ship+Vector3(j*2.54-26,2.4,4.9)
		port.beam(rail,rail+U*0.88,0.062,bone)
	port.beam(ship+Vector3(-28,3.2,4.9),ship+Vector3(29,3.2,4.9),0.044,bone)
	port.block(ship+Vector3(-26,13.5,0),Vector3(1.79,2.63,4.0),steel)
	port.block(ship+Vector3(-26,14.74,0),Vector3(1.91,0.38,4.1),metal)
	# Small sailboats break up the opposite shoreline.
	for i in 5:
		var keel := Vector3(_rand(26,95),-1.6,_rand(-110,-55))
		var mast := keel+U*_rand(8.5,14)
		var aft := keel - R*4
		var prow := keel + R*5.6
		var deck := keel + U*0.95
		for side in [-1,1]:
			var edge: Vector3 = Z*side
			var stern := aft+U*0.81+edge*1.13
			var hip := deck+R*1.95+edge*1.28
			port.quad(aft-U*0.53+edge*0.81,keel+R*2+edge-U*0.53,hip,stern,bone)
			port.quad(keel+R*2+edge-U*0.53,prow-U*0.46,prow+U*1.15,hip,bone)
			port.beam(stern-U*0.25,hip-U*0.25,0.080,metal)
			port.beam(hip-U*0.25,prow+U*0.9,0.083,metal)
			port.block(deck+edge*0.72,Vector3(3.4,0.93,0.16),metal)
		port.block(deck+U*0.55,Vector3(3.9,0.20,1.8),bone)
		port.beam(keel,mast,0.092,metal)
		port.beam(keel+U*1.9,keel+U*1.88+R*4.1,0.082,metal)
		port.beam(mast,prow+U*1.15,0.035,metal)
		port.quad(keel+U*2.0,keel+U*2.0+R*4.1,mast+R*0.26-U*0.24,mast-U*0.19,bone)
		port.quad(keel+U*2.15-R*3.85,keel+U*2.05-R*0.42,mast-U*0.97-R*0.21,mast-U*1.2-R*0.40,Color("f0a652") if i==2 else Color("acc3cd"))
		port.beam(mast-U*1.2,keel+U*2.15-R*3.85,0.049,metal)

func _district(city: Batch, fronts: Batch) -> void:
	# Keep the cable span visible between the two clusters of towers on
	# the opposite shore. Lower buildings occupy the near side of each row.
	for i in range(-9,10):
		var h := _rand(26,84)
		if absi(i) < 3: h *= 0.22
		_tower(city,fronts,i*29.0,-273.0,h)
		if i > 3 or i < -2:
			_tower(city,fronts,i*29.0-14.0,-309.0,_rand(40,111))
	for row in 2:
		var setback := 34.0 + row*45.0
		for i in range(-6,7):
			var height := _rand(12,42) if row==0 else _rand(35,123)
			_tower(city,fronts,i*30.0+6+row*11,154+setback+_rand(-4,4),height)
		for side in [-1,1]:
			var edge := 142.0 if side > 0 else -130.0
			for j in range(-4,6):
				var z := j*30.0+row*14
				var height := _rand(14,55) if row==0 else _rand(43,102)
				if j < -1: height *= 0.40
				_tower(city,fronts,edge+side*(setback+_rand(-5,5)),z,height)
			if row == 1: continue
			for z in range(-18,154,18):
				var post := Vector3(edge+side*9,0,z)
				city.beam(post,post+U*7,0.115,Color("343f43"),0.6)
				city.beam(post+U*6.65,post+U*7.35+R*side*1.9,0.11,Color("343f43"))
				city.block(post+U*7.3+R*side*1.8,Vector3(1.05,0.18,0.37),Color("f4debc"))

func _tower(city: Batch, fronts: Batch, x: float, z: float, h: float) -> void:
	var w := _rand(13,24)
	var d := _rand(14,24)
	var tint := Color("344d5f").lerp(Color("bbab98"),_rand(0,1))
	if absf(x) < 95 and z > 25 and fmod(absf(x),4.75) < 2:
		tint = Color("91594a").lerp(Color("61473d"),_rand(0,1))
	var concrete := tint.lightened(0.09)
	var top := Vector3(x,h,z)
	var center := top - U*h*0.5
	var style := _rand(0.03,0.88)
	if h > 45 and style > 0.61:
		_crown(city,fronts,center,w,d,h,tint)
		return
	for i in 4:
		var extent := w if i%2 == 0 else d
		var dx := extent*0.5
		var dz := (d if i%2 == 0 else w)*0.5
		var side := R.rotated(U,i*PI/2)
		var outward := side.cross(U)
		var p := center+outward*dz
		fronts.face(p,side*dx,U*h*0.5,Color(tint,style),Vector2(roundf(extent/1.7),roundf(h/2.95)))
		city.block(p+side*dx,Vector3(0.69,h,0.69),concrete)
		city.block(p-U*(h*0.5-1.97),side.abs()*extent+Vector3(0.74,3.94,0.74),tint.darkened(0.24))
		city.block(p-U*(h*0.5-3.89),side.abs()*extent+Vector3(1.89,0.33,1.89),concrete)
		if style > 0.76 and h < 50:
			var band := side.abs()*extent + Vector3(1.1,0.34,1.1)
			for j in range(3,int(h),3):
				city.block(p + U*(j-0.5*h),band,concrete)
		elif style > 0.33:
			for j in [-1,1]:
				city.block(p+side*dx*0.72*j,Vector3(0.38,h,0.38),concrete)
	city.block(top,Vector3(w+0.58,0.83,d+0.58),concrete)
	if h > 30 and style < 0.39:
		var wing := Vector3(w*0.46,h*0.37,d*0.47)
		var wing_origin := Vector3(x+0.27*w,h,z-0.18*d)
		for i in 4:
			var side := R.rotated(U,i*PI/2)
			var out := side.cross(U)
			var front := wing.x if i%2==0 else wing.z
			var depth := wing.z if i%2==0 else wing.x
			fronts.face(wing_origin + U*wing.y*0.5 + out*depth*0.5,side*front*0.5,U*wing.y*0.5,Color(tint,0.36),
				Vector2(roundf(front/1.7),roundf(wing.y/2.95)))
		city.block(wing_origin+U*wing.y,Vector3(wing.x+0.26,0.57,wing.z+0.26),concrete)
		city.block(wing_origin+U*(wing.y+0.71),Vector3(wing.x*0.73,1.32,wing.z*0.82),tint)
	city.block(top+U*1.25,Vector3(w*0.65,2.65,d*0.56),tint.darkened(0.18))
	if style > 0.40:
		for j in 3:
			var pos := top + Vector3((j-1)*1.85,1.14,-d*0.38)
			city.block(pos,Vector3(1.48,1.54,1.54),Color("a09c92"))
			city.block(pos-Z*0.77,Vector3(1.18,0.92,0.09),Color("464b4c"))
	if h > 50:
		city.block(top+U*3,Vector3(w*0.35,5,d*0.36),concrete)
		city.beam(top,top+U*12,0.34,tint,0.25)
		city.block(top+U*12,Vector3(0.48,0.55,0.48),Color("dc7044"))

# A faceted tower with a recessed lantern breaks up the flat rooftops.
func _crown(city: Batch, fronts: Batch, center: Vector3, w: float, d: float, h: float, tint: Color) -> void:
	var finish := Color("304957").lerp(tint,0.28)
	var top := center + U*h*0.5
	for j in 12:
		var a := TAU*j/12.0
		var b := TAU*(j+1)/12.0
		var left := Vector3(cos(a)*w*0.55,0,sin(a)*d*0.55)
		var right := Vector3(cos(b)*w*0.55,0,sin(b)*d*0.55)
		var glass_base := top-U*h
		var rib := 0.44 + 0.128*w*cos(a) + 0.23*w
		fronts.quad(glass_base+right,glass_base+left,top+left,top+right,Color(finish,0.12),Vector2(4,roundf(h/3.34)))
		city.beam(glass_base+left,top+left+U*rib,0.18,finish.lightened(0.23))
		city.beam(top+left,top+right,0.44,finish.lightened(0.30))
		city.beam(top+left+U*rib,top+right+U*(0.44+0.128*w*cos(b)+0.23*w),0.20,finish.lightened(0.34))
		city.quad(top+left,top+right,top+right*0.32,top+left*0.32,tint)
	city.block(top,Vector3(w*0.58,7.5,d*0.55),finish)
	city.beam(top,top+U*10,0.25,tint,0.35)

func _plant_quay() -> void:
	var points: Array[Vector3] = [Vector3(28,0,25),Vector3(33,0,25),Vector3(-18,0,24),Vector3(-9,0,24)]
	for x in [-115,-101,-93,-85,-77,-69,-61,-53,-39,44,52,60,68,76,84,92,100,108,116,124,132]:
		points.append(Vector3(x,0,-22.6))
	var trunks := StaticBody3D.new()
	trunks.name = "QuayPalms"
	trunks.collision_layer = 1
	add_child(trunks)
	var shape := CylinderShape3D.new()
	shape.height = 6.5
	shape.radius = 0.24
	for point in points:
		var collider := CollisionShape3D.new()
		collider.shape = shape
		collider.position = point + U * shape.height * 0.5
		trunks.add_child(collider)
	if DisplayServer.get_name() == "headless": return
	# Several different crowns, instanced along the promenade.
	_rng.seed = 220817
	for i in 3:
		var tree := Batch.new()
		_palm(tree, Vector3.ZERO)
		var copies := MultiMesh.new()
		copies.transform_format = MultiMesh.TRANSFORM_3D
		copies.mesh = tree.mesh(_mat())
		var subset := range(i,points.size(),3)
		copies.instance_count = subset.size()
		for j in subset.size():
			var basis := Basis(U,_rand(0,TAU)).scaled(Vector3(1,_rand(0.90,1.12),1))
			copies.set_instance_transform(j,Transform3D(basis,points[subset[j]]))
		var grove := MultiMeshInstance3D.new()
		grove.name = "Palm%d" % i
		grove.multimesh = copies
		add_child(grove)

func _plantings() -> void:
	var trees := Batch.new()
	var bark := Color("523f2d")
	for i in 7:
		var trunk := U*_rand(2.6,4.9)
		var fork := U*1.5
		var phi := TAU*i/7
		var out := Vector3(cos(phi),0,sin(phi))
		var tip := trunk+out*_rand(0.95,2.25)
		trees.beam(Vector3.ZERO, fork+out*0.13,0.118,bark,0.85)
		trees.beam(fork+out*0.13, tip,0.1,bark,0.54)
		for j in 5:
			var centre := tip+Vector3(_rand(-1.1,1.1),_rand(0.5,1.8),_rand(-1.1,1.1))
			trees.beam(tip,centre,0.047,bark,0.27)
			for k in 21:
				var n := Vector3(_rand(-1,1),_rand(-1,1),_rand(-1,1)).normalized()
				var p := centre + n*_rand(0.43,1.32)
				var side := n.cross(U).normalized()
				var forward := n.cross(side).normalized()
				var color := Color("16251e").lerp(Color("92963c"),clampf(_rand(-0.17,0.48)+0.52*n.dot(SUN),0,1))
				var w := _rand(0.14,0.32)
				var d := _rand(0.12,0.30)
				trees.quad(p-side*w,p-forward*d,p+side*w,p+forward*d*1.52,color)
	var copies := MultiMesh.new()
	copies.transform_format = MultiMesh.TRANSFORM_3D
	copies.mesh = trees.mesh(_mat())
	var origins: Array[Vector3] = []
	for x in range(-128,142,8):
		origins.append(Vector3(x,0.0,_rand(158.5,162.5)))
	for z in range(-19,154,7):
		origins.append(Vector3(_rand(146.2,148.2),0.0,z+2.0))
		origins.append(Vector3(_rand(-137.3,-134.8),0.0,z))
	var tree_count := origins.size()
	for x in range(-121,140,6):
		origins.append(Vector3(x,0,155.5))
	copies.instance_count = origins.size()
	for i in origins.size():
		var s := _rand(0.92,1.45)
		var basis := Basis(U,_rand(0,TAU)).scaled(Vector3(s,_rand(1.0,1.8),s))
		if i >= tree_count:
			basis = basis.scaled(Vector3(0.52,0.19,0.52))
		copies.set_instance_transform(i,Transform3D(basis,origins[i]))
	var grove := MultiMeshInstance3D.new()
	grove.multimesh = copies
	grove.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(grove)

# Arcing trunks and tapered pinnae read clearly in silhouette against the bay.
func _palm(geometry: Batch, root: Vector3) -> void:
	var h := _rand(9.6,13.9)
	var lean := R.rotated(U,_rand(0,TAU))*_rand(0.42,1.06)
	var p := root
	for j in 26:
		var t := float(j+1)/26.0
		var end := root + U*t*h + lean*t*t*t*t
		var brown := Color("58432d").lerp(Color("8d7056"),_rand(0,1))
		geometry.beam(p,end,0.26-0.12*t,brown,0.94)
		p = end
	for i in 19:
		var radial := R.rotated(U,i*2.40)
		var side := radial.cross(U)
		var pitch := lerpf(-0.28,1.05,float(i)/18)
		var span := _rand(2.8,4.4) * cos(pitch)
		var tint := Color("28422b").lerp(Color("889642"),_rand(0,1))
		var last := p
		for step in 14:
			var f := float(step+1)/14
			var here := p + radial*span*f + U*span*f*(pitch+0.84-1.1*f)
			var delta := here-last
			geometry.beam(last,here,0.055*(1-f*0.94),tint,0.76)
			for sign_side in [-1,1]:
				var width := (1.0-0.71*f)*_rand(0.42,0.78)
				var feather: Vector3 = radial*(0.21+0.35*f) + side*sign_side*width - U*width*_rand(0.34,0.95)
				geometry.quad(last,here,here+feather,last+feather+delta*0.77,tint.darkened(_rand(0.01,0.26)))
			last = here
