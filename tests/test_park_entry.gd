extends SceneTree
## No teleporting to the interaction zone. Walk out of spawn and through
## both centre-line openings before clicking each beacon.
var game: Node
var results := {}
var capture := false
var brief := false

func _initialize() -> void:
	run.call_deferred()

func frames(n: int) -> void:
	for f in n: await physics_frame

func key(code: Key, down := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code)
	key(code,false)

func click() -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = root.size * 0.5
		event.pressed = down
		root.push_input(event)

func press(parent: Node, text: String) -> bool:
	for button: Button in parent.find_children("*","Button",true,false):
		if button.text.begins_with(text) and button.is_visible_in_tree():
			button.pressed.emit()
			return true
	return false

func check(label: String, ok: bool) -> bool:
	results[label] = ok
	print("PARK ENTRY ",label," ",ok)
	return ok

func shot(label: String) -> void:
	if not capture: return
	RenderingServer.render_loop_enabled = true
	for f in 3: await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("/tmp/harbor-"+label+".jpg",0.95)
	RenderingServer.render_loop_enabled = false

func run() -> void:
	capture = DisplayServer.get_name()!="headless" and "--capture" in OS.get_cmdline_user_args()
	brief = "--brief" in OS.get_cmdline_user_args()
	if capture: RenderingServer.render_loop_enabled = false
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	await frames(5)
	await shot("home")
	if not check("free exploration",press(game.ui._page,"自由探索") and game.gates!=null): return finish()
	await frames(48)
	check("on turf",game.player.is_on_floor() and game.gates.nearby().is_empty())
	game.ui._toast_panel.hide()
	game.player.look(Vector2(0,56))
	await shot("start")
	tap(KEY_M)
	await frames(4)
	await shot("map")
	check("M opens guide",game.ui._mode=="park_guide" and not game.player.active)
	if capture:
		var chart: Control = game.ui._page.find_child("HarborDirectory",true,false)
		var hit_box: Rect2 = chart._targets["一对一排球"]
		check("separate map labels",not hit_box.intersects(chart._targets["滨海商业街"]))
		var event := InputEventMouseButton.new()
		event.position = hit_box.get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = true
		chart._gui_input(event)
		check("map pin sets target",game.gates.destination=="一对一排球" and not game.ui.is_open())
		tap(KEY_M)
		await frames(3)
	check("select volleyball",press(game.ui._page,"02") and game.gates.destination=="一对一排球")
	await frames(4)
	for kind in ["futsal","volleyball"]:
		var forward: bool = kind == "futsal"
		var move := KEY_W if forward else KEY_D
		key(move)
		for f in 840:
			await physics_frame
			var at:Vector3 = game.player.position
			if (at.z < 1.68 if forward else at.x > 23.5): break
		key(move,false)
		await frames(30)
		print("LOCATION ",game.player.position)
		if not check(kind+" reach",game.gates.nearby()==kind and game.ui._context.text.contains("参加")): return finish()
		await shot(kind)
		if brief: continue
		var at_gate: Vector3 = game.player.global_position
		click()
		await frames(30)
		var match_scene: Node = game.sports
		if not check(kind+" entered by mouse",is_instance_valid(match_scene) and match_scene.ready_to_play and match_scene.kind==kind): return finish()
		check(kind+" no start click leak",match_scene.world.rules.hits==0 if not forward else match_scene.world.rules.shots==Vector2i.ZERO)
		await shot(kind+"-play")
		tap(KEY_F6)
		await frames(3)
		var editor: Node = game.ui._page.get_node("TheaterEditor")
		editor._location.select(1)
		editor._location.item_selected.emit(1)
		press(editor,"开始演出")
		var stage: Node = match_scene.world.theater
		check(kind+" film on field",stage.active and stage._show.get("location")=="map")
		if stage.active:
			await shot(kind+"-theater")
			tap(KEY_ESCAPE)
		tap(KEY_ESCAPE)
		check(kind+" back to match",match_scene.stopped and not match_scene.directing)
		press(match_scene.panel,"退出比赛")
		await frames(8)
		check(kind+" exit back to light",not is_instance_valid(game.sports) and game.player.active and game.player.global_position.distance_to(at_gate)<0.05 and game.gates.nearby()==kind)
	if not brief:
		check("save at beacon",game.save_world("park_beacon"))
		game.start_builtin()
		await frames(4)
		check("no ghost interaction",not game.gates)
		check("load beacon",game.load_world("user://saves/park_beacon.json") and game.gates!=null)
		await frames(8)
		check("exactly two after reload",game.gates.gates.size()==2 and game.gates.nearby()=="volleyball")
		tap(KEY_E)
		await frames(20)
		check("E starts saved court",is_instance_valid(game.sports) and game.sports.ready_to_play and game.sports.kind=="volleyball" and game.sports.world.rules.hits==0)
		if is_instance_valid(game.sports):
			game.sports.leave()
			await frames(3)
	finish()

func finish() -> void:
	if not brief:
		var file := FileAccess.open("res://evidence/park_entry.json",FileAccess.WRITE)
		file.store_string(JSON.stringify(results,"\t"))
		file.close()
	quit(int(false in results.values()))

