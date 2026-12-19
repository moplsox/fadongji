extends RefCounted
## Some GLBs store the garment on a second copy of the body armature.
## Share the live pose (including late hand IK) without reparenting any meshes.
const Fit := preload("res://scripts/model_fit.gd")

static func _same_rig(model: Node3D, body: Skeleton3D, layer: Skeleton3D) -> bool:
	var count := body.get_bone_count()
	if count < 1 or layer.get_bone_count() != count: return false
	if not Fit.local_to_root(body,model).is_equal_approx(Fit.local_to_root(layer,model)): return false
	# Godot's glTF exporter can make node names unique by appending the
	# same number to every bone of a second armature (Hips2, Spine2, ...).
	var suffix := String(layer.get_bone_name(0)).trim_prefix(body.get_bone_name(0))
	if suffix != "" and not suffix.is_valid_int(): return false
	for i in count:
		if String(layer.get_bone_name(i)) != String(body.get_bone_name(i))+suffix: return false
		if body.get_bone_parent(i) != layer.get_bone_parent(i): return false
		if not body.get_bone_rest(i).is_equal_approx(layer.get_bone_rest(i)): return false
		if not body.get_bone_pose(i).is_equal_approx(layer.get_bone_pose(i)): return false
	return true

static func _palette(skin: Skin, body: Skeleton3D, layer: Skeleton3D) -> Skin:
	# Binds include the individual mesh's local offset. Keep all inverse
	# matrices, even when two meshes authored in different spaces overlap.
	var target := skin
	var mesh_frame := Transform3D.IDENTITY
	for i in skin.get_bind_count():
		var name := skin.get_bind_name(i)
		var index := layer.find_bone(name) if name != &"" else skin.get_bind_bone(i)
		if index < 0 or index >= layer.get_bone_count(): return null
		var frame := layer.get_bone_global_rest(index) * skin.get_bind_pose(i)
		if i == 0: mesh_frame = frame
		elif not frame.is_equal_approx(mesh_frame): return null
		if name != &"" and name != body.get_bone_name(index):
			if target == skin: target = skin.duplicate()
			target.set_bind_name(i,body.get_bone_name(index))
	return target

static func attach(model: Node3D, body: Skeleton3D) -> void:
	_attach_parts(model,body)
	var layers := {}
	for layer: Skeleton3D in model.find_children("*","Skeleton3D",true,false):
		if layer != body and _same_rig(model,body,layer): layers[layer] = {}
	if layers.is_empty(): return
	for node: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if not node.skin or not node.skin.get_bind_count() or node.skeleton.is_empty(): continue
		var layer := node.get_node_or_null(node.skeleton) as Skeleton3D
		if not layers.has(layer): continue
		var skins: Dictionary = layers[layer]
		if not skins.has(node.skin): skins[node.skin] = _palette(node.skin,body,layer)
		var target: Skin = skins[node.skin]
		if not target: continue
		node.skeleton = node.get_path_to(body)
		if target != node.skin: node.skin = target

# Samantha's GLB was assembled from separate FBXs. The head and hair have
# their own shortened chest chains, and the bracelet has a reduced body rig.
# Check anatomical anchors and actual layer meshes, never the source filename.
static func has_head_socket(sk: Skeleton3D) -> bool:
	var neck := sk.find_bone("neck")
	var root := sk.find_bone("neckRoot")
	var socket := sk.find_bone("headSocket")
	return neck >= 0 and root >= 0 and socket >= 0 and sk.get_bone_parent(neck)==root and sk.get_bone_parent(socket)==neck

static func _part_skin(src: Skin, layer: Skeleton3D, body: Skeleton3D, face: bool) -> Skin:
	var skin := Skin.new()
	for i in src.get_bind_count():
		var name := src.get_bind_name(i)
		var bone := layer.find_bone(name) if name != &"" else src.get_bind_bone(i)
		if bone < 0 or bone >= layer.get_bone_count(): return null
		name = layer.get_bone_name(bone)
		var target := body.find_bone(name)
		# Facial descendants have no independent tracks in the game. Let
		# them move with the skull. Morph targets remain on the source mesh.
		if face and target < 0: target = body.find_bone("neck")
		if target < 0: return null
		# headRoot and neck have distinct origins and bind axes. Changing
		# the joint index alone twists the face even in the neutral pose.
		var correction := body.get_bone_global_rest(target).affine_inverse() * layer.get_bone_global_rest(bone)
		skin.add_bind(target,correction * src.get_bind_pose(i))
	return skin

static func _attach_parts(model: Node3D, body: Skeleton3D) -> void:
	if not has_head_socket(body) or body.find_bone("lowerArm_right_Helper2")<0: return
	var frame := Fit.local_to_root(body,model)
	for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		var face := part.name in [&"SK_sam_towel_head_LOD0",&"SK_sam_towel_hair_LOD0"]
		if not face and part.name != &"SK_ps4_sam_towel_bracelet_LOD0": continue
		if not part.skin or part.skeleton.is_empty(): continue
		var layer := part.get_node_or_null(part.skeleton) as Skeleton3D
		if not layer or layer==body or not Fit.local_to_root(layer,model).is_equal_approx(frame): continue
		if face and layer.find_bone("headRoot")<0: continue
		var valid := true
		for label in (["neckRoot","chest","shoulder_right","shoulder_left"] if face else ["lowerArm_right_Helper2","wrist_right"]):
			var i := body.find_bone(label)
			var j := layer.find_bone(label)
			if i<0 or j<0 or body.get_bone_global_rest(i).origin.distance_to(layer.get_bone_global_rest(j).origin)>.0005:
				valid = false
				break
		if not valid: continue
		var skin := _part_skin(part.skin,layer,body,face)
		if skin:
			part.skeleton = part.get_path_to(body)
			part.skin = skin
