extends SceneTree
## Actual main scene + save/list/overwrite buttons. Run in TWO processes sharing
## an otherwise empty XDG_DATA_HOME, adding `-- --checkpoint-reload` to the second.
## Assertions deliberately continue across physics frames to catch deferred respawn.

const MANIFEST := "user://checkpoint_flow_manifest.json"
const TITLE := "试验场中文同名进度"
const COUNT := 10
const POSITION_TOLERANCE := 0.045
const ANGLE_TOLERANCE := 0.0001

var game: Node
var checks: Array[Dictionary] = []
var action_trace: Array[Dictionary] = []
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var packed = load("res://scenes/main.tscn")
	if packed == null:
		_record("main_scene_loads", false)
		_finish("reload" if _is_reload() else "create")
		return
	game = packed.instantiate()
	root.add_child(game)
	current_scene = game
	game.ui.action.connect(func(event: String, payload: Dictionary): action_trace.append({"event":event,"payload":payload.duplicate(true)}))
	await process_frame
	await _frames(3)
	_record("main_scene_menu", not game.playing and game.ui.is_open())
	if not game.saves.has_method("create_save") or not game.saves.has_method("overwrite_save"):
		_record("save_slot_api_available", false, {"message":"create_save/overwrite_save 尚未实现"})
		_finish("reload" if _is_reload() else "create")
		return
	if _is_reload():
		await _reload_and_overwrite()
		_finish("reload")
	else:
		await _create_ten()
		_finish("create")


func _is_reload() -> bool:
	return "--checkpoint-reload" in OS.get_cmdline_user_args()


func _create_ten() -> void:
	_record("isolated_save_directory", game.saves.list_saves().is_empty())
	if failed:
		return
	_click("＋   新建沙盒")
	await _frames(30)
	_record("new_builtin_from_menu", game.playing and game.current_map_id == "builtin:yard")
	var positions := [Vector3(-12,0.1,4),Vector3(-9,0.1,6),Vector3(-6,0.1,8),Vector3(-3,0.1,10),Vector3(3,0.1,12),Vector3(6,0.1,10),Vector3(9,0.1,8),Vector3(12,0.1,6),Vector3(10,0.1,12),Vector3(-10,0.1,12)]
	var manifest: Dictionary = {"title":TITLE,"map_id":"builtin:yard","slots":[],"spawn":_pose(game.player),"user_data_directory":OS.get_user_data_dir()}
	var unique_paths: Dictionary = {}
	for index in COUNT:
		game.ui.show_game()
		_set_pose(positions[index], -2.7 + float(index) * 0.51, -0.65 + float(index) * 0.13)
		await _frames(30)
		game.ui.show_pause()
		await process_frame
		var expected := _pose(game.player)
		game.ui._save_name.text = TITLE
		var saved := _click("另存为新档")
		await process_frame
		var selected: Dictionary = game.ui._selected_save()
		var path := str(selected.get("path", ""))
		var slot_entries: Array = game.saves.list_saves()
		var created := saved and not path.is_empty() and not unique_paths.has(path) and slot_entries.size() == index + 1
		_record("new_same_name_slot_%02d" % index, created, {"path":path,"expected":expected,"count":slot_entries.size()})
		if not created:
			return
		unique_paths[path] = true
		var data = _read_json(path)
		_record("saved_pose_%02d" % index, _pose_matches(data.get("player", {}), expected, 0.00001), {"path":path,"actual":data.get("player",{}),"expected":expected})
		_record("chinese_title_preserved_%02d" % index, str(selected.get("name", "")).begins_with(TITLE), {"name":selected.get("name", ""),"entered_name":TITLE})
		_record("ui_new_action_%02d" % index, not action_trace.is_empty() and action_trace.back().event == "save_new" and action_trace.back().payload.name == TITLE)
		manifest.slots.append({"path":path,"title":selected.get("name", TITLE),"pose":expected})
		_record("checkpoint_away_from_spawn_%02d" % index, game.player.position.distance_to(game.player.spawn_transform.origin) > 3.0)
	_write_json(MANIFEST, manifest)
	_record("ten_distinct_files", unique_paths.size() == COUNT)


