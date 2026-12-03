extends Node
## End-to-end smoke/physics acceptance, deliberately loaded by the normal main scene.
## Run with: godot --headless --path . -- --acceptance
## Then a fresh process: godot --headless --path . -- --acceptance --acceptance-reload

var game: Node
var checks: Array[Dictionary] = []
var failures := 0
var assets_by_name: Dictionary = {}

func _ready() -> void:
	game = get_parent()
	_run.call_deferred()

func _run() -> void:
	await get_tree().process_frame
	await get_tree().physics_frame
	if "--acceptance-reload" in OS.get_cmdline_user_args():
		await _restart_check()
		_finish("restart")
		return
	game.start_builtin()
	game.ui.show_game()
	game.player.active = true
	await _frames(150)
	_check("builtin_player_ground", game.player.is_on_floor(), {"position": _vec(game.player.position)})
	game.player.position = Vector3(-6, 0.3, -0.7)
	game.player.rotation = Vector3.ZERO
	game.player.velocity = Vector3.ZERO
	await _frames(60)
	_key(KEY_W, true)
	await _frames(245)
	_key(KEY_W, false)
	await _frames(35)
	_check("builtin_walk_up_ramp", game.player.position.y > 1.65, {"position": _vec(game.player.position)})
	# This temporary source emulates a user file that is moved/deleted after import.
	var source_map := "user://acceptance_source_map.glb"
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://assets/maps/test_yard.glb"), ProjectSettings.globalize_path(source_map))
	var map_id: String = game.import_asset(ProjectSettings.globalize_path(source_map), "map")
	_check("runtime_import_map", not map_id.is_empty() and game.current_map_id == map_id, {"id": map_id, "error": game.assets.last_error})
	if map_id.is_empty():
		_finish("initial")
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(source_map))
	game.ui.show_game()
	game.player.active = true
	await _frames(180)
	_check("imported_spawn_lands", game.player.is_on_floor() and absf(game.player.position.x) < 0.4 and absf(game.player.position.z - 10) < 0.4, {"position": _vec(game.player.position)})
	game.player.position = Vector3(-7, 0.3, 2)
	game.player.rotation = Vector3.ZERO
	game.player.velocity = Vector3.ZERO
	await _frames(50)
	_key(KEY_W, true)
	await _frames(250)
	_key(KEY_W, false)
	await _frames(30)
	_check("imported_walk_up_ramp", game.player.position.y > 2.0 and game.player.position.z < -5, {"position": _vec(game.player.position)})
	game.player.position = Vector3(5,0.3,2.6)
	game.player.velocity = Vector3.ZERO
	await _frames(40)
	_key(KEY_W,true)
	await _frames(180)
	_key(KEY_W,false)
	await _frames(20)
	_check("imported_stairs_route",game.player.position.y>1.4 and game.player.position.z < -2.0,{"position":_vec(game.player.position)})
	game.player.position = Vector3(7.4,0.3,-6)
	game.player.velocity = Vector3.ZERO
	await _frames(40)
	_key(KEY_W,true)
	await _frames(100)
	_key(KEY_W,false)
	await _frames(20)
	_check("imported_door_clearance",game.player.position.z < -9,{"position":_vec(game.player.position)})
	game.player.position.y = -50
	await _frames(180)
	_check("fall_returns_to_spawn",game.player.position.distance_to(Vector3(0,0,10)) < 0.4,{"position":_vec(game.player.position)})
	for asset_name in ["crate", "sphere", "plank", "cylinder"]:
		var src: String = "res://assets/props/" + asset_name + ".glb"
		var source_prop: String = "user://acceptance_source_" + asset_name + ".glb"
		DirAccess.copy_absolute(ProjectSettings.globalize_path(src), ProjectSettings.globalize_path(source_prop))
		var id: String = game.import_asset(ProjectSettings.globalize_path(source_prop), "prop")
		assets_by_name[asset_name] = id
		DirAccess.remove_absolute(ProjectSettings.globalize_path(source_prop))
		_check("runtime_import_" + asset_name, not id.is_empty(), {"id": id, "error": game.assets.last_error})
		if id.is_empty():
			_finish("initial")
			return
	var library_size: int = game.assets.entries.size()
	var prior_map: String = game.current_map_id
	var corrupt := FileAccess.open("user://acceptance_corrupt.glb", FileAccess.WRITE)
	corrupt.store_string("deliberately corrupt glb acceptance fixture")
	corrupt.close()
	var bad_id: String = game.import_asset(ProjectSettings.globalize_path("user://acceptance_corrupt.glb"), "map")
	_check("corrupt_import_transaction", bad_id.is_empty() and game.current_map_id == prior_map and game.assets.entries.size() == library_size, {"error": game.assets.last_error})
	game.ui.show_game()
	game.player.active = false
	# Keep the first-person body away from the controlled physics setup.
	game.player.position = Vector3(0,0.1,11)
	var bottom: RigidBody3D = _spawn("crate", Vector3(2, 3, 6), "ground_bottom", "box")
	await _frames(200)
	var top: RigidBody3D = _spawn("crate", Vector3(2, 3.2, 6), "ground_top", "box")
	await _frames(250)
	_check("independent_instances", bottom != top and bottom.get_meta("instance_id") != top.get_meta("instance_id"), {})
	_check("ground_stack", absf(bottom.position.y - 0.54) < 0.18 and top.position.y > 1.45 and top.position.y < 1.85, {"bottom": _vec(bottom.position), "top": _vec(top.position)})
	var platform_bottom: RigidBody3D = _spawn("crate", Vector3(10, 4, 5), "platform_bottom", "box")
	await _frames(180)
	var platform_top: RigidBody3D = _spawn("crate", Vector3(10, 4.3, 5), "platform_top", "box")
	await _frames(230)
	_check("platform_stack", absf(platform_bottom.position.y - 1.74) < 0.18 and platform_top.position.y > 2.65 and platform_top.position.y < 3.05, {"bottom": _vec(platform_bottom.position), "top": _vec(platform_top.position)})
	var sphere: RigidBody3D = _spawn("sphere", Vector3(5,3,8), "sphere_drop")
	await _frames(180)
	_check("convex_sphere_ground", sphere.position.y > 0.35 and sphere.position.y < 0.75, {"position":_vec(sphere.position)})
	var scaled: RigidBody3D = game.spawn_prop(str(assets_by_name.plank), Transform3D(Basis.IDENTITY,Vector3(5,3,10)), 0.5, "box", "scaled_plank")
	await _frames(180)
	_check("scaled_box_plank_ground", scaled.position.y > 0.025 and scaled.position.y < 0.16 and scaled.scale.is_equal_approx(Vector3.ONE), {"position":_vec(scaled.position),"scale_meta":scaled.get_meta("asset_scale")})
	await _build_actions()
	await _grab_wall()
	await _connections()
	var saved: bool = game.save_world("acceptance_imported")
	_check("save_written", saved, {"error":game.saves.last_error})
	var snapshot: Dictionary = game.serialize_world()
	var state := {"map_id": game.current_map_id, "assets":assets_by_name, "props":snapshot.props.size(), "connections":snapshot.connections.size(),"snapshot":snapshot}
	_write("res://evidence/acceptance_state.json", state)
	var loaded: bool = game.load_world("user://saves/acceptance_imported.json")
	_check("same_process_load", loaded and game.current_map_id == map_id, {"error":game.saves.last_error})
	await _frames(180)
	_check("restored_constraints", game.connections.records.size() == 2, {"count":game.connections.records.size()})
	await _check_restored_physics()
	# Missing resource must name the precise ID, without changing the live world.
	var broken := snapshot.duplicate(true)
	broken.props[0].asset_id = "missing:acceptance_asset"
	game.saves.write_save("acceptance_missing", broken)
	var active_map: String = game.current_map_id
	var missing_load: bool = game.load_world("user://saves/acceptance_missing.json")
	_check("missing_asset_error_transaction", not missing_load and game.saves.last_error.contains("missing:acceptance_asset") and game.current_map_id == active_map, {"error":game.saves.last_error})
	_finish("initial")

