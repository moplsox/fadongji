extends RefCounted
## Store bone names rather than transient indices. A re-export may reorder the bones.

const ROOT := "user://rig_mappings"
const ROLES := {
	"arm_l":"左上臂", "elbow_l":"左前臂", "hand_l":"左手腕",
	"arm_r":"右上臂", "elbow_r":"右前臂", "hand_r":"右手腕",
	"leg_l":"左大腿", "knee_l":"左小腿", "leg_r":"右大腿", "knee_r":"右小腿",
	"foot_l":"左脚踝", "foot_r":"右脚踝", "spine":"脊柱", "head":"头部",
}
const REQUIRED := ["arm_l","arm_r","elbow_l","elbow_r","hand_l","hand_r","leg_l","leg_r","knee_l","knee_r"]
const CHAINS := [["arm_l","elbow_l","hand_l"], ["arm_r","elbow_r","hand_r"],
	["leg_l","knee_l","foot_l"], ["leg_r","knee_r","foot_r"]]

static func path_for(id: String) -> String:
	return ROOT.path_join(id.sha256_text() + ".json")

static func validate(sk: Skeleton3D, roles: Dictionary) -> String:
	var used := {}
	for key in ROLES:
		if not roles.has(key):
			if key in REQUIRED: return "请指定" + ROLES[key] + "。"
			continue
		var index: int = roles[key]
		if index < 0 or index >= sk.get_bone_count(): return ROLES[key] + "的骨骼已失效。"
		if used.has(index): return "%s和%s使用了同一根骨骼。" % [ROLES[key], ROLES[used[index]]]
		used[index] = key
	for chain in CHAINS:
		for i in range(1, chain.size()):
			if not roles.has(chain[i]): continue
			var child: int = roles[chain[i]]
			var ancestor: int = roles[chain[i-1]]
			var parent := sk.get_bone_parent(child)
			while parent >= 0 and parent != ancestor:
				parent = sk.get_bone_parent(parent)
			if parent < 0:
				return "%s应位于%s下方的骨骼链中。" % [ROLES[chain[i]], ROLES[chain[i-1]]]
			var length := sk.get_bone_global_pose(child).origin.distance_to(sk.get_bone_global_pose(ancestor).origin)
			if length < 0.000001: return "%s与%s重合，请换一根骨骼。" % [ROLES[chain[i]], ROLES[chain[i-1]]]
	var shoulders := sk.get_bone_global_pose(roles.arm_l).origin - sk.get_bone_global_pose(roles.arm_r).origin
	var hips := sk.get_bone_global_pose(roles.leg_l).origin - sk.get_bone_global_pose(roles.leg_r).origin
	if shoulders.dot(hips) < 0.0: return "肩膀和髋部的左右方向相反，请检查左右侧。"
	return ""

static func resolve(sk: Skeleton3D, id: String, automatic: Dictionary) -> Dictionary:
	if not sk or id.is_empty(): return automatic
	var path := path_for(id)
	if not FileAccess.file_exists(path): return automatic
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or data.get("version") != 1 or not data.get("joints") is Dictionary:
		return automatic
	var chosen := {}
	for key in ROLES:
		if data.joints.get(key) is String: chosen[key] = sk.find_bone(data.joints[key])
	if not validate(sk, chosen).is_empty(): return automatic
	# Preserve auto-detected finger tracks for the supplied rig.
	for key in automatic:
		if not ROLES.has(key) and not automatic[key] in chosen.values(): chosen[key] = automatic[key]
	return chosen

static func save(sk: Skeleton3D, id: String, roles: Dictionary) -> String:
	var error := validate(sk, roles)
	if not error.is_empty(): return error
	if DirAccess.make_dir_recursive_absolute(ROOT) != OK: return "无法创建骨骼设置目录。"
	var path := path_for(id)
	var pending := path + ".pending"
	var names := {}
	for key in ROLES:
		if roles.has(key): names[key] = sk.get_bone_name(roles[key])
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if not file: return "无法写入骨骼设置。"
	file.store_string(JSON.stringify({"version":1, "joints":names}, "\t"))
	file.flush()
	var written := file.get_error() == OK
	file.close()
	if not written or DirAccess.rename_absolute(pending, path) != OK:
		DirAccess.remove_absolute(pending)
		return "保存失败，原设置已保留。"
	return ""

static func reset(id: String) -> String:
	var path := path_for(id)
	if FileAccess.file_exists(path) and DirAccess.remove_absolute(path) != OK: return "无法清除骨骼设置。"
	return ""
