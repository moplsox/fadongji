extends RefCounted
## Geometry and PCM synthesizer for the eight field technologies. No world
## timers or tweens here. The game clock owns all durations, including pause.

const Heroes = preload("res://scripts/ops/heroes.gd")

# Ground projection in the horizontal plane. Tick marks clearly distinguish
# the advertised edge of the effect from its interior decoration.
const DISC := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec3 tint : source_color;
uniform float strength;
uniform vec3 accent : source_color;
uniform float school;
uniform float slot;
void fragment(){
	vec2 p = UV * 2. - 1.;
	float r = length(p);
	float a = atan(p.y, p.x + 0.00001);
	float sweep = fract(r - TIME * (0.45 + school * 0.016));
	float spoke = step(0.84,cos(a * (6.+school*2.) + TIME * 1.2));
	float sign = step(.5,cos(a*32.));
	float line = 1.-smoothstep(.002,.018,abs(r-.975));
	float ticks = step(.88,r)*step(r,.955)*sign;
	float wave = (1.-smoothstep(0.,.12,sweep)) * (.6+.4*spoke);
	float field = max(max(line,ticks*.85),spoke*step(.73,r)*step(r,.86)*.67);
	float symbol;
	if (slot<.5) {
		symbol = step(.98,cos(a*4.))*step(.40,r)*step(r,.66);
	} else if (slot<1.5) {
		symbol = step(.5,cos(a*8.+TIME))*step(.54,r)*step(r,.61);
	} else if (slot<2.5) {
		symbol = smoothstep(.78,1.,cos(a-TIME*2.))*smoothstep(.05,.7,r)*step(r,.7);
	} else {
		symbol = step(.04,cos(a*3.-TIME))*step(.53,r)*step(r,.58);
		symbol += step(.53,cos(a*3.-TIME))*step(.38,r)*step(r,.44);
	}
	ALBEDO = mix(tint,accent,(1.-field)*.69)*(0.65+0.41*wave+0.5*field) + vec3(.35*line+.23*symbol);
	ALPHA = min(.96,(field+.145+.34*wave+.78*symbol)*strength)*(1.-smoothstep(.984,1.,r));
}
"""

# Opaque on both sides, so a player just inside cannot see out. The gameplay
# code separately checks sphere and curtain intersections for bots.
const FOG := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 tint : source_color;
uniform vec3 accent : source_color;
uniform float school;
uniform float slot;
varying vec3 pos;
void vertex() { pos = VERTEX; }
void fragment(){
	vec3 q=pos*4.5;
	float storm = step(2.5,slot);
	float s=TIME*(.64+.55*storm);
	float f=sin(q.x*2.12+s)*cos(q.z*2.42-s*.81)+sin(q.y*2.9+s);
	float swirl=.5+.26*sin(q.y*4.+f*2.3+s)+.24*cos(q.z*3.-q.x*2.-f*1.8);
	float fibers=sin(q.x*17.+q.y*23.+q.z*16.+swirl*9.-s*2.);
	float edge = pow(1.-clamp(abs(dot(NORMAL,VIEW)),0.,1.),2.4);
	float threads=smoothstep(.91,1.,cos(f+q.y*(4.+school)+swirl*4.+s*2.));
	vec3 c=mix(vec3(.055,.075,.13),accent,.11+swirl*.19+fibers*.036);
	c += vec3(.14,.18,.22)*swirl+tint*(.07+edge*.55+threads*.17);
	ALBEDO = c + storm * vec3(.46,.73,.08)*smoothstep(.81,.90,swirl);
}
"""

static var _shaders := {}
static var _paints := {}
static var _tones := {}
static var _meshes := {}

static func _shader(source: String, color: Color, school: int, slot: int) -> ShaderMaterial:
	if not _shaders.has(source):
		var shader := Shader.new()
		shader.code = source
		_shaders[source] = shader
	var mat := ShaderMaterial.new()
	mat.shader = _shaders[source]
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("school", float(school))
	mat.set_shader_parameter("slot", float(slot))
	mat.set_shader_parameter("accent", Heroes.info(school).color)
	return mat

