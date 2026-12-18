extends Node3D
## Procedural art direction for the three districts. Static details are batched
## into one street mesh and a non-shadow-casting panorama. Interactive props
## alone keep separate transforms. Decorative meshes never own physics bodies.
const Kit = preload("res://scripts/ops/maps_mesh.gd")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK
const INK := Color("1c3041")
const EDGE := Color("304957")
const STEEL := Color("657b82")
const ICE := Color("e0f3e8")
const WHITE := Color("fff2d3")
const GOLD := Color("ffc04e")
const CORAL := Color("ef5632")
const AQUA := Color("50ffe1")
const SKY := Color("6db6ee")
const GLASS := Color("2e5668")
const BLACK := Color("101d2b")
var id := 0
var cream: Color
var clay: Color
var sea: Color
var floor_color: Color
var a := Kit.new()
var trim := preload("res://scripts/ops/maps_trim.gd").new(a)
var rng := RandomNumberGenerator.new()
var material := ShaderMaterial.new()
var _wear: ImageTexture
var _imprint := Image.create(272,304,false,Image.FORMAT_RGBA8)
var _render := false
var _lights := [Vector3(-.76,.48,.21),Vector3(.43,.93,-.65),Vector3(-.46,.52,.7)]


func init(level: int) -> void:
	id = level
	_render = DisplayServer.get_name() != "headless"
	if not _render: return
	rng.seed = 68431+id
	cream = [Color("e7d0a9"),Color("fff0d2"),Color("e1edf1")][id]
	clay = [Color("c66041"),Color("ad492a"),Color("bb4c28")][id]
	sea = [Color("298284"),Color("287986"),Color("3a6687")][id]
	floor_color = [Color("404e63"),Color("a08b70"),Color("9db6c7")][id]
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 142+id
	noise.frequency = .035
	noise.fractal_octaves = 6
	var pic := noise.get_seamless_image(256,256)
	pic.generate_mipmaps()
	_wear = ImageTexture.create_from_image(pic)
	material.shader = preload("res://assets/ops/maps/district.gdshader")
	material.set_shader_parameter("wear",_wear)
	material.set_shader_parameter("district",id)
	material.set_shader_parameter("sky_reflection",Color("bfeaff"))
	_light()

func _light() -> void:
	var toward: Vector3 = _lights[id].normalized()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = preload("res://assets/ops/maps/light.gdshader")
	sky_mat.set_shader_parameter("wear",_wear)
	sky_mat.set_shader_parameter("sun_dir",toward)
	sky_mat.set_shader_parameter("horizon",[Vector3(1.,.48,.54),Vector3(1.,.77,.48),Vector3(.86,.91,1.)][id])
	sky_mat.set_shader_parameter("zenith",[Vector3(.085,.12,.39),Vector3(.14,.42,.66),Vector3(.085,.24,.48)][id])
	sky_mat.set_shader_parameter("district",id)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = [Color("99b8ff"),Color("ffebce"),Color("c7ddff")][id]
	env.ambient_light_energy = [0.49,0.50,0.53][id]
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_light_color = [Color("7d92c7"),Color("f9d0a9"),Color("cce4fe")][id]
	env.fog_density = [.0060,.0037,.0045][id]
	env.fog_sky_affect = 0.
	env.fog_sun_scatter = .08
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var key := DirectionalLight3D.new()
	key.basis = Basis.looking_at(-toward,Y)
	key.light_color = [Color("ffaf83"),Color("ffdda2"),Color("ffe6c8")][id]
	key.light_energy = [.65,.78,.68][id]
	key.shadow_enabled = true
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	key.directional_shadow_split_1 = .31
	key.directional_shadow_max_distance = 61.
	key.shadow_blur = 1.24
	key.shadow_bias = .055
	add_child(key)

func floor_slab(p: Vector3,size: Vector3,angle: float) -> void:
	if not _render: return
	a.box(p,size,floor_color if size.x>5 else STEEL,1,Basis(X,angle))

