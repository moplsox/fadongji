extends Node3D
## Builds four authored clips against the actual skeleton, retaining its bind axes.
## Imported motion clips use the same AnimationPlayer as the built-in clips.

const BRISK_SHA256 := "b5f7cd28458eed92e9ee0d2125edae2166aa1cd2005ff58a03f2c6758d2ac462"
const SLOTS := ["idle","walk","attack","hit"]
const GURA_JOINTS := {"spine":"_07","head":"_011","arm_l":"_0115","arm_r":"_087","elbow_l":"_0117","elbow_r":"_089","hand_r":"_091","hand_l":"_0119","leg_l":"_0202","leg_r":"_0206","knee_l":"_0184","knee_r":"_0207",
	"finger_index":"_094","finger_index_mid":"_095","finger_middle":"_098","finger_middle_mid":"_099",
	"finger_ring":"_0102","finger_ring_mid":"_0103","finger_pinky":"_0106","finger_pinky_mid":"_0107","thumb":"_0111"}
const BONE_NAMES := {
	"spine":["spine","chest","upperchest"], "head":["head"],
	"arm_l":["arml","leftarm","leftupperarm","upperarml"],"arm_r":["armr","rightarm","rightupperarm","upperarmr"],
	"elbow_l":["forearml","leftforearm","leftlowerarm","lowerarml"],"elbow_r":["forearmr","rightforearm","rightlowerarm","lowerarmr"],
	"hand_r":["handr","righthand","wristr"],"hand_l":["handl","lefthand","wristl"],"leg_l":["legl","leftupleg","leftupperleg","thighl"],
	"leg_r":["legr","rightupleg","rightupperleg","thighr"],"knee_l":["kneel","leftleg","leftlowerleg","shinl","calfl"],
	"knee_r":["kneer","rightleg","rightlowerleg","shinr","calfr"]
}
const LENGTHS := {"idle":2.4,"walk":1.10,"attack":0.68,"hit":0.32,"punch":0.52}
# One cycle, in character-local degrees. x = sagittal, y = twist, z = lateral.
const CLIPS := {
	"idle":{"spine":[Vector3(-1,0,0),Vector3(2,0,0),Vector3(-1,0,0)],"head":[Vector3(0,-3,0),Vector3(0,3,0),Vector3(0,-3,0)]},
	"walk":{"leg_l":[Vector3(-23,0,0),Vector3(24,0,0),Vector3(-23,0,0)],"leg_r":[Vector3(24,0,0),Vector3(-23,0,0),Vector3(24,0,0)],"knee_l":[Vector3(20,0,0),Vector3(3,0,0),Vector3(20,0,0)],"knee_r":[Vector3(3,0,0),Vector3(20,0,0),Vector3(3,0,0)],"arm_l":[Vector3(15,0,0),Vector3(-13,0,0),Vector3(15,0,0)],"arm_r":[Vector3(-13,0,0),Vector3(15,0,0),Vector3(-13,0,0)],"spine":[Vector3(0,-5,1),Vector3(0,5,-1),Vector3(0,-5,1)]},
	"attack":{"spine":[Vector3.ZERO,Vector3(-6,-18,1),Vector3(12,24,-3),Vector3.ZERO],"arm_r":[Vector3.ZERO,Vector3(-50,-32,-18),Vector3(22,56,14),Vector3.ZERO],"elbow_r":[Vector3.ZERO,Vector3(-12,-12,-9),Vector3(15,24,2),Vector3.ZERO],"head":[Vector3.ZERO,Vector3(0,7,0),Vector3(-4,-11,0),Vector3.ZERO]},
	# Right fist advances along the character's +Z axis, then returns to the guard.
	"punch":{"arm_r":[Vector3.ZERO,Vector3(-8,24,-23),Vector3(-15,79,-32),Vector3(-8,25,-22),Vector3.ZERO],"elbow_r":[Vector3.ZERO,Vector3(-25,45,0),Vector3(5,-8,0),Vector3(-22,39,0),Vector3.ZERO],"spine":[Vector3.ZERO,Vector3(1,-10,0),Vector3(7,12,0),Vector3(1,4,0),Vector3.ZERO],"arm_l":[Vector3.ZERO,Vector3(-10,-20,12),Vector3(-15,-20,16),Vector3(-5,-12,7),Vector3.ZERO]},
	"hit":{"spine":[Vector3.ZERO,Vector3(-15,8,7),Vector3.ZERO],"head":[Vector3.ZERO,Vector3(-8,-4,0),Vector3.ZERO]}
}
var skeleton: Skeleton3D
var bones := {}
var rest_rotation := {}
var parent_frames := {}
var reference_points := {}
var player := AnimationPlayer.new()
var clips := AnimationLibrary.new()
var slot := ""

