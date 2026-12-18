extends CharacterBody3D

const Rig = preload("res://scripts/npc_rig.gd")
const BAT_RANGE := 1.50
const FIST_RANGE := 0.82
const FIST_DAMAGE := 8
const BAT_DAMAGE := 14
var uses_fists := false
var service: Node3D
var rig := Rig.new()
var asset_id := ""
var weapon_id := ""
var instance_id := ""
var hp := 100
var title := Label3D.new()
var home := Vector3.ZERO
var wander := Vector3.ZERO
var change_in := 0.0
var aim_for: Node3D
var aggressor: WeakRef
var reaction := 0.0
var swing := 0.0
var cooldown := 0.0
var strike_sent := false
var seek_in := 0.0
var weapon_node: Node3D
var rng := RandomNumberGenerator.new()
var activity := ""
var activity_time := 0.0
var face_toward := Vector3.ZERO
var speech := Label3D.new()

func setup(owner_service: Node3D, visual: Node3D, bounds: AABB, id: String, weapon: Node3D, weapon_bounds: AABB, wid: String, health: int, uid: String, use_fists := false) -> void:
	service = owner_service
	asset_id = id
	uses_fists = use_fists
	weapon_id = wid
	instance_id = uid
	hp = health
	rng.seed = uid.hash()
	add_to_group("sandbox_npc")
	collision_layer = 8
	collision_mask = 15
	floor_snap_length = 0.35
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.28
	capsule.height = 1.65
	collider.shape = capsule
	collider.position.y = 0.826
	add_child(collider)
	rig.name = "Rig"
	add_child(rig)
	visual.name = "Visual"
	var factor := 1.70/bounds.size.y
	visual.position = -Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)*factor
	visual.scale *= factor
	rig.add_child(visual)
	rig.build(visual,asset_id,uses_fists)
	if weapon:
		var fitter = load("res://scripts/held_model.gd")
		weapon_node = fitter.fit(weapon,weapon_bounds,0.83)
		add_child(weapon_node)
	title.pixel_size = 0.0013
	title.font_size = 52
	title.outline_size = 9
	title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	title.position.y = 1.9
	title.modulate = Color("a9e3d4")
	add_child(title)
	title.text = "%d / 100" % hp
	if ResourceLoader.exists("res://assets/fonts/NotoSansCJK-Regular.ttc"):
		speech.font = load("res://assets/fonts/NotoSansCJK-Regular.ttc")
	speech.pixel_size = 0.0026
	speech.font_size = 48
	speech.outline_size = 13
	speech.outline_modulate = Color("112936")
	speech.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	speech.position.y = 2.03
	speech.modulate = Color("fff6d5")
	speech.hide()
	add_child(speech)
	home = global_position
	_pick_destination()

func _pick_destination() -> void:
	var angle := rng.randf_range(-PI,PI)
	wander = home + Vector3(cos(angle),0,sin(angle))*rng.randf_range(1.8,4.0)
	change_in = rng.randf_range(2.0,4.5)

func _line_clear(other: Node3D) -> bool:
	var query := PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*0.85,other.global_position+Vector3.UP*0.85,3)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _choose_target() -> Node3D:
	if weapon_node == null and not uses_fists: return null
	if aggressor:
		var who: Node3D = aggressor.get_ref()
		if is_instance_valid(who) and who.global_position.distance_to(global_position)<6 and _line_clear(who): return who
		aggressor = null
	var selected: Node3D
	var nearest := 4.3
	for other in service.get_children():
		if other == self or not other.is_in_group("sandbox_npc") or other.hp <= 0: continue
		if other.activity != "" or (not weapon_node and not other.weapon_node): continue
		var distance := global_position.distance_to(other.global_position)
		if distance < nearest and _line_clear(other):
			nearest = distance
			selected = other
	return selected

func perform(pose: String, look_at_point: Vector3, duration: float, line := "") -> void:
	activity = pose
	face_toward = look_at_point
	activity_time = duration
	aim_for = null
	speech.text = line
	speech.visible = not line.is_empty()
	title.visible = not speech.visible
	if weapon_node: weapon_node.visible = false
	rig.play_state(pose, true)

func end_activity() -> void:
	activity = ""
	activity_time = 0.0
	seek_in = 0.0
	speech.hide()
	title.show()
	if weapon_node: weapon_node.visible = true

