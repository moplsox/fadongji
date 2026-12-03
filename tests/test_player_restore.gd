extends SceneTree
## Run this script twice with the same isolated user data. Use -- --read for the second process.

const SLOT_A := "qa_player_pose_a"
const SLOT_B := "qa_player_pose_b"
const SLOT_RIDER := "qa_player_pose_rider"
var game: Node
var results: Array[Dictionary] = []
var phase := "write"

func _initialize() -> void:
	run.call_deferred()

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func check(label: String, ok: bool, detail: Variant = "") -> bool:
	results.append({"check":label,"passed":ok,"detail":str(detail)})
	print("PLAYER_RESTORE ",label," ",ok," ",detail)
	return ok

func finish() -> void:
	var failed := results.any(func(entry): return not entry.passed)
	var file := FileAccess.open("res://evidence/player_restore_" + phase + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"phase":phase,"passed":not failed,"checks":results},"\t"))
	file.close()
	quit(1 if failed else 0)

func path(slot: String) -> String:
	return "user://saves/" + slot + ".json"

func pose_matches(pose: Dictionary, tolerance := 0.0001) -> bool:
	var pos := Vector3(pose.position[0],pose.position[1],pose.position[2])
	return game.player.position.distance_to(pos) <= tolerance and absf(angle_difference(game.player.rotation.y,pose.yaw)) < 0.0001 and absf(game.player.pitch-pose.pitch) < 0.0001 and absf(game.player.camera.rotation.x-pose.pitch) < 0.0001

func move_then_save(slot: String, point: Vector3, yaw: float, pitch: float) -> void:
	game.player.position = point
	game.player.rotation.y = yaw
	game.player.pitch = pitch
	game.player.camera.rotation.x = pitch
	await frames(60)
	check("save_" + slot,game.save_world(slot),game.serialize_world().player)

func make_unmarked_map() -> String:
	var bytes := FileAccess.get_file_as_bytes("res://assets/maps/test_yard.glb")
	var length := bytes.decode_u32(12)
	var doc := bytes.slice(20, 20+length).get_string_from_utf8()
	var renamed := doc.replace("SpawnPoint","FloorProbe").replace("test_yard_v1","test_yard_v2").to_utf8_buffer()
	if renamed.size() != length: return ""
	for i in length: bytes[20+i] = renamed[i]
	var target := "user://qa_player_floor.glb"
	var f := FileAccess.open(target, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()
	return game.import_asset(ProjectSettings.globalize_path(target), "map")

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	if "--read" in OS.get_cmdline_user_args():
		phase = "read"
		await read_back()
		finish()
		return

	game.ui.action.emit("new_builtin",{})
	await frames(30)
	await move_then_save(SLOT_A,Vector3(-8,0.1,8),0.74,0.41)
	var id := make_unmarked_map()
	if not check("unmarked_map",not id.is_empty() and game.map_root.find_child("SpawnPoint",true,false)==null,id):
		finish()
		return
	await frames(35)
	await move_then_save(SLOT_B,Vector3(6,0.2,8),-1.08,-0.32)
	game.start_builtin()
	game.ui.show_game()
	await frames(30)
	var latias: String = game.import_asset(ProjectSettings.globalize_path("res://samples/models/latias.glb"),"vehicle")
	game.ui.action.emit("summon_vehicle",{"id":latias})
	if not check("spawn_vehicle",game.flight.fleet.size() == 1):
		finish()
		return
	var craft = game.flight.fleet[0]
	game.player.position = craft.position + Vector3.UP * (craft.hull.size.y + 0.5)
	await frames(100)
	var launch := InputEventKey.new()
	launch.physical_keycode = KEY_SPACE
	launch.pressed = true
	game._unhandled_input(launch)
	await frames(130)
	check("save_airborne",game.flight.mounted() and craft.airborne and game.save_world(SLOT_RIDER),craft.position)
	finish()

func read_back() -> void:
	var a: Dictionary = game.saves.read_save(path(SLOT_A),game.has_asset)
	var b: Dictionary = game.saves.read_save(path(SLOT_B),game.has_asset)
	if not check("previous_process_slots",not a.is_empty() and not b.is_empty()):
		return
	game.ui.action.emit("open_saves",{})
	game.ui.action.emit("load",{"path":path(SLOT_A)})
	check("saved_pose_immediate_marked",pose_matches(a.player),game.serialize_world().player)
	await frames(24)
	check("saved_pose_after_physics_marked",pose_matches(a.player,0.04),game.serialize_world().player)
	game.ui.action.emit("load",{"path":path(SLOT_B)})
	check("saved_pose_immediate_unmarked",pose_matches(b.player),game.serialize_world().player)
	await frames(24)
	check("fallback_anchor_does_not_teleport",pose_matches(b.player,0.04) and game.player.position.distance_to(game.player.spawn_transform.origin)>3,game.serialize_world().player)
	game.ui.action.emit("respawn",{})
	check("manual_respawn_uses_unmarked_map_anchor",game.player.global_position.is_equal_approx(game.player.spawn_transform.origin),game.player.position)
	# Load two maps before physics can resolve the first unmarked map's floor.
	game.ui.action.emit("load",{"path":path(SLOT_B)})
	game.ui.action.emit("load",{"path":path(SLOT_A)})
	check("consecutive_load_last_pose_immediate",pose_matches(a.player),game.serialize_world().player)
	await frames(24)
	check("stale_fallback_cannot_move_player_or_spawn",pose_matches(a.player,0.04) and game.player.spawn_transform.origin.distance_to(Vector3(0,0.25,9)) < 0.005,game.player.spawn_transform.origin)
	game.ui.action.emit("new_builtin",{})
	check("new_map_places_at_spawn",game.player.global_position.distance_to(Vector3(0,0.25,9)) < 0.005,game.player.global_position)
	game.ui.action.emit("load",{"path":path(SLOT_RIDER)})
	if check("saved_flight_immediate",game.flight.mounted() and game.flight.aircraft.airborne):
		var initial: Vector3 = game.flight.aircraft.position
		await frames(30)
		check("restored_flight_continues",game.flight.mounted() and game.player.position.distance_to(game.flight.aircraft.position) < 4 and game.flight.aircraft.position.distance_to(initial) > 0.5,game.player.position)
