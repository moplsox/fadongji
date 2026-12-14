extends Node3D
## A running-clock match on the 20 x 36 m court in harbor_sports.glb.
## The sandbox moves the human player. All other positions and the ball are
## advanced here, so opening a menu can suspend the entire match between ticks.
signal kicked(index: int, power: float)
signal scored(team: int)

const RADIUS := 0.105
const WIDTH := 10.0
const LENGTH := 18.0
const GOAL := 1.50
const BAR := 2.0
const FORMATION := [Vector3(0,0,3.5), Vector3(-5.5,0,5.8), Vector3(5.5,0,5.8), Vector3(0,0,10.5), Vector3(0,0,16.8)]

var score := Vector2i.ZERO
var shots := Vector2i.ZERO
var passes := Vector2i.ZERO
var seconds_left := 180.0
var phase := "开球"
var notice := ""
var finished := false
var possession := 0
var last_touch := 0
var velocity := Vector3.ZERO
var charging := false
var charge := 0.0
var runners: Array
var ball: Node3D
var _game: Node
var _speeds: Array[Vector3] = []
var _targets: Array[Vector3] = []
var _recover: Array[float] = []
var _chase := [-1, -1]
var _receiver := -1
var _controlled_for := 0.0
var _notice_time := 0.0
var _next_think := 0.0
var _restart_in := 0.0
var _restart_team := 0
var _call_time := 0.0
var _challenge_in := 0.0
var _travel_time := 0.0
var _rng := RandomNumberGenerator.new()

func setup(host: Node, players: Array, match_ball: Node3D) -> void:
	_game = host
	runners = players
	ball = match_ball
	_rng.seed = 80577
	_speeds.resize(10)
	_targets.resize(10)
	_recover.resize(10)
	score = Vector2i.ZERO
	passes = Vector2i.ZERO
	shots = Vector2i.ZERO
	seconds_left = 180.0
	finished = false
	_kickoff(0)

static func _team(i: int) -> int:
	return 0 if i < 5 else 1

static func _sign(team: int) -> float:
	return -1.0 if team == 0 else 1.0

static func _flat(point: Vector3) -> Vector3:
	return Vector3(point.x, 0, point.z)

func _at(i: int) -> Vector3:
	return _flat(runners[i].global_position)

func _forward(i: int) -> Vector3:
	return _flat(-runners[i].global_basis.z).normalized()

func _announce(text: String, length := 1.45) -> void:
	notice = text
	_notice_time = length

func _kickoff(team: int) -> void:
	_speeds.fill(Vector3.ZERO)
	_recover.fill(0.0)
	possession = -1
	for i in 10:
		var side := _sign(_team(i))
		var spot: Vector3 = FORMATION[i%5] * -side
		if i == team*5: spot.z = -side*0.63
		if i == 0:
			spot.y = 0.026
			_game.player.velocity = Vector3.ZERO
			_game.player.pitch = -0.23
			_game.player.camera.rotation.x = -0.23
		runners[i].global_position = spot
		runners[i].rotation.y = 0.0 if i < 5 else PI
		runners[i].set_meta("kick_time", 0.0)
		if i%5 == 4: runners[i].set_meta("keeper_hold", false)
		_targets[i] = spot
	ball.global_position = Vector3.UP*RADIUS
	_restart_in = 0.0
	_call_time = 0.0
	_challenge_in = 0.0
	_take(team*5)
	phase = "开球"
	_announce("蓝队开球 · 向前方橙色球门进攻" if team == 0 else "橙队开球", 2.5)

func cancel_input() -> void:
	charge = 0.0
	charging = false

func handle_input(event: InputEvent) -> bool:
	if finished or _restart_in > 0: return false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			charging = possession == 0
			if not charging: _challenge()
		else:
			if charging and possession == 0: _shoot(0)
			cancel_input()
		return true
	if event is InputEventKey:
		if not event.pressed or event.echo: return false
		var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
		if key == KEY_F:
			_challenge()
			return true
		if key != KEY_E: return false
	elif not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		return false
	if possession == 0:
		_pass_to(0, _pass_target(0))
	elif possession >= 5:
		_challenge()
	else:
		_call_time = 2.3
		_announce("举手要球 · 跑到空位")
	return true

func _challenge() -> void:
	if possession == 0 or _challenge_in > 0: return
	_challenge_in = 0.36
	var delta := _flat(ball.global_position) - _at(0)
	var facing := _forward(0).dot(delta.normalized())
	if _game.player.global_position.y > 0.4 or delta.length() > 1.34 or ball.global_position.y > 0.85 or facing < -0.25:
		_announce("靠近并面向球再抢断", 0.8)
		return
	if possession < 0 or possession >= 5:
		_take(0)
		_announce("夺回球权！")