static func skeleton_of(model: Node3D) -> Skeleton3D:
	var best: Skeleton3D
	for sk: Skeleton3D in model.find_children("*","Skeleton3D",true,false):
		if best == null or sk.get_bone_count() > best.get_bone_count(): best = sk
	return best

static func plain_bone(raw: String) -> String:
	var name_part := raw.to_lower().get_slice(":",raw.count(":")).replace("mixamorig","")
	var last := name_part.rfind("_")
	if last > 0 and name_part.substr(last+1).is_valid_int(): name_part = name_part.left(last)
	return name_part.replace(".","").replace("_","").replace("-","").replace(" ","")

static func identify(sk: Skeleton3D) -> Dictionary:
	var mapped := {}
	if sk == null: return mapped
	var gura := sk.get_bone_count() == 296 and str(sk.get_bone_name(1)).ends_with("_04") and str(sk.get_bone_name(272)).ends_with("_0202")
	for i in sk.get_bone_count():
		var bone := str(sk.get_bone_name(i))
		if gura:
			for key in GURA_JOINTS:
				if bone.ends_with(GURA_JOINTS[key]): mapped[key] = i
		else:
			var plain := plain_bone(bone)
			for key in BONE_NAMES:
				if not mapped.has(key) and plain in BONE_NAMES[key]: mapped[key] = i
	return mapped

func build(model: Node3D, asset_id: String, use_fists := false) -> bool:
	skeleton = skeleton_of(model)
	if not skeleton: return false
	bones = identify(skeleton)
	for old: AnimationPlayer in model.find_children("*","AnimationPlayer",true,false):
		old.stop()
		old.active = false
	add_child(player)
	player.root_node = ".."
	player.add_animation_library("",clips)
	var sk_to_rig := global_basis.inverse() * skeleton.global_basis
	for i in skeleton.get_bone_count():
		reference_points[i] = to_local(skeleton.to_global(skeleton.get_bone_global_pose(i).origin))
		rest_rotation[i] = skeleton.get_bone_pose_rotation(i)
		var frame := sk_to_rig
		var parent := skeleton.get_bone_parent(i)
		if parent >= 0: frame = frame * skeleton.get_bone_global_pose(parent).basis
		parent_frames[i] = frame.orthonormalized().get_rotation_quaternion()
	for state in SLOTS:
		var anim: Animation = null
		var path := motion_path(asset_id,state)
		if FileAccess.file_exists(path):
			anim = ResourceLoader.load(path,"Animation",ResourceLoader.CACHE_MODE_IGNORE) as Animation
			if state == "walk": anim = preload("res://scripts/walk_clip_upgrade.gd").upgrade(self,anim,path)
		if anim == null: anim = _animation(state)
		clips.add_animation(state,anim)
	if use_fists: clips.add_animation("punch",_animation("punch"))
	play_state("idle")
	return true

func track_path(index: int) -> NodePath:
	return NodePath(str(get_path_to(skeleton))+":"+str(skeleton.get_bone_name(index)))

