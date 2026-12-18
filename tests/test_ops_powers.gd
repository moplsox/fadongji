extends SceneTree
## Controlled range with the real round, shop, visibility and ballistics code.
const Powers = preload("res://scripts/ops/powers.gd")
const Trace = preload("res://scripts/ops/ballistics.gd")

class RangeLab extends "res://scripts/ops/rounds.gd":
	var events := {}
	func _ready() -> void:
		camera = Camera3D.new()
		powers = Powers.new()
		phase = "live"
		bots = self
		arms = self
		arena = self
		add_child(camera)
		camera.position = Vector3(0,1.75,2.2)
		add_child(powers)
		powers.setup(self)
		box(Vector3(0,-.5,0),Vector3(120.,1.,120.))
		for i in 10:
			var actor := Actor.new()
			add_child(actor)
			actor.setup(self,i,0,str(i))
			actor.enable_body(false)
			actors.append(actor)
		me = actors[0]
	func box(pos: Vector3, size: Vector3) -> StaticBody3D:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = size
		body.add_child(shape)
		add_child(body)
		body.position = pos
		return body
	func make_hero(_pick:int,_ally:bool) -> Node3D: return Node3D.new()
	func event(a,_kind): events[a.id] = events.get(a.id,0)+1
	func hear(_pos,_source,_radius): pass

var failures := 0
var total := 0
var lab := RangeLab.new()
var p
var a
var ally
var enemy

func _initialize() -> void: _run.call_deferred()

func check(label: String, valid: bool) -> void:
	total += 1
	if not valid:
		failures += 1
		print("FAILED ", label, " ",lab.notice)
	else:
		print("OK ",label)

func wait_for(seconds: float) -> void:
	for i in ceili(seconds*120.): p.tick(1./120.)

func reset(hero: int) -> void:
	p.reset()
	lab.notice = ""
	a.hero = hero
	a.spawn(Vector3.ZERO,true)
	a.grounded = true
	ally.spawn(Vector3(.5,0,-5),true)
	ally.hp = 25.
	enemy.spawn(Vector3(1.,0,-7.),true)
	a.pitch = -.275
	a.charges.assign([Powers.info(hero,0).max,Powers.info(hero,1).max,1,0])
	a.ult = 7

func cast(index: int) -> bool:
	await physics_frame
	var result: bool = lab.cast(a,index)
	wait_for(Powers.info(a.hero,index).cast+.02)
	return result

func _buy_tests() -> void:
	lab.phase = "buy"
	for hero in 8:
		reset(hero)
		a.charges.assign([0,0,1,0])
		var ok := true
		for slot in 2:
			var data := Powers.info(hero,slot)
			var item := 23+slot
			a.cash = data.price-1
			ok = ok and not lab.buy(a,item)
			a.cash = 800
			for i in data.max: ok = ok and lab.buy(a,item)
			ok = ok and a.charges[slot]==data.max and a.cash==800-data.max*data.price
			ok = ok and not lab.buy(a,item) and not lab.cast(a,slot)
			for i in data.max: ok = ok and lab.sell(a,item)
			ok = ok and a.cash==800 and a.charges[slot]==0 and not lab.sell(a,item)
		check("buy phase / price / limit / refund · "+str(hero),ok)
	lab.phase = "live"
	check("no combat purchases in ranked mode",not lab.buy(a,23))

func _smoke_tests() -> void:
	reset(2)
	enemy.global_position = Vector3(0,0,-12.)
	ally.global_position = Vector3(8.,0,-5.)
	await physics_frame
	check("bot visibility before smoke",lab.visible_to(enemy,a) and lab.visible_to(a,enemy))
	await cast(2)
	check("bot visibility blocked both ways",not lab.visible_to(enemy,a) and not lab.visible_to(a,enemy))
	var center: Vector3 = p.fields.front().pos
	lab.camera.global_position = center
	p.adjust_camera(lab.camera,a)
	check("inside smoke has matching camera and AI limits",p._interior.visible and p.blocks(center,center+Vector3.FORWARD*2.3) and not p.blocks(center,center+Vector3.FORWARD*2.1))
	lab.camera.global_position = a.eye()
	p.adjust_camera(lab.camera,a)
	check("outside smoke clears lens",not p._interior.visible)
	Trace.trace(lab,a,a.eye(),a.eye().direction_to(enemy.eye()))
	check("smoke does not stop bullets",enemy.hp<100.)
	ally.hero = 1
	ally.global_position = Vector3(0,0,4.)
	ally.charges[1] = 1
	lab.cast(ally,1)
	wait_for(.4)
	check("smoke blocks flash",enemy.blind==0.)
	ally.hero = 5
	ally.pitch = -.28
	lab.cast(ally,2)
	wait_for(1.)
	check("smoke blocks optical marks",p.fields.size()==2 and enemy.revealed==0.)
	wait_for(12.)
	check("optical sensor resumes after smoke",enemy.revealed>0. and lab.visible_to(a,enemy))

