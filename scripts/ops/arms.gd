extends CanvasLayer
## Hands, sights and weapon have a separate depth buffer. Only cosmetic
## view offsets live here. The controller owns aim, cooldowns and ammunition.
const Catalog = preload("res://scripts/ops/arms_catalog.gd")
const Tuning = preload("res://scripts/ops/tuning.gd")
const Glove = preload("res://scripts/ops/arms_glove.gd")
const Effects = preload("res://scripts/ops/arms_fx.gd")
const Voice = preload("res://scripts/ops/arms_audio.gd")

class Optics extends Control:
	var magnification := 0
	var zoom := 0.0
	var sniper := false
	var power := 1.
	func _draw() -> void:
		if zoom < 0.7: return
		var c := size/2
		var fade := smoothstep(.7,1.,zoom)
		if sniper:
			var radius := minf(c.x,c.y)*.87
			var ink := Color(.013,.023,.044,fade)
			var d := c.length()
			draw_arc(c,radius+d*.5,0,TAU,144,ink,d+1,true)
			draw_arc(c,radius-4,0,TAU,144,Color(.04,.1,.12,.82*fade),8,true)
			for dir in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]:
				draw_line(c+dir*5,c+dir*radius,ink,1.4,true)
				draw_line(c+dir*radius*.55,c+dir*radius,ink,5,true)
				for i in 5:
					var p:Vector2 = c+dir*radius*(i+1)*.09
					var tick:Vector2 = dir.orthogonal()*(6 if i%2==0 else 3)
					draw_line(p-tick,p+tick,ink,1.2,true)
			var factor := "4.5×" if magnification==2 else "%.1f×"%power
			draw_string(ThemeDB.fallback_font,c+Vector2(.16,-.18)*radius,factor,HORIZONTAL_ALIGNMENT_LEFT,-1,16,ink)
			if magnification == 2:
				draw_arc(c,radius*.12,0,TAU,32,Color(.14,.98,.8,.9*fade),1.2,true)
		draw_circle(c,3.6,Color(.03,.07,.12,.8*fade))
		draw_circle(c,2.1,Color(1,.31,.18,fade))

var game
var view := SubViewport.new()
var camera := Camera3D.new()
var rig := Node3D.new()
var gun:Node3D
var old_mag:Node3D
var parts := {}
var grips := {}
var sleeve_l:Node3D
var sleeve_r:Node3D
var left:Node3D
var right:Node3D
var fx := Effects.new()
var audio := Voice.new()
var optic := Optics.new()
var index := -1
var hero := -1
var zoom := 0.0
var speed := 0.0
var elapsed := 0.0
var cycle := 0.0
var kick := 0.0
var shot_timer := 2.0
var inspect_length := 2.
var cast_length := .4
var cast_timer := 0.0
var melee_time := 0.0
var swing := 0
var velocity_y := 0.0
var previous := Vector2.ZERO
var sway := Vector2.ZERO
var reload_t := 0.0
var reload_empty := false
var holstering := false
var case_pending := false
var lit_segments := -1
var operation := ""
var action_t := 0.0
var last_actor := -1

static func build(id:int, compact := false) -> Node3D:
	return Catalog.build(id, compact)

func setup(host) -> void:
	game = host
	layer = 1
	add_child(fx)
	add_child(audio)
	view.name = "HandsBuffer"
	view.transparent_bg = true
	view.own_world_3d = true
	view.handle_input_locally = false
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_2X
	add_child(view)
	camera.fov = 61
	camera.near = .012
	camera.far = 3.0
	view.add_child(camera)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.TRANSPARENT
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d7ecff")
	env.ambient_light_energy = .6
	camera.environment = env
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52,-41,5)
	sun.light_color = Color("fff0d2")
	sun.light_energy = 1.45
	view.add_child(sun)
	var edge := DirectionalLight3D.new()
	edge.rotation_degrees = Vector3(-28,147,0)
	edge.light_energy = 2.6
	edge.light_color = Color("9bdeff")
	view.add_child(edge)
	view.add_child(rig)
	var image := TextureRect.new()
	image.texture = view.get_texture()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(image)
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	optic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(optic)
	optic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED

func reset() -> void:
	visible = false
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	last_actor = -1
	holstering = false
	case_pending = false
	lit_segments = -1
	speed = 0.
	velocity_y = 0.
	index = -1
	fx.clear()
	audio.halt()
	shot_timer = 2.
	zoom = 0.
	sway = Vector2.ZERO
	cast_timer = 0.
	melee_time = 0.
	operation = ""

