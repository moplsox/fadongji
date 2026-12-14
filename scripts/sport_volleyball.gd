extends Node3D
## Harbor Park singles. Only a legal contact can change the live trajectory.
## The same parabolic path drives the ball, the landing ring and the NPC's read.
enum State { SERVE, LIVE, POINT, DONE }

const COURT_X := 24.0
const HALF_WIDTH := 4.5
const HALF_LENGTH := 9.0
const NET_HEIGHT := 2.24
const RADIUS := 0.11
const GRAVITY := 9.81
const WIN := 7
const BLUE := Color("53dafa")
const GOLD := Color("ffbe37")
const GREEN := Color("37fd94")
const RED := Color("ff6954")

var score := Vector2i.ZERO
var phase := ""
var notice := ""
var finished := false
var last_touch := -1
var server := 0
var hits := 0
var velocity := Vector3.ZERO
var landing := Vector3.ZERO
var ball: Node3D
var player: CharacterBody3D
var rival: Node3D
var _state := State.SERVE
var _timer := 0.0
var _flight_duration := 0.0
var _buffer := 0.0
var _soft := false
var _npc_goal := Vector3.ZERO
var _npc_speed := Vector3.ZERO
var _reaction := 0.0
var _read := Vector3.ZERO
var _player_rig: Node3D
var _aim: MeshInstance3D
var _impact: MeshInstance3D
var _countdown: MeshInstance3D

func setup(host: Node, runners: Array, match_ball: Node3D) -> void:
	player = runners[0]
	_player_rig = host.avatar.rig if "avatar" in host and is_instance_valid(host.avatar) else null
	rival = runners[1]
	ball = match_ball
	score = Vector2i.ZERO
	finished = false
	server = 0
	_read = Vector3.ZERO
	if not _aim:
		_aim = _ring("Aim", 0.58, 0.10, BLUE)
		var tip := MeshInstance3D.new()
		var pointer := CylinderMesh.new()
		pointer.radial_segments = 4
		pointer.top_radius = 0.17
		pointer.bottom_radius = 0
		pointer.height = 0.24
		tip.mesh = pointer
		tip.material_override = _aim.material_override
		tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tip.position.y = 0.25
		_aim.add_child(tip)
		_impact = _ring("Landing", 0.56, 0.09, GOLD)
		_countdown = _ring("TimeToFloor", 1.0, 0.037, GOLD)
	_ready_serve()

func _ring(label: String, radius: float, width: float, color: Color) -> MeshInstance3D:
	var marker := MeshInstance3D.new()
	marker.name = label
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var torus := TorusMesh.new()
	torus.inner_radius = radius - width
	torus.outer_radius = radius
	torus.rings = 48
	torus.ring_segments = 6
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	marker.mesh = torus
	marker.material_override = material
	add_child(marker)
	return marker

func _ready_serve() -> void:
	_state = State.SERVE
	hits = 0
	last_touch = -1
	_timer = 0
	_buffer = 0
	velocity = Vector3.ZERO
	_npc_speed = Vector3.ZERO
	player.global_position = Vector3(COURT_X, 0.04, 9.16 if server == 0 else 5.4)
	player.velocity = Vector3.ZERO
	player.set_meta("volley_time", 0.0)
	rival.set_meta("volley_time", 0.0)
	rival.set_meta("serve_ready", server == 1)
	player.rotation.y = 0
	player.pitch = -0.08
	player.camera.rotation.x = player.pitch
	rival.global_position = Vector3(COURT_X, 0.015, -5.15) + _read if server == 0 else Vector3(COURT_X, 0.015, -9.16)
	rival.rotation.y = PI
	phase = "我方发球" if server == 0 else "对方发球"
	notice = "瞄准蓝圈，左键或 E 发球" if server == 0 else "准备接发球"
	_serve_position()
	_update_markers()

func _serve_position() -> void:
	var actor: Node3D = player if server == 0 else rival
	if server == 0:
		# Hold the preparation frame until the player actually serves.
		player.set_meta("volley_time", 0.38 * (1.0 - 0.08/0.46))
	var rig: Node3D = _player_rig if server == 0 else rival.get_node_or_null("Rig")
	var hand := Vector3(0.32, 1.31, -0.53)
	if _timer >= 0.025 and rig and rig.bones.has("hand_r") and (server == 1 or player.third_person):
		var wrist: Transform3D = rig.skeleton.get_bone_global_pose(rig.bones.hand_r)
		hand = actor.to_local(rig.skeleton.to_global(wrist.origin)) + Vector3(0.028, 0.117, -0.079)
	ball.global_position = actor.to_global(hand)

func _keep_in_court() -> void:
	var pos := player.global_position
	var serving := _state == State.SERVE and server == 0
	var side := HALF_WIDTH - 0.25 if serving else HALF_WIDTH + 1.25
	pos.x = clampf(pos.x, COURT_X-side, COURT_X+side)
	pos.z = clampf(pos.z, 9.10 if serving else 0.43, 9.45 if serving else 10.1)
	player.global_position = pos

