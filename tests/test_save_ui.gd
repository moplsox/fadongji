extends SceneTree
## Run against isolated user data. Exercises the same buttons/signals as the game.
var game: Node
var ui: CanvasLayer
var checks := {}
var created: Array[String] = []
var health_by_path := {}

func _initialize() -> void:
	_run.call_deferred()

func _button(label: String) -> Button:
	for button in ui._page.find_children("*", "Button", true, false):
		if button.text == label:
			return button
	return null

func _check(key: String, passed: bool) -> void:
	checks[key] = passed
	print(key, " ", passed)

func _choose(path: String) -> bool:
	var list: ItemList = ui._save_list
	for index in list.item_count:
		if list.get_item_metadata(index).path == path:
			list.select(index)
			list.item_selected.emit(index)
			list.ensure_current_is_visible()
			return true
	return false

func _stored_health(path: String) -> int:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	return int(data.player.health)

func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	ui = game.ui
	ui.action.emit("new_builtin", {})
	await physics_frame
	var count_before: int = game.saves.list_saves().size()
	# Multiple empty names, then multiple identical names. Every scene is distinct.
	for index in 26:
		ui.show_pause()
		game.player.health = 65 + index
		ui._save_name.text = "" if index < 4 else "飞行练习"
		_button("另存为新档").pressed.emit()
		var entry: Dictionary = ui._selected_save()
		if entry.is_empty() or created.has(entry.path):
			_check("new_slot_uniqueness", false)
			_finish()
			return
		created.append(entry.path)
		health_by_path[entry.path] = game.player.health
	_check("26_independent_slots", game.saves.list_saves().size() == count_before + 26)
	_check("list_includes_every_slot", ui._save_list.item_count == count_before + 26)
	var all_snapshots := true
	for path in created:
		all_snapshots = all_snapshots and _stored_health(path) == health_by_path[path]
	_check("duplicate_names_keep_distinct_scenes", all_snapshots)
	var target := created[2]
	_choose(target)
	ui._save_replace_button.pressed.emit()
	_check("overwrite_prompt_names_target", ui._replace_notice.visible and ui._selected_save().name in ui._replace_label.text)
	game.player.health = 53
	_button("取消").pressed.emit()
	_check("cancel_keeps_original", _stored_health(target) == health_by_path[target])
	ui._save_replace_button.pressed.emit()
	_choose(created[5])
	_check("changing_selection_cancels_overwrite", not ui._replace_notice.visible and ui._pending_overwrite.is_empty())
	_choose(target)
	ui._save_replace_button.pressed.emit()
	_button("确认覆盖").pressed.emit()
	_check("explicit_overwrite_keeps_slot_count", game.saves.list_saves().size() == count_before + 26 and _stored_health(target) == 53)
	_check("previous_snapshot_backed_up", FileAccess.file_exists(target + ".bak") and _stored_health(target + ".bak") == health_by_path[target])
	await process_frame
	await process_frame
	_check("long_list_scrollable", ui._save_list.get_v_scroll_bar().visible)
	_choose(created.back())
	ui._save_replace_button.pressed.emit()
	if "--capture" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("res://evidence/save_slots_ui.jpg", 0.92)
	_button("取消").pressed.emit()
	# Open from main as player would after returning to the title screen.
	ui.action.emit("main_menu", {})
	_button("▤   读取存档").pressed.emit()
	_check("title_screen_only_reads", _button("覆盖选中存档…") == null and ui._save_load_button.disabled)
	_choose(target)
	ui._save_load_button.pressed.emit()
	await physics_frame
	await physics_frame
	await physics_frame
	_check("load_selected_path_restores_scene", game.playing and game.player.health == 53)
	_finish()

func _finish() -> void:
	var out := FileAccess.open("res://evidence/save_slots_ui.json", FileAccess.WRITE)
	out.store_string(JSON.stringify(checks, "  "))
	out.close()
	quit(1 if false in checks.values() else 0)
