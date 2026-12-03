extends SceneTree
## Select the shipped motion files in the game's NPC motion picker.
var checks := []
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check_result(label: String, passed: bool, details: Dictionary) -> void:
	checks.append({"check":label,"passed":passed,"details":details})
	if not passed: failures += 1
	print("MOTION_PACK ",label," ",passed," ",details)

func run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.start_builtin()
	game.ui.show_game()
	for i in 8: await physics_frame
	for character in ["gawr_gura", "pomni-no-labels"]:
		var source: String = ProjectSettings.globalize_path("res://samples/models/"+character+".glb")
		var id: String = game.import_asset(source,"npc")
		var ok: bool = not id.is_empty() and game.npcs.spawn_npc(id)
		check_result("spawn "+character,ok,{})
		if not ok: continue
		var rig = game.npcs.get_child(0).rig
		for item in [["idle","idle_wave","elbow_r",5],["walk","walk_brisk","leg_l",7]]:
			var slot: String = item[0]
			var file: String = item[1]
			var bone: int = rig.bones.get(item[2],-1)
			var path := ProjectSettings.globalize_path("res://samples/motions/"+file+".glb")
			game.ui.show_library(game.library_entries(), "npc", id)
			game.ui._show_motion_import(slot)
			game.ui._dialog.hide()
			game.ui._dialog.file_selected.emit(path)
			var clip: Animation = rig.clips.get_animation(slot)
			var rotation_change := 0.0
			if bone >= 0:
				rig.player.stop()
				rig.player.play(slot)
				rig.player.seek(0.0,true)
				var start: Quaternion = rig.skeleton.get_bone_pose_rotation(bone)
				for sample in range(1,12):
					rig.player.seek(clip.length*sample/12.0,true)
					rotation_change = maxf(rotation_change,start.angle_to(rig.skeleton.get_bone_pose_rotation(bone)))
			var expected: int = item[3]
			var passed := clip.get_track_count()==expected and rotation_change>0.25 and FileAccess.file_exists(rig.motion_path(id,slot))
			check_result(character+" / "+file,passed,{"bone":item[2],"rotation_change_radians":rotation_change,"tracks":clip.get_track_count()})
		game.npcs.clear_all()
	var output := FileAccess.open("res://evidence/motion_pack.json",FileAccess.WRITE)
	if output: output.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"checks":checks,"failures":failures},"\t"))
	quit(int(failures>0))