func _take(i: int, keeper_save := false) -> void:
	if possession >= 0 and possession != i:
		_recover[possession] = 0.95
	if i%5 == 4: runners[i].set_meta("keeper_hold", keeper_save)
	possession = i
	last_touch = i
	_receiver = -1
	_controlled_for = 0.0
	_next_think = 0.0
	velocity = Vector3.ZERO
	cancel_input()
	if i == 0:
		_call_time = 0.0
		_announce("你在控球", 0.8)

func _kick(i: int, v: Vector3, to := -1) -> void:
	runners[i].set_meta("kick_time", 0.42)
	if i%5 == 4: runners[i].set_meta("keeper_hold", false)
	velocity = v
	possession = -1
	last_touch = i
	_receiver = to
	_recover[i] = 0.32
	_travel_time = 0.0
	_next_think = 0.0
	phase = "比赛中"
	cancel_input()
	kicked.emit(i, v.length())

func _shoot(i: int) -> void:
	var team := _team(i)
	var side := _sign(team)
	var dir := _forward(i)
	var pos := ball.global_position
	var distance := absf(side * LENGTH - pos.z)
	var power := 13.0 + 12.5 * charge
	var lift := 1.7 + 4.0 * charge + clampf(float(_game.player.pitch)*5.0, -1.1, 3.4)
	if i == 0:
		# Gentle horizontal assistance within a narrow cone, never snap a wide miss.
		if dir.z < -0.25:
			var x := pos.x + dir.x*distance/absf(dir.z)
			if absf(x) < GOAL+distance*0.05:
				dir = (Vector3(clampf(x, -1.15, 1.15),0,-LENGTH) - _flat(pos)).normalized()
		_announce("射门！", 0.9)
	else:
		var keeper_x := _at(9 if i < 5 else 4).x
		var aim := (-1.0 if keeper_x > 0 else 1.0)*_rng.randf_range(0.63,1.64)
		dir = (Vector3(aim,0,side*LENGTH) - _flat(pos)).normalized()
		power = _rng.randf_range(16.2,21.5)
		lift = _rng.randf_range(1.0,4.3)
		runners[i].rotation.y = atan2(-dir.x, -dir.z)
	shots[team] += 1
	_kick(i, dir*power + Vector3.UP*lift)

func _pass_to(i: int, to: int) -> void:
	if to < 0: return
	var motion := _at(to)-_flat(ball.global_position)
	var speed := clampf(9.0+motion.length()*0.47, 10.0, 18.5)
	motion += (_speeds[to]*motion.length()/speed*0.72).limit_length(2.6)
	var dir := motion.normalized()
	if i != 0: runners[i].rotation.y = atan2(-dir.x, -dir.z)
	if to == 0:
		_call_time = 0.0
		_announce("传给你了！", 1.1)
	elif i == 0:
		_announce("传给队友", 0.9)
	passes[_team(i)] += 1
	var lift := minf(1.6,motion.length()*0.13)
	if i%5 == 4:
		# A keeper can distribute over nearby pressers rather than repeatedly
		# passing into the same opponent at the edge of the goal area.
		var flight := maxf(0.56,motion.length()/speed)
		speed = motion.length()/flight
		lift = flight*4.905 - (ball.global_position.y-0.34)/flight
	_kick(i, dir*speed + Vector3.UP*lift, to)

# Clearance of a pass or shot at ground level, apart from the goalie's reach.
func _lane(i: int, destination: Vector3) -> float:
	var clearance := 4.0
	var start := (1-_team(i))*5
	var origin := _at(i)
	for k in range(start,start+4):
		var p := _at(k)
		var nearest := Geometry3D.get_closest_point_to_segment(p,origin,destination)
		clearance = minf(clearance,nearest.distance_to(p))
	return clearance

func _pass_target(i: int) -> int:
	var start := _team(i)*5
	var best := -1
	var value := -INF
	var side := _sign(_team(i))
	for j in range(start,start+5):
		if j == i: continue
		var motion := _at(j)-_at(i)
		var range_m := motion.length()
		if range_m < 1.4:
			if best < 0: best = j
			continue
		var opening := _lane(i,_at(j))
		var rank := opening - range_m*0.13
		if i == 0:
			rank = _forward(0).dot(motion.normalized())*9.0 + opening*0.20 - range_m*0.12
		else:
			rank += motion.z*side*0.43 - absf(_at(j).x)*0.13
			if j == start+4: rank -= 9.0
			if i%5 == 4 and range_m < 6.0: rank -= 8.0
			if opening < 0.72: rank -= 4.0
		if rank > value:
			best = j
			value = rank
	return best

