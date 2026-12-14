extends CharacterBody3D
class_name SandboxPlayer

signal damaged(amount: float)

var health := 100
var camera: Camera3D
var active := false
var pitch := 0.0
var sensitivity := 0.0022
var spawn_transform := Transform3D.IDENTITY
var third_person := false
var crouching := false
var orbiting := false

var _collider := CollisionShape3D.new()
var _capsule := CapsuleShape3D.new()
var _headroom := PhysicsShapeQueryParameters3D.new()
var _camera_probe := PhysicsShapeQueryParameters3D.new()
var _pivot_y := 0.0
var _boom_distance := 0.0

const MAX_STEP_HEIGHT := 0.30
const STEP_CLEARANCE := 0.025
const CAPSULE_RADIUS := 0.30
const STAND_HEIGHT := 1.75
const CROUCH_HEIGHT := 1.23
const FOOT_OFFSET := 0.025
const STAND_EYE := 1.62
const CROUCH_EYE := 1.06
const SHOULDER_OFFSET := Vector3(0.69, 0.0, 3.20)

func _ready() -> void:
	collision_layer = 4
	collision_mask = 3
	floor_max_angle = deg_to_rad(48)
	floor_snap_length = 0.35
	safe_margin = 0.025
	_capsule.radius = CAPSULE_RADIUS
	_capsule.height = STAND_HEIGHT
	_collider.shape = _capsule
	_collider.position.y = FOOT_OFFSET + STAND_HEIGHT * 0.5
	add_child(_collider)
	# Only test the extra swept volume above the crouched player's shoulders.
	# Sampling an entire standing body would also see the floor on slopes.
	var clearance := CapsuleShape3D.new()
	clearance.radius = CAPSULE_RADIUS
	clearance.height = STAND_HEIGHT - CROUCH_HEIGHT + 2.0 * CAPSULE_RADIUS
	_headroom.shape = clearance
	_headroom.collision_mask = collision_mask
	_headroom.exclude = [get_rid()]
	var lens := SphereShape3D.new()
	lens.radius = 0.16
	_camera_probe.shape = lens
	_camera_probe.collision_mask = collision_mask
	_camera_probe.exclude = [get_rid()]
	camera = Camera3D.new()
	camera.position.y = STAND_EYE
	camera.fov = 78
	camera.near = 0.06
	camera.far = 700
	add_child(camera)
	camera.current = true
	_build_tool()

func set_crouching(enabled: bool) -> bool:
	if enabled == crouching: return true
	if not enabled:
		var clearance_y := FOOT_OFFSET + (CROUCH_HEIGHT + STAND_HEIGHT) * 0.5 - CAPSULE_RADIUS
		_headroom.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * clearance_y)
		if not get_world_3d().direct_space_state.intersect_shape(_headroom, 1).is_empty():
			return false
	crouching = enabled
	_capsule.height = CROUCH_HEIGHT if crouching else STAND_HEIGHT
	_collider.position.y = FOOT_OFFSET + _capsule.height * 0.5
	return true

func set_third_person(enabled: bool) -> void:
	if orbiting: set_orbit(false)
	third_person = enabled
	camera.fov = 68.0 if enabled else 78.0
	_update_camera(0.0, true)

func set_orbit(enabled: bool) -> void:
	if enabled == orbiting or (enabled and not third_person): return
	orbiting = enabled
	camera.rotation = Vector3(-0.12 if enabled else pitch, 0, 0)
	_update_camera(0.0, true)

func camera_back_distance() -> float:
	# Projection on the view axis, excluding the sideways shoulder offset.
	return _boom_distance * SHOULDER_OFFSET.z / SHOULDER_OFFSET.length()

func camera_obstructed() -> bool:
	return third_person and camera_back_distance() < 0.65