func _build_actions() -> void:
	game.ui.show_game()
	game.player.position = Vector3(13,0.1,12)
	game.player.rotation = Vector3.ZERO
	var source: RigidBody3D = _spawn("crate",Vector3(13,0.8,9),"action_source","box")
	await _frames(40)
	game.grab_body(source, source.global_position)
	_key(KEY_F,true)
	await _frames(2)
	_key(KEY_F,false)
	_check("freeze_key_releases_grab", source.freeze and not is_instance_valid(game.grabbed), {})
	game.undo()
	await _frames(2)
	_check("undo_freeze", not source.freeze,{})
	game.grab_body(source,source.global_position)
	game._copy_target()
	game.player.camera.look_at(Vector3(10,0,10),Vector3.UP)
	await _frames(4)
	var preview_good: bool = game.placing and is_instance_valid(game.preview) and game.preview_valid
	_check("copy_placement_preview",preview_good,{"valid":game.preview_valid,"position":_vec(game.preview.position) if is_instance_valid(game.preview) else []})
	var before_count: int = game.props_root.get_child_count()
	game._place()
	game._cancel_placement()
	await _frames(2)
	_check("place_copy_instance",game.props_root.get_child_count()==before_count+1,{"before":before_count,"after":game.props_root.get_child_count()})
	if game.props_root.get_child_count()!=before_count+1:
		return
	var copy: RigidBody3D = game.props_root.get_child(game.props_root.get_child_count()-1)
	var copied_id: String = copy.get_meta("instance_id")
	game.grab_body(copy,copy.global_position)
	game._delete_target()
	await _frames(2)
	_check("delete_instance",game.find_body(copied_id)==null,{})
	game.undo()
	await _frames(2)
	_check("undo_delete_restores_id",is_instance_valid(game.find_body(copied_id)),{"id":copied_id})
	game.undo()
	await _frames(2)
	_check("undo_placement",game.find_body(copied_id)==null,{})
	# Menu input gate: movement input must not translate the character.
	game.ui.show_pause()
	await _frames(2)
	var before_position: Vector3 = game.player.position
	_key(KEY_W,true)
	await _frames(30)
	_key(KEY_W,false)
	_check("menu_blocks_movement",game.player.position.distance_to(before_position)<0.001,{"distance":game.player.position.distance_to(before_position)})
	game.ui.show_game()
	await _frames(2)

