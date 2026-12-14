extends SceneTree
## Drive the actual lobby, the two isolated match worlds, and mouse/key gameplay.
var game: Node
var passed := {}
var snap := false

func _initialize() -> void:
	run.call_deferred()

func verify(label: String, ok: bool) -> void:
	print("SPORTS ",label," ",ok)
	passed[label] = ok

func press(node: Node, title: String) -> bool:
	for button: Button in node.find_children("*","Button",true,false):
		if button.text.begins_with(title) and button.is_visible_in_tree():
			button.pressed.emit()
			return true
	return false

func key(code: Key, down := true) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code)
	key(code,false)

func click(index: MouseButton, down := true) -> void:
	var event := InputEventMouseButton.new()
	event.position = root.size * 0.5
	event.button_index = index
	event.pressed = down
	root.push_input(event)

func frames(n: int) -> void:
	for i in n: await physics_frame

func photo(label: String) -> void:
	if not snap: return
	RenderingServer.render_loop_enabled = true
	for i in 3: await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("/tmp/fieldworks_"+label+".jpg",0.96)
	print("CAPTURE ",label)
	RenderingServer.render_loop_enabled = false

func run() -> void:
	snap = DisplayServer.get_name() != "headless" and "--capture" in OS.get_cmdline_user_args()
	if snap: RenderingServer.render_loop_enabled = false
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	verify("main menu to sports",press(game.ui._page,"海港运动公园") and game.ui._mode=="sports")
	await frames(5)
	await photo("sports")
	tap(KEY_ESCAPE)
	verify("leave lobby",game.ui._mode=="main")
	game.ui.action.emit("new_builtin",{})
	await frames(55)
	tap(KEY_ESCAPE)
	verify("pause to sports",press(game.ui._page,"海港运动公园"))
	var pose: Transform3D = game.player.global_transform
	var initial_map: Node = game.map_root
	var prop: Node3D = game.props_root.get_child(0)
	var box_start := prop.global_position
	for kind in ["volleyball","futsal"]:
		var volley: bool = kind == "volleyball"
		verify(kind+" start button",press(game.ui._page,"上场打排球" if volley else "上场踢足球"))
		await frames(26)
		var session: Node = game.sports
		if not is_instance_valid(session) or not session.ready_to_play:
			print("Launch failure ",game.ui._toast_label.text)
			quit(1)
			return
		var w: Node = session.world
		var rules: Node = w.rules
		var p: CharacterBody3D = w.player
		verify(kind+" live player and NPCs on GLB",w.cast.runners.size()==(2 if volley else 10) and p.is_on_floor() and p.active and w.avatar.visible and not game.ui.visible and w.get_world_3d()!=game.get_world_3d())
		await photo(kind)
		var ball_before: Vector3 = w.cast.ball.position
		tap(KEY_F6)
		await frames(2)
		verify(kind+" F6 opens editor",session.stopped and session.directing and game.ui._mode=="theater")
		var editor := game.ui._page.get_node("TheaterEditor") as Node
		verify(kind+" built-in play",press(editor,"开始演出") and w.theater.active)
		for f in 6: await process_frame
		tap(KEY_1)
		verify(kind+" switch camera",w.theater.camera_override==0)
		tap(KEY_ESCAPE)
		verify(kind+" back from play",not w.theater.active and session.directing and game.ui.visible)
		tap(KEY_ESCAPE)
		verify(kind+" theater leaves score intact",session.stopped and not session.directing and w.cast.ball.position.is_equal_approx(ball_before))
		tap(KEY_ESCAPE)
		await frames(2)
		tap(KEY_V)
		await frames(2)
		verify(kind+" first person",not p.third_person and not w.avatar.visible)
		tap(KEY_V)
		tap(KEY_ESCAPE)
		var at: Vector3 = w.cast.ball.position
		var old := p.global_position
		key(KEY_W)
		tap(KEY_E)
		await frames(20)
		key(KEY_W,false)
		verify(kind+" pause blocks game",session.stopped and not p.active and old.is_equal_approx(p.global_position) and at.is_equal_approx(w.cast.ball.position))
		tap(KEY_ESCAPE)
		await frames(5)
		verify(kind+" resumed",not session.stopped and p.active)
		if volley:
			click(MOUSE_BUTTON_LEFT)
			click(MOUSE_BUTTON_LEFT,false)
			key(KEY_W)
			await frames(76)
			key(KEY_W,false)
			verify("serve and advance",rules.hits==1 and w.cast.ball.position.y>2 and p.position.z < 7.5)
			for i in 500:
				if rules.last_touch==1 and rules.can_strike(): break
				await physics_frame
			verify("NPC returned",rules.last_touch==1)
			await photo("return")
			tap(KEY_E)
			await frames(5)
			verify("E returned live ball",rules.last_touch==0 and rules.hits>=3)
			await frames(1150)
			verify("rally scores",rules.score.x + rules.score.y > 0)
		else:
			var before: Vector3 = w.cast.runners[5].position
			click(MOUSE_BUTTON_RIGHT)
			click(MOUSE_BUTTON_RIGHT,false)
			await frames(53)
			verify("pass to squad",rules.passes.x==1 and rules.possession!=0 and before.distance_to(w.cast.runners[5].position)>0.03)
			await photo("pass")
			tap(KEY_ESCAPE)
			press(session.panel,"再来一局")
			await frames(3)
			click(MOUSE_BUTTON_LEFT)
			await frames(40)
			verify("charge and restart",rules.charging and rules.charge>0.1)
			click(MOUSE_BUTTON_LEFT,false)
			await frames(4)
			verify("shot",rules.shots.x==1 and rules.velocity.length()>1.0)
			rules.seconds_left = 0.06
			await frames(15)
			verify("full time",rules.finished and session.stopped and is_instance_valid(session.panel))
			await photo("final")
		if not session.stopped: tap(KEY_ESCAPE)
		verify(kind+" quit match",press(session.panel,"退出比赛"))
		await frames(4)
		verify(kind+" retained sandbox and lobby",game.sports==null and game.ui.visible and game.ui._mode=="sports" and game.player.global_transform.is_equal_approx(pose) and game.map_root==initial_map and prop.global_position.distance_to(box_start)<0.04)
	tap(KEY_ESCAPE)
	await frames(4)
	verify("pause returns",game.ui._mode=="pause")
	tap(KEY_ESCAPE)
	await frames(4)
	verify("control resumes",game.player.active and game.player.camera.current)
	game.ui.show_import("map")
	game.ui._dialog.hide()
	game.ui._dialog.file_selected.emit(ProjectSettings.globalize_path("res://assets/maps/harbor_sports.glb"))
	await frames(40)
	verify("import park as sandbox",game.current_map_id=="author_map_harbor_sports_v1" and game.player.is_on_floor() and absf(game.player.position.z-9)<0.15)
	game.start_builtin()
	await frames(3)
	var file := FileAccess.open("res://evidence/sports.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(passed,"\t"))
	file.close()
	quit(int(false in passed.values()))

