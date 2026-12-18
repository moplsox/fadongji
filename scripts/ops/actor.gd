extends CharacterBody3D
## Player and bot share the exact same controller, collision volumes and trigger.
const T = preload("res://scripts/ops/tuning.gd")
var game
var id: int
var team: int
var hero: int
var title: String
var skin
var hull: CollisionShape3D
var zones: Array = []
var alive := false
var hp := 100.0
var armor := 0.0
var cash := 800
var kills := 0
var deaths := 0
var assists := 0
var streak := 0
var ult := 0
var charges: Array[int] = [0,0,1,0]
var cooldowns: Array[float] = [0.,0.,0.,0.]
var inventory := [-1,0,18,-1,-1]
var slot := 1
var gun: Dictionary
var magazines := [0,12,0,0,36]
var pockets := [0,36,0,0,72]
var ammo: int:
	get: return magazines[slot]
	set(v): magazines[slot] = v
var reserve: int:
	get: return pockets[slot]
	set(v): pockets[slot] = v
var refunds := {}
var prior := {}
var assist_ids := {}
var ads := 0
var crouched := false
var grounded := false
var quiet := false
var pitch := 0.0
var dead_time := 0.0
var reloading := 0.0
var equipping := 0.0
var firing := 0.0
var inspecting := 0.0
var casting := 0.0
var last_cast := -1
var landing := 0.0
var jump_cd := 0.0
var hit_time := 0.0
var hit_angle := 0.0
var confirm := 0.0
var frag := 0.0
var recoil := Vector2.ZERO
var error := 0.0
var burst_left := 0
var spent := 0.0
var since_shot := 2.0
var trigger_down := false
var step_radius := 0.0
var report := []
var killer := ""
var interaction := ""
var progress := 0.0
var wish := Vector3.ZERO
var shoot := false
var jump := false
var duck := false
var walk := false
var use := false
var plant := false
var slow := 1.0
var blind := 0.0
var revealed := 0.0
var jammed := 0.0
var gravity_scale := 1.0
var buff := 1.0
var status := {}
var impulse := Vector3.ZERO
var rise := 0.0
var _step := 0.0
var _fatigue := 0.0
var _old_slot := 1

func setup(owner_game, number:int, pick:int, label:String) -> void:
	game = owner_game
	id = number
	team = 0 if number < 5 else 1
	hero = pick
	title = label
	name = "Operator%02d" % id
	motion_mode = MOTION_MODE_GROUNDED
	floor_max_angle = deg_to_rad(46)
	floor_snap_length = .32
	floor_constant_speed = true
	platform_floor_layers = 1
	platform_on_leave = PLATFORM_ON_LEAVE_DO_NOTHING
	collision_layer = 2
	collision_mask = 3
	hull = CollisionShape3D.new()
	hull.shape = CapsuleShape3D.new()
	hull.shape.radius = .30
	_set_height(T.HEIGHT)
	add_child(hull)
	# Separate damage volumes. Their local heights follow the crouch blend.
	_zone("头部",Vector3(0,1.65,-.036),Vector3(.286,.3,.29))
	_zone("胸部",Vector3(0,1.295,0),Vector3(.432,.41,.29))
	_zone("腹部",Vector3(0,.955,0),Vector3(.394,.27,.275))
	for s in [-1,1]:
		_zone("手臂",Vector3(.277*s,1.242,-.093),Vector3(.123,.442,.31))
		_zone("腿部",Vector3(.106*s,.41,.045*s),Vector3(.194,.82,.229))
	skin = game.make_hero(hero,team == 0)
	add_child(skin)

func _zone(label:String,center:Vector3,size:Vector3) -> void:
	var area := Area3D.new()
	area.collision_layer = 4
	area.collision_mask = 0
	area.monitoring = false
	area.set_meta("zone",label)
	area.set_meta("rest",center)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	area.add_child(shape)
	add_child(area)
	area.position = center
	zones.append(area)

func _set_height(height:float) -> void:
	hull.shape.height = height
	hull.position.y = height * .5
	for z in zones:
		var p:Vector3 = z.get_meta("rest")
		z.position.y = p.y - (T.HEIGHT-height) * clampf(p.y/1.4,0.,1.)
		if p.y < .82: z.scale.y = height / T.HEIGHT

func enable_body(on:bool) -> void:
	collision_layer = 2 if on else 0
	for z in zones: z.collision_layer = 4 if on else 0

