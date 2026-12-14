extends SceneTree
## Drive the workbench, view keys, real movement, accessories and save restore.
var game: Node
var checks := {}
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(label: String, ok: bool, detail = "") -> void:
	checks[label] = {"passed":ok, "detail":detail}
	if not ok: failed += 1
	print("AVATAR ", label, " ", ok, " ", detail)

func frames(n: int) -> void:
	for frame in n: await physics_frame

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code, true)
	key(code, false)

func mouse(index: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = down
	game._unhandled_input(event)

func import_model(file: String, role: String) -> String:
	game.ui.show_import(role)
	game.ui._dialog.hide()
	game.ui._dialog.file_selected.emit(ProjectSettings.globalize_path("res://samples/models/" + file))
	return game.selected_asset

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	game.ui.action.emit("new_builtin", {})
	await frames(40)
	tap(KEY_V)
	await frames(14)
	var actor: CharacterBody3D = game.player
	var avatar: Node3D = game.avatar
	check("V loads Gura", actor.third_person and avatar.visible and game.assets.get_entry(avatar.asset_id).name == "gawr_gura")
	check("first-person tool hidden", not actor.camera.get_node("GrabViewModel").visible)
	key(KEY_ALT, true)
	await frames(2)
	var turn := InputEventMouseMotion.new()
	turn.relative = Vector2(1400, -25)
	game._unhandled_input(turn)
	check("orbit shows the front independently", actor.orbiting and actor.camera.global_basis.z.dot(actor.global_basis.z) < -0.95)
	key(KEY_ALT, false)
	await frames(2)
	check("orbit release restores heading", not actor.orbiting and absf(actor.camera.rotation.y) < 0.001)
	var gura: String = avatar.asset_id
	tap(KEY_Q)
	for button in game.ui._page.find_children("*","Button",true,false):
		if button.text == "主角":
			button.pressed.emit()
			break
	check("open character library", game.ui._library_role == "avatar")
	var pomni := import_model("pomni-no-labels.glb", "avatar")
	game.ui._place_button.pressed.emit()
	await frames(20)
	check("file picker swaps actor", avatar.asset_id == pomni and avatar.rig.slot == "idle" and not game.ui.is_open())
	var bat := import_model("naotas_bat_from_flcl_pbr.glb", "weapon")
	var gun := import_model("ak47_asuka__blood_strike.glb", "gun")
	game.ui.show_game()
	check("unrigged model does not replace avatar", not game._choose_avatar(bat) and avatar.asset_id == pomni)
	for id in [gura,pomni]:
		game._choose_avatar(id)
		actor.global_position = Vector3(-8,0.05,7)
		actor.rotation.y = 0.0
		await frames(18)
		var name: String = game.assets.get_entry(id).name
		var observed := []
		key(KEY_W,true)
		await frames(28)
		observed.append(avatar.rig.slot)
		key(KEY_SHIFT,true)
		await frames(20)
		observed.append(avatar.rig.slot)
		key(KEY_SHIFT,false)
		key(KEY_SPACE,true)
		await frames(8)
		observed.append(avatar.rig.slot)
		key(KEY_SPACE,false)
		key(KEY_W,false)
		await frames(98)
		key(KEY_CTRL,true)
		await frames(24)
		observed.append(avatar.rig.slot)
		key(KEY_S,true)
		await frames(14)
		observed.append(avatar.rig.slot)
		key(KEY_S,false)
		key(KEY_CTRL,false)
		await frames(30)
		check(name+" locomotion", observed == ["walk","run","jump","crouch","crouch_walk"], observed)
		mouse(MOUSE_BUTTON_RIGHT,true)
		await frames(26)
		var wrist: Vector3 = avatar._joint("hand_r") - avatar._joint("arm_r")
		check(name+" unarmed gesture", avatar.upper_action == "punch" and wrist.z > 0.18, wrist.z)
		await frames(48)
		game._on_action("equip_weapon", {"id":bat})
		mouse(MOUSE_BUTTON_LEFT,true)
		await frames(18)
		check(name+" swinging with hand", avatar.upper_action == "attack" and avatar.held.position.distance_to(avatar._joint("hand_r")) < 0.08)
		mouse(MOUSE_BUTTON_LEFT,false)
		game._on_action("equip_gun", {"id":gun})
		await frames(18)
		var grip: float = avatar.held.position.distance_to(avatar._joint("hand_r"))
		var support: Vector3 = avatar.held.transform * Vector3(0,0,-0.205)
		var support_gap: float = support.distance_to(avatar._joint("hand_l"))
		check(name+" two-hand placement", avatar.upper_action == "hold" and grip < 0.09 and support_gap < 0.14 and not game.melee._overlay.visible, [grip,support_gap])
		mouse(MOUSE_BUTTON_LEFT,true)
		await frames(5)
		mouse(MOUSE_BUTTON_LEFT,false)
		check(name+" action and world flash", avatar.upper_action == "shoot" and game.melee.gun.ammo == 17 and is_instance_valid(game.melee.gun.effects._flash))
		await frames(30)
		tap(KEY_V)
		await frames(3)
		check(name+" first person returns", not actor.third_person and not avatar.visible and game.melee._overlay.visible)
		tap(KEY_V)
		tap(KEY_1)
		await frames(6)
		check(name+" stow accessory", avatar.held == null and not game.melee.equipped())
	var slot := "avatar_test"
	var at := actor.global_position
	check("write scene with avatar", game.save_world(slot))
	game._choose_avatar(gura)
	tap(KEY_V)
	check("restore model and view", game.load_world("user://saves/avatar_test.json") and game.avatar.asset_id == pomni and actor.third_person and at.is_equal_approx(actor.global_position))
	var bad: Dictionary = game.serialize_world()
	bad.player.avatar_id = "unknown_role_asset"
	game.saves.write_save("missing_avatar",bad)
	check("missing rig preserves active scene", not game.load_world("user://saves/missing_avatar.json") and game.last_load_error.contains("unknown_role_asset") and game.avatar.asset_id == pomni)
	var file := FileAccess.open("res://evidence/avatar.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"checks":checks,"failures":failed}, "\t"))
	file.close()
	quit(int(failed > 0))
