extends Node3D
## Arcade pulse state. Game-space hit tests and the camera-local viewmodel are separate.
const CAPACITY := 18
const POOL := 90
const INTERVAL := 0.135
const RELOAD_TIME := 1.12
const DAMAGE := 16
const MAX_DISTANCE := 70.0
const REST_POSITION := Vector3(0.23, -0.21, -0.48)
const REST_ROTATION := Vector3(5.5, 10.5, -2.5)
const HeldModel := preload("res://scripts/held_model.gd")

var game: Node
var hand: Node3D
var muzzle := Marker3D.new()
var effects: Node
var ammo := CAPACITY
var reserve := POOL
var reload_time := 0.0
var _held := false
var _pending := false
var _cooldown := 0.0
var _kick := 0.0
var _spread := 0.0
var _feedback := ""
var _feedback_left := 0.0
var _random := RandomNumberGenerator.new()

func setup(host: Node, grip: Node3D) -> void:
	game = host
	hand = grip
	muzzle.name = "GunMuzzle"
	hand.add_child(muzzle)
	effects = load("res://scripts/gun_fx.gd").new()
	add_child(effects)
	effects.setup(game, hand)

func fit_visual(model: Node3D, bounds: AABB) -> Node3D:
	var fitted := Node3D.new()
	fitted.name = "PulseViewModel"
	var axis := bounds.size.max_axis_index()
	var axis_length := maxf(bounds.size[axis], 0.001)
	var forward := Vector3.ZERO
	forward[axis] = 1.0
	var grip := bounds.get_center()
	var tip := bounds.get_center()
	var grip_marker := model.find_child("GripPoint", true, false) as Node3D
	var tip_marker := model.find_child("MuzzlePoint", true, false) as Node3D
	if not tip_marker:
		tip_marker = model.find_child("TipPoint", true, false) as Node3D
	if tip_marker and grip_marker:
		grip = HeldModel._relative_pose(grip_marker, model).origin
		tip = HeldModel._relative_pose(tip_marker, model).origin
		if grip.distance_to(tip) > 0.0001:
			forward = grip.direction_to(tip)
	else:
		# Sketchfab uploads have arbitrary local axes. Sample both ends after all
		# transforms; on the supplied model the narrow, forward end points to -X.
		var lo := bounds.position[axis] + axis_length * 0.04
		var hi := bounds.end[axis] - axis_length * 0.04
		var sections := HeldModel._sections(model, axis, lo, hi)
		var low_size := sections[0].size.length()
		var high_size := sections[1].size.length()
		if low_size > 0 and (low_size < high_size or high_size == 0):
			forward = -forward
		var end_section: AABB = sections[0] if forward[axis] < 0 else sections[1]
		if end_section.size.length_squared() > 0:
			tip = end_section.get_center()
		tip[axis] = bounds.position[axis] if forward[axis] < 0 else bounds.end[axis]
		grip -= forward * axis_length * 0.19
	# Preserve Y-up silhouettes even when the longitudinal direction is reversed.
	var up := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var alignment := Basis.looking_at(forward, up).inverse()
	var fitted_basis := alignment.scaled(Vector3.ONE * (0.80 / axis_length))
	model.transform = Transform3D(fitted_basis, -(fitted_basis * grip))
	fitted.add_child(model)
	fitted.set_meta("muzzle", model.transform * tip)
	return fitted

func start(fitted: Node3D) -> void:
	ammo = CAPACITY
	reserve = POOL
	reload_time = 0
	_cooldown = 0
	_feedback_left = 0
	_kick = 0
	_spread = 0
	_held = false
	_pending = false
	muzzle.position = fitted.get_meta("muzzle")
	_pose()

func cancel() -> void:
	_held = false
	_pending = false
	reload_time = 0
	_kick = 0
	_spread = 0
	_feedback_left = 0
	if is_instance_valid(effects):
		effects.clear_all()

func state() -> Dictionary:
	return {"ammo":ammo, "reserve":reserve}