func terrain() -> void:
	if not _render: return
	# Low edge lighting traces the grades along each bypass.
	for side in [-1,1]:
		for end in [-1,1]:
			var raised: bool = side<0
			var h := 2.45 if raised else -1.65
			for x in [30.35,33.7]:
				var col := GOLD if x<31 else ICE
				var p := Vector3(x*side,h+.018,0)
				a.beam(p,p+Z*8*end,.065,col,6)
				a.beam(p+Z*8*end,Vector3(x*side,.015,16*end),.065,col,6)
			for j in 7:
				var t := (j+1.)/8.
				var p := Vector3(32*side,h*t+.03,end*(16.-t*8.))
				a.face(p,X*1.54,Vector3(0,-h/8.,end)*.033,INK)
		a.box(Vector3(-30,.9,side*12),Vector3(.22,1.8,8),EDGE)
		a.box(Vector3(30,.46,side*7.8),Vector3(.18,.92,15.6),STEEL)
		a.box(Vector3(30,.91,side*7.8),Vector3(.22,.08,15.6),GOLD)
		for j in 9:
			a.box(Vector3(30,.47,side*(j*1.78+.35)),Vector3(.21,.94,.11),INK)
		var p := Vector3(32,1.35,4.5*side)
		a.box(p,Vector3(4,.25,5.8),EDGE)
		for x in [-1,1]:
			a.box(p+Vector3(x,-.14,0),Vector3(.09,.055,5.),AQUA,4)
		if id==2:
			# Exposed load-bearing rods and trusses of the suspended crossing.
			for j in 5:
				var z: float = side*(2+j*1.25)
				a.beam(Vector3(-33.88,2.5,z),Vector3(-33.88,5.4,z),.075,INK)
		a.box(Vector3(0,1.28,side*38.25),Vector3(68,2.56,.5),cream,0)
		a.box(Vector3(0,2.66,side*38.25),Vector3(68,.21,.58),EDGE)
		a.box(Vector3(side*34.25,0,0),Vector3(.5,4.,76),sea.darkened(.45),0)
		a.box(Vector3(side*34.25,2.06,0),Vector3(.54,.16,76),EDGE)
		for j in 19:
			var post := Vector3(side*34,1,j*4-36)
			a.box(post,Vector3(.18,2.18,.15),STEEL)
			a.box(post+Y*1.13,Vector3(.24,.08,.22),GOLD,4)
		# Tall wire fences bound the raised sectors while retaining the skyline.
		for j in 4:
			a.beam(Vector3(side*34,2.4+j*.57,-38),Vector3(side*34,2.4+j*.57,38),.04,STEEL)
		for j in 10:
			a.box(Vector3(side*34,3.15,j*8-36),Vector3(.09,3.1,.09),STEEL)
	a.box(Vector3(-30,1.12,0),Vector3(.22,2.24,16),EDGE)
	a.box(Vector3(30,-.9,0),Vector3(.28,1.8,32),EDGE)
	a.box(Vector3(23.5,5.7,-12),Vector3(13,.44,12),cream)
	# Colour-coded ground lanes and trench drains.
	for x in [-27,-20,-4,4,20,27]:
		for j in 17:
			var p := Vector3(x,.009,4*j-32)
			a.face(p,X*.034,-Z*1.12,Color("e0dabb"),6)
	for z in [-28,-21,16,27]:
		a.face(Vector3(0,.006,z),X*29,-Z*.10,EDGE)
		a.face(Vector3(0,.007,z),X*29,-Z*.043,BLACK)
		for i in range(-29,29,2):
			a.face(Vector3(i,.008,z),X*.018,-Z*.1,STEEL)
	for end in [-1,1]:
		a.facing(Vector3(0,.015,32*end),Z*end)
		for side in [-1,1]:
			a.text(Vector3(side*7,0,-2.4), "<<<" if side<0 else ">>>",.98,WHITE,6,true)
			a.text(Vector3(side*10,0,-2.4),"A" if side*end<0 else ("C" if id==1 else "B"),1.35,GOLD,6,true)
		a.reset()