func _choose_action(i: int) -> void:
	if _controlled_for < (0.84 if i%5 == 4 else 0.31): return
	if i < 5 and _call_time > 0 and _at(i).distance_to(_at(0)) > 1.3:
		_pass_to(i,0)
		return
	var team := _team(i)
	var net := Vector3(0,0,LENGTH*_sign(team))
	var distance := _at(i).distance_to(net)
	if i%5 != 4 and distance < 10.4 and (distance < 5.4 or _lane(i,net) > 0.78 or _controlled_for >= 1.35):
		_shoot(i)
		return
	var to := _pass_target(i)
	if to < 0: return
	var gain := (_at(to).z - _at(i).z)*_sign(team)
	if i%5 == 4 or _controlled_for > 2.4 or (gain > 2.8 and _lane(i,_at(to)) > 0.88 and _controlled_for > 0.5):
		_pass_to(i,to)

func _goalkeeper(i: int, spot: Vector3) -> Vector3:
	var own := -_sign(_team(i))
	if i == possession: return Vector3(0,0,own*15.4)
	var near := LENGTH-spot.z*own
	var x := spot.x*clampf(2.0/maxf(near,1),0.12,0.69)
	if velocity.z*own > 2.0 and near < 10.0:
		# Read the ball after a short reaction delay instead of instant tracking.
		if _travel_time > 0.24:
			x = spot.x+velocity.x*(near-1.4)/absf(velocity.z)
	elif possession < 0 and absf(spot.x) < 2.4 and near < 2.75:
		return spot
	return Vector3(clampf(x,-1.23,1.23),0,own*(16.4+clampf(2.1-near,0,0.8)))

func _plan() -> void:
	var spot := _flat(ball.global_position)
	var controlling := _team(possession if possession >= 0 else last_touch)
	var lead := spot + (_flat(velocity)*0.28).limit_length(3.25)
	for team in 2:
		var best := INF
		var side := _sign(team)
		var own_ball := controlling == team
		_chase[team] = -1
		for j in range(team*5,team*5+4):
			if j == 0 or j == possession: continue
			var distance := _at(j).distance_to(lead)
			if j == _receiver: distance -= 1.2
			if _recover[j] > 0.15: distance += 2.5
			if distance < best:
				best = distance
				_chase[team] = j
		for i in range(team*5,team*5+5):
			if i == 0: continue
			var slot := i%5
			var target := spot
			if phase == "开球" and possession == 0:
				target = _at(i)
			elif slot == 4:
				target = _goalkeeper(i,spot)
			elif possession == i:
				var lane := clampf(spot.x * 0.4,-1.9,1.9)
				if _lane(i,Vector3(0,0,LENGTH*side)) < 0.6:
					lane += -2.6 if spot.x > 0 else 2.6
				target = Vector3(lane,0,15.5*side)
			elif i == _chase[team] and (not own_ball or possession < 0):
				target = lead
			elif own_ball:
				# One deep outlet, two wide lanes and a runner beyond the ball.
				var depth := clampf(spot.z*side + 5.0,1.8,14.4)
				if slot == 0: target = Vector3(spot.x*-0.23,0, minf(15,depth+2)*side)
				elif slot == 3: target = Vector3(spot.x*0.35,0,clampf(spot.z*side-6,-13,3.5)*side)
				else: target = Vector3((-5.8 if slot == 1 else 5.8)+spot.x*0.16,0,depth*side)
			else:
				# Cover the passing lanes on the goal side of the attackers.
				var mark := (1-team)*5 + slot
				var zone := Vector3((-3.8 if slot == 1 else 3.8) if slot in [1,2] else 0.0,0,-side*10.0)
				zone.z = clampf(spot.z*side-(7.5 if slot == 3 else 4.0),-14.8,-0.3)*side
				target = zone.lerp(_at(mark)-Vector3.BACK*(1.2*side),0.41)
				target.x += spot.x*0.19
			_targets[i] = Vector3(clampf(target.x,-9.6,9.6),0,clampf(target.z,-17.55,17.55))

