extends SceneTree
## Director's desk and camera isolation on built-in and runtime GLB worlds.
var game: Node
var checks := {}
var stage: Node
var snap := false
var draft_id := ""

func _initialize() -> void:
	run.call_deferred()

func check(label: String, ok: bool) -> bool:
	print("LOCATION ", label, " ", ok)
	checks[label] = ok
	return ok

func key(code: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		root.push_input(event)

func frames(count: int) -> void:
	for i in count: await physics_frame

func capture(label: String) -> void:
	if not snap: return
	RenderingServer.render_loop_enabled = true
	for f in 3: await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("/tmp/locations-"+label+".jpg",0.96)
	RenderingServer.render_loop_enabled = false

func open_map(file: String) -> void:
	game.ui.show_import("map")
	game.ui._dialog.hide()
	game.ui._dialog.file_selected.emit(ProjectSettings.globalize_path("res://assets/maps/"+file+".glb"))
	await frames(80)

func choose(editor: Control, index: int) -> void:
	editor._location.select(index)
	editor._location.item_selected.emit(index)

func on_location(label: String) -> void:
	var player: Node3D = game.player
	var camera := root.get_camera_3d()
	var pose := player.global_transform
	var previous_visibility := player.visible
	var map: Node3D = game.map_root
	key(KEY_F6)
	await process_frame
	var editor: Control = game.ui._page.get_node("TheaterEditor")
	check(label+" F6 opens map option",not editor._location.is_item_disabled(1))
	editor._books["preset:delivery"].button.pressed.emit()
	choose(editor,1)
	if label == "builtin":
		editor._save_button.pressed.emit()
		draft_id = editor.draft.id
		check("location saved",draft_id.begins_with("show_") and editor.draft.location=="map")
	if label == "harbor": await capture("editor")
	editor.find_child("Play",true,false).pressed.emit()
	if not check(label+" live performance",stage.active and paused and stage.camera.current and not player.visible):
		print(stage.last_error)
		key(KEY_ESCAPE)
		return
	var root_stage: Node3D = stage._stage
	var in_front := (root_stage.global_position-pose.origin).dot(-pose.basis.z)
	check(label+" cast in front", in_front>2.0 and in_front<10.0 and root_stage.get_child_count()==3)
	var grounded := true
	for actor in stage.actors:
		var point: Vector3 = actor.body.global_position
		var ground := map.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			point + Vector3.UP*0.05, point - Vector3.UP*0.05,1))
		grounded = grounded and not ground.is_empty() and absf(point.y-ground.position.y)<0.02
	check(label+" standing on real collision",grounded)
	await capture(label)
	key(KEY_1)
	var first: Transform3D = stage.camera.global_transform
	key(KEY_2)
	check(label+" actor switches",stage.camera_override==1 and not first.is_equal_approx(stage.camera.global_transform))
	key(KEY_RIGHT)
	key(KEY_C)
	check(label+" script follows",stage.cue_index==1 and stage.camera_override==stage.SCRIPTED)
	key(KEY_ESCAPE)
	check(label+" back to editor",not paused and not stage.active and game.ui.visible and player.visible==previous_visibility and root.get_camera_3d()==camera and game.ui._mode=="theater")
	key(KEY_ESCAPE)
	await frames(4)
	check(label+" restored sandbox", map==game.map_root and game.player.active and pose.origin.distance_to(player.global_position)<0.02 and pose.basis.is_equal_approx(player.global_basis))

func run() -> void:
	snap = DisplayServer.get_name()!="headless" and "--capture" in OS.get_cmdline_user_args()
	if snap: RenderingServer.render_loop_enabled = false
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game=current_scene
	stage=game.theater
	game.ui.action.emit("theater",{})
	var editor: Node = game.ui._page.get_node("TheaterEditor")
	check("main menu defaults to stage",editor._location.selected==0 and editor._location.is_item_disabled(1))
	key(KEY_ESCAPE)
	game.ui.action.emit("new_builtin",{})
	await frames(36)
	await on_location("builtin")
	reload_current_scene()
	await scene_changed
	game=current_scene
	stage=game.theater
	await open_map("test_yard")
	key(KEY_F6)
	editor=game.ui._page.get_node("TheaterEditor")
	if editor._books.has(draft_id): editor._books[draft_id].button.pressed.emit()
	check("saved location read after restart",editor.draft.id==draft_id and editor._location.selected==1)
	key(KEY_ESCAPE)
	# Test a nonzero facing angle from the actual imported spawn.
	game.player.rotation.y = -0.26
	await frames(4)
	await on_location("test_yard")
	var retained: Camera3D = game.player.camera
	game.player.global_position = Vector3(0,0.02,-13.95)
	game.player.rotation = Vector3.ZERO
	key(KEY_F6)
	editor=game.ui._page.get_node("TheaterEditor")
	choose(editor,1)
	editor._play()
	check("solid wall prevents filming beyond it",not stage.active and not paused and stage.actors.is_empty() and game.ui.visible and retained.current and stage.last_error.contains("平地"))
	if stage.active: stage.stop()
	choose(editor,0)
	editor._play()
	check("stage fallback works at wall",stage.active and stage._stage.global_position.y>1000)
	if stage.active: key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	await open_map("harbor_sports")
	key(KEY_V)
	await frames(6)
	await on_location("harbor")
	if "--park" in OS.get_cmdline_user_args():
		key(KEY_F6)
		editor=game.ui._page.get_node("TheaterEditor")
		choose(editor,2)
		editor._play()
		check("outdoor park stage",stage.active and stage._stage.global_position.distance_to(Vector3(6,0.68,121))<0.05)
		if stage.active:
			await capture("park")
			key(KEY_ESCAPE)
		else: print(stage.last_error)
		key(KEY_ESCAPE)
	if not draft_id.is_empty(): DirAccess.remove_absolute(ProjectSettings.globalize_path("user://theater/"+draft_id+".json"))
	var report := FileAccess.open("res://evidence/locations.json",FileAccess.WRITE)
	report.store_string(JSON.stringify({"checks":checks,"engine":Engine.get_version_info().string},"\t"))
	report.close()
	quit(int(false in checks.values()))