func _hands(id:int) -> void:
	hero = id
	for n in grips.values(): n.free()
	grips.clear()
	for pose in ["Grip","Cradle","Hold","Cast"]:
		var m := Glove.make(hero,pose)
		rig.add_child(m)
		grips[pose] = m
	if sleeve_l:
		sleeve_l.free()
		sleeve_r.free()
	sleeve_l = Glove.make(hero,"Sleeve")
	sleeve_r = Glove.make(hero,"Sleeve")
	view.add_child(sleeve_l)
	view.add_child(sleeve_r)
	right = grips.Grip
	left = grips.Cradle

func _weapon(id:int) -> void:
	if gun: gun.free()
	holstering = false
	case_pending = false
	old_mag = null
	index = id
	gun = build(index)
	rig.add_child(gun)
	parts.clear()
	for child in gun.get_children():
		parts[str(child.name)] = child.position
	if gun.has_node("Magazine"):
		old_mag = gun.get_node("Magazine").duplicate()
		old_mag.name = "SpentMag"
		old_mag.visible = false
		gun.add_child(old_mag)
	shot_timer = 2.
	zoom = 0.
	kick = 0.
	reload_t = 0.

func event(actor, cue:String) -> void:
	var fp:bool = actor==game.viewer
	var volume := .30
	match cue:
		"step": volume = .048 if actor.quiet else .32
		"melee": volume = .58
		"land": volume = .52
		"skill": volume = .15
	var pitch := 1.0+float(actor.hero)*.041 if cue=="skill" else 1.
	audio.play(actor.global_position,cue,fp,volume,pitch)
	if not fp: return
	match cue:
		"equip":
			holstering = index>=0 and index!=actor.gun.id and actor.interaction==""
			melee_time = 0.
		"melee":
			melee_time = .43
			swing = (swing+1)%3
		"inspect": inspect_length = maxf(.35,actor.inspecting)
		"reload":
			reload_t = 0.
			reload_empty = actor.ammo==0
		"skill":
			cast_length = maxf(.38,actor.casting)
			cast_timer = cast_length

func fire(actor, end:Vector3, surface:String, normal:Vector3, fp:bool, extra:=false) -> void:
	var id:int = actor.gun.id
	var eye:Vector3 = actor.eye()
	var aim:Vector3 = actor.forward()
	var side:Vector3 = actor.global_basis.x
	var origin := eye+aim*.60+side*.14+Vector3.DOWN*.19
	if not fp and actor.skin and actor.skin.has_method("equipped_skin"):
		var custom:Node3D = actor.skin.equipped_skin(id)
		if custom: origin = custom.to_global(custom.get_meta("muzzle"))
	var near_player := fp or eye.distance_squared_to(game.camera.global_position)<3600
	if id!=18 and not extra:
		audio.play(eye,str(id),fp,.72 if fp else .45)
		if fp:
			if id!=index: _weapon(id)
			shot_timer = 0.
			kick = clampf(.45+actor.gun.damage*.012+(.58 if id in [7,8] else 0.),.5,1.95)
			fx.flash(gun,gun.get_meta("muzzle"),Vector3.FORWARD,id,true)
			fx.illuminate(origin,id)
			case_pending = id in [7,14]
			if not case_pending and id!=20: _eject(actor)
		elif near_player:
			fx.flash(fx,origin,aim,id,false)
	if fp and gun and id==index:
		var muzzle:Vector3 = rig.transform * (gun.transform * gun.get_meta("muzzle"))
		var viewport_camera:Camera3D = game.camera
		var ratio := tan(deg_to_rad(viewport_camera.fov*.5))/tan(deg_to_rad(camera.fov*.5))
		origin = viewport_camera.global_transform*(muzzle*Vector3(ratio,ratio,1))
	if near_player:
		fx.trace(origin,end,id,extra)
	if fp or end.distance_squared_to(game.camera.global_position)<1600:
		fx.impact(end,normal,surface,extra)
		if not extra and surface!="air":
			audio.play(end,surface,false,.20,1.45 if surface in ["glass","metal","steel"] else .65)

