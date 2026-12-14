extends SceneTree
## Open the actual editor, drive it via its buttons and dispatch live keyboard input.
var checks := {}
var failures := 0
var game: Node
var stage: Node

func _initialize() -> void:
	run.call_deferred()

func verify(label: String, passed: bool) -> bool:
	checks[label] = passed
	print("THEATER ", label, " ", passed)
	if not passed: failures += 1
	return passed

func press(parent: Node, title: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == title and not button.disabled and button.is_visible_in_tree():
			button.pressed.emit()
			return true
	return false

func key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = down
		root.push_input(event)

func choose(picker: OptionButton, value: Variant) -> void:
	for i in picker.item_count:
		if picker.get_item_metadata(i) == value:
			picker.select(i)
			picker.item_selected.emit(i)
			return

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	stage = game.theater
	if not verify("main_menu_opens_editor", press(game.ui._page, "小剧场   /   选剧本与拍摄") and game.ui._mode == "theater"):
		return finish()
	await process_frame
	var editor: Node = game.ui._page.get_node("TheaterEditor")
	var presets: Array = stage.presets()
	verify("three_preset_comedies", presets.size() >= 3)
	for script in presets:
		editor._books[script.id].button.pressed.emit()
		await process_frame
		var camera := root.get_camera_3d()
		var pose: Transform3D = game.player.global_transform
		if not verify(script.id + " starts", press(editor, "开始演出") and stage.active and paused
			and not game.ui.visible and stage.camera.current and stage.actors.size() == script.cast.size()):
			return finish()
		var seen := 0
		var actions_match := true
		var moved := false
		var first_camera: Transform3D = stage.camera.global_transform
		var deadline := 0
		while stage.active and deadline < 4500:
			if stage.cue_index == seen:
				var cue: Dictionary = script.cues[seen]
				var actor: Dictionary = stage.actors[cue.actor]
				actions_match = actions_match and stage._subtitle.text.contains(cue.line) and actor.animated and actor.rig.slot == cue.action
				seen += 1
			if not first_camera.is_equal_approx(stage.camera.global_transform): moved = true
			deadline += 1
			await process_frame
		verify(script.id + " plays every line, gesture and camera cut", seen == script.cues.size() and actions_match and moved)
		verify(script.id + " returns to editor", not stage.active and not paused and game.ui.visible and game.ui._mode == "theater"
			and root.get_camera_3d() == camera and game.player.global_transform.is_equal_approx(pose))
		if stage.active: stage.stop()

	key(KEY_ESCAPE)
	verify("return_to_main", game.ui._mode == "main" and not game.playing)
	game.ui.action.emit("new_builtin", {})
	for frame in 20: await physics_frame
	key(KEY_F6)
	if not verify("sandbox_shortcut_opens_editor", game.ui._mode == "theater"):
		return finish()
	editor = game.ui._page.get_node("TheaterEditor")
	press(editor, "＋  新建剧本")
	editor._title.text = "排练场的最后一杯奶茶"
	editor._title.text_changed.emit(editor._title.text)
	press(editor, "＋  演员")
	var dialogue := editor.find_child("Dialogue", true, false) as TextEdit
	dialogue.text = "珍珠也要单独买票吗？"
	dialogue.text_changed.emit()
	var seconds := editor._inspector.find_children("*", "SpinBox", true, false)[0] as SpinBox
	seconds.value = 2.7
	var menus: Array = editor._inspector.find_children("*", "OptionButton", true, false)
	choose(editor._actor, 2)
	choose(menus[1], "jump")
	choose(menus[2], "orbit")
	choose(editor._target, 1)
	choose(menus[-1], "sample:pomni")
	var cue: Dictionary = editor.draft.cues[0]
	verify("edit_text_duration_actor_shot_action_and_model", cue.line == dialogue.text and is_equal_approx(cue.duration, 2.7)
		and cue.actor == 2 and cue.target == 1 and cue.camera == "orbit" and cue.action == "jump"
		and editor.draft.cast.size() == 3 and editor.draft.cast[2].model == "sample:pomni")
	# Go through the in-game actor picker, without relying on the two symbolic sample IDs.
	press(editor, "导入模型")
	game.ui._dialog.hide()
	game.ui._dialog.file_selected.emit(ProjectSettings.globalize_path("res://samples/models/gawr_gura.glb"))
	await process_frame
	editor = game.ui._page.get_node("TheaterEditor")
	var imported_id: String = game.selected_asset
	menus = editor._inspector.find_children("*", "OptionButton", true, false)
	choose(menus[-1], imported_id)
	verify("picker_import_retains_draft_and_assigns_local_actor", game.assets.has_asset(imported_id)
		and editor.draft.cast[2].model == imported_id and editor.draft.cues[0] == cue)
	press(editor, "＋  加一段")
	press(editor, "上移")
	press(editor, "复制")
	press(editor, "删除")
	verify("insert_move_duplicate_delete", editor.draft.cues.size() == 2 and editor.draft.cues[1] == cue)
	press(editor, "保存剧本")
	var saved: Dictionary = editor.draft.duplicate(true)
	if not verify("save_copy_in_library", saved.id.begins_with("show_") and editor._books.has(saved.id)):
		return finish()
	var path := "user://theater/" + str(saved.id) + ".json"
	var digest := FileAccess.get_sha256(path)
	var invalid := saved.duplicate(true)
	invalid.cues[1].duration = 0.0
	verify("invalid_duration_preserves_last_save", not stage.save_script(invalid) and digest == FileAccess.get_sha256(path))
	invalid = saved.duplicate(true)
	invalid.cues[0].target = 6
	verify("reject_invalid_camera", not stage.play(invalid) and not stage.active and not paused)
	invalid = saved.duplicate(true)
	invalid.cast[1].model = "missing_cast"
	verify("missing_actor_rolls_back", not stage.play(invalid) and not stage.active and stage.actors.is_empty()
		and stage.last_error.contains("missing_cast") and game.ui.visible and game.player.camera.current and not paused)

	# A fresh game scene has neither the old editor nor its in-memory drafts.
	reload_current_scene()
	await scene_changed
	game = current_scene
	stage = game.theater
	game.ui.action.emit("new_builtin", {})
	for frame in 20: await physics_frame
	key(KEY_F6)
	editor = game.ui._page.get_node("TheaterEditor")
	if not verify("read_saved_script_after_scene_restart", editor._books.has(saved.id)): return finish()
	editor._books[saved.id].button.pressed.emit()
	await process_frame
	verify("dialogue_and_cast_restored", editor.draft.title == saved.title and editor.draft.cast == saved.cast
		and editor.draft.cues[1].line == cue.line and editor.draft.cues[1].camera == cue.camera)
	if not verify("play_saved_script", press(editor, "开始演出") and stage.active): return finish()
	key(KEY_SPACE)
	var cursor: float = stage.elapsed
	for frame in 12: await process_frame
	verify("space_pauses_clock", stage.paused and stage.elapsed == cursor)
	key(KEY_RIGHT)
	verify("jump_to_cue_and_subtitles", stage.cue_index == 1 and stage._subtitle.text.contains(cue.line))
	key(KEY_1)
	var shot1: Transform3D = stage.camera.global_transform
	key(KEY_3)
	verify("switch_actor_cameras", stage.camera_override == 2 and not shot1.is_equal_approx(stage.camera.global_transform))
	key(KEY_0)
	verify("master_shot", stage.camera_override == stage.MASTER)
	key(KEY_C)
	verify("resume_scripted_shots", stage.camera_override == stage.SCRIPTED)
	key(KEY_H)
	verify("subtitles_only", not stage._slate.visible and stage._subtitle.visible)
	key(KEY_H)
	verify("clean_frame", not stage._slate.visible and not stage._subtitle.visible and not stage._instructions.visible)
	key(KEY_LEFT)
	key(KEY_SPACE)
	for frame in 5: await process_frame
	verify("previous_cue_and_resume", stage.cue_index == 0 and not stage.paused and stage.elapsed > 0)
	key(KEY_ESCAPE)
	verify("stop_restores_sandbox_camera", not stage.active and not paused and game.player.camera.current and game.ui._mode == "theater")
	key(KEY_ESCAPE)
	await process_frame
	await process_frame
	verify("exit_editor_resumes_control", game.playing and game.player.active and not game.ui.is_open())
	# Only remove the randomly named file created by this run.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	finish()

func finish() -> void:
	if stage.active: stage.stop()
	var output := FileAccess.open("res://evidence/theater.json", FileAccess.WRITE)
	output.store_string(JSON.stringify({"engine":Engine.get_version_info().string, "checks":checks, "failures":failures}, "\t"))
	output.close()
	quit(int(failures > 0))
