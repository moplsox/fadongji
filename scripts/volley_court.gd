extends Node3D
## Temporary doubles practice on the existing floor. Gravity and a sphere sweep
## drive each free arc. Only the instants of contact assign a new velocity.
const Builtin = preload("res://scripts/builtin.gd")
const GRAVITY := 9.8
const RADIUS := 0.155
const TAPE_HEIGHT := 1.26
const RECEIVE_RADIUS := 1.25
const LANDING_OFFSETS := [0.0, 0.65, -0.85, 0.35, 1.35, -1.20]
var game: Node
var rival: CharacterBody3D
var partner: CharacterBody3D
var player_match := false
var returns := 0
var ball: MeshInstance3D
var landing: MeshInstance3D
var velocity := Vector3.ZERO
var to_player := true
var serve_in := 1.45
var flight_time := 0.0
var elapsed := 0.0
var receiver_ready := false
var player_start := Vector3.ZERO
var back := Vector3.BACK
var across := Vector3.RIGHT
var contact := PhysicsShapeQueryParameters3D.new()
var pressed_early := 0.0

func prepare(host: Node, server: CharacterBody3D, teammate: CharacterBody3D) -> bool:
	game = host
	rival = server
	player_match = teammate == null
	partner = game.player if player_match else teammate
	player_start = partner.global_position
	var gap := player_start - rival.global_position
	if absf(gap.y) > 0.30: return false
	gap.y = 0
	if gap.length() < 1.9 or gap.length() > 5.1: return false
	back = gap.normalized()
	across = Vector3.UP.cross(back)
	var center := (player_start + rival.global_position) * 0.5
	for point in [center, player_start, rival.global_position, center+across*1.2, center-across*1.2]:
		var ray := PhysicsRayQueryParameters3D.create(point+Vector3.UP*3.55, point-Vector3.UP*0.6, 3)
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit or absf(hit.position.y-center.y) > 0.30 or hit.normal.y < 0.92: return false
	global_transform = Transform3D(Basis(across, Vector3.UP, back), center)
	name = "VolleyCourt"
	var sphere := SphereShape3D.new()
	sphere.radius = RADIUS
	contact.shape = sphere
	contact.collision_mask = 3
	return true

func start() -> void:
	_build_court()
	rival.perform("wave", partner.global_position, 60.0, "准备好了吗？")
	if not player_match: partner.perform("idle", rival.global_position, 60.0)
	ball.global_position = rival.global_position + back*0.5 + Vector3.UP*1.38
	landing.hide()

func includes(actor: CharacterBody3D) -> bool:
	return actor == rival or actor == partner

func finish() -> void:
	if is_instance_valid(rival): rival.end_activity()
	if not player_match and is_instance_valid(partner): partner.end_activity()

func can_return() -> bool:
	if not to_player or serve_in > 0 or velocity.y >= 0: return false
	var delta := ball.global_position - partner.global_position
	return delta.y >= 0.30 and delta.y <= 2.40 and Vector2(delta.x, delta.z).length() <= RECEIVE_RADIUS

func hint() -> String:
	if serve_in > 0: return "准备接发球    ·    球落下时按 E    ·    B 离场"
	if can_return(): return "现在按 E 回球！    ·    已接 %d 球" % returns
	if to_player: return "移动到橙色落点附近    ·    E 回球    ·    B 离场"
	return "回球 %d 次    ·    等待对方接球    ·    B 离场" % returns

func return_ball() -> void:
	if not player_match or not to_player: return
	if can_return():
		_hit_back()
	else:
		pressed_early = 0.14

func _hit_back() -> void:
	pressed_early = 0.0
	returns += 1
	if player_match: game.player.set_meta("volley_time", 0.38)
	_launch(false)

func _launch(toward_partner: bool) -> void:
	to_player = toward_partner
	receiver_ready = false
	elapsed = 0
	var target := rival.global_position + back*0.48
	if to_player:
		var drift: float = LANDING_OFFSETS[returns % LANDING_OFFSETS.size()] if player_match else 0.0
		target = player_start - back*0.55 + across*drift
		landing.global_position = target + Vector3.UP*0.018
	landing.visible = to_player and player_match
	target.y += 1.34
	var motion := target - ball.global_position
	flight_time = clampf(0.79 + motion.length()*0.09, 1.0, 1.3)
	velocity = motion/flight_time + Vector3.UP*(0.5*GRAVITY*flight_time)

