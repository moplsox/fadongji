extends SceneTree
## Optional real-asset regression. Pass the external file after -- and run in a
## disposable profile. Only vertex positions shared across the neck seam count.
const Rig := preload("res://scripts/npc_rig.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> bool:
	if not ok:
		printerr("FAIL ",label)
		failures += 1
	return ok

func _surface(node: MeshInstance3D, label: String) -> Array:
	for i in node.mesh.get_surface_count():
		if label in node.mesh.surface_get_material(i).resource_name:
			return node.mesh.surface_get_arrays(i)
	return []

func _sample(skin: Skin, sk: Skeleton3D, arrays: Array, index: int) -> Array:
	var terms := []
	var stride: int = arrays[Mesh.ARRAY_BONES].size() / arrays[Mesh.ARRAY_VERTEX].size()
	for k in stride:
		var w: float = arrays[Mesh.ARRAY_WEIGHTS][index*stride+k]
		if w<=0: continue
		var bind: int = arrays[Mesh.ARRAY_BONES][index*stride+k]
		var name := skin.get_bind_name(bind)
		var bone := sk.find_bone(name) if name != &"" else skin.get_bind_bone(bind)
		terms.append([bone,skin.get_bind_pose(bind)*arrays[Mesh.ARRAY_VERTEX][index],w])
	return terms

func _pose(sk: Skeleton3D, terms: Array, rest := false) -> Vector3:
	var pos := Vector3.ZERO
	var total := 0.0
	for item in terms:
		var mat := sk.get_bone_global_rest(item[0]) if rest else sk.get_bone_global_pose(item[0])
		pos += (mat*item[1])*item[2]
		total += item[2]
	return pos/total

func _measure(avatar: Node) -> void:
	var rig: Node3D = avatar.rig
	var sk: Skeleton3D = rig.skeleton
	var body: MeshInstance3D
	var face: MeshInstance3D
	var meshes := rig.find_children("*","MeshInstance3D",true,false)
	for part: MeshInstance3D in meshes:
		check(part.get_node_or_null(part.skeleton)==sk,"shared driver "+str(part.name))
		if part.name == &"SK_ps4_sam_towel_LOD0": body = part
		if part.name == &"SK_sam_towel_head_LOD0": face = part
	if not check(meshes.size()==4 and body!=null and face!=null,"find body, head, hair and bracelet"): return
	check(face.mesh.get_blend_shape_count()==19,"expressions retained")
	var torso := _surface(body,"sam_top_body")
	var head := _surface(face,"head_sam_01")
	if not check(not torso.is_empty() and not head.is_empty(),"skin surfaces"): return
	var pairs := []
	var upper := PackedInt32Array()
	for i in torso[Mesh.ARRAY_VERTEX].size():
		if torso[Mesh.ARRAY_VERTEX][i].y>1.46: upper.append(i)
	for i in head[Mesh.ARRAY_VERTEX].size():
		var point: Vector3 = head[Mesh.ARRAY_VERTEX][i]
		if point.y>1.53: continue
		for j in upper:
			if point.distance_squared_to(torso[Mesh.ARRAY_VERTEX][j])<1e-10:
				pairs.append([_sample(face.skin,sk,head,i),_sample(body.skin,sk,torso,j)])
				break
	if not check(pairs.size()>=40,"paired seam vertices (%d)"%pairs.size()): return
	var peak := 0.0
	var static_control := 0.0
	var scale_factor := (rig.global_basis.inverse()*sk.global_basis).x.length()
	for state in ["run","walk","jump","crouch_walk","punch"]:
		rig.play_state(state,true)
		for i in 60:
			rig.player.advance(Rig.LENGTHS[state]/60.0)
			if i%5==0: avatar._reach("r",Vector3(-.15,1.1,.35))
			for pair in pairs:
				var p := _pose(sk,pair[1])
				peak = maxf(peak,p.distance_to(_pose(sk,pair[0])) * scale_factor)
				static_control = maxf(static_control,p.distance_to(_pose(sk,pair[0],true)) * scale_factor)
		print("SAMANTHA ",state," cumulative max gap (m) ",peak," static head control (m) ",static_control)
	check(static_control>.03,"control must move relative to static head")
	check(peak<.0001,"max seam opening below 0.1 mm")
	print("SAMANTHA pairs=",pairs.size()," frames=300 errors=",failures)

func run() -> void:
	if OS.get_cmdline_user_args().is_empty():
		printerr("Pass a local Samantha.glb path after --")
		quit(2)
		return
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var game := current_scene
	game.ui.action.emit("new_builtin",{})
	for i in 4: await physics_frame
	game.ui.show_import("avatar")
	game.ui._dialog.hide()
	game.ui._dialog.file_selected.emit(OS.get_cmdline_user_args()[0])
	game.ui._place_button.pressed.emit()
	if check(game.avatar.rig!=null and game.avatar.asset_id==game.selected_asset,"file picker and character switch"):
		_measure(game.avatar)
	quit(int(failures>0))