func _placement_tests() -> void:
	reset(2)
	ally.global_position = Vector3(6.,0,-5.)
	a.pitch = 0.
	var platform := lab.box(Vector3(0,.85,-8.),Vector3(3.,.3,3.))
	await physics_frame
	var accepted: bool = lab.cast(a,1)
	platform.free()
	await physics_frame
	wait_for(.5)
	check("lost floor cancels blink",accepted and a.global_position.z==0. and a.charges[1]==2 and a.cooldowns[1]==0.)
	reset(2)
	ally.global_position = Vector3(6.,0,-5.)
	var roof := lab.box(Vector3(0,1.5,-5.8),Vector3(2.,.1,2.))
	await physics_frame
	check("low ceiling rejects blink",not lab.cast(a,1))
	roof.free()
	await cast(3)
	var exit_point: Vector3 = p.fields[0].peer.global_position
	ally.global_position = exit_point
	await physics_frame
	var before: Vector3 = a.global_position
	check("occupied gate prevents overlap",p.interact(a) and a.global_position==before)
	ally.global_position = Vector3(6.,0,-5.)
	await physics_frame
	check("gate unlocks once clear",p.interact(a) and a.global_position.distance_to(exit_point)<.1 and not p.interact(a))
	reset(7)
	enemy.global_position = Vector3(0,0,-8.)
	await cast(0)
	await physics_frame
	var device = p.fields.front().node
	var toward: Vector3 = enemy.eye().direction_to(device.global_position)
	for shot in 4: Trace.trace(lab,enemy,enemy.eye(),toward)
	wait_for(.8)
	check("gun destroys trap before triggering",p.fields.is_empty() and enemy.hp==100. and enemy.revealed==0.)
	reset(6)
	ally.global_position = Vector3(6.,0,-5.)
	await cast(1)
	await physics_frame
	var blocked: bool = a.test_move(a.global_transform,Vector3.FORWARD*8.)
	var wall = p.fields.front().node
	var hp: float = wall.get_meta("hp")
	Trace.trace(lab,a,a.eye(),Vector3.FORWARD)
	check("crystal stops movement and takes independent damage",blocked and wall.get_meta("hp")<hp and a.hp==100.)
	wait_for(25.1)
	check("expired wall clears collision",not a.test_move(a.global_transform,Vector3.FORWARD*8.))

func _recon_tests() -> void:
	reset(4)
	var range_m: float = Powers.info(4,2).radius
	enemy.global_position = Vector3(0,0,-range_m-.01)
	await cast(2)
	check("scan excludes targets beyond radius",enemy.revealed==0.)
	reset(4)
	enemy.global_position = Vector3(0,0,-range_m+.01)
	await cast(2)
	var seconds: float = Powers.info(4,2).duration
	check("scan uses advertised lifetime",absf(enemy.revealed-seconds)<.05)
	wait_for(seconds)
	check("scan expires",enemy.revealed==0.)
	reset(4)
	enemy.global_position = Vector3(0,0,-32.)
	await cast(3)
	check("echo excludes distant target",enemy.revealed==0.)
	enemy.global_position = Vector3(0,0,-6.)
	wait_for(1.4)
	check("echo tracks late arrivals",enemy.revealed>0.)
	wait_for(12.)
	check("echo and its last mark expire",enemy.revealed==0. and p.fields.is_empty())
	reset(7)
	enemy.global_position = Vector3(0,0,-9.)
	await cast(2)
	enemy.hero = 7
	enemy.ult = 7
	enemy.pitch = -.42
	lab.cast(enemy,3)
	wait_for(.85)
	var initial_hp: float = enemy.hp
	wait_for(2.)
	check("EMP disables an enemy turret",initial_hp<100. and initial_hp==enemy.hp and p.fields[0].disabled)
	wait_for(11.)
	check("turret resumes after EMP",enemy.hp<initial_hp and not p.fields[0].disabled)