func _target(soft: bool) -> Vector3:
	var look := -player.global_basis.z
	var depth := clampf(5.8 + 7.0*player.pitch, 1.8, 9.7)
	if soft: depth = clampf(2.4 + 2.0*player.pitch, 1.2, 3.4)
	var x := player.global_position.x + look.x / maxf(0.1, -look.z) * (depth + player.global_position.z)
	return Vector3(clampf(x, COURT_X-5.25, COURT_X+5.25), RADIUS, -depth)

func _in_bounds(point: Vector3) -> bool:
	return absf(point.x - COURT_X) <= HALF_WIDTH and absf(point.z) <= HALF_LENGTH

func _update_markers() -> void:
	_aim.visible = (_state == State.SERVE and server == 0) or (_state == State.LIVE and last_touch == 1)
	_impact.visible = _state == State.LIVE
	_countdown.visible = _impact.visible
	if _aim.visible:
		var target := _target(false)
		_aim.global_position = Vector3(target.x, 0.052, target.z)
		_aim.material_override.albedo_color = BLUE if _in_bounds(target) else RED
	if _impact.visible:
		var tint := GOLD if last_touch == 1 else BLUE
		if not _in_bounds(landing): tint = RED
		elif can_strike(): tint = GREEN
		_impact.global_position = Vector3(landing.x, 0.054, landing.z)
		_countdown.global_position = _impact.global_position
		_countdown.scale = Vector3.ONE * (0.58 + 0.54 * maxf(0, _flight_duration - _timer))
		_impact.material_override.albedo_color = tint
		_countdown.material_override.albedo_color = tint

func can_strike() -> bool:
	if _state != State.LIVE or last_touch != 1 or ball.global_position.z < 0.05: return false
	var offset := ball.global_position - player.global_position
	return velocity.y < 0 and offset.y >= 0.12 and offset.y <= 2.28 and Vector2(offset.x, offset.z).length() <= 1.50

func cancel_input() -> void:
	_buffer = 0

func handle_input(event: InputEvent) -> bool:
	var drop := false
	if event is InputEventKey:
		if event.physical_keycode != KEY_E or event.echo or not event.pressed: return false
	elif event is InputEventMouseButton:
		if not event.pressed or event.button_index not in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]: return false
		drop = event.button_index == MOUSE_BUTTON_RIGHT
	else:
		return false
	if _state == State.SERVE and server == 0:
		_serve_position()
		_launch(0, _target(false), "发球")
	elif _state == State.LIVE and last_touch == 1:
		# A short input buffer tolerates imperfect timing, never a held button.
		_buffer = 0.23
		_soft = drop
		if can_strike(): _return_ball()
	return true

func _return_ball() -> void:
	var spike := player.global_position.y > 0.31 and ball.global_position.y > 1.8
	var action := "轻吊" if _soft else ("扣球" if spike else "回球")
	_launch(0, _target(_soft), action)

func _launch(team: int, target: Vector3, action: String) -> void:
	var actor: Node3D = player if team == 0 else rival
	if team == 0 and hits > 0:
		# Learn a favourite angle over several exchanges. Repeating a corner
		# becomes easier to cover while the opposite lane opens up.
		var bias := Vector3((target.x - COURT_X) * 0.51, 0, (target.z + 5.15) * 0.57)
		_read = _read.lerp(bias, 0.48)
	rival.set_meta("serve_ready", false)
	actor.set_meta("volley_time", 0.38)
	_state = State.LIVE
	hits += 1
	last_touch = team
	_timer = 0
	_buffer = 0
	landing = target
	var from := ball.global_position
	var travel := landing - from
	var length_xz := Vector2(travel.x, travel.z).length()
	var duration := 1.23 + 0.036*length_xz
	var margin := 0.36
	if action == "扣球":
		duration = 0.48 + 0.029*length_xz
		margin = 0.045
	elif action == "轻吊":
		duration = 1.11 + 0.036*length_xz
		margin = 0.10
	# Solve y(f) at the net for a reasonable minimum arc, capped so late,
	# low returns from close to the net can still hit the tape.
	var f := clampf(absf(from.z) / maxf(absf(travel.z), 0.01), 0.01, 0.99)
	var rise := NET_HEIGHT + RADIUS + margin - lerpf(from.y, target.y, f)
	var clear_time := sqrt(2.0 * maxf(rise, 0.0) / (GRAVITY * f * (1.0-f)))
	_flight_duration = minf(2.06, maxf(duration, clear_time))
	velocity = travel / _flight_duration + Vector3.UP * (0.5 * GRAVITY * _flight_duration)
	phase = "第 %d 拍" % hits
	notice = "我方" + action + "  ·  准备接球" if team == 0 else "移向黄圈，变绿时按左键或 E"
	if team == 0:
		# Predict where a descending ball reaches the opponent's chest.
		var contact_time := (velocity.y + sqrt(maxf(0, velocity.y*velocity.y + 2.0*GRAVITY*(from.y-1.53)))) / GRAVITY
		_npc_goal = from + velocity * contact_time
		_npc_goal.y = 0.015
		_npc_goal.x = clampf(_npc_goal.x, COURT_X-HALF_WIDTH, COURT_X+HALF_WIDTH)
		_npc_goal.z = clampf(_npc_goal.z-0.44, -9.6, -0.58)
		_reaction = 0.27 if action != "轻吊" else 0.43
	else:
		_npc_goal = Vector3(COURT_X, 0.015, -5.15) + _read
		_reaction = 0.23
	_update_markers()

