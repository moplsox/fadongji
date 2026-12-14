extends SceneTree
## Launch with --fixed-fps 120. Exercise the production player controller on
## a bare court, without loading the renderer or depending on any actor skin.
const Volleyball := preload("res://scripts/sport_volleyball.gd")
const Player := preload("res://scripts/sport_player.gd")
const STEP := 1.0 / 120.0

var court := Node3D.new()
var rules := Volleyball.new()
var player := Player.new()
var rival := Node3D.new()
var ball := Node3D.new()
var checks := {}
var peak := 0.0

func _initialize() -> void:
	run.call_deferred()

func check(label: String, ok: bool) -> void:
	checks[label] = ok
	print("VOLLEYBALL ", label, " ", ok)

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	if code == KEY_E:
		rules.handle_input(event)
	else:
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func strike(button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	rules.handle_input(event)

func play_frame() -> void:
	await physics_frame
	rules.tick(STEP)
	peak = maxf(peak, ball.global_position.y)

func aim(x: float, depth: float) -> void:
	var desired := -atan2(Volleyball.COURT_X+x-player.global_position.x, player.global_position.z + depth)
	player.look(Vector2((player.rotation.y-desired) / player.sensitivity, 0))

func reset() -> void:
	rules.setup(court, [player, rival], ball)

func run() -> void:
	root.add_child(court)
	var floor_body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var plane := BoxShape3D.new()
	plane.size = Vector3(14.0, 0.30, 23.0)
	collision.shape = plane
	floor_body.add_child(collision)
	court.add_child(floor_body)
	floor_body.position = Vector3(24.0, -0.15, 0.0)
	for actor in [player, rival, ball, rules]: court.add_child(actor)
	player.active = true
	reset()
	for f in 22: await play_frame()
	check("waits_for_human_serve", rules.hits == 0 and player.is_on_floor() and rules._aim.visible)
	strike()
	check("manual_serve", rules.hits == 1 and rules.last_touch == 0 and rules.velocity.z < 0.0)
	key(KEY_W, true)
	for f in 73: await play_frame()
	key(KEY_W, false)
	check("walk_into_court", player.position.z < 7.0 and player.position.z > 5.5)
	for f in 240:
		await play_frame()
		if rules.last_touch == 1: break
	check("opponent_intercepts", rules.hits == 2 and rules.velocity.z > 0.0 and rival.get_meta("volley_time", 0.0) > 0)
	check("clears_net", peak > 2.36)
	check("landing_marker", rules._impact.visible and is_equal_approx(rules._impact.position.z, rules.landing.z))
	for f in 260:
		await play_frame()
		if rules.can_strike(): break
	key(KEY_E, true)
	check("player_returns_to_npc", rules.hits == 3 and player.get_meta("volley_time", 0.0) > 0)
	for f in 290:
		await play_frame()
		if rules.hits == 4: break
	check("npc_targets_open_space", rules.hits == 4 and absf(rules.landing.x-player.position.x) > 2.0)
	for f in 270:
		await play_frame()
		if rules.score.y: break
	check("no_automatic_save_on_miss", rules.score == Vector2i(0, 1) and rules.server == 1)
	for f in 480:
		await play_frame()
		if rules.hits == 1: break
	check("winner_serves_next", rules.last_touch == 1 and rules.velocity.z > 0)
	reset()
	player.look(Vector2(275.0, 0.0))
	strike()
	for f in 300:
		await play_frame()
		if rules.score.y: break
	check("sideline_out", "出界" in rules.notice and rules.score == Vector2i(0, 1))
	reset()
	# A late, low contact directly at the tape cannot clear the net.
	ball.global_position = Vector3(24.0, 0.35, 0.51)
	rules._launch(0, Vector3(24.0, Volleyball.RADIUS, -7.0), "回球")
	for f in 40: await play_frame()
	check("net_fault", rules.score == Vector2i(0, 1) and "触网" in rules.notice)
	reset()
	strike()
	key(KEY_W, true)
	for f in 73: await play_frame()
	key(KEY_W, false)
	for f in 400:
		await play_frame()
		if rules.last_touch == 1 and rules._flight_duration - rules._timer <= 0.60: break
	key(KEY_SPACE, true)
	for f in 12: await play_frame()
	key(KEY_SPACE, false)
	for f in 75:
		await play_frame()
		if rules.can_strike(): break
	aim(3.84, 5.24)
	strike()
	check("jump_spike", "扣球" in rules.notice and player.position.y > 0.31 and rules.hits == 3)
	for f in 260:
		await play_frame()
		if rules.score.x: break
	check("spike_beats_defender", rules.score == Vector2i(1, 0))
	reset()
	# Complete a match using only input events, alternating short corners.
	var drops := 0
	for f in 120*90:
		await play_frame()
		if rules.finished: break
		if rules.hits == 0 and rules.server == 0: strike()
		if rules.can_strike():
			aim(-4.15 if drops % 2 == 0 else 4.15, 2.24)
			strike(MOUSE_BUTTON_RIGHT)
			drops += 1
	check("short_shots", drops >= 7)
	check("first_to_seven", rules.finished and rules.score.x == 7)
	var point := ball.global_position
	for f in 15:
		strike()
		await play_frame()
	check("result_locked", rules.finished and ball.global_position == point)
	print("VOLLEYBALL final ", rules.score, " peak ", peak, " drops ", drops)
	if "--report" in OS.get_cmdline_user_args():
		var result := FileAccess.open("res://evidence/sport_volleyball.json", FileAccess.WRITE)
		result.store_string(JSON.stringify({"checks":checks, "score":[rules.score.x,rules.score.y], "peak_m":peak, "drops":drops}, "\t"))
		result.close()
	quit(int(false in checks.values()))
