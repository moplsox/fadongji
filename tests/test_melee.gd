extends SceneTree

var game: Node3D
var checks := {}
var damage_history := []
func _initialize() -> void:
	run.call_deferred()

func wait_frames(count: int) -> void:
	for frame in count:
		await physics_frame

func click() -> void:
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		game._unhandled_input(event)

func check(label: String, ok: bool) -> bool:
	checks[label] = ok
	print("MELEE ",label," ",ok)
	return ok

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	game.ui.action.emit("new_builtin",{})
	await wait_frames(10)
	var bat: String = game.import_asset(ProjectSettings.globalize_path("res://samples/models/naotas_bat_from_flcl_pbr.glb"),"weapon")
	var gura: String = game.import_asset(ProjectSettings.globalize_path("res://samples/models/gawr_gura.glb"),"npc")
	var latias: String = game.import_asset(ProjectSettings.globalize_path("res://samples/models/latias.glb"),"vehicle")
	game.ui.action.emit("equip_weapon",{"id":bat})
	check("bat_equipped",game.melee.equipped() and game.melee.asset_id == bat)
	game.ui.show_game()
	check("equipping_hides_grab_model", not game.player.camera.get_node("GrabViewModel").visible)
	if not check("spawn_gura",game.npcs.spawn_npc(gura)): return finish()
	var actor: CharacterBody3D = game.npcs.get_child(0)
	# Stationary training target with the real actor's collider and take_hit.
	actor.set_physics_process(false)
	game.player.position = Vector3(0,0.05,8)
	game.player.rotation = Vector3.ZERO
	game.player.pitch = 0
	game.player.camera.rotation = Vector3.ZERO
	actor.position = Vector3(0,0.05,6.55)
	await wait_frames(8)
	damage_history.append(actor.hp)
	click()
	await wait_frames(46)
	damage_history.append(actor.hp)
	click()
	await wait_frames(63)
	damage_history.append(actor.hp)
	click()
	await wait_frames(97)
	damage_history.append(actor.hp)
	check("three_swing_damage_once_each",damage_history == [100,82,62,36])
	check("player_is_hit_source",actor.aggressor and actor.aggressor.get_ref() == game.player)
	await wait_frames(85)
	var blocker := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3,3,0.2)
	shape.shape = box
	blocker.add_child(shape)
	game.add_child(blocker)
	blocker.position = Vector3(0,1.4,7.2)
	await wait_frames(4)
	click()
	await wait_frames(90)
	check("map_wall_blocks_contact", actor.hp == 36)
	blocker.free()
	game.ui.show_pause()
	await wait_frames(4)
	click()
	await wait_frames(75)
	check("menu_hides_model_and_blocks_swing", not game.melee._overlay.visible and actor.hp == 36)
	game.ui.show_game()
	await wait_frames(3)
	check("equipped_view_returns_on_foot", game.melee._overlay.visible)
	if not check("summon_latias",game.flight.summon(latias)): return finish()
	var craft: CharacterBody3D = game.flight.fleet[0]
	game.player.position = craft.position + Vector3.UP*(craft.hull.size.y+0.8)
	game.player.velocity = Vector3.DOWN
	await wait_frames(110)
	check("mounted_hides_bat",game.flight.mounted() and not game.melee._overlay.visible and game.melee.equipped())
	game.flight.dismount()
	await wait_frames(8)
	check("dismount_restores_same_bat", not game.flight.mounted() and game.melee._overlay.visible and game.melee._viewport.render_target_update_mode != SubViewport.UPDATE_DISABLED and game.melee.asset_id == bat)
	finish()

func finish() -> void:
	var file := FileAccess.open("res://evidence/melee.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"hp_after_hits":damage_history,"engine":Engine.get_version_info().string},"  "))
	file.close()
	quit(1 if false in checks.values() else 0)
