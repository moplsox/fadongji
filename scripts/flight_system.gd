extends Node3D
## Arcade flight. The pilot steers attitude; velocity takes time to align with the nose.

const CAPACITY := 8
const STALL_SPEED := 9.0
const TOP_SPEED := 42.0
const MAX_BANK := 1.2
const MAX_PITCH := 1.1

class Aircraft extends CharacterBody3D:
	var asset_id: String
	var fuselage: Node3D
	var hull: BoxShape3D
	var yaw := 0.0
	var pitch := 0.0
	var bank := 0.0
	var speed := 0.0
	var throttle := 0.0
	var airborne := false

var game: Node
var fleet: Array[Aircraft] = []
var aircraft: Aircraft
var chase: Camera3D
var last_error := ""
var _yaw_input := 0.0
var _pitch_target := 0.0
var _launch := false
var _boarding_delay := 0.0
var _player_mask := 3
var _player_layer := 4

func setup(owner_game: Node) -> void:
	game = owner_game
	chase = Camera3D.new()
	chase.near = 0.08
	chase.far = 3000
	add_child(chase)
	chase.current = false

func mounted() -> bool:
	return is_instance_valid(aircraft)

func _fail(message: String) -> bool:
	last_error = message
	return false

func _new_vehicle(id: String) -> Aircraft:
	var visual: Node3D = game.assets.make_visual(id)
	if not visual:
		last_error = game.assets.last_error
		return null
	var bounds: AABB = game.assets.get_bounds(visual)
	var span := maxf(bounds.size.x, bounds.size.z)
	if not bounds.size.is_finite() or span < 0.001 or bounds.size.y < 0.0001:
		visual.free()
		last_error = "模型尺寸无效，无法生成坐骑。"
		return null
	# Normalise to rideable dimensions while preserving the mesh's aspect ratio.
	var scale_factor := minf(4.3 / span, 1.22 / bounds.size.y)
	var fitted := bounds.size * scale_factor
	var craft := Aircraft.new()
	craft.asset_id = id
	craft.collision_layer = 2
	craft.collision_mask = 3
	craft.safe_margin = 0.015
	craft.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	craft.fuselage = Node3D.new()
	craft.add_child(craft.fuselage)
	var model := Node3D.new()
	craft.fuselage.add_child(model)
	model.scale = Vector3.ONE * scale_factor
	var centre := bounds.get_center()
	model.position = -Vector3(centre.x, bounds.position.y, centre.z) * scale_factor
	model.add_child(visual)
	craft.hull = BoxShape3D.new()
	craft.hull.size = Vector3(clampf(fitted.x * 0.64, 0.55, 2.8), clampf(fitted.y * 0.76, 0.18, 0.92), clampf(fitted.z * 0.72, 0.7, 3.2))
	var collider := CollisionShape3D.new()
	collider.shape = craft.hull
	collider.position.y = craft.hull.size.y * 0.5
	craft.add_child(collider)
	return craft

func summon(id: String) -> bool:
	last_error = ""
	if fleet.size() >= CAPACITY:
		return _fail("场内最多同时停放 8 架载具。")
	var craft := _new_vehicle(id)
	if not craft: return false
	var yaw: float = game.player.rotation.y
	var heading := Basis(Vector3.UP, yaw)
	var space := get_world_3d().direct_space_state
	for offset in [Vector3(0, 0, -4.0), Vector3(3.3, 0, -2), Vector3(-3.3, 0, -2), Vector3(0, 0, 3.5)]:
		var origin: Vector3 = game.player.global_position + heading * offset
		var ray := PhysicsRayQueryParameters3D.create(origin + Vector3.UP * 2.1, origin - Vector3.UP * 8, 1)
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or hit.normal.y < 0.88: continue
		var at: Vector3 = hit.position + Vector3.UP * 0.065
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = craft.hull
		query.transform = Transform3D(heading, at + Vector3.UP * craft.hull.size.y * 0.5)
		query.collision_mask = 7
		if not space.intersect_shape(query, 1).is_empty(): continue
		craft.yaw = yaw
		craft.transform = Transform3D(heading, at)
		add_child(craft)
		fleet.append(craft)
		return true
	craft.free()
	return _fail("附近没有足够宽的落脚点，请在平地上召唤。")

func _board(craft: Aircraft) -> void:
	aircraft = craft
	game.melee.set_riding(true)
	game.release_grab()
	_player_mask = game.player.collision_mask
	_player_layer = game.player.collision_layer
	game.player.collision_mask = 0
	game.player.collision_layer = 0
	game.player.active = false
	game.player.velocity = Vector3.ZERO
	_pitch_target = aircraft.pitch
	_yaw_input = 0
	_launch = false
	_sync_camera(0, true)
	chase.current = true