func _npc_target() -> Vector3:
	# The first exchange is forgiving. After that, hit open space and mix
	# short and deep balls. Placement depends on where the receiver moved.
	var side := 1.0 if (score.x + score.y) % 2 == 0 else -1.0
	if hits <= 1:
		return Vector3(COURT_X + 0.48*side, RADIUS, 8.82 if hits == 1 else 6.20)
	var pos := player.global_position
	if absf(pos.x-COURT_X) > 0.72:
		side = signf(COURT_X-pos.x)
	elif hits % 4 >= 2:
		side = -side
	var depth := 4.75 if pos.z > 6.2 else 7.55
	var wide := minf(3.32, 1.92 + 0.20 * hits)
	return Vector3(COURT_X + wide*side, RADIUS, depth)

func _move_rival(dt: float) -> void:
	_reaction -= dt
	var speed := Vector3.ZERO
	if _reaction <= 0:
		var offset := _npc_goal - rival.global_position
		speed = offset.normalized() * minf(3.55, offset.length()*9.0)
	_npc_speed = _npc_speed.move_toward(speed, 15.0*dt)
	rival.global_position += _npc_speed*dt
	var facing := ball.global_position - rival.global_position
	if Vector2(facing.x, facing.z).length_squared() > 0.01:
		rival.rotation.y = lerp_angle(rival.rotation.y, atan2(-facing.x, -facing.z), minf(1, dt * 10.0))
	if last_touch != 0 or velocity.y >= 0 or ball.global_position.z >= 0.0: return
	if not _in_bounds(landing): return
	var gap := ball.global_position - rival.global_position
	if gap.y > 1.85 or gap.y < 0.24 or Vector2(gap.x, gap.z).length() > 1.08: return
	_launch(1, _npc_target(), "回球")

func _award(winner: int, reason: String) -> void:
	server = winner
	score[winner] += 1
	_timer = 0
	finished = score[winner] >= WIN
	_state = State.DONE if finished else State.POINT
	phase = "比赛结束" if finished else "得分"
	notice = "%s  ·  %s%s" % [reason, "我方" if winner == 0 else "对方", "获胜" if finished else "得分"]
	_update_markers()

func _advance(dt: float) -> void:
	var before := ball.global_position
	var after := before + velocity * dt + Vector3.DOWN * (0.5*GRAVITY*dt*dt)
	velocity.y -= GRAVITY * dt
	if _state == State.LIVE and _timer >= _flight_duration:
		after = landing
	if _state == State.LIVE and before.z * after.z <= 0.0 and before.z != after.z:
		var crossing := before.lerp(after, before.z / (before.z-after.z))
		if absf(crossing.x-COURT_X) > HALF_WIDTH:
			ball.global_position = crossing
			_award(1-last_touch, "越过标志杆外侧")
			return
		if crossing.y <= NET_HEIGHT+RADIUS:
			velocity *= Vector3(0.44, 0.38, -0.15)
			ball.global_position = crossing + Vector3.BACK*signf(before.z)*RADIUS
			_award(1-last_touch, "触网未过")
			return
	if after.y <= RADIUS:
		after.y = RADIUS
		velocity *= Vector3(0.71, -0.43, 0.71)
		if _state == State.LIVE:
			ball.global_position = after
			if not _in_bounds(landing):
				_award(1-last_touch, "出界")
			else:
				_award(0 if after.z < 0 else 1, "界内落地")
			return
	ball.global_position = after

func tick(delta: float) -> void:
	if finished: return
	_timer += delta
	_buffer = maxf(0, _buffer-delta)
	_keep_in_court()
	match _state:
		State.SERVE:
			_serve_position()
			if server == 1 and _timer >= 1.45: _launch(1, _npc_target(), "发球")
		State.LIVE:
			_advance(delta)
			if _state != State.LIVE: return
			_move_rival(delta)
			if _buffer > 0 and can_strike(): _return_ball()
			if last_touch == 1:
				if can_strike():
					notice = "左键扣球  ·  右键轻吊" if player.global_position.y > 0.31 and ball.global_position.y > 1.8 else "现在按左键或 E 回球  ·  右键轻吊"
				else:
					var delta_x := landing.x - player.global_position.x
					var delta_z := landing.z - player.global_position.z - 0.85
					var direction := ("左" if delta_x < -0.9 else ("右" if delta_x > 0.9 else ""))
					direction += "前" if delta_z < -1.60 else ("后" if delta_z > 1.60 else "")
					notice = "移向%s方黄圈  ·  变绿时按左键或 E" % direction if direction else "落点已就位  ·  等球落下再回球"
		State.POINT:
			_advance(delta)
			if _timer >= 1.47: _ready_serve()
	_update_markers()