func _eject(actor) -> void:
	var side:Vector3 = actor.global_basis.x
	var origin:Vector3 = actor.eye()+actor.forward()*.48+side*.19-Vector3.UP*.15
	fx.eject(origin,side,index)
	case_pending = false

func tick(dt:float, actor) -> void:
	if not is_instance_valid(actor) or not actor.alive or actor.status.get("remote",false):
		visible = false
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var new_index:int = 19 if actor.interaction in ["plant","defuse"] else actor.gun.id
	if hero!=actor.hero: _hands(actor.hero)
	if actor.equipping<=actor.gun.equip*.77 or new_index==index or actor.interaction!="": holstering = false
	if index!=new_index and not holstering: _weapon(new_index)
	var viewport_size := Vector2i(get_viewport().get_visible_rect().size)
	if viewport_size.x>0 and viewport_size.y>0 and view.size!=viewport_size: view.size = viewport_size
	var angles := Vector2(actor.rotation.y,actor.pitch)
	if last_actor!=actor.get_instance_id():
		previous = angles
		last_actor = actor.get_instance_id()
		velocity_y = 0.
		speed = 0.
		case_pending = false
		reload_t = 0.
		reload_empty = actor.ammo==0
		sway = Vector2.ZERO
		zoom = 0.
		shot_timer = 2.
		cast_timer = 0.
		melee_time = 0.
	var delta := Vector2(angle_difference(previous.x,angles.x),angles.y-previous.y)
	previous = angles
	sway = (sway+delta*.55).limit_length(.08)*exp(-dt*12.)
	var travel := Vector2(actor.velocity.x,actor.velocity.z).length()
	speed = lerpf(speed, travel if actor.grounded else 0.,1.-exp(-dt*10.))
	velocity_y = lerpf(velocity_y,actor.velocity.y if not actor.grounded else 0.,1.-exp(-dt*12.))
	cycle += dt*speed*PI/(1.32 if actor.quiet else 1.83)
	elapsed += dt
	var previous_shot := shot_timer
	shot_timer += dt
	if case_pending and shot_timer>=(.37 if index==14 else .21):
		_eject(actor)
		audio.play(Vector3.ZERO,"bolt",true,.48,.87 if index==14 else .97)
	var close := .765 if index==14 else .39
	if index in [7,14] and previous_shot<close and shot_timer>=close:
		audio.play(Vector3.ZERO,"insert",true,.39,.89)
	melee_time = maxf(0.,melee_time-dt)
	cast_timer = maxf(0.,cast_timer-dt)
	zoom = move_toward(zoom,1. if actor.ads and actor.reloading<=0 and actor.equipping<=0 and actor.casting<=0 and actor.inspecting<=0 and (index<18 or index==20) else 0.,dt*7.)
	optic.sniper = index in [13,14,15]
	optic.magnification = actor.ads
	optic.power = actor.gun.zoom
	optic.zoom = zoom
	optic.queue_redraw()
	visible = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	rig.visible = not (optic.sniper and zoom>.89)
	sleeve_l.visible = rig.visible
	sleeve_r.visible = rig.visible
	_pose(actor)
	_fingers(actor)
	_sleeves()

