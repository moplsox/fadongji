extends SceneTree
## Exercise the same library, picker, use buttons and scene loading code as F5.
var game: Node
var checks: Dictionary = {}
const INPUT_DIR := "user://qa_role_inputs"
const MODELS := ["latias.glb", "naotas_bat_from_flcl_pbr.glb", "gawr_gura.glb", "pomni-no-labels.glb"]

func _initialize() -> void:
	call_deferred("run")

func frames(count: int) -> void:
	for step in count:
		await physics_frame

func capture(name: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args(): return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_jpg("res://evidence/" + name + ".jpg", 0.88)

func check(label: String, ok: bool) -> bool:
	print(label, " ", ok)
	checks[label] = ok
	return ok

func select_file(filename: String, role: String) -> String:
	var ui = game.ui
	ui.show_import(role)
	ui._dialog.hide()
	ui._dialog.file_selected.emit(ProjectSettings.globalize_path(INPUT_DIR.path_join(filename)))
	return game.selected_asset

func use_role(id: String, role: String) -> void:
	game.ui.show_library(game.library_entries(), role, id)
	game.ui._place_button.pressed.emit()

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	if "--restore-roles" in OS.get_cmdline_user_args():
		await verify_restart()
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(INPUT_DIR))
	for filename in MODELS:
		var source := ProjectSettings.globalize_path("res://samples/models/" + str(filename))
		var target := ProjectSettings.globalize_path(INPUT_DIR.path_join(filename))
		if not check("supply_" + str(filename), DirAccess.copy_absolute(source, target) == OK):
			finish()
			return
	game.ui.action.emit("new_builtin",{})
	await frames(20)
	var bat := select_file("naotas_bat_from_flcl_pbr.glb", "weapon")
	use_role(bat, "weapon")
	check("equip_from_workbench", game.melee.asset_id == bat and not game.ui.is_open())
	var latias := select_file("latias.glb", "vehicle")
	use_role(latias, "vehicle")
	if not check("summon_from_workbench", game.flight.fleet.size() == 1):
		finish()
		return
	check("summoning_preserves_weapon", game.melee.asset_id == bat)
	# Place the actors in two visible, separated spots in the yard.
	game.player.global_position = Vector3(-5,0.15,7)
	var gura := select_file("gawr_gura.glb", "npc")
	use_role(gura, "npc")
	game.player.global_position = Vector3(5,0.15,7)
	var pomni := select_file("pomni-no-labels.glb", "npc")
	game.ui.show_library(game.library_entries(), "npc", pomni)
	game.ui._npc_weapon_id = bat
	game.ui._place_button.pressed.emit()
	await frames(12)
	check("both_npcs_from_workbench", game.npcs.snapshot().size() == 2)
	game.player.global_position = Vector3(0,0.15,10)
	game.player.rotation = Vector3.ZERO
	await frames(5)
	await capture("roles_on_foot")
	game.ui.show_library(game.library_entries(), "npc", pomni)
	await capture("roles_library")
	game.ui.show_game()
	var craft: CharacterBody3D = game.flight.fleet[0]
	game.player.global_position = craft.global_position + Vector3.UP * (craft.hull.size.y + 0.8)
	game.player.velocity = Vector3.DOWN
	await frames(100)
	if not check("mount_on_descent",game.flight.mounted()):
		finish()
		return
	var launch := InputEventKey.new()
	launch.physical_keycode = KEY_SPACE
	launch.pressed = true
	game._unhandled_input(launch)
	await frames(190)
	check("mounted_launch", craft.airborne and craft.speed > 12 and craft.position.y > 2.0)
	# Level the nose and enter a shallow turn using the flight controller.
	var steer := InputEventMouseMotion.new()
	steer.relative = Vector2(48, 97)
	game._unhandled_input(steer)
	await frames(38)
	await capture("latias_flight")
	var state: Dictionary = game.serialize_world()
	check("weapon_npcs_flight_snapshot",state.version == 2 and state.vehicles.size() == 1 and state.npcs.size() == 2 and state.equipped_weapon == bat)
	check("write_scene",game.save_world("roles_entry"))
	for filename in MODELS:
		check("remove_source_" + str(filename), DirAccess.remove_absolute(ProjectSettings.globalize_path(INPUT_DIR.path_join(filename))) == OK)
	game.start_builtin()
	check("new_world_clears_roles", game.flight.fleet.is_empty() and game.npcs.snapshot().is_empty() and not game.melee.equipped())
	check("load_scene", game.load_world("user://saves/roles_entry.json"))
	await frames(3)
	check("resume_airborne_session", game.flight.mounted() and game.flight.aircraft.airborne and not game.player.active)
	check("restore_actors_equipment", game.npcs.snapshot().size() == 2 and game.melee.asset_id == bat)
	# An existing static asset cannot stand in for a rigged NPC. An aborted
	# load should leave the active session, including its pilot, untouched.
	var broken: Dictionary = state.duplicate(true)
	broken.npcs[0].asset_id = bat
	game.saves.write_save("roles_invalid",broken)
	check("unusable_npc_preserves_active_scene", not game.load_world("user://saves/roles_invalid.json") and game.flight.mounted() and game.npcs.snapshot().size() == 2)
	# Earlier versions could attach equipment to Gura. A missing copy of that
	# old equipment is irrelevant when the actor is loaded as a boxer.
	var legacy: Dictionary = state.duplicate(true)
	for actor in legacy.npcs:
		if actor.asset_id == gura: actor.weapon_id = "retired_gura_bat"
	game.saves.write_save("roles_legacy_gura", legacy)
	var migrated: bool = game.load_world("user://saves/roles_legacy_gura.json")
	var gura_unarmed := false
	var pomni_equipped := false
	for actor in game.npcs.snapshot():
		if actor.asset_id == gura: gura_unarmed = actor.weapon_id.is_empty()
		if actor.asset_id == pomni: pomni_equipped = actor.weapon_id == bat
	check("old_save_missing_gura_bat_restores_fists", migrated and gura_unarmed and pomni_equipped)
	for actor in legacy.npcs:
		if actor.asset_id == pomni: actor.weapon_id = "missing_pomni_bat"
	game.saves.write_save("roles_missing_other_weapon", legacy)
	check("other_missing_equipment_identified", not game.load_world("user://saves/roles_missing_other_weapon.json") and "missing_pomni_bat" in game.last_load_error)
	finish()