func _clear_camera_fraction(eye: Vector3, motion: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	_camera_probe.transform = Transform3D(Basis.IDENTITY, eye)
	_camera_probe.motion = Vector3.ZERO
	# cast_motion ignores colliders already touching the starting sphere.
	if not space.intersect_shape(_camera_probe, 1).is_empty(): return 0.0
	_camera_probe.motion = motion
	return space.cast_motion(_camera_probe)[0]

func _update_camera(delta: float, snap := false) -> void:
	var eye_y := CROUCH_EYE if crouching else STAND_EYE
	var eye := global_position + Vector3.UP * eye_y
	if not third_person:
		_boom_distance = 0.0
		var height := eye_y if snap else move_toward(camera.position.y, eye_y, delta * 5.0)
		if height > eye_y:
			# Crouching shortens the collider immediately. Keep the easing eye
			# below the lintel if the player is already moving under it.
			var clearance := _clear_camera_fraction(eye, Vector3.UP * (height - eye_y))
			height = lerpf(eye_y, height, clearance)
		camera.position = Vector3(0, height, 0)
		return
	# Dampen stairs and landings independently of aim. Always sweep from the
	# player's actual eye, never from the previous camera (possibly behind a wall).
	if snap or absf(_pivot_y - eye.y) > 1.0:
		_pivot_y = eye.y
	else:
		_pivot_y = lerpf(_pivot_y, eye.y, 1.0 - exp(-delta * 18.0))
		_pivot_y = clampf(_pivot_y, eye.y - 0.32, eye.y + 0.32)
	var boom := camera.global_basis * SHOULDER_OFFSET
	if orbiting:
		boom = camera.global_basis.z * 2.45 - Vector3.UP * (0.38 if crouching else 0.67)
	var motion := boom + Vector3.UP * (_pivot_y - eye.y)
	var max_distance := SHOULDER_OFFSET.length() * _clear_camera_fraction(eye, motion)
	if snap or _boom_distance > max_distance:
		_boom_distance = max_distance
	else:
		_boom_distance = lerpf(_boom_distance, max_distance, 1.0 - exp(-delta * 10.0))
	camera.global_position = eye + motion * (_boom_distance / SHOULDER_OFFSET.length())

func look(relative: Vector2) -> void:
	if orbiting:
		camera.rotation.y -= relative.x * sensitivity
		camera.rotation.x = clampf(camera.rotation.x - relative.y * sensitivity, -1.13, 0.35)
		_update_camera(0.0)
		return
	rotate_y(-relative.x * sensitivity)
	pitch = clampf(pitch - relative.y * sensitivity, -1.5, 1.5)
	camera.rotation.x = pitch
	if third_person: _update_camera(0.0)

func _physics_process(delta: float) -> void:
	if not active:
		velocity = Vector3.ZERO
		return
	set_crouching(Input.is_physical_key_pressed(KEY_CTRL))
	var input := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	input = input.limit_length()
	var direction := global_basis * Vector3(input.x, 0, input.y)
	var speed := 8.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 4.8
	if crouching: speed = 2.25
	velocity.x = move_toward(velocity.x, direction.x * speed, 28.0 * delta)
	velocity.z = move_toward(velocity.z, direction.z * speed, 28.0 * delta)
	if not is_on_floor():
		velocity.y -= 22.0 * delta
	elif not crouching and Input.is_physical_key_pressed(KEY_SPACE):
		velocity.y = 7.2
	# A checked vertical lift lets the capsule reach short stair treads. Each
	# sweep uses the full player capsule, including clearance under ceilings.
	var stepped := _try_step_up(Vector3(velocity.x, 0, velocity.z) * delta)
	var original_snap := floor_snap_length
	if stepped:
		floor_snap_length = 0.0
	move_and_slide()
	floor_snap_length = original_snap
	if global_position.y < -45:
		respawn()
	_update_camera(delta)

func _try_step_up(horizontal_motion: Vector3) -> bool:
	# Never add a lift while jumping, falling, paused, or walking a normal slope.
	if not active or not is_on_floor() or velocity.y > 0.01 or horizontal_motion.length_squared() < 0.000001:
		return false
	var blocked := KinematicCollision3D.new()
	if not test_move(global_transform, horizontal_motion, blocked, safe_margin):
		return false
	var has_riser := false
	for index in blocked.get_collision_count():
		if blocked.get_collider(index) is StaticBody3D and blocked.get_normal(index).dot(Vector3.UP) < cos(floor_max_angle):
			has_riser = true
			break
	if not has_riser:
		return false
	var forward := horizontal_motion.normalized()
	# Probe beyond the capsule's leading edge: the rounded capsule otherwise
	# finds a steep corner normal before its centre reaches a short tread.
	var probe_position := global_position + forward * (CAPSULE_RADIUS + horizontal_motion.length() + 0.065)
	var query := PhysicsRayQueryParameters3D.create(
		probe_position + Vector3.UP * (MAX_STEP_HEIGHT + STEP_CLEARANCE),
		probe_position - Vector3.UP * 0.05, 1, [get_rid()])
	var support := get_world_3d().direct_space_state.intersect_ray(query)
	if support.is_empty() or not support.collider is StaticBody3D:
		return false
	var surface_normal: Vector3 = support.normal
	if surface_normal.dot(Vector3.UP) < cos(floor_max_angle):
		return false
	var height: float = support.position.y - global_position.y
	if height < 0.035 or height > MAX_STEP_HEIGHT + 0.015:
		return false
	var lift := Vector3.UP * (height + STEP_CLEARANCE)
	# All three legs must be clear. The downward support ray is only used to
	# select a tread; it cannot allow the player's body through a wall or roof.
	if test_move(global_transform, lift, null, 0.005):
		return false
	var raised := global_transform
	raised.origin += lift
	if test_move(raised, horizontal_motion, null, 0.005):
		return false
	var destination := raised
	destination.origin += horizontal_motion
	if test_move(destination, Vector3.ZERO, null, 0.005, true):
		return false
	global_position += lift
	velocity.y = 0.0
	return true

func take_hit(amount: float, _source: Node = null) -> void:
	if not active or not is_finite(amount) or amount <= 0.0: return
	health = maxi(0, health - roundi(amount))
	damaged.emit(amount)

func respawn() -> void:
	global_transform = spawn_transform
	velocity = Vector3.ZERO
	pitch = 0
	camera.rotation.x = 0
	set_crouching(false)
	_update_camera(0.0, true)

func _build_tool() -> void:
	# A small original fork-shaped field manipulator in the lower-right view.
	var tool := Node3D.new()
	tool.name = "GrabViewModel"
	tool.position = Vector3(0.36, -0.3, -0.63)
	tool.rotation = Vector3(-0.12, -0.12, 0)
	camera.add_child(tool)
	for spec in [[Vector3(0,0,0),Vector3(0.16,0.17,0.38),Color("273b47")], [Vector3(0,-0.12,0.09),Vector3(0.11,0.23,0.12),Color("1c2933")], [Vector3(-0.12,0,-0.22),Vector3(0.055,0.09,0.23),Color("ffb65d")], [Vector3(0.12,0,-0.22),Vector3(0.055,0.09,0.23),Color("ffb65d")], [Vector3(0,0.095,-0.04),Vector3(0.13,0.025,0.16),Color("66e2cf")]]:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = spec[1]
		mesh.mesh = box
		mesh.position = spec[0]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = spec[2]
		mat.roughness = 0.5
		mesh.material_override = mat
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tool.add_child(mesh)
