extends SceneTree
## A renamed upper arm must be recoverable through the same UI as any imported GLB.
const Rig := preload("res://scripts/npc_rig.gd")
const Mapping := preload("res://scripts/rig_mapping.gd")
var checks := {}
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(label: String, ok: bool) -> bool:
	checks[label] = ok
	if not ok: failed += 1
	print("RIG_MAPPING ",label," ",ok)
	return ok

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var game := current_scene
	var reference := Skeleton3D.new()
	for bone in ["J_Bip_L_UpperArm", "J_Bip_R_LowerArm", "CC_Base_L_Hand", "Bip001 R Calf", "mixamorig1LeftUpLeg"]:
		reference.add_bone(bone)
	var names := Rig.identify(reference)
	check("common_humanoid_prefixes", names.has_all(["arm_l","elbow_r","hand_l","knee_r","leg_l"]))
	reference.free()
	game.ui.action.emit("new_builtin", {})
	for frame in 8: await physics_frame
	var bytes := FileAccess.get_file_as_bytes("res://samples/models/pomni-no-labels.glb")
	var end := bytes.decode_u32(12) + 20
	var header := bytes.slice(20, end).get_string_from_utf8().replace("Arm.L_22", "WingX_22").to_utf8_buffer()
	if not check("fixture_has_same_size", header.size() == end - 20): return finish()
	var path := "user://unknown_arm.glb"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes.slice(0, 20))
	file.store_buffer(header)
	file.store_buffer(bytes.slice(end))
	file.close()
	game.ui.show_import("avatar")
	game.ui._dialog.hide()
	game.ui._dialog.file_selected.emit(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(path)
	var id: String = game.selected_asset
	if not check("character_import", game.ui._library_role == "avatar" and game.assets.has_asset(id)): return finish()
	game.ui.action.emit("rig_mapping", {"id":id})
	var editor = game.ui._page.get_node("RigMapping")
	if not check("one_unmapped_arm", not editor.joints.has("arm_l")): return finish()
	if "--capture" in OS.get_cmdline_user_args():
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg("/tmp/fw04_rig_mapping.jpg", 0.94)
	editor._pick_role("arm_l")
	editor._filter("WingX")
	if not check("find_custom_name", editor.bones.item_count == 1): return finish()
	editor.bones.select(0)
	editor.bones.item_selected.emit(0)
	editor.bind_button.pressed.emit()
	var sk: Skeleton3D = editor.skeleton
	var assigned: Dictionary = editor.joints
	if not check("complete_manual_pairing", Mapping.validate(sk,assigned).is_empty()): return finish()
	var invalid := assigned.duplicate()
	invalid.hand_l = invalid.hand_r
	check("reject_reused_joint", not Mapping.save(sk,id,invalid).is_empty())
	invalid = assigned.duplicate()
	invalid.hand_l = assigned.hand_r
	invalid.hand_r = assigned.hand_l
	check("reject_crossed_arm_chains", not Mapping.save(sk,id,invalid).is_empty())
	editor._save()
	check("saved_and_returned", FileAccess.file_exists(Mapping.path_for(id)) and game.ui._library_role == "avatar" and game.selected_asset == id)
	game.ui.action.emit("rig_mapping", {"id":id})
	editor = game.ui._page.get_node("RigMapping")
	check("reopened_custom_pairing", editor.joints.get("arm_l", -1) == assigned.arm_l)
	editor._back()
	game.ui._place_button.pressed.emit()
	check("third_person_uses_pairing", game.avatar.asset_id == id and game.avatar.rig.bones.arm_l == assigned.arm_l)
	var npc_ok: bool = game.npcs.spawn_npc(id)
	check("npc_uses_pairing", npc_ok and game.npcs.get_child(0).rig.bones.arm_l == assigned.arm_l)
	var play: Dictionary = game.theater.presets()[0]
	play.cast[0].model = id
	var play_ok: bool = game.theater.play(play)
	check("theater_uses_pairing", play_ok and game.theater.actors[0].rig.bones.arm_l == assigned.arm_l)
	game.theater.stop()
	check("reset_and_auto_detect", Mapping.reset(id).is_empty() and not Rig.identify(game.avatar.rig.skeleton, id).has("arm_l"))
	await process_frame
	await process_frame
	finish()

func finish() -> void:
	var output := FileAccess.open("res://evidence/rig_mapping.json", FileAccess.WRITE)
	output.store_string(JSON.stringify({"checks":checks, "failures":failed}, "\t"))
	output.close()
	quit(int(failed > 0))