func dismount() -> void:
	if not mounted(): return
	var craft := aircraft
	aircraft = null
	var feet: Vector3 = craft.global_position + Vector3.UP * (craft.hull.size.y + 0.10)
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.8
	for side in [1.0, -1.0]:
		var point := craft.global_position + craft.global_basis.x * (craft.hull.size.x * 0.5 + 0.55) * float(side) + Vector3.UP * 0.18
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = capsule
		query.transform.origin = point + Vector3.UP * 0.91
		query.collision_mask = 3
		if get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			feet = point
			break
	game.player.global_position = feet
	game.player.rotation = Vector3(0, craft.yaw, 0)
	game.player.pitch = 0.0
	game.player.camera.rotation = Vector3.ZERO
	game.player.collision_mask = _player_mask
	game.player.collision_layer = _player_layer
	game.player.velocity = Vector3.ZERO
	game.player.camera.current = true
	game.player.active = game.playing and not game.ui.is_open()
	game.melee.set_riding(false)
	_boarding_delay = 0.8
	_launch = false

func _physics_process(delta: float) -> void:
	if not is_instance_valid(game) or not game.playing or game.ui.is_open(): return
	_boarding_delay = maxf(0, _boarding_delay - delta)
	for craft in fleet.duplicate():
		if craft == aircraft: continue
		if craft.global_position.y < -60:
			_remove_craft(craft)
			continue
		if craft.airborne:
			craft.throttle = move_toward(craft.throttle, 0.0, delta * 0.4)
			_fly(craft, delta, 0, -0.25)
		else:
			_settle(craft, delta)
	if not mounted():
		if not game.karts.mounted(): _detect_landing_on_back()
		return
	var craft := aircraft
	if craft.global_position.y < -45:
		dismount()
		_remove_craft(craft)
		game.player.respawn()
		return
	if craft.airborne or _launch:
		if _launch and not craft.airborne:
			craft.airborne = true
			craft.throttle = 0.66
			craft.speed = 10.0
			craft.pitch = 0.43
			_pitch_target = craft.pitch
			craft.velocity = -craft.global_basis.z * craft.speed + Vector3.UP * 4.6
		_launch = false
		var throttle_input := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
		craft.throttle = clampf(craft.throttle + throttle_input * delta * 0.38, 0, 1)
		var bank_input := float(Input.is_physical_key_pressed(KEY_A)) - float(Input.is_physical_key_pressed(KEY_D))
		_fly(craft, delta, clampf(bank_input + _yaw_input, -1, 1), _pitch_target)
		_yaw_input = move_toward(_yaw_input, 0.0, 0.65 * delta)
	else:
		_settle(craft, delta)
	_sync_camera(delta)

func _detect_landing_on_back() -> void:
	if _boarding_delay > 0 or game.player.velocity.y > 0.05: return
	for craft in fleet:
		if craft.airborne: continue
		var local: Vector3 = craft.to_local(game.player.global_position)
		var deck := craft.hull.size
		if absf(local.x) > deck.x * 0.5 or absf(local.z) > deck.z * 0.5: continue
		if local.y < deck.y - 0.1 or local.y > deck.y + 0.16: continue
		_board(craft)
		break

func _settle(craft: Aircraft, delta: float) -> void:
	craft.velocity.x = 0
	craft.velocity.z = 0
	craft.velocity.y = maxf(-22.0, minf(0, craft.velocity.y) - 16.0 * delta)
	craft.move_and_slide()

func _fly(craft: Aircraft, delta: float, steering: float, target_pitch: float) -> void:
	var authority := clampf(craft.speed / 16.0, 0.26, 1.0)
	craft.bank = move_toward(craft.bank, steering * MAX_BANK, delta * 1.9)
	craft.pitch = move_toward(craft.pitch, target_pitch, delta * (0.45 + authority * 0.85))
	craft.yaw = wrapf(craft.yaw + sin(craft.bank) * delta * (1.55 - craft.speed / 75.0) * authority, -PI, PI)
	var nose := Basis(Vector3.UP, craft.yaw) * Basis(Vector3.RIGHT, craft.pitch)
	var target_speed := maxf(0, 4.0 + craft.throttle * (TOP_SPEED - 4.0) - sin(craft.pitch) * 5.0)
	craft.speed = move_toward(craft.speed, target_speed, delta * (7.0 + 3.0 * craft.throttle))
	var sink := 9.0 * (1.0 - smoothstep(4.0, STALL_SPEED + 3.0, craft.speed)) + absf(sin(craft.bank)) * 1.6
	var desired_velocity := -nose.z * craft.speed + Vector3.DOWN * sink
	craft.velocity = craft.velocity.lerp(desired_velocity, 1.0 - exp(-delta * (1.2 + authority)))
	craft.rotation.y = craft.yaw
	craft.fuselage.basis = Basis(Vector3.RIGHT, craft.pitch) * Basis(Vector3.BACK, craft.bank)
	var incoming := craft.velocity
	craft.move_and_slide()
	for index in craft.get_slide_collision_count():
		var collision := craft.get_slide_collision(index)
		var normal := collision.get_normal()
		if normal.y > 0.66 and incoming.y <= 0.05:
			craft.airborne = false
			craft.pitch = 0
			craft.bank = 0
			craft.speed = 0
			craft.throttle = 0
			craft.fuselage.basis = Basis.IDENTITY
			craft.velocity = Vector3.ZERO
			return
		if incoming.dot(normal) < -2:
			craft.speed *= 0.68
			craft.velocity += normal * 1.5