func spawn(at:Vector3,full_reset:bool) -> void:
	if full_reset:
		streak = 0
		ult = 0
	if full_reset or not alive:
		armor = 0
		inventory = [-1,0,18,-1,-1]
		charges.assign([0,0,1,0])
		if full_reset: cash = game.initial
	inventory[3] = -1
	inventory[4] = -1
	for k in 3:
		if inventory[k] >= 0:
			magazines[k] = game.guns[inventory[k]].mag
			pockets[k] = game.guns[inventory[k]].reserve
	charges[2] = 1
	cooldowns.fill(0.0)
	refunds.clear()
	prior.clear()
	assist_ids.clear()
	status.clear()
	report.clear()
	killer = ""
	global_position = at + Vector3.UP * .025
	rotation = Vector3(0,0 if team == game.attacking else PI,0)
	pitch = 0.
	hp = 100.
	alive = true
	enable_body(true)
	_set_height(T.HEIGHT)
	velocity = Vector3.ZERO
	impulse = Vector3.ZERO
	reset_controls()
	dead_time = 0.
	casting = 0.
	firing = 0.
	landing = 0.
	jump_cd = 0.
	hit_time = 0.
	confirm = 0.
	frag = 0.
	blind = 0.
	revealed = 0.
	jammed = 0.
	gravity_scale = 1.
	slow = 1.
	buff = 1.
	interaction = ""
	progress = 0.
	rise = 0.
	_fatigue = 0.
	grounded = false
	crouched = false
	trigger_down = false
	force_update_transform()
	select(0 if inventory[0]>=0 else (1 if inventory[1]>=0 else 2),true)
	equipping = 0.

func reset_controls() -> void:
	wish = Vector3.ZERO
	shoot = false
	jump = false
	duck = false
	walk = false
	use = false
	plant = false

func eye() -> Vector3:
	return global_position + Vector3.UP * (hull.shape.height - .15)

func forward() -> Vector3:
	return (global_basis * Basis(Vector3.RIGHT,pitch)) * Vector3.FORWARD

func select(idx:int, force := false) -> bool:
	if not alive or idx < 0 or idx >= inventory.size() or inventory[idx] < 0: return false
	if not force and (slot == 4 or casting > 0 or interaction != "" or slot == idx): return false
	slot = idx
	gun = game.guns[inventory[idx]]
	ads = 0
	burst_left = 0
	reloading = 0.
	inspecting = 0.
	recoil = Vector2.ZERO
	spent = 0.
	since_shot = 1.
	equipping = gun.equip
	if not force: game.arms.event(self,"equip")
	return true

func energy(on:bool) -> void:
	if on and inventory[4] == -1:
		_old_slot = slot
		inventory[4] = 20
		magazines[4] = 36
		pockets[4] = 72
		select(4,true)
	elif not on and inventory[4] >= 0:
		inventory[4] = -1
		select(_old_slot if inventory[_old_slot]>=0 else 2,true)

func reload() -> bool:
	if not alive or ammo >= gun.mag or reserve < 1 or reloading>0 or equipping>0 or casting>0 or interaction!="": return false
	reloading = gun.reload
	ads = 0
	burst_left = 0
	inspecting = 0.
	game.arms.event(self,"reload")
	return true