func _animation(state: String) -> Animation:
	var anim := Animation.new()
	anim.length = LENGTHS[state]
	anim.loop_mode = Animation.LOOP_LINEAR if state in ["idle","walk"] else Animation.LOOP_NONE
	for key in bones:
		if key in ["hand_r","hand_l"]: continue
		var i: int = bones[key]
		var track := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track,track_path(i))
		if state == "walk" and key in ["arm_l","arm_r","elbow_l","elbow_r"]:
			if _add_walk_arm(anim,track,key): continue
		var keys: Array = CLIPS[state].get(key,[Vector3.ZERO,Vector3.ZERO])
		if state == "punch" and str(key).begins_with("finger_"):
			keys = [Vector3.ZERO,Vector3(0,0,52),Vector3(0,0,63),Vector3(0,0,47),Vector3.ZERO]
		elif state == "punch" and key == "thumb":
			keys = [Vector3.ZERO,Vector3(-18,8,13),Vector3(-20,8,14),Vector3(-14,5,9),Vector3.ZERO]
		for k in keys.size():
			var angles: Vector3 = keys[k]
			var delta_q := Basis.from_euler(angles * PI / 180).get_rotation_quaternion()
			var parent_q: Quaternion = parent_frames[i]
			var pose: Quaternion = parent_q.inverse()*delta_q*parent_q*rest_rotation[i]
			anim.rotation_track_insert_key(track,anim.length*k/(keys.size()-1),pose.normalized())
	return anim

# Aim both links from the imported pose. Some GLBs start in an A-pose,
# others bend the forearm back toward the shoulder. A fixed rotation about
# X on a horizontal humerus mostly twists the arm and barely moves the wrist.
func _add_walk_arm(anim: Animation, track: int, role: String) -> bool:
	var side := role.right(1)
	var arm: int = bones.get("arm_"+side,-1)
	var elbow: int = bones.get("elbow_"+side,-1)
	var wrist: int = bones.get("hand_"+side,-1)
	if arm < 0 or elbow < 0 or wrist < 0: return false
	var upper := Vector3(reference_points[elbow] - reference_points[arm]).normalized()
	var lower := Vector3(reference_points[wrist] - reference_points[elbow]).normalized()
	if upper.is_zero_approx() or lower.is_zero_approx(): return false
	var left := side == "l"
	var outward := 1.0 if left else -1.0
	var index := arm if role.begins_with("arm") else elbow
	var parent: Quaternion = parent_frames[index]
	# +Z faces forward. At left-foot contact the right hand passes forward.
	for sample in 9:
		var phase := float(sample)/8.0
		var swing := cos(phase*TAU) * outward
		var shoulder_pitch := deg_to_rad(27.0*swing + 3.0)
		var elbow_flex := deg_to_rad(18.0 - 7.0*swing)
		var upper_target := Vector3(0.20*outward,-1,0).normalized().rotated(Vector3.RIGHT,shoulder_pitch)
		var lower_target := Vector3(0.08*outward,-1,0).normalized().rotated(Vector3.RIGHT,shoulder_pitch-elbow_flex)
		var shoulder_delta := Quaternion(upper,upper_target)
		var delta_rotation := shoulder_delta
		if index == elbow:
			# The elbow inherits the shoulder rotation through any twist bones.
			delta_rotation = Quaternion(lower,(shoulder_delta.inverse()*lower_target).normalized())
		var pose: Quaternion = parent.inverse()*delta_rotation*parent*rest_rotation[index]
		anim.rotation_track_insert_key(track,anim.length*phase,pose.normalized())
	return true

func play_state(state: String, restart := false) -> void:
	if slot == state and not restart: return
	slot = state
	if restart: player.stop()
	player.play(state,0.07)

func install(state: String, anim: Animation) -> void:
	player.stop()
	clips.remove_animation(state)
	clips.add_animation(state,anim)
	play_state(slot,true)

static func motion_path(id: String, state: String) -> String:
	return "user://npc_motions/"+id.sha256_text()+"/"+state+".res"