func _pose(actor) -> void:
	var pistol := index<5
	var idle := sin(elapsed*1.91)
	var stride := minf(1.4,speed/5.1)
	var run := smoothstep(2.8,6.2,speed)
	var pos := Vector3(.162,-.215,-.461)
	if pistol: pos = Vector3(.111,-.156,-.390)
	elif index==18: pos = Vector3(.190,-.142,-.395)
	elif index==19: pos = Vector3(.109,-.210,-.423)
	if index in [13,14,15,11]: pos += Vector3(.026,-.025,-.04)
	var rot := Vector3(.024,.158,-.058)
	if index==18: rot = Vector3(.49,.69,.18)
	if index==19: rot = Vector3(.35,.07,-.04)
	if actor.crouched: pos.y += .01
	pos += Vector3(sin(cycle)*.014,cos(2*cycle+.58)*.011,sin(2*cycle)*.005)*stride
	pos += Vector3(sin(elapsed)*.002,idle*.003,-.004*idle)
	rot.z += cos(cycle)*.046*stride+idle*.007
	rot.x += .018*cos(2*cycle)*stride
	rot.y += run*.083
	rot.z -= run*.092
	pos.x -= run*.019
	rot.x -= velocity_y*.011
	pos.y -= clampf(velocity_y,-5.,6.)*.004
	pos.y -= sin(clampf(actor.landing/.24,0.,1.)*PI)*.036
	pos.x += sway.x*.19
	pos.y -= sway.y*.16
	rot.y -= sway.x
	rot.x -= sway.y
	var focus := smoothstep(0.,1.,zoom)
	var aim:Vector3 = gun.get_meta("reticle")
	pos = pos.lerp(Vector3(-aim.x,-aim.y,-.33 if pistol else -.361),focus)
	rot = rot.lerp(Vector3.ZERO,focus)
	var pulse := kick*exp(-shot_timer*23.)*(1.-.64*focus)
	pos.z += .052*pulse
	rot.x += (.17 if pistol else .086)*pulse
	rot.z -= pulse*.038
	var equip := clampf(actor.equipping/maxf(.05,actor.gun.equip),0.,1.)
	if holstering:
		equip = smoothstep(1.,.77,equip)
		rot.y += .41*equip
	else: equip = clampf(equip/.77,0.,1.)
	pos += Vector3(.16,-.36,.13)*equip*equip
	rot += Vector3(-.77,-.2,-.85)*equip
	if actor.inspecting>0:
		var t := clampf(1.-actor.inspecting/inspect_length,0.,1.)
		var blend := _window(t,0.,.22,.77,1.)
		var flip := smoothstep(.38,.67,t)
		pos = pos.lerp(Vector3(.114,-.145,-.511) if not pistol else Vector3(.062,-.087,-.32),blend)
		rot = rot.lerp(Vector3(.23,1.06 if not pistol else 1.24,lerpf(.56,-.39,flip)),blend)
	if actor.reloading>0 and index!=19:
		var t := clampf(1.-actor.reloading/actor.gun.reload,0.,1.)
		var blend := _window(t,0.,.18,.80,1.)
		pos = pos.lerp(Vector3(.095,-.065,-.484),blend)
		rot = rot.lerp(Vector3(.387,.76,-.62),blend)
		var pull := _window(t,.59,.74,.81,.98)
		pos += Vector3(-.003,.014,-.03)*pull
		rot.z += (.77 if index in [11,13,14,15] else .33)*pull
		pos.y += .012*_window(t,.59,.627,.63,.69)
		if index in [8,11,15]: pos.z -= .097*blend
	if index==14 and shot_timer<1.2 and actor.reloading<=0 and not actor.ads:
		var bolt := _window(shot_timer,.10,.31,.86,1.18)
		rot.z += .55*bolt
		rot.y -= .26*bolt
		pos += Vector3(-.16,.049,-.024)*bolt
	if melee_time>0:
		var t := 1.-melee_time/.43
		var strike := _window(t,0.,.36,.46,1.)
		var direction := -1. if swing==1 else 1.
		pos.x -= (.18 if swing!=2 else .11)*strike
		pos.z -= strike*(.31 if swing==2 else .14)
		rot.y += direction*strike*(.9 if swing!=2 else -.55)
		rot.x += strike*(.14 if swing!=2 else -.26)
		rot.z += strike*direction
	if cast_timer>0:
		var t := 1.-cast_timer/cast_length
		var cast := _window(t,0.,.21,.58,1.)
		pos += Vector3(.08,-.36,.04)*cast
		rot.z -= .54*cast
	if actor.interaction!=operation:
		operation = actor.interaction
		action_t = elapsed
		lit_segments = -1
	if not operation.is_empty():
		var t := elapsed-action_t
		var lower := smoothstep(0.,.32,t)
		pos = pos.lerp(Vector3(.091,-.167,-.458),lower)
		rot = rot.lerp(Vector3(.72,.07,.04*cos(t*6)),lower)
	rig.position = pos
	rig.rotation = rot

func _window(t:float,a:float,b:float,c:float,d:float) -> float:
	return smoothstep(a,b,t)*(1.-smoothstep(c,d,t))

