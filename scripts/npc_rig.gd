extends Node3D
## Builds locomotion, gesture and interaction clips against each imported bind pose.
## Imported motion clips use the same AnimationPlayer as the built-in clips.

const BRISK_SHA256 := "fac77a533f488b0dc3575ac52cd42cee8eabae0ac1934ff338b3c224c1e666ac"
const RigLayers = preload("res://scripts/rig_layers.gd")
const Mapping = preload("res://scripts/rig_mapping.gd")
const Poses = preload("res://scripts/body_poses.gd")
const SLOTS := ["idle","walk","attack","hit"]
const GURA_JOINTS := {"spine":"_07","head":"_011","arm_l":"_0115","arm_r":"_087","elbow_l":"_0117","elbow_r":"_089","hand_r":"_091","hand_l":"_0119","leg_l":"_0202","leg_r":"_0206","knee_l":"_0184","knee_r":"_0207","foot_l":"_0204","foot_r":"_0208",
	"finger_index":"_094","finger_index_mid":"_095","finger_middle":"_098","finger_middle_mid":"_099",
	"finger_ring":"_0102","finger_ring_mid":"_0103","finger_pinky":"_0106","finger_pinky_mid":"_0107","thumb":"_0111"}
const BONE_NAMES := {
	"spine":["spine","chest","upperchest","spine1","spine01","上半身"], "head":["head","頭"],
	"foot_l":["footl","leftfoot","foot1l","anklel","左足首"], "foot_r":["footr","rightfoot","foot1r","ankler","右足首"],
	"arm_l":["arml","leftarm","leftupperarm","upperarml","armleft","leftshoulderarm","左腕"],"arm_r":["armr","rightarm","rightupperarm","upperarmr","armright","rightshoulderarm","右腕"],
	"elbow_l":["forearml","leftforearm","leftlowerarm","lowerarml","elbowl","forearmleft","左ひじ"],"elbow_r":["forearmr","rightforearm","rightlowerarm","lowerarmr","elbowr","forearmright","右ひじ"],
	"hand_r":["handr","righthand","wristr","handright","右手首"],"hand_l":["handl","lefthand","wristl","handleft","左手首"],"leg_l":["legl","leftupleg","leftupperleg","thighl","upperlegl","uplegl","thighleft","左足"],
	"leg_r":["legr","rightupleg","rightupperleg","thighr","upperlegr","uplegr","thighright","右足"],"knee_l":["kneel","leftleg","leftlowerleg","shinl","calfl","lowerlegl","lowerlegl","shinleft","左ひざ"],
	"knee_r":["kneer","rightleg","rightlowerleg","shinr","calfr","lowerlegr","lowerlegr","shinright","右ひざ"]
}
const LENGTHS := {
	"idle":2.4, "walk":1.10, "attack":0.68, "hit":0.32, "punch":0.52,
	"run":0.60, "jump":0.65, "crouch":1.8, "crouch_walk":0.92,
	"talk":1.8, "wave":1.35, "volley":0.46, "kick":0.42, "hold":1.6, "shoot":0.2
}
# One cycle, in character-local degrees. x = sagittal, y = twist, z = lateral.
const CLIPS := {
	"kick":{
		"spine":[Vector3(4,-7,0),Vector3(11,-13,6),Vector3(-7,13,7),Vector3(4,10,4),Vector3.ZERO],
		"leg_r":[Vector3(8,0,0),Vector3(-21,-8,-4),Vector3(-57,-6,3),Vector3(-37,0,1),Vector3.ZERO],
		"knee_r":[Vector3(35,0,0),Vector3(38,0,0),Vector3(6,0,0),Vector3(15,0,0),Vector3.ZERO],
		"foot_r":[Vector3.ZERO,Vector3(14,12,0),Vector3(20,8,0),Vector3(6,3,0),Vector3.ZERO],
		"leg_l":[Vector3(-4,0,0),Vector3(-8,0,0),Vector3(-5,0,0),Vector3.ZERO],
		"knee_l":[Vector3(8,0,0),Vector3(15,0,0),Vector3(10,0,0),Vector3.ZERO],
	},
	"run":{"spine":[Vector3(11,-6,2),Vector3(14,0,0),Vector3(11,6,-2),Vector3(14,0,0),Vector3(11,-6,2)]},
	"jump":{"leg_l":[Vector3(-12,0,0),Vector3(-52,0,0),Vector3(-30,0,0)],"leg_r":[Vector3(10,0,0),Vector3(19,0,0),Vector3(-18,0,0)],"knee_l":[Vector3(7,0,0),Vector3(62,0,0),Vector3(38,0,0)],"knee_r":[Vector3(22,0,0),Vector3(42,0,0),Vector3(30,0,0)]},
	"talk":{"head":[Vector3(0,-3,0),Vector3(8,1,0),Vector3(-3,4,0),Vector3(4,2,-4),Vector3(0,-3,0)]},
	"wave":{"head":[Vector3(0,0,0),Vector3(-4,-4,7),Vector3(0,0,0)]},
	"volley":{"spine":[Vector3(3,0,0),Vector3(-10,0,0),Vector3(13,0,0),Vector3(3,0,0)]},
	"hold":{}, "shoot":{}, "crouch":{}, "crouch_walk":{},
	"idle":{"spine":[Vector3(-1,0,0),Vector3(2,0,0),Vector3(-1,0,0)],"head":[Vector3(0,-3,0),Vector3(0,3,0),Vector3(0,-3,0)]},
	"walk":{"leg_l":[Vector3(-23,0,0),Vector3(24,0,0),Vector3(-23,0,0)],"leg_r":[Vector3(24,0,0),Vector3(-23,0,0),Vector3(24,0,0)],"knee_l":[Vector3(20,0,0),Vector3(3,0,0),Vector3(20,0,0)],"knee_r":[Vector3(3,0,0),Vector3(20,0,0),Vector3(3,0,0)],"arm_l":[Vector3(15,0,0),Vector3(-13,0,0),Vector3(15,0,0)],"arm_r":[Vector3(-13,0,0),Vector3(15,0,0),Vector3(-13,0,0)],"spine":[Vector3(0,-5,1),Vector3(0,5,-1),Vector3(0,-5,1)]},
	"attack":{"spine":[Vector3.ZERO,Vector3(-6,-18,1),Vector3(12,24,-3),Vector3.ZERO],"arm_r":[Vector3.ZERO,Vector3(-50,-32,-18),Vector3(22,56,14),Vector3.ZERO],"elbow_r":[Vector3.ZERO,Vector3(-12,-12,-9),Vector3(15,24,2),Vector3.ZERO],"head":[Vector3.ZERO,Vector3(0,7,0),Vector3(-4,-11,0),Vector3.ZERO]},
	# Right fist advances along the character's +Z axis, then returns to the guard.
	"punch":{"arm_r":[Vector3.ZERO,Vector3(-8,24,-23),Vector3(-15,79,-32),Vector3(-8,25,-22),Vector3.ZERO],"elbow_r":[Vector3.ZERO,Vector3(-25,45,0),Vector3(5,-8,0),Vector3(-22,39,0),Vector3.ZERO],"spine":[Vector3.ZERO,Vector3(1,-10,0),Vector3(7,12,0),Vector3(1,4,0),Vector3.ZERO],"arm_l":[Vector3.ZERO,Vector3(-10,-20,12),Vector3(-15,-20,16),Vector3(-5,-12,7),Vector3.ZERO]},
	"hit":{"spine":[Vector3.ZERO,Vector3(-15,8,7),Vector3.ZERO],"head":[Vector3.ZERO,Vector3(-8,-4,0),Vector3.ZERO]}
}
var gait := preload("res://scripts/gait.gd").new()
var skeleton: Skeleton3D
var bones := {}
var rest_rotation := {}
var parent_frames := {}
var reference_points := {}
var player := AnimationPlayer.new()
var clips := AnimationLibrary.new()
var slot := ""
var _cadence := 0.0