func _reload_and_overwrite() -> void:
	var manifest := _read_json(MANIFEST)
	_record("first_process_manifest_available", manifest.get("slots", []).size() == COUNT)
	if failed:
		return
	_record("restarted_with_ten_slots", game.saves.list_saves().size() == COUNT)
	# Enter through the main menu's read button. No direct load_world call is used.
	_click("▤   读取存档")
	for index in COUNT:
		var slot: Dictionary = manifest.slots[index]
		if index > 0:
			_open_save_manager()
		if not _select_path(slot.path):
			return
		_click("读取选中存档")
		var immediate := _pose(game.player)
		await _frames(20)
		var after_frames := _pose(game.player)
		_record("reload_pose_%02d" % index, _pose_matches(after_frames, slot.pose), {"path":slot.path,"expected":slot.pose,"immediate":immediate,"after_20_physics_frames":after_frames})
		_record("reload_map_%02d" % index, game.playing and game.current_map_id == manifest.map_id, {"map_id":game.current_map_id,"error":game.last_load_error})
		_record("reload_not_spawn_%02d" % index, game.player.position.distance_to(game.player.spawn_transform.origin) > 3.0)
		_record("ui_load_action_%02d" % index, not action_trace.is_empty() and action_trace.back().event == "load" and action_trace.back().payload.path == slot.path)
	var target: String = manifest.slots[4].path
	var originals: Dictionary = {}
	for slot: Dictionary in manifest.slots:
		originals[slot.path] = FileAccess.get_file_as_string(slot.path)
	game.ui.show_game()
	_set_pose(Vector3(-13,0.1,-12),2.62,-0.41)
	await _frames(30)
	_open_save_manager()
	await process_frame
	var replacement := _pose(game.player)
	_select_path(target)
	_click("覆盖选中存档…")
	_record("overwrite_requires_explicit_confirmation", FileAccess.get_file_as_string(target) == originals[target] and game.ui._pending_overwrite == target and game.ui._replace_notice.visible)
	_click("确认覆盖")
	await process_frame
	var changed: Array[String] = []
	for path: String in originals:
		if FileAccess.get_file_as_string(path) != originals[path]:
			changed.append(path)
	_record("only_selected_slot_overwritten", changed == [target], {"selected":target,"changed":changed})
	_record("overwrite_keeps_ten_slots", game.saves.list_saves().size() == COUNT)
	_record("ui_overwrite_action", not action_trace.is_empty() and action_trace.back().event == "save_overwrite" and action_trace.back().payload.path == target)
	_record("backup_is_exact_previous_file", FileAccess.get_file_as_string(target + ".bak") == originals[target], {"path":target + ".bak","old_pose":_read_json(target + ".bak").get("player",{})})
	_record("overwrite_records_new_pose", _pose_matches(_read_json(target).get("player",{}),replacement,0.00001), {"expected":replacement,"actual":_read_json(target).get("player",{})})
	_select_path(target)
	_click("读取选中存档")
	await _frames(20)
	_record("overwritten_pose_loads", _pose_matches(_pose(game.player),replacement), {"actual":_pose(game.player),"expected":replacement})
	var spawn: Transform3D = game.player.spawn_transform
	game.ui.show_pause()
	_click("回到出生点")
	_record("respawn_still_uses_map_spawn", game.player.global_position.distance_to(spawn.origin) < 0.00001 and absf(game.player.pitch) < 0.00001, {"spawn":_vec(spawn.origin),"immediate":_pose(game.player)})
	await _frames(30)
	_record("respawn_settles_at_map_spawn", Vector2(game.player.position.x,game.player.position.z).distance_to(Vector2(spawn.origin.x,spawn.origin.z)) < 0.01 and absf(game.player.position.y - spawn.origin.y) < 0.35, {"spawn":_vec(spawn.origin),"after_30_physics_frames":_pose(game.player)})


func _open_save_manager() -> void:
	game.ui.show_pause()
	_click("管理已有存档")


func _select_path(path: String) -> bool:
	var list: ItemList = game.ui._save_list
	if not is_instance_valid(list):
		_record("save_list_exists", false)
		return false
	for index in list.item_count:
		var metadata: Dictionary = list.get_item_metadata(index)
		if str(metadata.get("path", "")) == path:
			list.select(index)
			list.item_selected.emit(index)
			return true
	_record("save_path_in_read_panel", false, {"path":path})
	return false


func _click(text: String) -> bool:
	var button := _find_button(game.ui, text)
	var exists := is_instance_valid(button) and not button.disabled
	if not exists:
		_record("ui_button_available", false, {"text":text})
		return false
	button.pressed.emit()
	return true


func _find_button(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text == text:
		return node as Button
	for child in node.get_children():
		var found := _find_button(child, text)
		if found != null:
			return found
	return null


func _set_pose(at: Vector3, yaw: float, pitch: float) -> void:
	game.player.global_position = at
	game.player.rotation = Vector3(0,yaw,0)
	game.player.pitch = pitch
	game.player.camera.rotation.x = pitch
	game.player.velocity = Vector3.ZERO


func _pose(player: Node) -> Dictionary:
	return {"position":_vec(player.global_position),"yaw":player.rotation.y,"pitch":player.pitch,"camera_pitch":player.camera.rotation.x}


func _pose_matches(actual: Dictionary, expected: Dictionary, position_tolerance: float = POSITION_TOLERANCE) -> bool:
	if not actual.has("position") or not actual.has("yaw") or not actual.has("pitch"):
		return false
	var p: Array = actual.position
	var e: Array = expected.position
	var same_position := Vector3(p[0],p[1],p[2]).distance_to(Vector3(e[0],e[1],e[2])) < position_tolerance
	var same_yaw := absf(wrapf(float(actual.yaw) - float(expected.yaw),-PI,PI)) < ANGLE_TOLERANCE
	var same_pitch := absf(float(actual.pitch) - float(expected.pitch)) < ANGLE_TOLERANCE
	var same_camera := absf(float(actual.get("camera_pitch",actual.pitch)) - float(expected.pitch)) < ANGLE_TOLERANCE
	return same_position and same_yaw and same_pitch and same_camera


func _vec(value: Vector3) -> Array:
	return [value.x,value.y,value.z]


func _frames(count: int) -> void:
	for _frame in count:
		await physics_frame
	await process_frame


func _record(label: String, ok: bool, details: Dictionary = {}) -> void:
	checks.append({"check":label,"passed":ok,"details":details})
	if not ok:
		failed = true
		push_error("CHECKPOINT_FLOW: " + label + " " + JSON.stringify(details))


func _read_json(path: String) -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _write_json(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file == null:
		_record("evidence_file_writable", false, {"path":path})
		return
	file.store_string(JSON.stringify(data,"\t"))
	file.close()


func _finish(phase: String) -> void:
	var result := {"passed":not failed,"phase":phase,"checks":checks,"ui_actions":action_trace,"user_data_directory":OS.get_user_data_dir()}
	_write_json("res://evidence/checkpoint_" + phase + ".json",result)
	print("CHECKPOINT_FLOW_RESULT ",JSON.stringify({"passed":not failed,"phase":phase,"checks":checks.size()}))
	quit(1 if failed else 0)