func _step_up(motion:Vector3) -> void:
	if motion.length_squared()<.000001 or not test_move(global_transform,motion): return
	var p := global_position + motion.normalized()*(.36 + motion.length())
	var q := PhysicsRayQueryParameters3D.create(p+Vector3.UP*(T.STEP+.04),p-Vector3.UP*.02,1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or hit.normal.y < .7: return
	var h:float = hit.position.y-global_position.y
	if h < .03 or h > T.STEP: return
	var lift := Vector3.UP*(h+.012)
	if test_move(global_transform,lift) or test_move(global_transform.translated(lift),motion): return
	global_position += lift
	rise += lift.y

func _motion(dt:float) -> void:
	var height:float = hull.shape.height
	var next := move_toward(height,T.CROUCH_HEIGHT if duck else T.HEIGHT,4.5*dt)
	if next != height and (next < height or not test_move(global_transform,Vector3.UP*(next-height))):
		_set_height(next)
	crouched = hull.shape.height < T.HEIGHT-.10
	quiet = crouched or walk
	var speed:float = T.CROUCH_SPEED if crouched else (T.QUIET_SPEED if walk else gun.speed)
	if ads: speed *= .76
	if hit_time > .18: speed *= .4
	if game.phase == "buy" or interaction != "" or status.get("remote",false):
		wish = Vector3.ZERO
		jump = false
	var v := Vector3(velocity.x,0,velocity.z)
	var accel := T.AIR
	if grounded:
		accel = T.BRAKE if wish.is_zero_approx() else (T.REVERSE if wish.dot(v)<0 else T.ACCEL)
	v = v.move_toward(wish.limit_length() * speed * slow,accel*dt)
	velocity.x = v.x
	velocity.z = v.z
	if grounded and jump and jump_cd <= 0 and slow > .1:
		velocity.y = sqrt(2*T.GRAVITY*T.JUMP) * (1.-.31*_fatigue)
		_fatigue = 1.
		jump_cd = .32
		grounded = false
		game.arms.event(self,"jump")
	elif grounded and velocity.y <= .01:
		_step_up(v * dt)
		_fatigue = move_toward(_fatigue,0.,dt * 1.8)
	var impact := velocity.y
	velocity.y -= T.GRAVITY * gravity_scale * dt
	var applied := impulse
	velocity += applied
	move_and_slide()
	velocity -= applied
	impulse *= exp(-5.0*dt)
	var floor_now := is_on_floor()
	if floor_now and not grounded and impact < -3.:
		landing = .24
		velocity.y = 0.
		game.arms.event(self,"land")
		game.sound(global_position,self,14.)
	grounded = floor_now
	rise = move_toward(rise,0.,dt*3.1)
	step_radius = (3. if quiet else 20.) if grounded and v.length() > .65 else 0.
	if step_radius > 0.:
		_step += v.length()*dt
		if _step >= (1.32 if quiet else 1.83):
			_step = 0.
			game.sound(global_position,self,step_radius)
			game.arms.event(self,"step")

func accuracy() -> float:
	if slot == 2 or slot == 3: return 0.
	var optic:bool = gun.category == "狙击枪"
	var running := Vector2(velocity.x,velocity.z).length()
	var movement := pow(clampf(running / gun.speed,0.,1.),1.65)
	var base:float = gun.spread * (.8 if crouched else 1.0)
	if ads: base *= (.009 if optic else .62)
	if gun.pellets > 1: base = gun.spread
	var deviation:float = movement * (9.5 if optic else (1.55 if gun.category == "冲锋枪" else 3.7))
	if not grounded: deviation += 9.2 if optic else 5.6
	deviation += landing * 10. + minf(1.,hit_time*4.)*.45
	return base + deviation*(.03 if slot == 4 else 1.) + minf(11.,spent)*gun.bloom

func _trigger(dt:float) -> void:
	since_shot += dt
	if since_shot > minf(gun.recover*.45,.15):
		var blend := minf(1.,dt/maxf(.001,gun.recover-since_shot+dt))
		spent = lerpf(spent,0.,blend)
		recoil = recoil.lerp(Vector2.ZERO,blend)
	error = accuracy()
	var pressed:bool = shoot and (gun.automatic or not trigger_down)
	trigger_down = shoot
	if not (pressed or burst_left>0) or firing>0. or slot==3: return
	if game.phase not in ["live","planted"] or equipping>0 or casting>0 or interaction!="" or status.get("remote",false): return
	if slot != 2 and ammo<=0:
		burst_left = 0
		if reserve > 0: reload()
		return
	if reloading>0: return
	if burst_left == 0: burst_left = gun.burst
	burst_left -= 1
	firing = 1./(gun.rate * buff)
	if gun.burst > 1 and burst_left == 0: firing += .17
	if slot != 2: ammo -= 1
	inspecting = 0.
	refunds.erase(gun.id)
	game.fire(self)
	since_shot = 0.
	spent += 1.
	var idx := mini(23,roundi(spent))
	var point:Vector2 = gun.recoil[idx]
	if spent > 8: point.x += game.rng.randf_range(-.35,.35)
	recoil = point * (.79 if crouched else .92 if ads else 1.)
	if burst_left == 0 and gun.id == 14: ads = 0

func simulate(dt:float) -> void:
	if not alive:
		dead_time += dt
		return
	for k in ["equipping","firing","inspecting","landing","jump_cd","hit_time","confirm","frag"]:
		set(k,maxf(0.,get(k)-dt))
	if reloading > 0:
		reloading = maxf(0.,reloading-dt)
		if reloading <= 0.:
			var load_count := mini(reserve,gun.mag-ammo)
			ammo += load_count
			reserve -= load_count
	_motion(dt)
	_trigger(dt)