# The bundled walk is authored for hanging arms. Align its arm chains with the
# actual shoulder/elbow/wrist positions so A-pose and bent-arm actors follow
# the same authored directions. Targets without a full chain use normal retargeting.
func _arm_bind_alignment(src: Skeleton3D, roles: Dictionary, src_basis: Basis) -> Dictionary:
	var alignments := {}
	for side in ["l", "r"]:
		var parent_alignment := Quaternion.IDENTITY
		var joints := ["arm_"+side, "elbow_"+side, "hand_"+side]
		if not joints.all(func(key): return roles.has(key) and bones.has(key)): continue
		for link in 2:
			var joint: String = joints[link]
			var child: String = joints[link+1]
			var src_segment := src_basis * (src.get_bone_global_rest(roles[child]).origin - src.get_bone_global_rest(roles[joint]).origin)
			var dest_segment: Vector3 = reference_points[bones[child]] - reference_points[bones[joint]]
			if src_segment.is_zero_approx() or dest_segment.is_zero_approx(): break
			var alignment := Quaternion(dest_segment.normalized(), src_segment.normalized())
			alignments[bones[joint]] = [parent_alignment, alignment]
			parent_alignment = alignment
	return alignments

# Retarget rotation deltas in rig space. Never import root translation, scale,
# events or method tracks from a foreign scene.
func retarget(source: Node3D, state: String, bundled_brisk := false) -> Animation:
	var src := skeleton_of(source)
	if src == null: return null
	var src_roles := identify(src)
	var src_basis := source.global_basis.inverse() * src.global_basis
	var alignments := _arm_bind_alignment(src,src_roles,src_basis) if bundled_brisk else {}
	var src_names := {}
	for i in src.get_bone_count():
		var bone_name := str(src.get_bone_name(i))
		var dest := skeleton.find_bone(bone_name)
		var role = src_roles.find_key(i)
		if dest < 0 and role != null: dest = bones.get(role,-1)
		if dest >= 0: src_names[bone_name] = [i,dest]
	for ap: AnimationPlayer in source.find_children("*","AnimationPlayer",true,false):
		var names: Array = Array(ap.get_animation_list())
		names.sort_custom(func(a,b): return str(a).to_lower().contains(state) and not str(b).to_lower().contains(state))
		for clip_name in names:
			if clip_name == "RESET": continue
			var original := ap.get_animation(clip_name)
			var result := Animation.new()
			result.length = original.length
			result.loop_mode = Animation.LOOP_LINEAR if state in ["idle","walk"] else Animation.LOOP_NONE
			for t in original.get_track_count():
				if original.track_get_type(t) != Animation.TYPE_ROTATION_3D: continue
				var path := original.track_get_path(t)
				if path.get_subname_count() != 1: continue
				var name_key := str(path.get_subname(0))
				if not src_names.has(name_key): continue
				var ids: Array = src_names[name_key]
				var si: int = ids[0]
				var di: int = ids[1]
				var basis_from := src_basis
				var parent := src.get_bone_parent(si)
				if parent >= 0: basis_from = basis_from*src.get_bone_global_rest(parent).basis
				var frame_src := basis_from.orthonormalized().get_rotation_quaternion()
				var frame_dest: Quaternion = parent_frames[di]
				var before_delta := frame_dest.inverse()*frame_src
				var after_delta := before_delta.inverse()
				if alignments.has(di):
					# Undo the inherited parent alignment before applying this link's own.
					var inherited: Quaternion = alignments[di][0]
					var link_alignment: Quaternion = alignments[di][1]
					before_delta = frame_dest.inverse()*inherited.inverse()*frame_src
					after_delta = frame_src.inverse()*link_alignment*frame_dest
				var rest_src := src.get_bone_rest(si).basis.orthonormalized().get_rotation_quaternion()
				var dest_track := result.add_track(Animation.TYPE_ROTATION_3D)
				result.track_set_path(dest_track,track_path(di))
				for k in original.track_get_key_count(t):
					var rot: Quaternion = original.track_get_key_value(t,k)
					var converted: Quaternion = before_delta*(rot*rest_src.inverse())*after_delta*rest_rotation[di]
					result.rotation_track_insert_key(dest_track,original.track_get_key_time(t,k),converted.normalized())
			if result.get_track_count() > 0: return result
	return null