static func _paint(color: Color, lit := false) -> StandardMaterial3D:
	var key := str(color.to_rgba32()) + str(lit)
	if not _paints.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		if lit:
			mat.metallic = 0.45
			mat.roughness = 0.36
			mat.emission_enabled = true
			mat.emission = Color(color,1.0)*0.25
		else:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if color.a < 1.0:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_paints[key] = mat
	return _paints[key]

static func _mesh(kind: String) -> Mesh:
	if not _meshes.has(kind):
		var mesh
		match kind:
			"orb":
				mesh = SphereMesh.new()
				mesh.radial_segments = 36
				mesh.rings = 18
			"disc":
				mesh = PlaneMesh.new()
				mesh.size = Vector2.ONE
			"rod":
				mesh = CylinderMesh.new()
				mesh.height = 1.0
				mesh.radial_segments = 10
				mesh.rings = 1
			"ring":
				mesh = TorusMesh.new()
				mesh.inner_radius = 0.46
				mesh.outer_radius = 0.50
				mesh.rings = 28
				mesh.ring_segments = 6
			_:
				mesh = BoxMesh.new()
		_meshes[kind] = mesh
	return _meshes[kind]

static func _piece(root: Node3D, kind: String, size: Vector3, p: Vector3, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = _mesh(kind)
	part.material_override = material
	part.scale = size
	part.position = p
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(part)
	return part

static func disc(root: Node3D, radius: float, color: Color, school: int, slot: int, strength := 1.0) -> MeshInstance3D:
	var mat := _shader(DISC, color, school, slot)
	mat.set_shader_parameter("strength", strength)
	return _piece(root, "disc", Vector3(2*radius,1,2*radius), Vector3.UP*0.045, mat)

static func smoke(root: Node3D, size: Vector3, tint: Color, school: int, slot: int, sphere: bool, interior := false) -> void:
	_piece(root, "orb" if sphere else "box", size, Vector3.ZERO, _shader(FOG,tint,school,slot))
	if sphere and not interior:
		_piece(root, "ring", Vector3(size.x*1.011,0.46,size.z*1.011), Vector3.ZERO, _paint(Color(tint,.75)))

static func barrier(root: Node3D, size: Vector3, tint: Color, crystal: bool) -> void:
	var shell := _paint(tint.darkened(.42),true)
	var edge := _paint(tint.lightened(.24))
	var ribs := _paint(Color("273948"), true)
	_piece(root,"box",size,Vector3.ZERO,shell)
	for face in [-1,1]:
		var z: float = face*(size.z*.5+.012)
		for y in [-1,1]:
			_piece(root,"box",Vector3(size.x,.042,.022),Vector3(0,y*size.y*.44,z),edge)
		for i in 8:
			var x := (float(i)-3.5)*size.x/8
			var panel := _piece(root,"box",Vector3(.022,size.y*.86,.025),Vector3(x,0,z),ribs)
			if crystal:
				panel.rotation.z = .14 if i%2 == 0 else -.14
				var jewel := _piece(root,"box",Vector3(.22,.22,.035),Vector3(x,0,z),edge)
				jewel.rotation.z = PI/4
			else:
				_piece(root,"box",Vector3(size.x*.078,.055,.024),Vector3(x,0,z),edge)

static func orb(root: Node3D, radius: float, tint: Color) -> MeshInstance3D:
	return _piece(root, "orb", Vector3.ONE*(2.0*radius), Vector3.ZERO,_paint(tint))

static func impact(root: Node3D, radius: float, tint: Color, hero: int, slot: int) -> void:
	disc(root,radius,tint,hero,slot)
	var accent: Color = Heroes.info(hero).color
	orb(root,radius,Color(accent.lerp(tint,.38),.10))
	if hero in [1,5] and slot==1:
		orb(root,radius*.3,Color("fff7df"))
		for i in (6 if hero==1 else 4):
			var ray := _piece(root,"box",Vector3(.065,2.5,.055),Vector3.ZERO,_paint(accent.lightened(.6)))
			ray.rotation.z = i*(PI/6. if hero==1 else PI/4.)
			ray.rotation.y = i*1.4
	elif hero==6 and slot==2:
		for i in 2:
			var crossbar := _piece(root,"box",Vector3(.135,.61,.135),Vector3.ZERO,_paint(accent))
			crossbar.rotation.z = PI*.5*i
	elif slot==3 or (hero==0 and slot==2):
		for i in 3:
			var hoop := _piece(root,"ring",Vector3(1.86,.65,1.86)*radius,Vector3.ZERO,_paint(Color(accent,.58)))
			hoop.rotation = Vector3(.36+i*.7,TAU/3*i,.52)

static func gate(root: Node3D, radius: float, tint: Color) -> void:
	disc(root, radius, tint, 2, 3)
	for i in 4:
		var ring := _piece(root,"ring",Vector3(2*radius,.5,2*radius),Vector3.UP*(.10+i*.28),_paint(Color(tint,.8-i*.14)))
		ring.rotation.x = .04*i

static func beam(root: Node3D, start: Vector3, end: Vector3, tint: Color) -> void:
	var direction := end - start
	if direction.length_squared() < 0.0001: return
	var ray := _piece(root,"box",Vector3.ONE,(start+end)*.5,_paint(tint))
	ray.quaternion = Quaternion(Vector3.FORWARD,direction.normalized())
	ray.scale = Vector3(.014,.014,direction.length())

static func gadget(root: Node3D, kind: String, tint: Color) -> Node3D:
	var top := Node3D.new()
	root.add_child(top)
	var alloy := _paint(Color("293745"),true)
	var enamel := _paint(Color("b8c7ce"),true)
	var lamp := _paint(tint)
	match kind:
		"trap":
			_piece(top,"rod",Vector3(.47,.09,.47),Vector3.ZERO,alloy)
			_piece(top,"ring",Vector3(.36,.45,.36),Vector3.UP*.05,lamp)
			for s in [-1,1]:
				_piece(top,"box",Vector3(.10,.065,.18),Vector3(.18*s,.035,0),enamel)
		"turret":
			_piece(root,"rod",Vector3(.46,.28,.46),Vector3.DOWN*.18,alloy)
			_piece(top,"box",Vector3(.42,.28,.48),Vector3.UP*.11,enamel)
			_piece(top,"box",Vector3(.24,.19,.43),Vector3(0,.07,-.27),alloy)
			_piece(top,"box",Vector3(.14,.06,.04),Vector3(0,.07,-.486),lamp)
			_piece(top,"box",Vector3(.39,.055,.46),Vector3.UP*.262,lamp)
		"drone":
			_piece(top,"box",Vector3(.24,.13,.34),Vector3.ZERO,enamel)
			_piece(top,"orb",Vector3.ONE*.13,Vector3(0,-.035,-.15),lamp)
			for s in [-1,1]:
				_piece(top,"ring",Vector3(.32,1.5,.32),Vector3(.24*s,0,0),alloy)
				_piece(top,"rod",Vector3(.265,.012,.265),Vector3(.24*s,0,0),_paint(Color(tint,.5)))
		_:
			_piece(top,"orb",Vector3.ONE*.32,Vector3.ZERO,alloy)
			_piece(top,"ring",Vector3(.358,1.2,.358),Vector3.ZERO,lamp)
			_piece(top,"orb",Vector3.ONE*.165,Vector3(0,0,-.115),lamp)
			if kind=="scanner":
				_piece(root,"rod",Vector3(.11,.30,.11),Vector3.DOWN*.14,enamel)
				for i in 3:
					var vane := _piece(top,"box",Vector3(.04,.15,.12),Vector3(.17,0,0).rotated(Vector3.UP,i*TAU/3),enamel)
					vane.rotation.y = i*TAU/3
			elif kind=="camera":
				_piece(root,"rod",Vector3(.045,1.68,.045),Vector3.DOWN*.84,alloy)
				_piece(root,"rod",Vector3(.32,.07,.32),Vector3.DOWN*1.675,enamel)
				_piece(top,"box",Vector3(.27,.06,.27),Vector3(0,.11,-.08),enamel)
			elif kind=="probe":
				for i in [-1,1]:
					var fin := _piece(top,"ring",Vector3(.49,.6,.49),Vector3.ZERO,enamel)
					fin.rotation.z = i*.74
	return top

# An individual time/frequency profile per hero, with a distinct interval,
# attack and delay for each of the four ability slots.
static func sound(hero: int, slot: int) -> AudioStreamWAV:
	var key := hero*4 + slot
	if _tones.has(key): return _tones[key]
	const RATE := 16000
	var data := PackedByteArray()
	var length: float = [.25,.35,.32,.58][slot]
	var frames := int(length*RATE)
	data.resize(frames*2)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7549 + key
	var air := 0.0
	var pitch: float = [202,106,148,249,534,398,642,162][hero]*[1,.75,1.5,.5][slot]
	var slope: float = [1.5,-.58,.85,-.35][slot]
	for i in frames:
		var t := float(i)/RATE
		var u := t/length
		var envelope := smoothstep(0,.006,t)*pow(1.-u,1.8)
		var strike := exp(-29.*t)
		phase += TAU*pitch*(1.+slope*u+.6*strike)/RATE
		air = lerpf(air,rng.randf_range(-1.,1.),.23)
		var sample := 0.0
		match hero:
			0: sample = sin(phase+2.0*sin(phase*.51))*0.65+air
			1: sample = sin(phase)*.35+air*1.6
			2: sample = .5*(sin(phase)+sin(phase*1.013))
			3: sample = .6*sin(phase+.8*sin(phase*1.5))+air
			4: sample = sin(phase)*(.45+.4*cos(TAU*t*17.))
			5: sample = .45*sin(phase)+.28*sin(phase*2.5)+.2*cos(phase*4.2)
			6: sample = .4*sin(phase)+.27*sin(phase*1.498)+.2*sin(phase*2.007)
			7: sample = .46*tanh(3.*sin(phase))+.32*cos(phase*2.)+air*.7
		sample = (.66*sample+strike*air*.46)*envelope
		var lag := 1320 + 213*slot
		if i>=lag: sample += .23*float(data.decode_s16((i-lag)*2))/32767.
		data.encode_s16(i*2,roundi(clampf(sample,-.94,.94)*32767))
	var stream := AudioStreamWAV.new()
	stream.mix_rate = RATE
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.data = data
	_tones[key] = stream
	return stream

static func hazard(root: Node3D, kind: String, radius: float, team: Color) -> void:
	var palette := {"ice": Color("82ddff"), "burn": Color("ff9938"), "acid":Color("d9f446"),"rift":Color("a98eff")}
	var paint := _paint(Color(palette[kind].lerp(team,.23),.77))
	for i in 16:
		var a := i*2.4
		var p := Vector3(cos(a),0,sin(a))*radius*sqrt((i+.5)/16.)
		var height := .10+.24*absf(sin(a*3.25))
		if kind=="acid":
			_piece(root,"rod",Vector3(height,.085,height),p+Vector3.UP*.03,paint)
		elif kind=="rift":
			_piece(root,"ring",Vector3(height*2.,.9,height*2.),p+Vector3.UP*height*.75,paint)
		else:
			var spike := _piece(root,"box",Vector3(.10,height,.10),p+Vector3.UP*height*.5,paint)
			spike.rotation = Vector3(.25,a,.48)