func verify_restart() -> void:
	var absent := true
	for filename in MODELS:
		absent = absent and not FileAccess.file_exists(INPUT_DIR.path_join(filename))
	check("external_files_still_absent", absent)
	game.ui.action.emit("open_saves", {})
	game.ui.action.emit("load", {"path":"user://saves/roles_entry.json"})
	await frames(5)
	var loaded: bool = game.playing and not game.ui.is_open() and game.flight.mounted()
	if check("load_pilot_from_main_menu", loaded):
		var craft = game.flight.aircraft
		var start: Vector3 = craft.position
		await frames(15)
		check("flight_continues", craft.airborne and craft.speed > 12 and craft.position.distance_to(start) > 0.5)
		var weapons := {}
		for actor in game.npcs.snapshot():
			weapons[game.assets.get_entry(actor.asset_id).name] = actor.weapon_id
		check("gura_uses_fists_pomni_keeps_bat", weapons.size() == 2 and weapons.get("gawr_gura") == "" and weapons.get("pomni-no-labels") == game.melee.asset_id)
		check("same_equipment_and_vehicle", game.assets.get_entry(game.melee.asset_id).name == "naotas_bat_from_flcl_pbr" and game.assets.get_entry(craft.asset_id).name == "latias")
	finish()

func finish() -> void:
	var report := "role_restart.json" if "--restore-roles" in OS.get_cmdline_user_args() else "role_entry.json"
	var file := FileAccess.open("res://evidence/" + report,FileAccess.WRITE)
	file.store_string(JSON.stringify(checks,"  "))
	file.close()
	quit(1 if false in checks.values() else 0)
