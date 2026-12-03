extends CharacterBody3D
class_name SandboxPlayer

signal damaged(amount: float)

var health := 100
var camera: Camera3D
var active := false
var pitch := 0.0
var sensitivity := 0.0022
var spawn_transform := Transform3D.IDENTITY

const MAX_STEP_HEIGHT := 0.30
const STEP_CLEARANCE := 0.025
const CAPSULE_RADIUS := 0.30

func _ready() -> void:
	collision_layer = 4
	collision_mask = 3
	floor_max_angle = deg_to_rad(48)
	floor_snap_length = 0.35
	safe_margin = 0.025
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.75
	collider.shape = capsule
	collider.position.y = 0.9
	add_child(collider)
	camera = Camera3D.new()
	camera.position.y = 1.62
	camera.fov = 78
	camera.near = 0.06
	camera.far = 700
	add_child(camera)
	camera.current = true
	_build_tool()

func look(relative: Vector2) -> void:
	rotate_y(-relative.x * sensitivity)
	pitch = clampf(pitch - relative.y * sensitivity, -1.5, 1.5)
	camera.rotation.x = pitch

func _physics_process(delta: float) -> void:
	if not active:
		velocity = Vector3.ZERO
		return
	var input := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	input = input.limit_length()
	var direction := global_basis * Vector3(input.x, 0, input.y)
	var speed := 8.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 4.8
	velocity.x = move_toward(velocity.x, direction.x * speed, 28.0 * delta)
	velocity.z = move_toward(velocity.z, direction.z * speed, 28.0 * delta)
	if not is_on_floor():
		velocity.y -= 22.0 * delta
	elif Input.is_physical_key_pressed(KEY_SPACE):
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
