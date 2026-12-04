extends SceneTree
## Exercise real file import, normal equipment actions and the FPS input route.
var game: Node3D
var checks := {}
var details := {}

func _initialize() -> void:
	run.call_deferred()

func frames(n: int) -> void:
	for i in n: await physics_frame

func check(label: String, result: bool) -> bool:
	checks[label] = result
	print("GUN ", label, " ", result)
	return result

func trigger(pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	game._unhandled_input(e)

func reload_key() -> void:
	var e := InputEventKey.new()
	e.physical_keycode = KEY_R
	e.pressed = true
	game._unhandled_input(e)

func capture(stem: String) -> void:
	if not "--capture" in OS.get_cmdline_user_args(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://evidence/"+stem+".jpg",0.94)

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	game.ui.action.emit("new_builtin",{})
	await frames(12)
	var path := ProjectSettings.globalize_path("res://samples/models/ak47_asuka__blood_strike.glb")
	var gun_id: String = game.import_asset(path,"gun")
	if not check("import_player_model",not gun_id.is_empty()): return finish()
	var npc_id: String = game.import_asset(ProjectSettings.globalize_path("res://samples/models/gawr_gura.glb"),"npc")
	game.ui.action.emit("equip_gun",{"id":gun_id})
	if not check("equip_gun",game.melee.kind == "gun" and game.melee.asset_id == gun_id): return finish()
	if not check("spawn_target_npc",game.npcs.spawn_npc(npc_id)): return finish()
	var actor: CharacterBody3D = game.npcs.get_child(0)
	actor.set_physics_process(false)
	game.player.position = Vector3(0,0.02,8)
	game.player.rotation = Vector3.ZERO
	game.player.pitch = -0.12
	game.player.camera.rotation.x = game.player.pitch
	actor.position = Vector3(0,0.03,2.0)
	await frames(20)
	var gun = game.melee.gun
	var local_muzzle: Vector3 = gun.muzzle.position
	details["muzzle_in_hand"] = [local_muzzle.x,local_muzzle.y,local_muzzle.z]
	check("authored_narrow_end_points_forward",local_muzzle.z < -0.35 and absf(local_muzzle.x) < 0.12)
	await capture("gun_first_person")
	trigger(true)
	trigger(false)
	await frames(2)
	check("tap_fires_one_hit",gun.ammo == 17 and actor.hp == 84)
	await capture("gun_hit")
	await frames(32)
	check("released_trigger_stays_idle",gun.ammo == 17 and actor.hp == 84)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3,3,0.3)
	shape.shape = box
	wall.add_child(shape)
	game.add_child(wall)
	wall.position = Vector3(0,1.5,5)
	await frames(3)
	trigger(true)
	await frames(57)
	trigger(false)
	var after_burst: int = gun.ammo
	check("held_trigger_fires_repeatedly",after_burst >= 12 and after_burst <= 14)
	check("wall_occludes_target",actor.hp == 84)
	check("consecutive_shots_increase_spread",gun._spread > 0.25 and gun._kick > 0.2)
	await frames(140)
	check("released_aim_recovers",is_zero_approx(gun._spread) and is_zero_approx(gun._kick))
	reload_key()
	await frames(10)
	trigger(true)
	trigger(false)
	await frames(4)
	check("reload_in_progress_blocks_attack",gun.reload_time > 0 and gun.ammo == after_burst)
	await frames(150)
	check("reload_transfers_reserve",gun.ammo == 18 and gun.reserve == 90-(18-after_burst))
	# Stop all pending clicks when a menu or focus change interrupts a burst.
	trigger(true)
	await frames(3)
	game.ui.show_pause()
	await frames(3)
	var before_menu: int = gun.ammo
	await frames(60)
	game.ui.show_game()
	await frames(30)
	check("menu_cancels_trigger",gun.ammo == before_menu and game.melee._overlay.visible)
	trigger(true)
	await frames(2)
	game.melee.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var before_focus: int = gun.ammo
	await frames(30)
	game.melee.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await frames(30)
	check("focus_loss_cancels_trigger",gun.ammo == before_focus)
	game.melee.set_riding(true)
	await frames(3)
	trigger(true)
	await frames(22)
	check("riding_suspends_weapon",not game.melee._overlay.visible and gun.ammo == before_focus)
	game.melee.set_riding(false)
	await frames(3)
	check("on_foot_equipment_restored",game.melee._overlay.visible and gun.ammo == before_focus)
	check("empty_state_restorable",game.melee.restore_gun_state({"ammo":0,"reserve":3}))
	trigger(true)
	trigger(false)
	await frames(25)
	check("empty_click_consumes_no_round",gun.ammo == 0 and gun.reserve == 3)
	reload_key()
	await frames(150)
	check("last_partial_reload",gun.ammo == 3 and gun.reserve == 0)
	var serialized: Dictionary = game.serialize_world()
	check("gun_state_saved",serialized.get("weapon_kind") == "gun" and serialized.get("gun_state") == {"ammo":3,"reserve":0})
	var saved: bool = game.save_world("gun_check")
	game.ui.action.emit("unequip_weapon",{})
	var loaded: bool = game.load_world("user://saves/gun_check.json")
	check("gun_ammo_read_from_save",saved and loaded and game.melee.asset_id == gun_id and game.melee.gun_state() == {"ammo":3,"reserve":0})
	await frames(20)
	var resting: float = gun.dispersion()
	var left_mark := float(game.ui._reticle_lines[0].position.x)
	for down in [true, false]:
		var move := InputEventKey.new()
		move.physical_keycode = KEY_D
		move.pressed = down
		Input.parse_input_event(move)
		Input.flush_buffered_events()
		await frames(30)
		game._update_hud()
		if down:
			check("moving_reticle_opens",gun.dispersion() > resting and game.ui._reticle_lines[0].position.x < left_mark)
		else:
			check("resting_reticle_recovers",is_equal_approx(gun.dispersion(), resting) and is_equal_approx(game.ui._reticle_lines[0].position.x,left_mark))
	finish()

func finish() -> void:
	var file := FileAccess.open("res://evidence/gun.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"details":details,"engine":Engine.get_version_info().string},"  "))
	file.close()
	quit(1 if false in checks.values() else 0)