func _shadow(p: Vector3,size: Vector3,tint := Color.BLACK) -> void:
	var corner := Vector2(p.x+34-size.x*.5,p.z+38-size.z*.5)
	_imprint.fill_rect(Rect2i(Vector2i(corner*4),Vector2i(Vector2(size.x,size.z)*4)),tint)

func building(p: Vector3,size: Vector3,kind: String) -> void:
	if not _render: return
	_shadow(p,size,AQUA if kind=="lab" else (CORAL if kind=="shop" else GOLD))
	var color := cream if kind=="shop" else (sea if kind=="lab" else clay)
	var skin := color.lerp(cream,rng.randf_range(.06,.38))
	a.box(p,size,skin,0)
	var roof := p+Y*p.y
	a.box(roof,Vector3(size.x+.22,.3,size.z+.22),EDGE)
	a.box(roof+Y*.2,Vector3(size.x,.16,size.z),WHITE if id==2 else STEEL)
	var center := p-Y*p.y
	var dirs := [Z,X,-Z,-X]
	for normal: Vector3 in dirs:
		var width := size.x if normal.z else size.z
		a.facing(center+normal*absf(size.dot(normal))*.5,normal)
		_front(width,size.y,kind,skin,center)
		a.reset()
	if minf(size.x,size.z)>4.5:
		_roof(roof,size,kind)

