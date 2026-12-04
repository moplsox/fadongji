extends SceneTree
## Verify the uploaded Candy Kart through the real import dialog and vehicle workbench.
var game: Node
var checks := {}
var driving: CharacterBody3D

func _initialize() -> void:
	run.call_deferred()

func ticks(count: int) -> void:
	for i in count: await physics_frame

func key(code: int, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func tap(code: int) -> void:
	key(code,true)
	key(code,false)

func record(label: String, ok: bool, detail: Variant = "") -> void:
	checks[label] = {"passed":ok,"detail":str(detail)}
	print("KART ",label," ",ok," ",detail)

func capture(filename: String) -> void:
	if not "--capture" in OS.get_cmdline_user_args(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("res://evidence/"+filename+".jpg",0.9)

func reset_lane(x: float, z: float) -> void:
	driving.position = Vector3(x,0.12,z)
	driving.velocity = Vector3.ZERO
	driving.speed = 0
	driving.yaw = 0
	driving.rotation = Vector3.ZERO
	driving.road_normal = Vector3.UP
	await ticks(25)

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	game.ui.action.emit("new_builtin",{})
	await ticks(22)
	game.player.global_position = Vector3(-7,0.15,11)
	game.player.rotation.y = 0.0
	await ticks(6)
	game.ui.show_import("car")
	game.ui._dialog.hide()
	game.ui._dialog.file_selected.emit(ProjectSettings.globalize_path("res://samples/models/candy_kart__sugar_rush_free_to_download.glb"))
	var id: String = game.selected_asset
	record("runtime_car_import",not id.is_empty(),id)
	game.ui.show_library(game.library_entries(),"car",id)
	game.ui._place_button.pressed.emit()
	if game.karts.fleet.is_empty():
		record("summon_from_workbench",false,game.karts.last_error)
		finish()
		return
	record("summon_from_workbench",true)
	driving = game.karts.fleet[0]
	await ticks(24)
	record("floor_and_four_moving_wheels",driving.is_on_floor() and driving.wheel_pivots.size()==4,driving.wheel_pivots.size())
	tap(KEY_E)
	await ticks(3)
	record("enter_with_E",game.karts.mounted() and game.karts.camera.current and not game.player.active)
	if not game.karts.mounted():
		finish()
		return
	if "--capture" in OS.get_cmdline_user_args():
		# Let the summoning notification fade before the driving screenshots.
		await ticks(490)
	var starting_pos: Vector3 = driving.position
	key(KEY_W,true)
	await ticks(48)
	var before_switch: float = driving.speed
	tap(KEY_V)
	await ticks(12)
	key(KEY_W,false)
	record("accelerates_forward", driving.speed > 3 and driving.position.z<starting_pos.z-0.5,driving.speed)
	var eye_local: Vector3 = driving.to_local(game.karts.camera.global_position)
	record("switch_cockpit_while_moving",driving.first_person and eye_local.distance_to(driving.eye)<0.01 and driving.speed>=before_switch,eye_local)
	await capture("kart_cockpit")
	var yaw_before: float = driving.yaw
	key(KEY_D,true)
	await ticks(42)
	key(KEY_D,false)
	record("steer_right_in_motion",driving.yaw < yaw_before-0.08,driving.yaw-yaw_before)
	tap(KEY_V)
	await ticks(6)
	record("switch_chase_while_moving",not driving.first_person and driving.global_position.distance_to(game.karts.camera.global_position)>3 and driving.speed>1)
	if "--capture" in OS.get_cmdline_user_args():
		var orbit := InputEventMouseMotion.new()
		orbit.relative = Vector2(250,0)
		game.karts.handle_input(orbit)
		await ticks(18)
	await capture("kart_chase")
	key(KEY_SPACE,true)
	await ticks(48)
	key(KEY_SPACE,false)
	record("service_brake", absf(driving.speed)<0.02,driving.speed)
	key(KEY_S,true)
	await ticks(80)
	key(KEY_S,false)
	record("reverse",driving.speed < -2.0,driving.speed)
	game.ui.show_pause()
	var paused_at: Vector3 = driving.position
	key(KEY_W,true)
	await ticks(25)
	key(KEY_W,false)
	record("menu_blocks_motion",driving.position.is_equal_approx(paused_at))
	game.ui.show_game()
	await reset_lane(0,-10)
	key(KEY_W,true)
	await ticks(250)
	key(KEY_W,false)
	record("wall_stops_car",driving.position.z > -15 and driving.position.z < -13 and absf(driving.speed)<0.6,[driving.position,driving.speed])
	await reset_lane(-6,2)
	key(KEY_W,true)
	var high_point := 0.0
	var tilt := 0.0
	for i in 180:
		await physics_frame
		high_point = maxf(high_point,driving.position.y)
		tilt = maxf(tilt,absf(driving.global_basis.z.y))
	key(KEY_W,false)
	record("climb_yard_ramp",high_point>1.45 and tilt>0.12,{"max_y":high_point,"tilt":tilt,"position":driving.position})
	await reset_lane(-11,10)
	var prop: RigidBody3D = game.spawn_prop("builtin:crate",Transform3D(Basis.IDENTITY,Vector3(-11,0.7,5)))
	await ticks(45)
	var box_start: Vector3 = prop.position
	key(KEY_W,true)
	await ticks(165)
	key(KEY_W,false)
	record("push_physics_prop",prop.position.z < box_start.z-0.25,prop.position-box_start)
	tap(KEY_V)
	await ticks(2)
	var was_inside: bool = driving.first_person
	var saved_at: Vector3 = driving.position
	record("save_while_driving",game.save_world("kart_driver"))
	game.start_builtin()
	record("load_driving_session",game.load_world("user://saves/kart_driver.json") and game.karts.mounted())
	driving = game.karts.car
	if not driving:
		finish()
		return
	record("restore_driver_camera_and_pose",game.karts.camera.current and was_inside and driving.first_person and driving.position.distance_to(saved_at)<0.03,driving.position)
	tap(KEY_E)
	await ticks(6)
	record("exit_with_E",not game.karts.mounted() and game.player.camera.current and game.player.active and game.player.collision_layer==4)
	finish()

func finish() -> void:
	var ok := true
	for item in checks.values(): ok = ok and item.passed
	var file := FileAccess.open("res://evidence/kart.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":ok,"checks":checks},"\t"))
	quit(0 if ok else 1)
