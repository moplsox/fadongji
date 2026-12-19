extends SceneTree
## Run in an isolated profile. Optional arguments after -- are the external
## Osaka source and/or its already skinned GLB. Tern runs without either.
const Binder := preload("res://scripts/auto_rig.gd")
const Fit := preload("res://scripts/model_fit.gd")
const Rig := preload("res://scripts/npc_rig.gd")
var game: Node
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	if not ok:
		failures += 1
		printerr("FAIL ",label)
	return ok

func _wear(path: String) -> bool:
	game.ui.show_import("avatar")
	game.ui._dialog.hide()
	game.ui._dialog.file_selected.emit(ProjectSettings.globalize_path(path))
	var id: String = game.selected_asset
	if not check(game.assets.has_asset(id) and game.assets.get_entry(id).sha256==FileAccess.get_sha256(path),"import "+path): return false
	game.ui._place_button.pressed.emit()
	return check(game.avatar.asset_id==id and game.avatar.rig!=null,"wear "+id)

func _seam() -> void:
	# Probe a split UV seam with two near-coincident vertices, one on each
	# side of the midline. They must move together even at maximum stride.
	var rig: Node3D = game.avatar.rig
	var sk: Skeleton3D = rig.skeleton
	var box: AABB = rig.get_node("Visual").get_meta("preview_bounds")
	var origin := Binder.floor_center(box)
	var joints := PackedVector3Array()
	for i in sk.get_bone_count():
		joints.append((sk.get_bone_global_rest(i).origin-origin)/box.size.y)
	var y := joints[rig.bones.leg_l].y-.1
	var seam := PackedVector3Array([Vector3(.000001,y,0),Vector3(-.000001,y,0)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	Binder._weights(seam,joints,arrays)
	rig.play_state("run",true)
	var gap := 0.0
	var stride := 0.0
	for frame in 80:
		rig.player.advance(Rig.LENGTHS.run/80.)
		var posed := PackedVector3Array()
		for j in 2:
			var rest := seam[j]*box.size.y+origin
			var point := Vector3.ZERO
			for k in 4:
				var bone: int = arrays[Mesh.ARRAY_BONES][4*j+k]
				var pose := sk.get_bone_global_pose(bone)*sk.get_bone_global_rest(bone).affine_inverse()
				point += (pose*rest)*arrays[Mesh.ARRAY_WEIGHTS][4*j+k]
			posed.append(point)
		gap = maxf(gap,posed[0].distance_to(posed[1]))
		stride = maxf(stride,absf(game.avatar._joint("foot_l").z-game.avatar._joint("foot_r").z))
	check(stride>.2 and gap<.0001,"Tern seam in motion")
	print("Tern seam (m) ",gap," stride (m) ",stride)

func _face(rig: Node3D) -> void:
	var sk: Skeleton3D = rig.skeleton
	var meshes := rig.find_children("*","MeshInstance3D",true,false)
	if not check(meshes.size()==1 and rig.bones.has("head"),"Osaka mesh and skull"): return
	var mesh: MeshInstance3D = meshes[0]
	var uvs: PackedVector2Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var eyes := PackedInt32Array()
	var hair := PackedInt32Array()
	# Select actual atlas islands so that a correctly rotated joint with
	# a backwards mesh cannot pass. Test the low hair tips near the arms too.
	for i in uvs.size():
		var uv := uvs[i]
		if uv.x>.53 and uv.x<.61 and ((uv.y>.29 and uv.y<.40) or (uv.y>.72 and uv.y<.84)): eyes.append(i)
		if uv.distance_squared_to(Vector2(.86836,.91992))<.000001: hair.append(i)
	if not check(eyes.size()==16 and hair.size()==85,"atlas eyes=%d hair=%d"%[eyes.size(),hair.size()]): return
	var reference := PackedVector3Array()
	var drift := 0.0
	var forward := INF
	for state in ["idle","walk","run"]:
		rig.play_state(state,true)
		for frame in 24:
			rig.player.advance(Rig.LENGTHS[state]/24.)
			var points := Fit.vertices(mesh,rig)
			var head := Fit.local_to_root(sk,rig)*sk.get_bone_global_pose(rig.bones.head)
			var eye_center := Vector3.ZERO
			for i in eyes: eye_center += points[i]
			forward = minf(forward,(eye_center/eyes.size()-head.origin).z)
			var relative := head.affine_inverse()*points
			if reference.is_empty(): reference = relative
			for i in hair:
				drift = maxf(drift,head.basis.get_scale().x*relative[i].distance_to(reference[i]))
	check(forward>.05 and drift<.0001,"Osaka eyes in front and hair locked to head")
	print("Osaka min eye offset (m) ",forward," hair drift (m) ",drift)

func _osaka(path: String) -> void:
	if not _wear(path): return
	var id: String = game.avatar.asset_id
	_face(game.avatar.rig)
	if game.assets.get_entry(id).rigged: return
	if not check(game.assets.set_orientation(id,Vector3i(0,2,0)) and game.avatar.set_model(id),"manual 180-degree correction"): return
	_face(game.avatar.rig)
	check(game.assets.set_orientation(id,Vector3i.ZERO),"restore orientation")
	if check(game.npcs.spawn_npc(id),"Osaka NPC"):
		_face(game.npcs.get_child(0).rig)

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	game = current_scene
	game.ui.action.emit("new_builtin",{})
	for i in 4: await physics_frame
	if _wear("res://samples/models/tern_unrigged.glb"): _seam()
	for path in OS.get_cmdline_user_args(): _osaka(path)
	print("CHARACTER_FIT failures=",failures)
	quit(int(failures>0))
