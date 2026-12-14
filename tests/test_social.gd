extends SceneTree
## Exercise the main scene's workbench, interaction keys and autonomous NPCs.
## Run with Godot --fixed-fps 120 in the isolated acceptance project.
var game: Node
var checks := {}
var metrics := {}

func _initialize() -> void:
	run.call_deferred()

func check(label: String, passed: bool) -> bool:
	checks[label] = passed
	print("SOCIAL ", label, " ", passed)
	return passed

func frames(count: int) -> void:
	for step in count: await physics_frame

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	game._unhandled_input(event)

func spawn(filename: String) -> CharacterBody3D:
	var count: int = game.npcs.get_child_count()
	var id: String = game.bundled_character(filename)
	game.ui.show_library(game.library_entries(), "npc", id)
	game.ui._place_button.pressed.emit()
	if game.npcs.get_child_count() != count + 1: return null
	var actor: CharacterBody3D = game.npcs.get_child(count)
	# Keep an open lane and eliminate the randomly selected patrol destination.
	actor.wander = actor.global_position
	actor.change_in = 60
	return actor

func capture(filename: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args() or DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://evidence/" + filename + ".jpg", 0.9)

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	game.ui.action.emit("new_builtin", {})
	await frames(30)
	game.player.global_position = Vector3(-6, 0.04, 10)
	var gura := spawn("gawr_gura.glb")
	if not check("spawn_from_workbench", is_instance_valid(gura)):
		finish()
		return
	await frames(18)
	if "--capture" in OS.get_cmdline_user_args():
		game.ui.action.emit("choose_avatar", {"id": game.bundled_character("pomni-no-labels.glb")})
		game.ui._toast_panel.hide()
		game.player.global_position.x -= 1.5
		game.player.look(Vector2(0, 56))
		await frames(5)
	var social = game.npcs.social
	check("nearby_actions", "聊天" in game.npcs.social_hint() and "排球" in game.npcs.social_hint())
	key(KEY_E)
	await frames(15)
	check("chat_starts", social.speaker == gura and gura.speech.visible and gura.rig.slot == "talk")
	check("readable_chat_hud", game.ui._social_line.text == gura.speech.text and "J " in game.ui._readout.text and not game.ui._context.visible)
	await capture("social_chat")
	var topic: int = social.topic
	key(KEY_J)
	check("first_choice", social.answered and gura.speech.text == social.TOPICS[topic][3])
	key(KEY_J)
	check("continue_conversation", social.topic != topic and not social.answered)
	key(KEY_K)
	check("second_choice", social.answered and gura.speech.text == social.TOPICS[social.topic][4])
	key(KEY_E)
	check("goodbye", social.speaker == null and not gura.speech.visible)
	var previous: Vector3 = game.player.global_position
	game.player.global_position = gura.global_position + Vector3.BACK * 1.3
	key(KEY_B)
	check("too_close_rejected", social.court == null)
	game.player.global_position = previous
	key(KEY_B)
	var court: Node3D = social.court
	if not check("invite_on_flat_ground", is_instance_valid(court) and court.player_match):
		finish()
		return
	await frames(215)
	var point: Vector3 = court.ball.global_position
	var in_flight: bool = court.landing.visible and court.velocity.y > 0
	key(KEY_ESCAPE)
	await frames(45)
	key(KEY_B)
	check("pause_preserves_rally", game.ui.is_open() and social.court == court and court.ball.global_position == point)
	key(KEY_ESCAPE)
	await frames(22)
	check("serve_and_resume", in_flight and court.ball.global_position.distance_to(point) > 0.10)
	check("single_rally_prompt", not game.ui._readout.visible and "回球" in game.ui._social_line.text)
	await capture("social_volleyball")
	var other_return := false
	var highest := 0.0
	for step in 520:
		await physics_frame
		if not is_instance_valid(court): break
		highest = maxf(highest, court.ball.position.y)
		if court.returns == 1 and court.to_player: other_return = true
		if court.can_return(): key(KEY_E)
		if court.returns >= 2: break
	metrics["highest_ball_m"] = highest
	check("ball_arcs_over_net", highest > 1.8)
	check("rival_returns_ball", other_return)
	if not check("two_player_returns", is_instance_valid(court) and court.returns == 2):
		finish()
		return
	metrics["player_returns"] = court.returns
	check("player_return_gesture", game.player.get_meta("volley_time", 0.0) > 0)
	key(KEY_B)
	await frames(3)
	check("leave_court", not is_instance_valid(court) and gura.activity.is_empty())
	key(KEY_B)
	await frames(410)
	check("miss_ends_rally", social.court == null and gura.activity.is_empty())
	game.player.global_position += Vector3.RIGHT * 3
	var pomni := spawn("pomni-no-labels.glb")
	if not check("second_actor", is_instance_valid(pomni)):
		finish()
		return
	await frames(15)
	social.ambient_in = 0.05
	await frames(15)
	var starter: CharacterBody3D = social.first
	var listener: CharacterBody3D = social.second
	check("actors_converse", starter != null and listener != null and starter.speech.visible and not listener.speech.visible)
	await frames(275)
	check("actors_respond", listener != null and listener.speech.visible and not starter.speech.visible)
	await frames(360)
	court = social.court
	check("autonomous_volleyball", is_instance_valid(court) and not court.player_match)
	await frames(380)
	check("autonomous_rally", is_instance_valid(court) and court.returns > 0 and gura.hp == 100 and pomni.hp == 100)
	check("activities_are_transient", game.serialize_world().npcs.size() == 2 and game.serialize_world().props.size() == 5)
	game.ui.action.emit("new_builtin", {})
	await frames(35)
	check("map_change_clears_court", not is_instance_valid(court) and game.npcs.get_child_count() == 0)
	game.player.global_position = Vector3(-6, 0.04, 10)
	gura = spawn("gawr_gura.glb")
	var ball: RigidBody3D = game.spawn_prop("builtin:sphere", Transform3D(Basis.IDENTITY, gura.position + Vector3(1.08, 0.46, 0)))
	await frames(75)
	var before := ball.position
	social.ambient_in = 0.05
	await frames(48)
	metrics["sphere_travel_m"] = ball.position.distance_to(before)
	check("actor_moves_sandbox_ball", gura.rig.slot == "volley" and ball.position.distance_to(before) > 0.25)
	finish()

func finish() -> void:
	var file := FileAccess.open("res://evidence/social.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine": Engine.get_version_info().string, "checks": checks, "metrics": metrics}, "\t"))
	file.close()
	quit(int(false in checks.values()))
