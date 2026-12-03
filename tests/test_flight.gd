extends SceneTree

var game: Node
var checks: Array[Dictionary] = []

func _initialize() -> void:
	run.call_deferred()

func ticks(count: int) -> void:
	for i in count:
		await physics_frame

func key(code: int, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func check(label: String, ok: bool, detail: Variant) -> void:
	checks.append({"check":label,"passed":ok,"detail":str(detail)})
	print("FLIGHT ",label," ",ok," ",detail)

func finish() -> void:
	var failures := 0
	for item in checks:
		if not item.passed: failures += 1
	var report := {"failures":failures,"checks":checks}
	var file := FileAccess.open("res://evidence/flight.json",FileAccess.WRITE)
	if file: file.store_string(JSON.stringify(report,"\t"))
	print("FLIGHT_FINISHED failures=",failures)
	quit(1 if failures else 0)

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game._on_action("new_builtin",{})
	await ticks(80)
	var id: String = game.import_asset(ProjectSettings.globalize_path("res://samples/models/latias.glb"),"prop")
	check("real_latias_import",not id.is_empty(),game.assets.last_error)
	if id.is_empty():
		finish()
		return
	# A broad runway leaves room for high-speed turning and an actual descent.
	var runway := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(500, 2, 500)
	col.shape = shape
	runway.add_child(col)
	game.add_child(runway)
	runway.position = Vector3(250, 9, 250)
	game.ui.show_game()
	game.player.global_position = Vector3(230,10.1,250)
	game.player.rotation = Vector3.ZERO
	await ticks(45)
	game._on_action("summon_vehicle",{"id":id})
	if game.flight.fleet.is_empty():
		finish_with_error("normal_summon",game.flight.last_error)
		return
	var craft = game.flight.fleet[0]
	check("normal_summon", craft.asset_id == id, craft.global_position)
	key(KEY_W,true)
	await ticks(37)
	key(KEY_SPACE,true)
	await ticks(3)
	key(KEY_SPACE,false)
	var max_y: float = game.player.position.y
	for i in 105:
		await physics_frame
		max_y = maxf(max_y,game.player.position.y)
		if game.flight.mounted(): break
	key(KEY_W,false)
	check("physical_jump_onto_back",game.flight.mounted() and max_y > 11,{"max_y":max_y,"craft_position":craft.global_position,"player":game.player.global_position})
	if not game.flight.mounted():
		finish()
		return
	key(KEY_SPACE,true)
	await ticks(2)
	key(KEY_SPACE,false)
	key(KEY_W,true)
	await ticks(115)
	key(KEY_W,false)
	check("ground_tool_hidden_in_flight",not game.player.camera.get_node("GrabViewModel").visible,"third person")
	check("accelerating_takeoff",craft.airborne and craft.global_position.y > 12 and craft.speed > 14,{"speed":craft.speed,"height":craft.global_position.y})
	var old_heading: float = craft.yaw
	key(KEY_D,true)
	await ticks(84)
	key(KEY_D,false)
	var heading_change: float = absf(angle_difference(old_heading,craft.yaw))
	var slip: float = acos(clampf(craft.velocity.normalized().dot(-craft.fuselage.global_transform.basis.z),-1,1))
	check("bank_turn_with_inertia", absf(craft.bank) > 0.5 and heading_change > 0.24 and slip > 0.05,{"bank_rad":craft.bank,"yaw_change":heading_change,"slip":slip})
	game.ui.show_pause()
	var paused_at: Vector3 = craft.global_position
	key(KEY_S,true)
	await ticks(35)
	key(KEY_S,false)
	check("menu_blocks_flight_input",craft.global_position.is_equal_approx(paused_at),craft.global_position)
	game.ui.show_game()
	var previous: Array = game.flight.snapshot()
	game.flight.clear_all()
	var restored: bool = game.flight.restore(previous)
	craft = game.flight.fleet[0] if restored else null
	check("restore_pilot_airborne",restored and game.flight.mounted() and craft.airborne,game.flight.last_error)
	if not restored:
		finish()
		return
	var pitch_event := InputEventMouseMotion.new()
	pitch_event.relative = Vector2(0,300)
	game._unhandled_input(pitch_event)
	key(KEY_S,true)
	for i in 800:
		await physics_frame
		if not craft.airborne: break
	key(KEY_S,false)
	check("descent_and_ground_collision", not craft.airborne and absf(craft.global_position.y-10)<0.2,craft.global_position)
	key(KEY_E,true)
	key(KEY_E,false)
	await ticks(10)
	check("dismount_walk_camera", not game.flight.mounted() and game.player.camera.current and game.player.collision_layer == 4 and game.player.camera.get_node("GrabViewModel").visible,game.player.global_position)
	var bat_id: String = game.import_asset(ProjectSettings.globalize_path("res://samples/models/naotas_bat_from_flcl_pbr.glb"),"prop")
	if game.melee.equip(bat_id):
		game.ui.show_game()
		game.flight.resume_rider(0)
		var hidden: bool = not game.melee._overlay.visible and not game.player.camera.get_node("GrabViewModel").visible
		game.flight.dismount()
		check("mounted_weapon_visibility",hidden and game.melee._overlay.visible and not game.player.camera.get_node("GrabViewModel").visible,"mounted hides both; dismount shows equipped bat")
	else:
		check("mounted_weapon_visibility",false,game.melee.last_error)
	finish()

func finish_with_error(label: String, error: String) -> void:
	check(label,false,error)
	finish()