func _move_players(dt: float) -> void:
	_speeds[0] = _flat(_game.player.velocity)
	for i in range(1,10):
		var runner: Node3D = runners[i]
		var dir := _targets[i]-_at(i)
		var speed := 4.75
		if i%5 == 4: speed = 3.75
		elif i == possession: speed = 5.15
		elif i == _chase[_team(i)] or i == _receiver: speed = 6.35
		if _recover[i] > 0.36: speed *= 0.37
		var desired := (dir*6.0).limit_length(speed)
		_speeds[i] = _speeds[i].move_toward(desired,dt*22.0)
		var look := _speeds[i] if _speeds[i].length_squared() > 0.49 and i%5 != 4 else _flat(ball.global_position)-_at(i)
		if look.length_squared() > 0.001:
			runner.rotation.y = lerp_angle(runner.rotation.y,atan2(-look.x,-look.z),minf(dt*16.0,1))
		runner.global_position += _speeds[i]*dt
	# Resolve contact without ever moving the human player's physics capsule.
	for i in range(1,10):
		var here := _at(i)
		for j in i:
			var offset := here-_at(j)
			if offset.length_squared() >= 0.59*0.59: continue
			var push := (offset.normalized() if not offset.is_zero_approx() else Vector3.RIGHT)*(0.59-offset.length())
			if j != 0:
				push *= 0.5
				runners[j].global_position -= push
			here += push
		runners[i].global_position = Vector3(clampf(here.x,-9.75,9.75),0,clampf(here.z,-17.7,17.7))

func _dribble(dt: float) -> void:
	var i := possession
	var owner := _at(i)
	_controlled_for += dt
	if i == 0 and runners[0].global_position.y > 0.28:
		possession = -1
		velocity = _speeds[0]
		_recover[0] = 0.21
		_travel_time = 0.0
		cancel_input()
		return
	var forward := _forward(i)
	if i%5 == 4:
		forward = Vector3.BACK*_sign(_team(i))
		runners[i].rotation.y = 0.0 if i < 5 else PI
	var pace := minf(1.0,_speeds[i].length()/5.0)
	var stride := sin(_controlled_for*13.0)
	var foot := owner + forward*(0.56+pace*(0.13+0.085*stride))
	# On the human runner keep the ball beside the leading foot so
	# the third-person camera can see it past the athlete's legs.
	var lead := 0.24 if i == 0 else 0.0
	foot += forward.cross(Vector3.UP)*(lead + stride*0.09*pace)
	var pos := ball.global_position
	var destination := Vector3(foot.x,RADIUS+0.037*pace*absf(stride),foot.z)
	if i%5 == 4 and runners[i].get_meta("keeper_hold",false): destination = owner + forward*0.42 + Vector3.UP*0.81
	var next := pos.lerp(destination,1-exp(-dt*23.0))
	velocity = (next-pos)/dt
	ball.global_position = next
	if phase == "开球" and (_controlled_for > 3.0 or owner.distance_to(Vector3.ZERO) > 1.15):
		phase = "比赛中"
	if _boundary(pos): return
	if i%5 == 4 or _controlled_for < (0.85 if i == 0 else 0.58): return
	var opponents := (1-_team(i))*5
	for j in range(opponents,opponents+5):
		if j == 0 or _recover[j] > 0: continue
		var reach := 0.81 if j%5 != 4 else 1.02
		if _at(j).distance_to(_flat(next)) < reach:
			_take(j)
			if i == 0: _announce("对方抢断 · 靠近后按 F 反抢")
			return

func _advance_ball(dt: float) -> void:
	_travel_time += dt
	var p := ball.global_position
	var next := p + velocity*dt + Vector3.DOWN*(4.905*dt*dt)
	velocity.y -= 9.81*dt
	velocity *= exp(-0.046*dt)
	if next.y <= RADIUS:
		next.y = RADIUS
		velocity.y = -velocity.y*0.38 if velocity.y < -1.45 else 0.0
		velocity = velocity.move_toward(Vector3.UP*velocity.y,dt*2.15)
	ball.global_position = next
	if _boundary(p): return
	var nearest := -1
	var best := INF
	for i in 10:
		if _recover[i] > 0 or runners[i].global_position.y > 0.40: continue
		if last_touch%5 == 4 and _travel_time < 0.19: continue
		var keeper := i%5 == 4
		if next.y > (1.90 if keeper else 0.87): continue
		var dist := _at(i).distance_to(_flat(next))
		var reach := 0.83 if keeper else (0.91 if i == 0 else 0.72)
		if keeper and velocity.length() > 14.5: reach = 0.59
		if not keeper and velocity.length() > 15.0 and i != _receiver: reach *= 0.64
		if dist < reach and dist < best:
			nearest = i
			best = dist
	if nearest < 0: return
	var save := nearest%5 == 4 and _team(last_touch) != _team(nearest)
	if save: _announce("门将扑救！")
	_take(nearest,save)