static func skeleton_of(model: Node3D) -> Skeleton3D:
	var best: Skeleton3D
	for sk: Skeleton3D in model.find_children("*","Skeleton3D",true,false):
		if best == null or sk.get_bone_count() > best.get_bone_count(): best = sk
	return best

static func plain_bone(raw: String) -> String:
	var name_part := raw.to_lower().get_slice(":",raw.count(":"))
	var last := name_part.rfind("_")
	if last > 0 and name_part.substr(last+1).is_valid_int(): name_part = name_part.left(last)
	for prefix in ["def-", "org-", "bip001 ", "bip01 ", "j_bip_", "cc_base_", "mixamorig1", "mixamorig"]:
		name_part = name_part.trim_prefix(prefix)
	# Some exported rigs spell the side out after the joint (wrist_right).
	if name_part.ends_with("_left"): name_part = name_part.trim_suffix("_left")+"l"
	elif name_part.ends_with("_right"): name_part = name_part.trim_suffix("_right")+"r"
	# VRM and 3ds Max put the side before the bone, e.g. J_Bip_L_UpperArm.
	if name_part.length() > 2 and name_part[0] in ["l", "r"] and name_part[1] in ["_", " ", "-", "."]:
		name_part = name_part.substr(2) + name_part[0]
	return name_part.replace(".","").replace("_","").replace("-","").replace(" ","")

static func identify(sk: Skeleton3D, asset_id := "") -> Dictionary:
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
	if not mapped.has("head") and RigLayers.has_head_socket(sk):
		mapped.head = sk.find_bone("neck")
	return Mapping.resolve(sk, asset_id, mapped)