func _front(w: float,h: float,kind: String,skin: Color,center: Vector3) -> void:
	var main := absf(center.x)<3.5 and a.frame.basis.z==Z and center.z > 15
	var accent := Color("ff693a") if kind=="shop" else (AQUA if kind=="lab" else GOLD)
	var span := w*.5
	a.box(Vector3(0,.24,.023),Vector3(w,.48,.058),EDGE)
	a.face(Vector3(0,.49,.024),X*span,Y*.048,accent)
	for x in [-span+.16,span-.16]:
		a.box(Vector3(x,1.61,.04),Vector3(.3,3.22,.08),EDGE)
		a.face(Vector3(x,.75,.085),X*.087,Y*.47,accent,6)
	if w>=3.5:
		if kind=="shop":
			a.face(Vector3(0,1.37,.064),X*(span-.42),Y*1.37,Color("55626c"),5)
			a.box(Vector3(0,2.83,.31),Vector3(w-.5,.19,.74),EDGE)
			a.face(Vector3(0,2.61,.075),X*(span-.58),Y*.06,WHITE,4)
			for j in range(1,int(w/2.3)):
				a.box(Vector3((j-float(int(w/2.3))*.5)*2.3,1.4,.094),Vector3(.093,2.8,.09),INK)
			if w>5 and not main:
				_awning(w-1.,.95)
		elif kind=="lab":
			var span_door := minf(1.22,span-.68)
			a.face(Vector3(0,1.46,.09),X*span_door,Y*1.46,INK)
			for s in [-1,1]:
				var x: float = s*.49*span_door
				a.face(Vector3(x,1.38,.10),X*span_door*.476,Y*1.38,STEEL)
				a.face(Vector3(x,1.8,.11),X*span_door*.36,Y*.41,BLACK,3)
				a.face(Vector3(x,2.56,.11),X*span_door*.39,Y*.035,AQUA,4)
			if w>=6.4:
				for s in [-1,1]:
					var region := (span-1.92)*.5
					var x: float = s*(1.52+region)
					a.face(Vector3(x,1.65,.041),X*region,Y*.73,GLASS,3)
					a.face(Vector3(x,.90,.065),X*region,Y*.045,ICE)
		else:
			var wide := minf(span-.62,2.4)
			a.face(Vector3(0,1.51,.057),X*wide,Y*1.51,INK)
			a.face(Vector3(0,1.42,.08),X*(wide-.14),Y*1.42,STEEL,5)
			a.face(Vector3(0,.24,.09),X*(wide-.16),Y*.055,GOLD)
			a.face(Vector3(0,1.55,.09),X*(wide-.14),Y*.28,EDGE)
			for s in [-1,1]:
				a.face(Vector3(s*(wide-.07),1.89,.094),X*.04,Y*.29,GOLD,4)
		a.box(Vector3(0,3.18,.115),Vector3(w,.31,.29),EDGE)
		a.box(Vector3(0,3.13,.264),Vector3(w-.22,.07,.016),accent,4)
	if h>=5.:
		var upper := (h-3.9)*.5
		if kind=="lab" or main:
			a.face(Vector3(0,3.54+upper,.04),X*(span-.32),Y*upper,GLASS,3)
			for i in range(1,int(w/1.7)):
				a.box(Vector3(i*1.7-span,3.54+upper,.075),Vector3(.08,upper*2,.08),EDGE)
			a.box(Vector3(0,3.57,.087),Vector3(w,.17,.25),cream)
		else:
			for i in int(w/2.1):
				var x := -span+1.32+i*2.02
				a.face(Vector3(x,h-.98,.04),X*.77,Y*.39,INK)
				a.face(Vector3(x,h-.98,.047),X*.72,Y*.34,GLASS,3)
				a.face(Vector3(x,h-.98,.059),X*.044,Y*.34,EDGE)
			if upper>=1.8:
				var x := span-1.35
				_ac(Vector3(x,4.46,.24))
				a.beam(Vector3(-span,5.4,.13),Vector3(span,5.4,.13),.12,EDGE)
				a.beam(Vector3(x,4.46,.13),Vector3(x,5.4,.13),.12,EDGE)
		if w>5 and not main:
			var code := ("L" if kind=="lab" else "S")+str(10+int(absf(center.x+center.z))%80)
			if kind=="shop": code = ["YUZU","CAFE","POST"][id]
			a.box(Vector3(-span+1.86,4.09,.17),Vector3(2.82,.94,.29),INK)
			a.text(Vector3(-span+1.86,4.09,.321),code,.48,accent)
	if main: _landmark(w)
	trim.service(w,h,kind,id,main,accent)
	if h>6. and w>7.:
		a.round_pipe(Vector3(-span+.37,.48,.14),Vector3(-span+.37,h+.24,.14),.097,STEEL,6)
		for y in [1.15,2.28,5.42,6.73]:
			a.face(Vector3(-span+.37,y,.242),X*.18,Y*.064,INK)
	if w>6 and kind=="depot":
		for side in [-1,1]:
			a.face(Vector3(side*(span-.56),1.72,.052),X*.13,Y*1.07,skin.lightened(.50))

func _ac(p: Vector3) -> void:
	a.box(p,Vector3(1.74,.96,.55),cream)
	var front := p+Z*.282
	a.round_pipe(front-X*.35,front-X*.35+Z*.03,.38,INK,12)
	a.round_pipe(front-X*.35,front-X*.35+Z*.042,.085,STEEL,8)
	for i in 7:
		a.face(front+Vector3(.44,i*.09-.27,.024),X*.31,Y*.019,EDGE)
	for i in 4:
		var dir := X*cos(i*PI*.25)+Y*sin(i*PI*.25)
		a.stroke(front-X*.35+Z*.05-dir*.36,front-X*.35+Z*.05+dir*.36,.018,STEEL,2)

func _awning(w: float,depth: float) -> void:
	var n := maxi(4,roundi(w/.58))
	var width := w/n
	for j in n:
		var x := -w*.5+(j+.5)*width
		var c := CORAL if j%2 else WHITE
		a.face(Vector3(x,2.91,depth*.5),X*width*.5,Vector3(0,.26,-depth*.5),c)
		a.face(Vector3(x,2.55,depth),X*width*.5,Y*.103,c)