# Grip-local coordinates are in metres. The hand follows the actual magazine
# or handle through the action. Shoulder anchors stay in camera coordinates.
func _fingers(actor) -> void:
	right.transform = Transform3D.IDENTITY
	var support:Vector3 = gun.get_meta("support")
	var home := Transform3D(Basis.IDENTITY,support)
	left = grips.Cradle
	if index<5:
		left = grips.Hold
		home = Transform3D(Basis.from_euler(Vector3(-.13,.25,-.16)),Vector3(-.013,-.013,-.031))
	if index==19:
		left = grips.Hold
	elif index==18:
		right.basis = Basis(Vector3.FORWARD,.86)*Basis(Vector3.RIGHT,-PI/2)
		left = grips.Cast
		home = rig.transform.affine_inverse()*Transform3D(Basis.from_euler(Vector3(.18,-.42,-.49)),Vector3(-.18,-.17-.03*sin(elapsed*3.),-.45))
	left.transform = home
	if parts.has("Magazine"):
		_mechanism(actor,home)
	if index==19: _core(actor,home)
	if cast_timer>0:
		var t := 1.-cast_timer/cast_length
		var cast := _window(t,0.,.25,.65,1.)
		var cast_mode := clampi(actor.last_cast,0,3)
		var sweep:float = [-.48,.34,.05,-.18][cast_mode]
		var hand := Transform3D(Basis.from_euler(Vector3(.63,-.45+sweep*t,-.18-sweep)),Vector3(-.12+sweep*(t-.34),-.083,-.39-.20*smoothstep(.14,.56,t)))
		left = grips.Cast
		left.transform = home.interpolate_with(rig.transform.affine_inverse()*hand,cast)
	for grip in grips.values(): grip.visible = grip==right or grip==left

func _core(actor,home:Transform3D) -> void:
	var installing := operation=="plant"
	var t := elapsed-action_t
	var fraction:float = clampf(actor.progress/(Tuning.PLANT if installing else Tuning.DEFUSE),0.,1.)
	var amount := fraction if installing else 1.-fraction
	if operation=="": amount = .09+.12*(sin(elapsed*3.)+1.)
	var level := ceili(amount*9.)
	if lit_segments!=level and lit_segments>=0 and operation!="":
		audio.play(Vector3.ZERO,operation,true,.19,.82+.046*level)
	lit_segments = level
	for i in 9: gun.get_node("Meter%d"%i).visible = i<level
	for i in 3:
		var rail:Node3D = gun.get_node("Cell%d"%i)
		rail.position.z = parts["Cell%d"%i].z+.024*smoothstep(0.,1.,3.*amount-i)
	if operation=="": return
	var touch := _window(t,.08,.46,3.65 if installing else 6.65,4. if installing else 7.)
	var pulse := TAU*fraction*(6 if installing else 9)
	var button := Transform3D(Basis.from_euler(Vector3(-.27,-.31,PI-.11)),Vector3(-.124+.042*cos(pulse*.5),.179+.013*cos(pulse),.056))
	left = grips.Cast
	left.transform = home.interpolate_with(button,touch)

func _mechanism(actor,home:Transform3D) -> void:
	var cycle_back := _window(shot_timer,0.,.023,.038,.085)
	var trigger := _window(shot_timer,0.,.015,.043,.087)
	var loading:bool = actor.reloading>0.
	var empty:bool = reload_empty if loading else actor.ammo<=0
	var t := clampf(1.-actor.reloading/actor.gun.reload,0.,1.) if loading else 0.
	var pistol := index<5
	var long_bolt := index in [11,13,14,15]
	var manual := index==14
	var pump := index==7
	var hold := 1.-smoothstep(.80,.85,t) if empty and not manual and not pump else 0.
	var pull := _window(t,.66,.76,.79,.85)
	var handle := _window(t,.57,.68,.81,.94)
	if not empty and not manual and not pump:
		handle = 0.
		pull = 0.
	if manual or pump:
		var start := .23 if manual else .12
		var duration := .56 if manual else .27
		if not loading:
			pull = _window(shot_timer,start,start+duration*.44,start+duration*.6,start+duration)
			handle = _window(shot_timer,start-.11,start,start+duration,start+duration+.18)
		cycle_back = pull
	var opening := maxf(cycle_back,maxf(hold,pull))
	var travel := .033 if pistol else .080
	gun.get_node("Trigger").rotation.x = -.38*trigger
	right.get_node("Index").rotation.y = -.19*trigger
	var bolt:Node3D = gun.get_node("Bolt")
	var rail:Node3D = gun.get_node("Slide")
	var port:Node3D = gun.get_node("Ejection")
	bolt.position = parts.Bolt+Vector3.BACK*opening*travel
	bolt.rotation.z = handle*.54 if manual else 0.
	rail.position = parts.Slide+Vector3.BACK*opening*(.033 if pistol else .017)
	port.rotation.x = opening*.66
	gun.get_node("Optic").position = rail.position-parts.Slide if pistol else Vector3.UP*(trigger*.0008)
	gun.get_node("Muzzle").position = parts.Muzzle+Vector3.BACK*trigger*.004
	if pump:
		gun.get_node("Pump").position = parts.Pump+Vector3.BACK*opening*.10
		left.position.z += opening*.10
	if handle>0. and not pump:
		if long_bolt:
			var lever := Transform3D(Basis.from_euler(Vector3(.05,.45,.36)),bolt.transform*Vector3(.071,-.031,.026))
			right.transform = right.transform.interpolate_with(lever,handle)
		else:
			var center := Vector3(-.023,.082,.008+opening*.031) if pistol else Vector3(-.065,.065,-.009+opening*travel)
			var lever := Transform3D(Basis.from_euler(Vector3(.13,-.01,-.51)),center)
			left = grips.Hold
			left.transform = home.interpolate_with(lever,handle)
	var fresh:Node3D = gun.get_node("Magazine")
	old_mag.visible = loading and t<.43
	fresh.visible = not loading or t>=.38
	fresh.position = parts.Magazine
	fresh.rotation = Vector3.ZERO
	if gun.has_node("Round"):
		var cartridge:Node3D = gun.get_node("Round")
		cartridge.visible = loading and t>=.38 and t<.625
		if cartridge.visible: cartridge.position = fresh.position
	if loading:
		_exchange(t,fresh)
		if gun.has_node("Round"): gun.get_node("Round").transform = fresh.transform
	reload_t = t