func _grab_wall() -> void:
	# The imported map has a solid wall across x=-13.5..-8.5 at z=7.
	game.ui.show_game()
	game.player.position = Vector3(-11,0.1,11)
	game.player.rotation = Vector3.ZERO
	game.player.pitch = 0
	game.player.camera.rotation = Vector3.ZERO
	var body: RigidBody3D = _spawn("crate",Vector3(-11,1.4,9),"wall_grab","box")
	await _frames(10)
	game.grab_body(body, body.global_position)
	game.grab_distance = 7.0
	var minimum_z := 100.0
	for i in range(240):
		await get_tree().physics_frame
		minimum_z = minf(minimum_z, body.global_position.z)
	var held_sleeping: bool = body.sleeping
	game.release_grab()
	_check("grab_wall_blocks", minimum_z > 7.35, {"minimum_z":minimum_z,"released_position":_vec(body.position)})
	await _frames(100)
	_check("grab_release_gravity", body.position.y < 1.0 and not body.freeze, {"position":_vec(body.position),"held_sleeping":held_sleeping,"sleeping":body.sleeping,"frozen":body.freeze,"velocity":_vec(body.linear_velocity)})

func _connections() -> void:
	var weld_a: RigidBody3D = _spawn("cylinder", Vector3(6,4,-1), "weld_a")
	weld_a.freeze = true
	var weld_b: RigidBody3D = _spawn("plank", Vector3(7.8,4.7,-1), "weld_b","box")
	var weld: Dictionary = game.connections.connect_props(weld_a,weld_b,"weld",Vector3(6,4.7,-1),Vector3.FORWARD,"acceptance_weld")
	var weld_delta: Vector3 = weld_b.position - weld_a.position
	await _frames(180)
	_check("weld_holds_under_gravity", not weld.is_empty() and (weld_b.position-weld_a.position).distance_to(weld_delta) < 0.3, {"error":game.connections.last_error,"offset_error":(weld_b.position-weld_a.position).distance_to(weld_delta)})
	var hinge_a: RigidBody3D = _spawn("cylinder", Vector3(-1,5,-1), "hinge_a")
	hinge_a.freeze = true
	var hinge_b: RigidBody3D = _spawn("plank", Vector3(0.8,5.7,-1), "hinge_b","box")
	var anchor := Vector3(-1,5.7,-1)
	var local_b: Vector3 = hinge_b.to_local(anchor)
	var hinge: Dictionary = game.connections.connect_props(hinge_a,hinge_b,"hinge",anchor,Vector3.FORWARD,"acceptance_hinge")
	await _frames(150)
	_check("hinge_rotates_and_holds_anchor", not hinge.is_empty() and hinge_b.rotation.length() > 0.1 and hinge_b.to_global(local_b).distance_to(anchor) < 0.3, {"rotation":_vec(hinge_b.rotation),"anchor_error":hinge_b.to_global(local_b).distance_to(anchor),"error":game.connections.last_error})