func _physics_process(delta: float) -> void:
	if not service or not is_instance_valid(service.game) or not service.game.playing: return
	if service.game.ui.is_open(): return
	if hp <= 0: return
	if activity != "":
		activity_time -= delta
		if activity_time <= 0: end_activity()
	seek_in -= delta
	if seek_in <= 0 and activity == "":
		aim_for = _choose_target()
		seek_in = 0.3
	cooldown = maxf(0,cooldown-delta)
	reaction = maxf(0,reaction-delta)
	change_in -= delta
	if change_in <= 0: _pick_destination()
	var goal := wander
	if activity != "": goal = face_toward
	var has_target := is_instance_valid(aim_for) and not aim_for.is_queued_for_deletion()
	if has_target: goal = aim_for.global_position
	var direction := goal-global_position
	var distance := direction.length()
	direction.y = 0.0
	direction = direction.normalized()
	var speed := 1.25
	var animation := "walk"
	var attack_slot := "punch" if uses_fists else "attack"
	var reach := FIST_RANGE if uses_fists else BAT_RANGE
	if reaction > 0:
		animation = "hit"
		speed = 0.0
	elif activity != "":
		animation = activity
		speed = 0.0
	elif swing > 0:
		swing -= delta
		animation = attack_slot
		speed = 0.0
		var impact_remaining := 0.26 if uses_fists else 0.32
		if swing < impact_remaining and not strike_sent:
			strike_sent = true
			if has_target and distance < reach+(0.05 if uses_fists else 0.22) and _line_clear(aim_for):
				var damage := FIST_DAMAGE if uses_fists else BAT_DAMAGE
				if aim_for.is_in_group("sandbox_npc"): aim_for.take_hit(damage,self)
				elif aim_for.has_method("take_hit"): aim_for.take_hit(damage)
	elif has_target and distance < reach:
		speed = 0.0
		if cooldown <= 0:
			swing = 0.52 if uses_fists else 0.67
			cooldown = 1.1 if uses_fists else 1.45
			strike_sent = false
			animation = attack_slot
		else: animation = "idle"
	elif not has_target and distance < 0.5:
		speed = 0.0
		animation = "idle"
	# Check solid walls and floor edges before advancing.
	if speed > 0:
		var front := global_position + direction*0.65
		var state := get_world_3d().direct_space_state
		var wall := state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position+Vector3.UP*0.5,front+Vector3.UP*0.5,3))
		var ground := state.intersect_ray(PhysicsRayQueryParameters3D.create(front+Vector3.UP*0.35,front-Vector3.UP*1.0,1))
		if wall or ground.is_empty() or ground.normal.y < 0.68:
			speed = 0.0
			animation = "idle"
			if not has_target: _pick_destination()
	if direction.length_squared()>0.01 and (speed>0 or has_target or activity != ""):
		rotation.y = lerp_angle(rotation.y,atan2(direction.x,direction.z),minf(1.0,delta*8.0))
	velocity.x = direction.x*speed
	velocity.z = direction.z*speed
	velocity.y = -0.2 if is_on_floor() else maxf(-20,velocity.y-18*delta)
	move_and_slide()
	if position.y < home.y-16:
		global_position = home
		velocity = Vector3.ZERO
	rig.play_state(animation)
	if animation == "walk" and speed > 0.0: rig.player.speed_scale = rig.pace(speed)
	title.modulate = Color("ffaa7b") if reaction > 0 else Color("a9e3d4")
	if weapon_node:
		var hand: int = rig.bones.get("hand_r",-1)
		if hand >= 0:
			weapon_node.global_position = rig.skeleton.to_global(rig.skeleton.get_bone_global_pose(hand).origin)
		else: weapon_node.position = Vector3(-0.35,0.96,0.15)
		var phase := 1-clampf(swing/0.67,0,1)
		weapon_node.rotation = Vector3(0.45+sin(phase*PI*2)*0.65,0,-0.46+sin(phase*PI*2)*0.72)

func take_hit(damage: float, source: Node3D = null) -> void:
	if hp <= 0 or not is_finite(damage) or damage<=0: return
	if activity != "":
		service.social.interrupt(self)
		end_activity()
	hp = maxi(0,hp-roundi(damage))
	title.text = "%d / 100" % hp
	reaction = 0.28
	swing = 0
	if source and source != self:
		aggressor = weakref(source)
		seek_in = 0
	rig.play_state("hit",true)
	if hp == 0:
		collision_layer = 0
		collision_mask = 0
		queue_free()