func _landmark(w: float) -> void:
	var banner := Vector3(0,5.05,.63)
	var accent := [Color("c82837"),GOLD,Color("214672")][id] as Color
	var width := w-.85
	a.box(banner-Z*.27,Vector3(width,3.25,.52),INK)
	a.face(banner,X*(width*.5-.16),Y*1.48,accent,9)
	var type_color := WHITE if id!=1 else INK
	a.text(banner+Vector3(1.55,.31,.03),["TIDE","HELIOS","AURORA"][id],.91,type_color)
	a.text(banner+Vector3(1.55,-.63,.03),["HARBOR LINE   07","SOLAR FIELD   21","POLAR STATION  3"][id],.286,type_color)
	var logo := banner+Vector3(-3.16,0,.03)
	if id==0:
		# Koi transit company. The white cap and tail remain readable from mid.
		var body := logo-X*.42
		for j in 16:
			var t := j*TAU/16.
			var s := (j+1)*TAU/16.
			a.quad(body,body+X*cos(t)*1.23+Y*sin(t)*.69,body+X*cos(s)*1.23+Y*sin(s)*.69,body,WHITE,4)
		a.quad(body+X*.68,body+X*1.82+Y*.84,body+X*1.62,body+X*1.82-Y*.84,WHITE,4)
		a.round_pipe(body-X*.67+Y*.16,body-X*.67+Y*.16+Z*.05,.113,BLACK,10)
		a.stroke(body+Vector3(-.1,.55,.02),body+Vector3(.16,-.5,.02),.19,CORAL,4)
		for i in 2:
			a.stroke(body+Vector3(-1.3,-.96-i*.18,.03),body+Vector3(1,-.96-i*.18,.03),.063,WHITE,4)
	else:
		for i in 6:
			var v := X*cos(i*PI/3)+Y*sin(i*PI/3)
			a.stroke(logo+v*.21,logo+v*1.09,.15,type_color)
	for side in [-1,1]:
		var mark := Vector3(side*(w*.5-.93),1.67,.13)
		a.face(mark,X*.84,Y*1.36,INK)
		a.text(mark+Y*.15+Z*.012,"A" if side<0 else ("C" if id==1 else "B"),1.,AQUA if side>0 else GOLD)
		a.text(mark-Y*.78+Z*.012,"<<" if side<0 else ">>",.41,WHITE)
	if id==0:
		for i in 9:
			var p := Vector3((i-4)*.75,2.78,.74)
			a.round_pipe(p-Y*.29,p+Y*.17,.17,CORAL,8,4)
			a.round_pipe(p+Y*.17,p+Y*.39,.055,INK,6)

func _roof(p: Vector3,size: Vector3,kind: String) -> void:
	var unit := p+Vector3(size.x*.15,.91,0)
	a.box(unit,Vector3(2.95,1.18,2.55),STEEL)
	a.box(unit+Y*.6,Vector3(3.11,.13,2.66),EDGE)
	for i in range(4):
		a.face(unit+Vector3(0,i*.15-.28,1.286),X*1.31,Y*.04,INK)
	for sign in [-1,1]:
		var foot := p+Vector3(-size.x*.29,.25,sign*1.15)
		a.round_pipe(foot,foot+Y*1.83,.42,EDGE,8)
		a.round_pipe(foot+Y*1.83,foot+Y*2.0,.48,STEEL,8)
		if kind=="lab":
			a.round_pipe(foot+Y*2.,foot+Y*2.15,.45,AQUA,8,4)