func _timing_tests() -> void:
	reset(0)
	a.pitch = 0.
	p.preview(a,0)
	check("projectile trajectory has visible segments",p._trajectory.get_surface_count()==1)
	p.preview(a,-1)
	await cast(0)
	check("cooldown blocks a second charge",a.charges[0]==1 and not lab.cast(a,0))
	wait_for(1.9)
	check("cooled paid charge remains available",a.charges[0]==1 and lab.cast(a,0))
	reset(0)
	a.wish = Vector3.RIGHT
	var ok: bool = lab.cast(a,2)
	wait_for(.04)
	check("no dash during windup",ok and a.casting>0. and a.impulse.is_zero_approx())
	wait_for(.05)
	check("dash follows strafe input",a.impulse.x>0. and a.impulse.z==0.)
	reset(1)
	a.pitch = 0.
	enemy.global_position = Vector3(0,0,-10.)
	await cast(1)
	check("flash inhibits forward vision",enemy.blind>.9 and not lab.visible_to(enemy,a))
	wait_for(2.)
	check("flash expires",enemy.blind==0. and lab.visible_to(enemy,a))
	reset(6)
	a.pitch = 0.
	await cast(3)
	wait_for(14.)
	check("unused mirror shield expires",not p.prevent_death(ally))
	reset(6)
	a.pitch = 0.
	lab.cast(a,2)
	ally.hp = 100.
	wait_for(.4)
	check("redundant healing refunded",a.cooldowns[2]==0. and a.charges[2]==1)
	reset(6)
	await cast(0)
	wait_for(1.)
	ally.hero = 2
	ally.global_position = Vector3(0.,0.,1.)
	ally.pitch = -.24
	ally.charges[0] = 1
	lab.cast(ally,0)
	wait_for(.5)
	check("overlapping slows use strongest field",is_equal_approx(enemy.slow,Powers.info(6,0).power))
	wait_for(6.)
	check("weaker field remains after ice expires",is_equal_approx(enemy.slow,Powers.info(2,0).power))
	p.reset()
	wait_for(.02)
	check("round reset clears remaining effects",enemy.slow==1. and p.fields.is_empty() and p._scheduled.is_empty())

