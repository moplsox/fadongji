extends SceneTree
## Run with a display: godot --path . --resolution 640x360 --fixed-fps 24 --script tests/test_stage_recording.gd
## The resulting silent MOV stays in user://movies. Its path is printed for ffprobe.
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(label: String, passed: bool) -> bool:
	print("STAGE_RECORDING ", label, " ", passed)
	if not passed: failures += 1
	return passed

func press(parent: Node, title: String) -> bool:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == title and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			return true
	return false

func key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event)

func valid_movie(path: String, sizes: PackedInt32Array) -> bool:
	if sizes.size() < 3 or not path.ends_with(".mov") or FileAccess.file_exists(path + ".part"):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if not file: return false
	file.big_endian = true
	for expected in ["ftyp", "mdat", "moov"]:
		var start := file.get_position()
		var size := file.get_32()
		var kind := file.get_buffer(4).get_string_from_ascii()
		if size < 8 or start + size > file.get_length() or kind != expected: return false
		if kind == "mdat":
			# Decode the first and last samples, on opposite sides of the camera cuts.
			var first := Image.new()
			var last := Image.new()
			if first.load_jpg_from_buffer(file.get_buffer(sizes[0])) != OK: return false
			file.seek(start + size - sizes[-1])
			if last.load_jpg_from_buffer(file.get_buffer(sizes[-1])) != OK: return false
			if first.get_size() != last.get_size() or first.get_data() == last.get_data(): return false
			print("VIDEO_SIZE ", first.get_size(), " FRAMES ", sizes.size())
		file.seek(start + size)
	return file.get_position() == file.get_length()

func run() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP 录像需要图形窗口。请在桌面运行此测试，去掉 --headless。")
		quit()
		return
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var game := current_scene
	var stage: Node = game.theater
	var camera := root.get_camera_3d()
	if not check("open_editor", press(game.ui._page, "小剧场   /   选剧本与拍摄")):
		quit(1)
		return
	await process_frame
	if not check("record_from_first_cue", press(game.ui._page, "录制演出") and stage.active and stage.recorder.recording):
		print(stage.last_error)
		quit(1)
		return
	check("captions_without_controls", stage._subtitle.visible and not stage._instructions.visible and not stage._slate.visible)
	var first := Transform3D.IDENTITY
	var switches := 0
	while stage.active and stage.recorder.recording and stage.recorder._elapsed < 2.5:
		await process_frame
		if switches == 0 and stage.recorder._elapsed >= 0.7:
			key(KEY_1)
			first = stage.camera.global_transform
			switches += 1
		elif switches == 1 and stage.recorder._elapsed >= 1.6:
			key(KEY_2)
			check("live_camera_cut", stage.camera_override == 1 and not first.is_equal_approx(stage.camera.global_transform))
			switches += 1
	check("both_actor_views_recorded", switches == 2 and stage.recorder.recording)
	key(KEY_ESCAPE)
	check("exit_finalizes_recording", not stage.active and not paused and not stage.recorder.recording
		and game.ui.visible and root.get_camera_3d() == camera and game.ui._mode == "theater")
	var path: String = stage.recorder.last_path
	check("mov_atoms_and_jpeg_samples", valid_movie(path, stage.recorder._sizes))
	print("MOVIE ", path)
	quit(int(failures > 0))