func cargo(p: Vector3,size: Vector3) -> void:
	if not _render: return
	_shadow(p,size)
	var box := size.y<1.4
	var color := Color("bb8e59") if box else (clay if p.x<0 else sea)
	a.box(p,size,color)
	for normal: Vector3 in [X,Z,-X,-Z]:
		var width := size.x if normal.z else size.z
		var h := size.y
		a.facing(p-Y*p.y+normal*absf(size.dot(normal))*.5,normal)
		var border := INK if box else color.darkened(.36)
		for y in [.086,h-.086]:
			a.face(Vector3(0,y,.016),X*width*.5,Y*.086,border)
		for x in [-width*.5+.088,width*.5-.088]:
			a.face(Vector3(x,h*.5,.018),X*.088,Y*h*.5,border)
		if box:
			a.stroke(Vector3(-width*.5+.08,.125,.026),Vector3(width*.5-.08,h-.125,.026),.123,cream,2)
			a.stroke(Vector3(-width*.5+.08,h-.125,.024),Vector3(width*.5-.08,.125,.024),.123,cream,2)
			a.face(Vector3(0,.53,.04),X*.37,Y*.24,WHITE)
			a.text(Vector3(0,.53,.045),"UP",.23,INK,2)
		elif width>2.9:
			for i in int((width-.36)/.36):
				var x := -width*.5+.34+i*.36
				a.face(Vector3(x,h*.5,.021),X*.063,Y*(h*.5-.18),color.darkened(.28))
			a.face(Vector3(-.32,h*.53,.036),X*1.026,Y*.31,color)
			a.text(Vector3(-.32,h*.53,.042),["TIDE","SOL","ICE"][id],.39,WHITE,6)
			a.face(Vector3(width*.5-.51,.47,.026),X*.27,Y*.16,GOLD,6)
		else:
			a.face(Vector3(0,h*.5,.017),X*.047,Y*h*.5,INK)
			for side in [-1,1]:
				var x: float = side*width*.27
				a.beam(Vector3(x,.17,.031),Vector3(x,h-.18,.031),.083,STEEL)
				a.face(Vector3(x,.85,.083),X*.21,Y*.034,ICE)
		a.reset()

func marker(i: int,p: Vector3) -> void:
	if not _render: return
	var color: Color = [GOLD,AQUA,SKY][i]
	for j in 40:
		var t := TAU*j/40.
		var d := X*cos(t)+Z*sin(t)
		var step := TAU*(j+.86)/40.
		var e := X*cos(step)+Z*sin(step)
		var center := p+Y*.025
		a.quad(center+d*4.2,center+d*4.02,center+e*4.02,center+e*4.2,color,6)
		if j%5==0:
			a.stroke(center+d*3.88,center+d*3.44,.084,WHITE,6,Y)
	a.text(p+Y*.036,char(65+i),2.4,color,6,true)
	var side := -1 if i==0 else 1
	if i==1 and id==1:
		a.facing(Vector3(0,3.,-17.84),Z)
	else:
		var x := -18. if side<0 else (16. if id==1 else (17. if id==0 else 18.))
		a.facing(Vector3(x,3.4,-13.8 if id==2 else (-11.54 if id==1 and side>0 else -12.8)),X*side)
	a.box(Vector3(0,0,.26),Vector3(2.26,2.74,.67),INK)
	a.text(Vector3(0,.13,.61),char(65+i),1.63,color)
	a.text(Vector3(0,-.95,.61),"CORE",.24,WHITE)
	a.reset()

func lift(node: StaticBody3D) -> void:
	if not _render: return
	var kit := Kit.new()
	kit.box(Vector3.ZERO,Vector3(2.55,.24,2.55),GOLD)
	kit.box(Y*.115,Vector3(2.22,.018,2.22),EDGE)
	kit.text(Y*.128,"UP",.66,GOLD,4,true)
	kit.install(node,material,"MirrorLift")
	for s in [-1,1]:
		var p := node.position+Vector3(-1.24,0,s*1.19)
		a.beam(p,p+Y*3.94,.14,INK)
		a.beam(p+Y*3.69,p+Y*3.96,.15,AQUA,4)