func restore(state_data: Dictionary) -> bool:
	if state_data.is_empty():
		ammo = CAPACITY
		reserve = POOL
		return true
	for field in ["ammo","reserve"]:
		var value = state_data.get(field)
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
			return false
		var n := float(value)
		var maximum := CAPACITY if field == "ammo" else POOL
		if n != floor(n) or n < 0 or n > maximum:
			return false
	ammo = int(state_data.ammo)
	reserve = int(state_data.reserve)
	return true

func handle_event(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_held = event.pressed
		if event.pressed and reload_time == 0:
			_pending = true
		return true
	if event is InputEventKey and event.physical_keycode == KEY_R:
		if event.pressed and not event.echo and ammo < CAPACITY and reserve > 0 and reload_time <= 0:
			reload_time = RELOAD_TIME
			_pending = false
			_held = false
			effects.reload_started()
		return true
	return false

func tick(delta: float) -> void:
	_cooldown = maxf(0, _cooldown - delta)
	_feedback_left = maxf(0, _feedback_left - delta)
	_kick = move_toward(_kick, 0, delta * 4.5)
	_spread = move_toward(_spread, 0, delta * 1.7)
	if reload_time > 0:
		reload_time = maxf(0, reload_time - delta)
		if reload_time == 0:
			var refill := mini(CAPACITY - ammo, reserve)
			ammo += refill
			reserve -= refill
			effects.reload_finished()
	elif (_pending or _held) and _cooldown == 0:
		_pending = false
		if ammo == 0:
			_held = false
			effects.empty_click()
			_feedback = "弹匣已空"
			_feedback_left = 0.5
		else:
			_fire()
	_pose()

func dispersion() -> float:
	var lateral_speed := Vector2(game.player.velocity.x, game.player.velocity.z).length()
	var movement := 0.5 * clampf(lateral_speed / 8.0, 0, 1)
	var airborne := 0.6 if not game.player.is_on_floor() else 0.0
	return minf(1.4, _spread + movement + airborne) * 0.036

func _fire() -> void:
	var cam := game.player.camera as Camera3D
	# The first pulse shoots through the reticle. Rapid follow-up pulses accrue
	# a short-lived visual kick and game-space spread, shared by hit and tracer.
	var radius := dispersion()
	var offset_x := _random.randf_range(-1, 1) * radius
	var offset_y := _random.randf_range(-1, 1) * radius * 0.75 + _kick * 0.019
	var direction := cam.global_basis * Vector3(offset_x, offset_y, -1).normalized()
	var origin := cam.global_position
	var end := origin + direction * MAX_DISTANCE
	var query := PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [game.player.get_rid()]
	query.hit_from_inside = true
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(query)
	var normal := -direction
	var actor_hit := false
	if not hit.is_empty():
		end = hit.position
		normal = hit.normal if hit.normal.length_squared() > 0.001 else -direction
		var body: Node = hit.collider
		if body.is_in_group("sandbox_npc") and body.has_method("take_hit"):
			body.take_hit(DAMAGE, game.player)
			actor_hit = true
			_feedback = "命中  −%d" % DAMAGE
			_feedback_left = 0.35
	ammo -= 1
	_cooldown = INTERVAL
	_kick = minf(1.6, _kick + 0.9)
	_spread = minf(1.0, _spread + 0.36)
	_pose()
	var muzzle_world := cam.to_global(hand.transform * muzzle.position)
	if game.player.third_person and is_instance_valid(game.avatar.held):
		muzzle_world = game.avatar.muzzle_position()
	effects.fire(muzzle_world, end, normal, not hit.is_empty(), actor_hit)

func _pose() -> void:
	var dip := sin(PI * reload_time / RELOAD_TIME)
	hand.position = REST_POSITION + Vector3(-0.07 * dip, -0.14 * dip + 0.016 * _kick, 0.07 * _kick)
	hand.rotation_degrees = REST_ROTATION + Vector3(4.5 * _kick - 25.0 * dip, 15.0 * dip, -16.0 * dip)

func status() -> String:
	if reload_time > 0:
		return "装填中 %d%%" % roundi(100 * (1.0 - reload_time / RELOAD_TIME))
	if _feedback_left > 0:
		return _feedback
	if ammo == 0: return "按 R 装填" if reserve > 0 else "弹药耗尽"
	return ""
