extends SceneTree
## Drive the actual game and file picker. Use a disposable XDG_DATA_HOME.
const SOURCE := "res://samples/models/tern_unrigged.glb"
const Fit = preload("res://scripts/model_fit.gd")
const Binder = preload("res://scripts/auto_rig.gd")
const Rig = preload("res://scripts/npc_rig.gd")
var checks := 0
var failures := 0
var capture := false
var game: Node

func _initialize() -> void:
	capture = "--capture" in OS.get_cmdline_user_args()
	run.call_deferred()

func check(label: String, condition: bool, detail = "") -> bool:
	checks += 1
	if not condition: failures += 1
	print("AUTORIG ", label," ",condition," ",detail)
	return condition

func finish() -> void:
	print("AUTORIG ",checks-failures,"/",checks)
	quit(int(failures > 0))

func snapshot(file: String) -> void:
	if not capture: return
	for frame in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("user://"+file+".jpg",0.94)

func inspect_skin(model: Node3D) -> void:
	var max_error := 0.0
	var count := 0
	var blended := 0
	var materials := {}
	var indexed := true
	for node: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if not node.visible: continue
		if not node.skin or node.skin.get_bind_count() != Binder.JOINTS.size():
			check("skin present",false,node.name)
			return
		for i in node.mesh.get_surface_count():
			var arrays := node.mesh.surface_get_arrays(i)
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			materials[node.mesh.surface_get_material(i)] = true
			for j in arrays[Mesh.ARRAY_VERTEX].size():
				count += 1
				var total := 0.0
				var highest := 0.0
				for k in 4:
					var slot: int = j*4+k
					indexed = indexed and bones[slot] >= 0 and bones[slot] < Binder.JOINTS.size()
					total += weights[slot]
					highest = maxf(highest,weights[slot])
				if highest < 0.99: blended += 1
				max_error = maxf(max_error,absf(total-1.0))
	check("skin indexed and normalised",indexed and count > 1000 and max_error < 0.0001,[count,max_error])
	check("soft links and original materials",blended > 240 and materials.size()==6,[blended,materials.size()])

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	game.ui.action.emit("new_builtin",{})
	for i in 8: await physics_frame
	var path := "user://pilot.glb"
	DirAccess.copy_absolute(SOURCE,path)
	game.ui.show_import("avatar")
	game.ui._dialog.hide()
	game.ui._dialog.file_selected.emit(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(path)
	var id: String = game.selected_asset
	if not check("file picker accepts unrigged pilot",game.assets.has_asset(id) and game.ui._library_role == "avatar"): return finish()
	var raw: Node3D = game.assets.make_visual(id)
	check("raw asset is still static",not game.assets.get_entry(id).rigged and not Rig.skeleton_of(raw))
	var original := PackedVector3Array()
	for node in raw.find_children("*","MeshInstance3D",true,false):
		original.append_array(Fit.vertices(node,raw))
	raw.free()
	var dressed: Node3D = game.assets.make_character(id)
	if not check("real generated skeleton",dressed != null and Rig.skeleton_of(dressed).get_bone_count()==15): return finish()
	root.add_child(dressed)
	dressed.hide()
	inspect_skin(dressed)
	var sk := Rig.skeleton_of(dressed)
	var visual := PackedVector3Array()
	for node in dressed.find_children("*","MeshInstance3D",true,false):
		visual.append_array(Fit.vertices(node,dressed))
	var offset := 0.0
	for i in mini(original.size(),visual.size()): offset = maxf(offset,original[i].distance_to(visual[i]))
	check("inverse binds preserve rest geometry",original.size() == visual.size() and offset < 0.0001,offset)
	sk.set_bone_pose_rotation(sk.find_bone("Arm.L"),Quaternion(Vector3.RIGHT,0.9))
	await process_frame
	var deformed := PackedVector3Array()
	for node in dressed.find_children("*","MeshInstance3D",true,false):
		deformed.append_array(Fit.vertices(node,dressed))
	var changed := 0
	var other := 0
	for i in visual.size():
		if deformed[i].distance_to(visual[i]) < 0.08: continue
		if visual[i].x > 0.22: changed += 1
		if visual[i].x < -0.01 or visual[i].y < 0.5: other += 1
	check("one arm deforms independently",changed>400 and other==0,[changed,other])
	dressed.free()
	game.ui.action.emit("rig_mapping",{"id":id})
	var editor = game.ui._page.find_child("AutoRig",true,false)
	if not check("calibration editor",editor != null): return finish()
	for i in 3: await process_frame
	editor._reset()
	await snapshot("auto_rig")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = editor._project(4)
	editor._input_point(click)
	var drag := InputEventMouseMotion.new()
	drag.position = click.position+Vector2(3,2)
	editor._input_point(drag)
	click.pressed = false
	editor._input_point(click)
	check("mirror drag",editor.selection.selected==4 and is_equal_approx(editor.joints[4].x,-editor.joints[7].x))
	editor._swap_view()
	var p: Vector3 = editor.joints[4]
	click.position = editor._project(4)
	click.pressed = true
	editor._input_point(click)
	drag.position = click.position + Vector2(2,0)
	editor._input_point(drag)
	var q: Vector3 = editor.joints[4]
	check("side view depth correction",q.z>p.z and is_equal_approx(q.x,p.x))
	editor.trial.pressed.emit()
	check("trial uses walking skin",editor.puppet != null and editor.puppet.slot=="walk")
	await snapshot("auto_rig_motion")
	editor._save()
	game.assets.configure()
	var reused: Node3D = game.assets.make_character(id)
	var updated: Vector3 = Rig.skeleton_of(reused).get_bone_global_rest(4).origin
	var bounds: AABB = game.assets.get_bounds(reused)
	check("calibration survives library reload",updated.distance_to(q*bounds.size.y+Binder.floor_center(bounds)) < 0.0001)
	reused.free()
	game.ui._place_button.pressed.emit()
	if not check("avatar selection",game.avatar.asset_id == id and game.avatar.rig.bones.has_all(Rig.Mapping.REQUIRED)): return finish()
	game.avatar.pose_combat(0.04,5.3,false,false,true)
	check("fps adapter",game.avatar.rig.slot=="run" and game.avatar.upper_action=="shoot" and game.avatar.basis.z.z < -0.99)
	check("npc from same asset",game.npcs.spawn_npc(id))
	if game.npcs.get_child_count() == 1:
		var npc = game.npcs.get_child(0)
		check("independent skeleton",npc.rig.skeleton != game.avatar.rig.skeleton)
	var stored: bool = game.save_world("auto_skin")
	check("save and restore actors",stored and game.load_world("user://saves/auto_skin.json") and game.avatar.asset_id == id and game.npcs.get_child_count()==1)
	var play: Dictionary = game.theater.presets()[0]
	for part in play.cast: part.model = id
	var ok: bool = game.theater.play(play)
	check("theater uses animated actors",ok and game.theater.actors.all(func(a):return a.animated))
	if ok: game.theater.stop()
	check("bat remains a prop",game.assets.import_glb("res://samples/models/naotas_bat_from_flcl_pbr.glb","prop","",true).is_empty())
	for i in 2: await process_frame
	finish()