func _boundary(before: Vector3) -> bool:
	var pos := ball.global_position
	if absf(pos.z) > LENGTH-0.3 and absf(pos.x) < GOAL+0.3:
		# Distance to the nearest upright and crossbar. 120 Hz substeps keep
		# the fastest shot from skipping a full post diameter.
		var line := LENGTH*signf(pos.z)
		var upright := Vector3(-GOAL if pos.x < 0 else GOAL,minf(pos.y,BAR),line)
		var crossbar := Vector3(clampf(pos.x,-GOAL,GOAL),BAR,line)
		var closest := upright if pos.distance_squared_to(upright) < pos.distance_squared_to(crossbar) else crossbar
		if pos.distance_to(closest) < RADIUS+0.04:
			var normal := (before-closest).normalized()
			if normal.is_zero_approx(): normal = Vector3.FORWARD*signf(pos.z)
			ball.global_position = closest+normal*(RADIUS+0.041)
			if velocity.dot(normal) < 0: velocity = velocity.bounce(normal)*0.73
			possession = -1
			_receiver = -1
			_travel_time = 0
			cancel_input()
			_announce("击中门框！")
			return true
	if absf(pos.z) > LENGTH + RADIUS:
		var attacking := 0 if pos.z < 0 else 1
		if absf(pos.x) < GOAL - RADIUS and pos.y < BAR - RADIUS:
			score[attacking] += 1
			phase = "进球"
			_restart_team = 1-attacking
			_restart_in = 2.1
			_announce("蓝队进球！" if attacking == 0 else "橙队进球！", 2.1)
			possession = -1
			cancel_input()
			scored.emit(attacking)
		elif _team(last_touch) == attacking:
			_restart("球门球",1-attacking,Vector3(0,0,signf(pos.z)*15.5))
		else:
			_restart("角球",attacking,Vector3(-9.7 if pos.x < 0 else 9.7,0,signf(pos.z)*17.7))
		return true
	if absf(pos.x) > WIDTH + RADIUS:
		_restart("边线球",1-_team(last_touch),Vector3(signf(pos.x)*9.8,0,clampf(pos.z,-17.4,17.4)))
		return true
	return false

func _restart(kind: String, team: int, spot: Vector3) -> void:
	phase = kind
	_restart_team = team
	_restart_in = 1.05
	_announce(("蓝队" if team == 0 else "橙队") + kind, 1.65)
	var taker := team*5+4
	if kind != "球门球":
		for j in range(team*5,team*5+4):
			if j > 0 and (taker%5 == 4 or _at(j).distance_to(spot) < _at(taker).distance_to(spot)):
				taker = j
	runners[taker].global_position = spot
	_speeds[taker] = Vector3.ZERO
	ball.global_position = spot+Vector3.UP*RADIUS
	_take(taker)

func tick(delta: float) -> void:
	if finished or delta <= 0: return
	var steps := maxi(1,ceili(delta*120.0))
	for n in steps:
		_advance(delta/steps)
		if finished: break

func _advance(dt: float) -> void:
	var p: Vector3 = runners[0].global_position
	runners[0].global_position = Vector3(clampf(p.x,-10.12,10.12),p.y,clampf(p.z,-17.7,17.7))
	seconds_left = maxf(0,seconds_left-dt)
	if seconds_left <= 0.00001:
		seconds_left = 0.0
		phase = "全场结束"
		finished = true
		cancel_input()
		_announce("平局" if score.x == score.y else ("蓝队获胜！" if score.x > score.y else "橙队获胜！"))
		return
	_notice_time -= dt
	if _notice_time <= 0: notice = ""
	_challenge_in = maxf(0.0,_challenge_in-dt)
	_call_time = maxf(0.0,_call_time-dt)
	for i in 10: _recover[i] = maxf(0.0,_recover[i]-dt)
	if _restart_in > 0:
		_restart_in -= dt
		if phase == "进球":
			var net := Vector3(clampf(ball.global_position.x,-1.32,1.32),RADIUS,_sign(1-_restart_team)*18.78)
			ball.global_position = ball.global_position.lerp(net,1.0-exp(-dt*9))
			if _restart_in <= 0: _kickoff(_restart_team)
		elif _restart_in <= 0:
			_pass_to(possession,_pass_target(possession))
		return
	if charging: charge = minf(1.0, charge+dt/0.84)
	_next_think -= dt
	if _next_think <= 0:
		if possession > 0: _choose_action(possession)
		_plan()
		_next_think = 0.075
	_move_players(dt)
	if possession >= 0: _dribble(dt)
	else: _advance_ball(dt)