func advance(delta: float) -> String:
	if not is_instance_valid(rival) or not is_instance_valid(partner): return "伙伴离开了"
	if player_match and (game.is_riding() or partner.global_position.distance_to(player_start) > 4.3):
		return "已离开球场"
	if serve_in > 0:
		serve_in -= delta
		if serve_in <= 0.19 and rival.activity != "volley": rival.perform("volley", partner.global_position, 0.46)
		if serve_in <= 0: _launch(true)
		return ""
	elapsed += delta
	pressed_early = maxf(0, pressed_early-delta)
	var before := ball.global_position
	var motion := velocity*delta + Vector3.DOWN*(0.5*GRAVITY*delta*delta)
	velocity.y -= GRAVITY*delta
	contact.transform.origin = before
	contact.motion = motion
	var result := get_world_3d().direct_space_state.cast_motion(contact)
	if result.size() == 2 and result[0] < 1.0:
		return "球落地了" if before.y < global_position.y + 0.5 else "球碰到障碍物了"
	ball.global_position += motion
	ball.rotate_x(delta*5.5)
	ball.rotate_z(delta*2.4)
	if signf(to_local(before).z) != signf(ball.position.z) and ball.position.y < TAPE_HEIGHT + RADIUS:
		return "球碰网了"
	if ball.position.y < RADIUS or elapsed > flight_time + 0.45: return "球落地了"
	if player_match and to_local(partner.global_position).z < 0.10: return "过网了，下局再来！"
	if rival.activity_time <= delta: rival.perform("idle", partner.global_position, 60.0)
	if not player_match and partner.activity_time <= delta: partner.perform("idle", rival.global_position, 60.0)
	if to_player and player_match:
		if pressed_early > 0 and can_return(): _hit_back()
		return ""
	var receiver := partner if to_player else rival
	if not receiver_ready and elapsed >= flight_time-0.19:
		receiver.perform("volley", ball.global_position, 0.46)
		receiver_ready = true
	if elapsed >= flight_time:
		if (ball.global_position-receiver.global_position-Vector3.UP*1.35).length() > 1.0: return "差一点就接到了！"
		if to_player: _hit_back()
		elif not player_match and returns >= 4: return "练习结束"
		else: _launch(true)
	return ""

func _build_court() -> void:
	# Allocate the visuals only after the terrain and clearance checks succeed.
	ball = MeshInstance3D.new()
	landing = MeshInstance3D.new()
	for side in [-1, 1]:
		Builtin.box(self, Vector3(1.50*side, 0.71, 0), Vector3(0.06, 1.42, 0.06), Color("ffac45"), false)
		Builtin.box(self, Vector3(1.50*side, 0.04, 0), Vector3(0.25, 0.08, 0.26), Color("1c4154"), false)
	Builtin.box(self, Vector3(0, TAPE_HEIGHT, 0), Vector3(3.05, 0.054, 0.025), Color("f2f9ec"), false)
	for row in 5:
		Builtin.box(self, Vector3(0, 0.51+row*0.15, 0), Vector3(3, 0.009, 0.009), Color("b8dee1"), false)
	for column in range(-9, 10):
		Builtin.box(self, Vector3(column*0.15, 0.88, 0), Vector3(0.009, 0.75, 0.009), Color("b8dee1"), false)
	var sphere := SphereMesh.new()
	sphere.radius = RADIUS
	sphere.height = 2*RADIUS
	ball.mesh = sphere
	var panels := Shader.new()
	panels.code = """
shader_type spatial;
varying vec3 p;
void vertex() { p = normalize(VERTEX); }
void fragment() {
	vec3 d = normalize(p);
	float seam = sin(atan(d.x, d.z)*3.0 + 1.9*d.y);
	vec3 panel = seam > 0.0 ? vec3(1.0, 0.57, 0.04) : vec3(0.03, 0.22, 0.46);
	ALBEDO = mix(vec3(1.0, 0.98, 0.85), panel, smoothstep(0.35, 0.40, abs(seam)));
	ROUGHNESS = 0.65;
}
"""
	var surface := ShaderMaterial.new()
	surface.shader = panels
	ball.material_override = surface
	add_child(ball)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.35
	ring.outer_radius = 0.41
	landing.mesh = ring
	landing.material_override = Builtin.material(Color("ffc260"))
	add_child(landing)