func cable(p: Vector3) -> void:
	if not _render: return
	a.round_pipe(p,p+Y*5.4,.063,GOLD,8,4)
	a.beam(p+Y*5.36,p+Vector3(-5.4,5.36,0),.23,INK)
	a.box(p+Y*5.26,Vector3(.42,.48,.51),GOLD)
	a.round_pipe(p,p+Y*.09,.43,STEEL)
	a.round_pipe(p+Y*.09,p+Y*.13,.29,GOLD)
	for j in 7:
		a.round_pipe(p+Y*(.5+j*.55),p+Y*(.59+j*.55),.095,INK,6)

func door(node: StaticBody3D,shut: Vector3,w: float) -> void:
	if not _render: return
	a.box(shut+Y*1.98,Vector3(3.3,.76,w),EDGE)
	var kit := Kit.new()
	kit.box(Vector3.ZERO,Vector3(.22,3.2,w),INK,5)
	for s in [-1,1]:
		a.facing(shut+Y*1.98+X*1.66*s,X*s)
		a.text(Vector3.ZERO,"GATE  01",.34,WHITE)
		a.face(Vector3(0,-.33,.006),X*w*.48,Y*.032,GOLD,4)
		for j in [-1,1]:
			var p := Vector3(j*(w*.5-.13),-2.,-.22)
			a.box(p,Vector3(.26,3.24,.29),EDGE)
			a.box(p,Vector3(.14,2.24,.303),AQUA,4)
		a.reset()
		kit.facing(X*.115*s,X*s)
		kit.face(Vector3.ZERO,X*w*.49,Y*.46,EDGE)
		kit.text(Z*.01,"- 01 -",.57,GOLD)
		kit.face(Vector3(0,-1.41,.014),X*w*.49,Y*.068,CORAL,4)
	kit.install(node,material,"Shutter")

func glass(node: StaticBody3D,size: Vector3) -> void:
	if not _render: return
	var pane := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = size
	pane.mesh = shape
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	mat.albedo_color = Color(.25,.88,.98,.35)
	mat.roughness = .12
	pane.material_override = mat
	node.add_child(pane)
	var kit := Kit.new()
	for y in [-1.29,1.29,.14,-.14]:
		kit.box(Y*y,Vector3(size.x,.063,.15),ICE if absf(y)<1 else EDGE)
	kit.box(Vector3.ZERO,Vector3(1.,.23,.156),INK)
	for s in [-1,1]:
		kit.facing(Z*.083*s,Z*s)
		kit.text(Vector3.ZERO,"GLASS",.145,AQUA)
	kit.install(node,material,"Breakline")

func _atrium() -> void:
	var ceiling := Vector3(23.5,5.41,-12)
	for i in 5:
		var p := ceiling+Z*(i-2)*2.38
		a.box(p,Vector3(13,.18,.18),INK)
		a.box(p-Y*.12,Vector3(10,.054,.13),AQUA,4)
	for s in [-1,1]:
		var p: Vector3 = ceiling+Z*5.96*s
		a.box(p,Vector3(13,1.42,.35),sea)
		a.face(p-Y*.44+Z*.18*s,X*6.44*s,Y*.037,AQUA,4)
		a.facing(p+Z*.19*s,Z*s)
		a.text(Vector3.ZERO,["TIDE   LAB   02","SOLAR   UNIT   C","AURORA    BASE"][id],.43,ICE)
		a.reset()
	for x in [18,29]:
		a.box(Vector3(x,5.13,-12),Vector3(.36,.97,12),EDGE)
		a.round_pipe(Vector3(x,4.61,-18),Vector3(x,4.61,-6),.094,GOLD,8)

func finish(_arena) -> void:
	if not _render: return
	_atrium()
	trim.utilities(id)
	trim.finish(self)
	trim = null
	_imprint.generate_mipmaps()
	material.set_shader_parameter("footprint",ImageTexture.create_from_image(_imprint))
	a.install(self,material,"StreetKit")
	preload("res://scripts/ops/maps_horizon.gd").new().fit(self,material,id)
	a = null