func _run() -> void:
	root.add_child(lab)
	await physics_frame
	p = lab.powers
	a = lab.me
	ally = lab.actors[1]
	enemy = lab.actors[5]
	var sounds := {}
	for hero in 8:
		for index in 4:
			reset(hero)
			var data := Powers.info(hero,index)
			var key: String = data.id
			if key in ["heal","protect","flare","nova","pulse"]: a.pitch = 0.
			if key in ["nova","flare"]:
				enemy.global_position = Vector3(0.,0.,-data.reach-3.)
			if key=="pulse":
				enemy.global_position = Vector3(0.,0.,-8.)
			if key=="trap":
				enemy.global_position = Vector3(1.,0.,-6.)
			if key=="turret":
				enemy.global_position = Vector3(0.,0.,-9.)
			if key=="drone": ally.global_position = Vector3(8,0,-9)
			if key in ["blink","gate"]: ally.global_position = Vector3(7.,0.,-2.)
			await physics_frame
			p.preview(a,index)
			var preview_ok: bool = p.preview_radius==data.radius and p._aim.is_visible_in_tree()
			p.preview(a,-1)
			var accepted: bool = lab.cast(a,index)
			var charged: bool = (a.charges[index]==data.max-1 if index!=3 else a.ult==0)
			var begun: bool = a.casting>0. and a.cooldowns[index]>0. and not p.cast(a,index)
			var clip := Powers.Fx.sound(hero,index)
			sounds[hash(clip.data)] = true
			wait_for(data.cast+.04)
			await physics_frame
			var seen := false
			match key:
				"pulse":
					wait_for(.72)
					seen = enemy.hp<100. and enemy.velocity.y>0.
				"lift": seen = a.velocity.y>2.
				"dash": seen = a.impulse.z< -2.
				"zero":
					seen = a.gun.id==20 and a.gravity_scale<.5
					wait_for(11.1)
					seen = seen and a.gun.id==0 and a.gravity_scale==1.
				"burn": seen = enemy.hp<100. and ally.hp==25.
				"flare","nova": seen = enemy.blind>.9 and ally.blind==0.
				"heat","crystal":
					var to := Vector3(0.,1.7,-11.)
					seen = not lab.clear_line(a.eye(),to)
					if not p.fields.is_empty():
						var wall = p.fields[0].node
						var hp: float = wall.get_meta("hp")
						Trace.trace(lab,a,a.eye(),Vector3.FORWARD)
						seen = seen and wall.get_meta("hp")<hp
						for shot in 25: Trace.trace(lab,a,a.eye(),Vector3.FORWARD)
						wait_for(.03)
						seen = seen and lab.clear_line(a.eye(),to)
				"overload": seen = a.buff>1. and a.slow>1.
				"rift","ice": seen = enemy.slow<.65 and ally.slow==1.
				"blink": seen = a.global_position.z< -4.
				"nebula","mist","storm":
					seen = not lab.clear_line(a.eye(),Vector3(0,1.65,-15)) and lab.clear_line(Vector3(0,1.65,4),Vector3(8,1.65,4))
					if key=="storm": seen = seen and enemy.slow<1. and enemy.hp<100.
				"gate":
					seen = p.interact(a) and a.global_position.z< -4.
					wait_for(.85)
					seen = seen and p.interact(a) and absf(a.global_position.z)<.1
				"acid": seen = enemy.hp<100.
				"veil":
					wait_for(.58)
					seen = p.blocks(a.eye(),Vector3(0,1.6,-11)) and p.cast(a,2)
					wait_for(.65)
					seen = seen and lab.clear_line(a.eye(),Vector3(0,1.6,-11))
				"probe","camera":
					wait_for(.55)
					p.adjust_camera(lab.camera,a)
					seen = a.status.get("remote",false) and lab.camera.global_position.z< -1.
					seen = seen and p.cast(a,index) and not a.status.get("remote",false)
				"shock": seen = enemy.hp<100. and enemy.buff<1.
				"scan","echo","drone","scanner":
					wait_for(.65)
					seen = enemy.revealed>0. and ally.revealed==0.
				"jam","emp": seen = enemy.jammed>0. and not p.cast(enemy,2)
				"heal": seen = ally.hp==90.
				"protect":
					lab.hurt(ally,enemy,120.,"头部","AR-27")
					seen = ally.alive and ally.hp==35. and not p.prevent_death(ally)
				"trap":
					wait_for(.62)
					seen = enemy.revealed>0. and enemy.slow<.4 and enemy.hp<100.
				"turret":
					wait_for(.62)
					seen = enemy.hp<100. and ally.hp==25.
			check(key,accepted and preview_ok and charged and begun and seen)
	check("32 distinct PCM streams",sounds.size()==32)
	reset(7)
	enemy.global_position = Vector3(0,0,-8.)
	await cast(0)
	check("outside trigger can disarm",p.prompt(enemy)!="" and p.interact(enemy))
	wait_for(.55)
	check("disarmed trap is gone",p.fields.is_empty() and enemy.hp==100.)
	reset(2)
	ally.global_position = Vector3(0.,0.,-5.8)
	await physics_frame
	check("occupied blink destination rejected",not p.cast(a,1) and a.charges[1]==2)
	reset(2)
	ally.global_position = Vector3(2.,0.,-3.)
	await physics_frame
	p.cast(a,1)
	ally.global_position = Vector3(0.,0.,-5.8)
	await physics_frame
	wait_for(.6)
	check("recheck landing on release",a.charges[1]==2 and a.global_position.z==0.)
	reset(1)
	a.pitch = 0.
	enemy.global_position = Vector3(0,0,-10.)
	enemy.rotation.y = 0.
	await cast(1)
	check("flash facing away",enemy.blind<.1)
	reset(1)
	a.pitch = 0.
	enemy.global_position = Vector3(0,0,-10.)
	var obstruction = lab.box(Vector3(0,1.6,-8.5),Vector3(3.,4.,.23))
	await cast(1)
	check("flash through wall blocked",enemy.blind==0.)
	obstruction.free()
	reset(2)
	await cast(2)
	wait_for(26.)
	check("smoke expires and E recharges",a.charges[2]==1 and p.fields.is_empty())
	reset(0)
	a.pitch = 0.
	var wall = lab.box(Vector3(0,1.,-3.),Vector3(6.,4.,.15))
	await cast(0)
	wait_for(.25)
	check("projectile ricochet",not p.fields.is_empty() and p.fields[0].speed.z>0.)
	wall.free()
	reset(0)
	a.charges[0] = 0
	a.ult = 6
	check("empty charges rejected",not p.cast(a,0) and not p.cast(a,3))
	a.ult = 7
	p.cast(a,3)
	a.alive = false
	wait_for(1.)
	check("death cancels windup",a.inventory[4]==-1)
	_buy_tests()
	await _smoke_tests()
	await _placement_tests()
	await _recon_tests()
	await _timing_tests()
	if DisplayServer.get_name()!="headless":
		reset(1)
		lab.camera.position = Vector3(3,4,3)
		lab.camera.look_at(Vector3(0,0,-7))
		await cast(0)
		a.hero = 2
		a.pitch = -.12
		await cast(2)
		for i in 3: await RenderingServer.frame_post_draw
		if "--capture" in OS.get_cmdline_user_args():
			root.get_texture().get_image().save_png(OS.get_environment("XDG_DATA_HOME").path_join("fields.png"))
	p.reset()
	lab.free()
	await process_frame
	print("POWERS ",total-failures,"/",total)
	quit(int(failures>0))
