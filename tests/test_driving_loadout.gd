extends SceneTree
## Two game processes share only the sandbox's installed assets and saved slot.
const UPLOADS := {
	"gun":"ak47_asuka__blood_strike.glb",
	"car":"candy_kart__sugar_rush_free_to_download.glb"
}
const SOURCES := "user://drive_test_inputs"
const SLOT := "drive_and_shoot"
var checks := {}
var game: Node
var reload_phase := false

func _initialize() -> void:
	run.call_deferred()

func frames(ticks: int) -> void:
	for i in ticks: await physics_frame

func record(label: String, result: bool) -> bool:
	checks[label] = result
	print("DRIVING_LOADOUT ", label, " ", result)
	return result

func press_key(code: int) -> void:
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = pressed
		game._unhandled_input(event)

func click() -> void:
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		game._unhandled_input(event)

func choose_file(role: String) -> String:
	var path := ProjectSettings.globalize_path(SOURCES.path_join(UPLOADS[role]))
	game.ui.show_import(role)
	game.ui._dialog.hide()
	game.ui._dialog.file_selected.emit(path)
	var id := str(game.selected_asset)
	if not record(role + "_file_picker", game.assets.has_asset(id) and game.ui._library_role == role): return ""
	game.ui._place_button.pressed.emit()
	return id

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	reload_phase = "--reload" in OS.get_cmdline_user_args()
	if reload_phase:
		for filename in UPLOADS.values():
			record("source_absent_" + filename, not FileAccess.file_exists(SOURCES.path_join(filename)))
		game.ui.action.emit("open_saves", {})
		game.ui.action.emit("load", {"path":"user://saves/" + SLOT + ".json"})
		await frames(10)
		if record("driver_and_first_person_after_restart",game.karts.mounted() and game.karts.car.first_person and game.karts.camera.current and not game.player.active):
			record("one_ground_car_no_aircraft",game.karts.fleet.size() == 1 and game.flight.fleet.is_empty())
			record("saved_gun_ammo",game.melee.kind == "gun" and game.melee.gun_state().ammo == 17)
			press_key(KEY_E)
			await frames(8)
			record("retained_gun_on_foot",not game.is_riding() and game.player.camera.current and game.melee._overlay.visible)
			click()
			await frames(4)
			record("loaded_gun_fires",game.melee.gun_state().ammo == 16)
			# Let the audio mixer retire the last voice before the headless process exits.
			game.melee.unequip()
			var deadline := Time.get_ticks_msec() + 120
			while Time.get_ticks_msec() < deadline:
				OS.delay_msec(3)
				await process_frame
		finish()
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SOURCES))
	for filename in UPLOADS.values():
		var from := ProjectSettings.globalize_path("res://samples/models/" + filename)
		if not record("copy_" + filename,DirAccess.copy_absolute(from, ProjectSettings.globalize_path(SOURCES.path_join(filename))) == OK):
			finish()
			return
	game.ui.action.emit("new_builtin", {})
	await frames(12)
	if choose_file("gun").is_empty(): return finish()
	await frames(4)
	click()
	await frames(4)
	record("first_click_fires",game.melee.kind == "gun" and game.melee.gun_state().ammo == 17)
	if choose_file("car").is_empty(): return finish()
	await frames(10)
	record("gun_kept_on_summon",game.melee.kind == "gun")
	press_key(KEY_E)
	await frames(4)
	if not record("board_from_driver_prompt",game.karts.mounted() and not game.karts.car.first_person): return finish()
	press_key(KEY_V)
	await frames(4)
	record("switch_to_cockpit",game.karts.car.first_person and game.karts.camera.current)
	click()
	await frames(24)
	record("no_shots_from_driver_seat",game.melee.gun_state().ammo == 17 and not game.melee._overlay.visible)
	record("save_current_driver",game.save_world(SLOT))
	for filename in UPLOADS.values():
		record("remove_" + filename,DirAccess.remove_absolute(ProjectSettings.globalize_path(SOURCES.path_join(filename))) == OK)
	finish()

func finish() -> void:
	var filename := "driving_loadout_restart" if reload_phase else "driving_loadout"
	var f := FileAccess.open("res://evidence/" + filename + ".json",FileAccess.WRITE)
	f.store_string(JSON.stringify({"passed": not false in checks.values(), "checks":checks}, "  "))
	f.close()
	quit(1 if false in checks.values() else 0)