func _sync_camera(delta: float, snap := false) -> void:
	var craft := aircraft
	var nose := Basis(Vector3.UP, craft.yaw) * Basis(Vector3.RIGHT, craft.pitch * 0.65)
	var target := craft.global_position + Vector3.UP * (craft.hull.size.y + 0.4)
	game.player.global_position = target
	var camera_goal := target + nose.z * (4.6 + craft.speed * 0.035) + Vector3.UP * 1.45
	var query := PhysicsRayQueryParameters3D.create(target, camera_goal, 3, [craft.get_rid()])
	var wall := get_world_3d().direct_space_state.intersect_ray(query)
	if wall: camera_goal = wall.position + wall.normal * 0.15
	chase.global_position = camera_goal
	chase.look_at(target - nose.z * 1.75, Vector3.UP)
	chase.rotate_object_local(Vector3.BACK, craft.bank * 0.18)
	var desired_fov := 72.0 + craft.speed * 0.38
	chase.fov = desired_fov if snap else lerpf(chase.fov, desired_fov, 1.0 - exp(-delta * 3.0))

func handle_input(event: InputEvent) -> bool:
	if not mounted() or game.ui.is_open(): return false
	if event is InputEventMouseMotion:
		_pitch_target = clampf(_pitch_target - event.relative.y * 0.004, -MAX_PITCH, MAX_PITCH)
		_yaw_input = clampf(_yaw_input - event.relative.x * 0.012, -1, 1)
		return true
	if event is InputEventKey:
		if event.physical_keycode in [KEY_ESCAPE, KEY_Q]: return false
		if event.pressed and not event.echo:
			if event.physical_keycode == KEY_SPACE: _launch = true
			elif event.physical_keycode == KEY_E: dismount()
		return true
	return event is InputEventMouseButton

func hud_text() -> String:
	if not mounted(): return ""
	if not aircraft.airborne: return "已登乘  ·  空格起飞  ·  E 下车"
	var state := "低速下沉" if aircraft.speed < STALL_SPEED else "飞行"
	return "%s   %d km/h   ·   油门 %d%%   ·   高度 %.0f m" % [state, roundi(aircraft.speed * 3.6), roundi(aircraft.throttle * 100), aircraft.global_position.y]

func _remove_craft(craft: Aircraft) -> void:
	fleet.erase(craft)
	remove_child(craft)
	craft.queue_free()

func clear_all() -> void:
	dismount()
	for craft in fleet.duplicate(): _remove_craft(craft)

func snapshot() -> Array:
	var result := []
	for craft in fleet:
		result.append({"asset_id": craft.asset_id, "position": _vector(craft.global_position), "yaw": craft.yaw, "pitch": craft.pitch, "bank": craft.bank, "speed": craft.speed, "velocity": _vector(craft.velocity), "throttle": craft.throttle, "airborne": craft.airborne, "ridden": craft == aircraft})
	return result

func _vector(value: Vector3) -> Array:
	return [value.x, value.y, value.z]

func _valid_vector(value: Variant) -> bool:
	if not value is Array or value.size() != 3: return false
	for number in value:
		if not _number(number) or absf(number) > 1000000: return false
	return true

func _number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))

func restore(saved: Array) -> bool:
	if saved.size() > CAPACITY: return _fail("存档载具数量无效。")
	var prepared: Array[Aircraft] = []
	var rider: Aircraft
	for record in saved:
		var ok: bool = record is Dictionary and record.get("asset_id") is String and _valid_vector(record.get("position")) and _valid_vector(record.get("velocity")) and record.get("airborne") is bool and record.get("ridden") is bool
		if ok:
			for key in ["yaw", "pitch", "bank", "speed", "throttle"]:
				if not _number(record.get(key)): ok = false
		if not ok or (record.ridden and rider != null):
			for item in prepared: item.free()
			return _fail("存档中的飞行参数无效。")
		var craft := _new_vehicle(record.asset_id)
		if not craft:
			for item in prepared: item.free()
			return false
		craft.position = Vector3(record.position[0],record.position[1],record.position[2])
		craft.yaw = wrapf(record.yaw, -PI, PI)
		craft.rotation.y = craft.yaw
		craft.pitch = clampf(record.pitch, -MAX_PITCH, MAX_PITCH)
		craft.bank = clampf(record.bank, -MAX_BANK, MAX_BANK)
		craft.speed = clampf(record.speed, 0.0, TOP_SPEED + 6.0)
		craft.throttle = clampf(record.throttle, 0, 1)
		craft.airborne = record.airborne
		craft.velocity = Vector3(record.velocity[0],record.velocity[1],record.velocity[2]).limit_length(TOP_SPEED + 12.0)
		craft.fuselage.basis = Basis(Vector3.RIGHT, craft.pitch) * Basis(Vector3.BACK, craft.bank)
		prepared.append(craft)
		if record.ridden: rider = craft
	clear_all()
	for craft in prepared:
		add_child(craft)
		fleet.append(craft)
	if rider: _board(rider)
	return true

func resume_rider(index: int) -> void:
	if index >= 0 and index < fleet.size() and not mounted():
		_board(fleet[index])
