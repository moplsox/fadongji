extends SceneTree
## Deterministic court simulation. The gameplay scene supplies the same physical
## player and nine animated nodes; these checks don't require a renderer.
class Host extends Node:
	var player: CharacterBody3D

const Rules = preload("res://scripts/futsal.gd")
var arena := Host.new()
var rules := Rules.new()
var ball := Node3D.new()
var roster: Array = []
var assertions := {}
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(label: String, result: bool) -> void:
	print("FUTSAL ",label," ",result)
	assertions[label] = result
	if not result: failed += 1

func reset() -> void:
	rules.setup(arena,roster,ball)

func mouse(button: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	rules.handle_input(event)

func press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	rules.handle_input(event)

func launch(point: Vector3, speed: Vector3, shooter := 0) -> void:
	reset()
	ball.global_position = point
	rules._kick(shooter,speed)

func run() -> void:
	root.add_child(arena)
	arena.player = preload("res://scripts/sport_player.gd").new()
	arena.add_child(arena.player)
	arena.add_child(ball)
	arena.add_child(rules)
	roster.append(arena.player)
	for i in 9:
		var actor := Node3D.new()
		arena.add_child(actor)
		roster.append(actor)

	reset()
	check("five_a_side_kickoff",roster.size() == 10 and rules.possession == 0 and rules.seconds_left == 180.0 and roster[4].position.z > 16 and roster[9].position.z < -16)
	arena.player.velocity = Vector3.FORWARD*4
	for frame in 15:
		arena.player.global_position += arena.player.velocity/60.0
		rules.tick(1.0/60.0)
	check("ball_follows_running_player",ball.position.z < -0.8 and rules.possession == 0)
	mouse(MOUSE_BUTTON_LEFT,true)
	rules.tick(0.45)
	check("shot_charges",rules.charge > 0.5 and rules.charging)
	rules.cancel_input()
	mouse(MOUSE_BUTTON_LEFT,false)
	check("pause_cancels_shot",rules.shots == Vector2i.ZERO and not rules.charging)

	# Start a strike just inside the penalty area, in front of an open corner.
	reset()
	arena.player.global_position = Vector3(1.07,0.02,-13.8)
	roster[9].position.x = -1.1
	ball.global_position = Vector3(1.07,0.105,-14.4)
	mouse(MOUSE_BUTTON_LEFT,true)
	rules.tick(0.33)
	mouse(MOUSE_BUTTON_LEFT,false)
	check("release_kicks_ball",rules.shots.x == 1 and rules.possession == -1 and rules.velocity.z < -16 and arena.player.get_meta("kick_time") > 0)
	rules.tick(0.35)
	check("human_goal",rules.phase == "进球" and rules.score == Vector2i(1,0))
	rules.tick(2.0)
	check("conceding_team_kicks_off",rules.possession == 5 and rules.phase == "开球" and rules.score == Vector2i(1,0))

	reset()
	mouse(MOUSE_BUTTON_RIGHT,true)
	var teammate := rules._receiver
	check("right_click_pass",teammate in [1,2,3] and rules.passes.x == 1)
	for frame in 180:
		rules.tick(1.0/120.0)
		if rules.possession >= 0: break
	check("teammate_controls_pass",rules.possession == teammate)
	press(KEY_E)
	for frame in 180:
		rules.tick(1.0/120.0)
		if rules.possession == 0: break
	check("request_return_pass",rules.passes.x >= 2 and rules.possession == 0)

	reset()
	roster[5].position.z = -0.53
	rules._take(5)
	press(KEY_F)
	check("close_challenge",rules.possession == 0)
	reset()
	rules._take(5)
	ball.position.z = -3
	press(KEY_F)
	check("far_challenge_rejected",rules.possession == 5)

	launch(Vector3(0,0.15,-14.3),Vector3(0,0,-19))
	rules.tick(0.15)
	check("keeper_save",rules.possession == 9 and rules.score == Vector2i.ZERO and roster[9].get_meta("keeper_hold"))
	rules.tick(1.05)
	check("keeper_distribution",rules.passes.y == 1 and rules.last_touch == 9 and not roster[9].get_meta("keeper_hold"))
	launch(Vector3(1.52,0.25,-17.63),Vector3(0,0,-23))
	rules.tick(0.022)
	check("upright_rebound",rules.score == Vector2i.ZERO and rules.velocity.z > 0)
	launch(Vector3(0,2.03,-17.63),Vector3(0,0,-22))
	rules.tick(0.022)
	check("crossbar_rebound",rules.score == Vector2i.ZERO and rules.velocity.z > 0)
	launch(Vector3(0,2.5,-17.63),Vector3(0,0,-22))
	rules.tick(0.045)
	check("above_bar_goal_clearance",rules.phase == "球门球" and rules.possession == 9 and rules.score == Vector2i.ZERO)
	launch(Vector3(9.98,0.2,3),Vector3(13,0,0))
	rules.tick(0.035)
	check("opponent_kick_in",rules.phase == "边线球" and rules.possession >= 5 and rules.score == Vector2i.ZERO)
	rules.tick(1.1)
	check("restart_passes",rules.phase == "比赛中" and rules.passes.y == 1)
	launch(Vector3(3.65,0.37,-17.67),Vector3(0,0,-19),7)
	rules.tick(0.045)
	check("corner_for_blue",rules.phase == "角球" and rules.possession in [1,2,3] and rules.score == Vector2i.ZERO)
	launch(Vector3(-1.0,0.43,17.96),Vector3(0,0,16),6)
	rules.tick(0.1)
	check("orange_goal",rules.score == Vector2i(0,1))

	reset()
	var touched := {}
	var traveled := PackedFloat32Array()
	traveled.resize(10)
	var max_gap := 0.0
	var gap := 0.0
	var previous := 0
	for frame in 180*60:
		var positions := roster.map(func(node): return node.position)
		rules.tick(1.0/60.0)
		for i in range(1,10): traveled[i] += roster[i].position.distance_to(positions[i])
		touched[rules.last_touch] = true
		if previous != rules.last_touch:
			previous = rules.last_touch
			gap = 0.0
		gap += 1.0/60.0
		max_gap = maxf(gap,max_gap)
	check("all_npcs_move",traveled.size() == 10 and Array(traveled.slice(1)).min() > 8.0)
	check("both_teams_pass_and_shoot",rules.passes.x > 2 and rules.passes.y > 2 and rules.shots.x > 0 and rules.shots.y > 0)
	check("no_stalled_play",touched.size() >= 8 and max_gap < 12.0)
	check("three_minute_final_whistle",rules.finished and rules.phase == "全场结束" and rules.seconds_left == 0)
	var end := ball.position
	rules.tick(2.0)
	check("after_whistle_ball_stops",ball.position == end)
	var results := {"score":[rules.score.x,rules.score.y], "passes":[rules.passes.x,rules.passes.y],
		"shots":[rules.shots.x,rules.shots.y], "players_touching_ball":touched.size(), "longest_unchanged_touch_s":max_gap}
	reset()
	check("replay_resets_result",not rules.finished and rules.passes == Vector2i.ZERO and rules.score == Vector2i.ZERO and rules.possession == 0)
	var file := FileAccess.open("res://evidence/futsal.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":assertions,"failures":failed,"idle_player_full_match":results},"\t"))
	file.close()
	print("FUTSAL ",results)
	quit(int(failed != 0))