func _exchange(t:float,fresh:Node3D) -> void:
	var pistol := index<5
	var out := smoothstep(.16,.29,t)
	var away := smoothstep(.24,.44,t)
	old_mag.position = parts.Magazine+Vector3(0.,-.143,.037 if pistol else 0.)*out+Vector3(-.13,-.24,.11)*away
	old_mag.rotation = Vector3(.58,.26,-.62)*away
	var coming := 1.-smoothstep(.38,.52,t)
	var insertion := 1.-smoothstep(.51,.63,t)
	fresh.position += Vector3(-.21,-.18,.105)*coming+Vector3(0.,-.143,.037 if pistol else 0.)*insertion
	fresh.rotation = Vector3(.11,.21,-.82)*coming
	var reach := _window(t,.035,.16,.616,.71)
	if reach>0.:
		var held := old_mag.transform.interpolate_with(fresh.transform,smoothstep(.33,.40,t))
		var offset := Vector3(-.013,-.034,0.) if not pistol else Vector3(-.005,-.022,0.)
		if index in [8,16,17]: offset.x = -.035
		var grip := Transform3D(Basis.from_euler(Vector3(-.24 if pistol else 0.,.1,-.14)),offset)
		var previous_pose := left.transform
		left = grips.Hold
		left.transform = previous_pose.interpolate_with(held*grip,reach)
	if reload_t<.16 and t>=.16: audio.play(Vector3.ZERO,"catch",true,.39)
	if reload_t<.615 and t>=.615: audio.play(Vector3.ZERO,"insert",true,.55)
	if (reload_empty or index in [7,14]) and reload_t<.80 and t>=.80: audio.play(Vector3.ZERO,"bolt",true,.46,1.16 if pistol else .86)

func _sleeves() -> void:
	_arm(sleeve_l,left,-1.)
	_arm(sleeve_r,right,1.)

func _arm(sleeve:Node3D,hand:Node3D,side:float) -> void:
	var palm := rig.transform*hand.transform
	var cuff := Vector3(side*.021,-.021,.051)
	if hand==grips.Cradle: cuff = Vector3(-.042,-.036,.046)
	if hand==grips.Cast: cuff = Vector3(0.,0.,.041)
	if hand==right and index==18: cuff = Vector3(.024,-.044,-.022)
	var wrist := palm*cuff
	var to_elbow := Vector3(.29*side,-.405,-.03)-wrist
	var z := to_elbow.normalized()
	var axis := Vector3.UP if absf(z.y)<.97 else Vector3.FORWARD
	sleeve.transform = Transform3D(Basis.looking_at(-z,axis).scaled_local(Vector3(1.,1.,to_elbow.length()/.31)),wrist)