func _check_restored_physics() -> void:
	var weld_a: RigidBody3D = game.find_body("weld_a")
	var weld_b: RigidBody3D = game.find_body("weld_b")
	var hinge_a: RigidBody3D = game.find_body("hinge_a")
	var hinge_b: RigidBody3D = game.find_body("hinge_b")
	if not is_instance_valid(weld_a) or not is_instance_valid(weld_b) or not is_instance_valid(hinge_a) or not is_instance_valid(hinge_b):
		_check("restored_connection_bodies",false,{})
		return
	var offset: Vector3 = weld_b.position-weld_a.position
	var rotation_before: Vector3 = hinge_b.rotation
	var anchor := Vector3.ZERO
	var local_b := Vector3.ZERO
	for record in game.connections.records:
		if record.type == "hinge":
			anchor = hinge_a.to_global(_unvec(record.local_anchor))
			local_b = _unvec(record.local_anchor_b)
	hinge_b.apply_torque_impulse(Vector3(0,0,0.6))
	await _frames(100)
	_check("loaded_weld_stays_fixed", (weld_b.position-weld_a.position).distance_to(offset) < 0.3, {"offset_error":(weld_b.position-weld_a.position).distance_to(offset)})
	_check("loaded_hinge_still_moves", hinge_b.rotation.distance_to(rotation_before) > 0.03 and hinge_b.to_global(local_b).distance_to(anchor)<0.3, {"rotation_change":hinge_b.rotation.distance_to(rotation_before),"anchor_error":hinge_b.to_global(local_b).distance_to(anchor)})

func _restart_check() -> void:
	var state: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://evidence/acceptance_state.json"))
	_check("source_files_absent", not FileAccess.file_exists("user://acceptance_source_map.glb") and not FileAccess.file_exists("user://acceptance_source_crate.glb"), {})
	var loaded: bool = game.load_world("user://saves/acceptance_imported.json")
	_check("restart_load_cached_glb", loaded and game.current_map_id == str(state.map_id), {"error":game.saves.last_error})
	if not loaded:
		return
	game.ui.show_game()
	await _frames(180)
	_check("restart_all_instances", game.props_root.get_child_count() == int(state.props), {"expected":state.props,"actual":game.props_root.get_child_count()})
	_check("restart_constraints", game.connections.records.size() == int(state.connections), {"expected":state.connections,"actual":game.connections.records.size()})
	await _check_restored_physics()

func _spawn(asset_name: String, at: Vector3, instance_id: String, collision_mode := "convex") -> RigidBody3D:
	return game.spawn_prop(str(assets_by_name[asset_name]), Transform3D(Basis.IDENTITY,at),1.0,collision_mode,instance_id)

func _frames(count: int) -> void:
	for i in range(count):
		await get_tree().physics_frame

func _key(code: int, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func _check(label: String, passed: bool, details: Dictionary) -> void:
	checks.append({"check":label,"passed":passed,"details":details})
	if not passed:
		failures += 1
	print("ACCEPTANCE ","PASS " if passed else "FAIL ",label," ",JSON.stringify(details))

func _finish(phase: String) -> void:
	_write("res://evidence/acceptance_"+phase+".json",{"phase":phase,"engine":Engine.get_version_info().string,"checks":checks,"failures":failures,"timestamp_utc":Time.get_datetime_string_from_system(true)})
	print("ACCEPTANCE_FINISHED ",phase," failures=",failures)
	get_tree().quit(1 if failures else 0)

func _write(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data,"\t"))
		file.close()

func _vec(value: Vector3) -> Array:
	return [value.x,value.y,value.z]

func _unvec(value: Array) -> Vector3:
	return Vector3(float(value[0]),float(value[1]),float(value[2]))