func build(model: Node3D, asset_id: String, _use_fists := false) -> bool:
	skeleton = skeleton_of(model)
	if not skeleton: return false
	bones = identify(skeleton,asset_id)
	RigLayers.attach(model,skeleton)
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
	gait.setup(self)
	for state in SLOTS:
		var anim: Animation = null
		var path := motion_path(asset_id,state)
		if FileAccess.file_exists(path):
			anim = ResourceLoader.load(path,"Animation",ResourceLoader.CACHE_MODE_IGNORE) as Animation
			if state == "walk": anim = preload("res://scripts/walk_clip_upgrade.gd").upgrade(self,anim,path)
		if anim == null: anim = _animation(state)
		clips.add_animation(state,anim)
	for state in LENGTHS:
		if not clips.has_animation(state): clips.add_animation(state,_animation(state))
	play_state("idle")
	return true

func track_path(index: int) -> NodePath:
	return NodePath(str(get_path_to(skeleton))+":"+str(skeleton.get_bone_name(index)))

func _animation(state: String) -> Animation:
	var anim := Animation.new()
	anim.length = LENGTHS[state]
	anim.loop_mode = Animation.LOOP_LINEAR if state in ["idle","walk","talk","wave","run","hold","crouch","crouch_walk"] else Animation.LOOP_NONE
	var stride := state in ["walk","run"] and gait.rise > 0.0
	for key in bones:
		if key in ["hand_r","hand_l"]: continue
		if stride and (key.get_slice("_",0) in ["leg","knee","foot"] or bones[key] in [gait.pelvis,gait.chest]): continue
		var i: int = bones[key]
		var track := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(track,track_path(i))
		if key in ["arm_l","arm_r","elbow_l","elbow_r"]:
			if Poses.arm_track(self,anim,track,key,state):
				# Counterbalance the swing without assuming a particular shoulder bind axis.
				if state == "kick" and key in ["arm_l","arm_r"]:
					var sign_side := 1.0 if key == "arm_l" else -1.0
					var frame: Quaternion = parent_frames[i]
					for k in anim.track_get_key_count(track):
						var t := anim.track_get_key_time(track,k)/anim.length
						var angles := Vector3(0.58 * (1.0-2.0*t),0.0,0.68) * sign_side * sin(PI*t)
						var delta := Basis.from_euler(angles).get_rotation_quaternion()
						var pose_q: Quaternion = anim.track_get_key_value(track,k)
						anim.track_set_key_value(track,k,(frame.inverse()*delta*frame*pose_q).normalized())
				continue
		if state in ["run","crouch","crouch_walk"]:
			if Poses.lower_track(self,anim,track,key,state): continue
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
	if stride: gait.bake(self,anim,state == "run")
	else: gait.neutral(self,anim)
	return anim

func pace(speed: float, fallback := 1.0) -> float:
	var clip := clips.get_animation(slot)
	if not clip.has_meta("stride_ratio") or gait.rise <= 0.0: return fallback
	var distance: float = clip.get_meta("stride_ratio") * gait.rise
	# Short-legged avatars should not reach a six-step-per-second sprint.
	var limit := gait.MAX_CADENCE * clip.length if slot == "run" else 1.78
	return clampf(speed*clip.length/distance,0.65,limit)

func locomotion(speed: float, threshold: float) -> String:
	# Avoid flickering between poses as velocity fluctuates on stairs.
	if speed > threshold - (0.22 if slot == "run" else 0.0): return "run"
	return "walk" if speed > 0.15 else "idle"

# For manually advanced avatars. Ease cycles/second, not raw playback speed:
# the walk and run clips have different durations but share footfall phase.
func advance_motion(delta: float, speed: float, fallback: float) -> void:
	if slot not in ["walk","run"]:
		player.advance(delta*fallback)
		return
	var duration := player.current_animation_length
	var target := pace(speed,fallback) / duration
	if _cadence <= 0.0: _cadence = target
	_cadence = lerpf(_cadence,target,1.0-exp(-delta*16.0))
	player.advance(delta * _cadence * duration)

func play_state(state: String, restart := false) -> void:
	if slot == state and not restart: return
	var previous := slot
	var transitioning := previous in ["walk","run"] and state in ["walk","run"] and not restart
	var phase := 0.0
	if transitioning: phase = player.current_animation_position / maxf(0.001,player.current_animation_length)
	else: _cadence = 0.0
	slot = state
	var clip := clips.get_animation(state)
	var external := gait.rise > 0.0 and clip.find_track(track_path(gait.root),Animation.TYPE_POSITION_3D) < 0
	if restart or external:
		player.stop()
		gait.reset(self)
	if transitioning and not external:
		# AnimationPlayer advances both clips by the same elapsed seconds
		# while blending. Match the outgoing clip's normalized stride rate
		# so the same leg stays planted throughout the crossfade.
		player.play(previous,0.,player.current_animation_length/clip.length)
	player.speed_scale = 1.0
	var blend := 0.13 if state in ["walk","run","idle"] else 0.07
	if transitioning: blend = minf(clip.length*.31,.34)
	player.play(state,blend)
	if transitioning: player.seek(phase*clip.length,true)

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
			if result.get_track_count() > 0:
				# Keep the authored arm swing. Rebuild sole contacts for this bind
				# pose only for the known, bundled stride, never for user clips.
				if bundled_brisk: gait.bake(self,result,false,true)
				return result
	return null
