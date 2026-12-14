extends SceneTree
## Exercise the motion picker and sample the moving NPCs in the test yard.
var checks := []
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check_result(label: String, passed: bool, details: Dictionary) -> void:
	checks.append({"check": label, "passed": passed, "details": details})
	if not passed: failures += 1
	print("MOTION_PACK ", label, " ", passed, " ", details)

func select_motion(game: Node, id: String, slot: String, filename: String) -> void:
	var path := ProjectSettings.globalize_path("res://samples/motions/" + filename + ".glb")
	game.ui.show_library(game.library_entries(), "npc", id)
	game.ui._show_motion_import(slot)
	game.ui._dialog.hide()
	game.ui._dialog.file_selected.emit(path)

func joint_position(actor: Node3D, role: String) -> Vector3:
	var skeleton: Skeleton3D = actor.rig.skeleton
	var pose := skeleton.get_bone_global_pose(actor.rig.bones[role])
	return actor.to_local(skeleton.to_global(pose.origin))

func check_patrol(game: Node, actor: CharacterBody3D, label: String) -> void:
	for role in ["hand_l", "hand_r", "arm_l", "arm_r", "knee_l", "knee_r"]:
		if not actor.rig.bones.has(role):
			check_result(label, false, {"missing_joint": role})
			return
	game.ui.show_game()
	actor.global_position = Vector3(-8, 0.04, 7)
	actor.velocity = Vector3.ZERO
	actor.wander = actor.position + Vector3.RIGHT * 5
	actor.change_in = 10
	for frame in 32: await physics_frame # Settle onto the floor and blend into the walk.
	var start := actor.position
	var min_l := INF
	var max_l := -INF
	var min_r := INF
	var max_r := -INF
	var min_drop := INF
	var max_spread := 0.0
	var left_step := false
	var right_step := false
	var walking_frames := 0
	var frames := ceili(actor.rig.clips.get_animation("walk").length * Engine.physics_ticks_per_second) + 2
	for frame in frames:
		await physics_frame
		if actor.rig.slot != "walk" or not actor.is_on_floor(): continue
		walking_frames += 1
		# Character-local metres exclude forward travel and heading changes.
		var left := joint_position(actor, "hand_l")
		var right := joint_position(actor, "hand_r")
		var offset_l := left - joint_position(actor, "arm_l")
		var offset_r := right - joint_position(actor, "arm_r")
		min_drop = minf(min_drop, minf(-offset_l.y, -offset_r.y))
		max_spread = maxf(max_spread, maxf(absf(offset_l.x), absf(offset_r.x)))
		min_l = minf(min_l, left.z)
		max_l = maxf(max_l, left.z)
		min_r = minf(min_r, right.z)
		max_r = maxf(max_r, right.z)
		var knee_lead := joint_position(actor, "knee_l").z - joint_position(actor, "knee_r").z
		var hand_lead := left.z - right.z
		left_step = left_step or (knee_lead > 0.09 and hand_lead < -0.13)
		right_step = right_step or (knee_lead < -0.09 and hand_lead > 0.13)
	var travel := actor.position.distance_to(start)
	var passed := walking_frames == frames and travel > 0.65 and left_step and right_step
	passed = passed and max_l-min_l > 0.22 and max_r-min_r > 0.22 and min_drop > 0.22 and max_spread > 0.095 and max_spread < 0.21
	check_result(label, passed, {"walk_frames": walking_frames, "travel_m": travel,
		"left_wrist_range_m": max_l-min_l, "right_wrist_range_m": max_r-min_r,
		"minimum_wrist_below_shoulder_m": min_drop, "maximum_wrist_sideways_from_shoulder_m": max_spread,
		"left_step_opposite_hand": left_step, "right_step_opposite_hand": right_step})

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var game := current_scene
	game.ui.action.emit("new_builtin", {})
	for frame in 12: await physics_frame
	for character in ["gawr_gura", "pomni-no-labels"]:
		var source := ProjectSettings.globalize_path("res://samples/models/" + character + ".glb")
		game.ui.show_import("npc")
		game.ui._dialog.hide()
		game.ui._dialog.file_selected.emit(source)
		var id: String = game.selected_asset
		game.ui.show_library(game.library_entries(), "npc", id)
		game.ui._place_button.pressed.emit()
		var ok: bool = not id.is_empty() and game.npcs.get_child_count() == 1
		check_result("spawn " + character, ok, {})
		if not ok: continue
		var actor: CharacterBody3D = game.npcs.get_child(0)
		var rig = actor.rig
		await check_patrol(game, actor, character + " / default patrol")
		select_motion(game, id, "idle", "idle_wave")
		var idle: Animation = rig.clips.get_animation("idle")
		var elbow: int = rig.bones.get("elbow_r", -1)
		var rotation_change := 0.0
		if elbow >= 0:
			rig.player.stop()
			rig.player.play("idle")
			rig.player.seek(0.0, true)
			var first: Quaternion = rig.skeleton.get_bone_pose_rotation(elbow)
			for sample in range(1, 12):
				rig.player.seek(idle.length * sample / 12.0, true)
				rotation_change = maxf(rotation_change, first.angle_to(rig.skeleton.get_bone_pose_rotation(elbow)))
		var wave_ok := idle.get_track_count() == 5 and rotation_change > 0.25
		check_result(character + " / idle_wave", wave_ok and FileAccess.file_exists(rig.motion_path(id, "idle")),
			{"elbow_rotation_radians": rotation_change, "tracks": idle.get_track_count()})
		select_motion(game, id, "walk", "walk_brisk")
		var brisk: Animation = rig.clips.get_animation("walk")
		var imported := is_equal_approx(brisk.length, 0.8) and brisk.get_track_count() >= 9
		check_result(character + " / walk_brisk imported", imported and FileAccess.file_exists(rig.motion_path(id, "walk")),
			{"length": brisk.length, "tracks": brisk.get_track_count()})
		await check_patrol(game, actor, character + " / brisk patrol")
		game.npcs.clear_all()
	var output := FileAccess.open("res://evidence/motion_pack.json", FileAccess.WRITE)
	if output: output.store_string(JSON.stringify({"engine": Engine.get_version_info().string, "checks": checks, "failures": failures}, "\t"))
	quit(int(failures > 0))
