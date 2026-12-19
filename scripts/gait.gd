extends RefCounted
## Bake an in-place stride in the actor's frame (+Z forward) at rig creation.
## The position curve moves only the skeleton, never its collision body.
const Poses = preload("res://scripts/body_poses.gd")
const SAMPLES := 40
const RUN_SAMPLES := 80
const RUN_STRIDE := 3.65
const MAX_CADENCE := 2.32
const SIDES := ["l","r"]
var pelvis := -1
var chest := -1
var root := -1
var rise := 0.0
var root_position := Vector3.ZERO
var root_space := Basis.IDENTITY
var extra_bones := []

static func _inherits(sk: Skeleton3D, index: int, ancestor: int) -> bool:
	while index >= 0:
		if index == ancestor: return true
		index = sk.get_bone_parent(index)
	return false

static func _shared_parent(sk: Skeleton3D, a: int, b: int) -> int:
	while a >= 0 and a != b and not _inherits(sk,b,a):
		a = sk.get_bone_parent(a)
	return a

func setup(rig: Node3D) -> void:
	var sk: Skeleton3D = rig.skeleton
	var bones: Dictionary = rig.bones
	if not bones.has_all(["leg_l","leg_r","knee_l","knee_r","foot_l","foot_r","arm_l","arm_r"]): return
	pelvis = _shared_parent(sk,bones.leg_l,bones.leg_r)
	chest = _shared_parent(sk,bones.arm_l,bones.arm_r)
	if pelvis < 0 or chest < 0 or chest == pelvis or _inherits(sk,pelvis,chest): return
	root = _shared_parent(sk,chest,pelvis)
	if root < 0: return
	# Some rigs call the pelvis "Spine". Turn the upper body from its
	# first independent vertebra, without rotating the legs a second time.
	var spine: int = bones.get("spine",-1)
	if spine >= 0 and _inherits(sk,chest,spine) and not _inherits(sk,pelvis,spine) and spine != pelvis:
		chest = spine
	elif spine == pelvis and _inherits(sk,chest,pelvis):
		while sk.get_bone_parent(chest) != pelvis:
			chest = sk.get_bone_parent(chest)
	for index in [pelvis,chest]:
		if index not in bones.values(): extra_bones.append(index)
	root_position = sk.get_bone_pose_position(root)
	var parent := sk.get_bone_parent(root)
	var frame: Basis = rig.global_basis.inverse() * sk.global_basis
	if parent >= 0: frame *= sk.get_bone_global_pose(parent).basis
	root_space = frame.inverse()
	var length := 0.0
	for side in SIDES:
		var hip: Vector3 = rig.reference_points[bones["leg_"+side]]
		var knee: Vector3 = rig.reference_points[bones["knee_"+side]]
		var foot: Vector3 = rig.reference_points[bones["foot_"+side]]
		if hip.y <= foot.y or hip.is_equal_approx(knee) or foot.is_equal_approx(knee): return
		length += 0.5 * (hip.y - foot.y)
	rise = length

func _rotation_track(rig: Node3D, clip: Animation, index: int) -> int:
	var path: NodePath = rig.track_path(index)
	var existing := clip.find_track(path,Animation.TYPE_ROTATION_3D)
	if existing >= 0:
		for k in range(clip.track_get_key_count(existing)-1,-1,-1): clip.track_remove_key(existing,k)
		return existing
	var track := clip.add_track(Animation.TYPE_ROTATION_3D)
	clip.track_set_path(track,path)
	return track

func _balance_track(rig: Node3D, clip: Animation) -> int:
	var track := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(track,rig.track_path(root))
	return track

func neutral(rig: Node3D, clip: Animation) -> void:
	if rise <= 0.0: return
	var track := _balance_track(rig,clip)
	clip.position_track_insert_key(track,0,root_position)
	for index in extra_bones:
		var turn := _rotation_track(rig,clip,index)
		clip.rotation_track_insert_key(turn,0,rig.rest_rotation[index])

func reset(rig: Node3D) -> void:
	if rise <= 0.0: return
	rig.skeleton.set_bone_pose_position(root,root_position)
	for index in extra_bones:
		rig.skeleton.set_bone_pose_rotation(index,rig.rest_rotation[index])

# Start at heel strike. The sole rolls around the heel, stays flat through
# mid-stance, then rolls around the toe. The returning foot clears the floor.
static func foot_path(phase: float, stride: float, running: bool) -> Vector3:
	var end := 0.26 if running else 0.59
	var contact := 0.101 if running else 0.24
	var swing := clampf((phase-end)/(1.0-end),0.0,1.0)
	var toe := 57.0 if running else 36.0
	var heel := -5.0 if running else -13.0
	var pitch := heel * (1.0 - smoothstep(0.0,0.09,phase))
	if running:
		# Keep rolling through toe-off. Peak plantar flexion comes in flight.
		pitch += toe * smoothstep(.108,.395,phase)
		pitch += (heel-toe) * smoothstep(.415,.894,phase)
	else:
		pitch += toe * smoothstep(end-0.20,end,phase)
		pitch += (heel-toe) * smoothstep(0.07,0.87,swing)
	pitch = deg_to_rad(pitch)
	# Hermite recovery matches the stance velocity at both ends of the loop.
	var travel := (contact-phase+smoothstep(0.0,1.0,swing))*stride
	var lift := 0.088 * pow(sin(PI*swing),2.0)
	if running:
		# Fold the heel behind the hips before the knee drives forward.
		# Both corrections have zero endpoint velocity at ground contact.
		var arc := sin(PI*swing)
		travel -= .075*arc*arc
		lift = .285 * pow(sin(PI*(swing+.114*arc)),2.0)
	var pivot := 0.21 if pitch > 0.0 else -0.085
	return Vector3(pitch,lift+0.11*(cos(pitch)-1.0)+pivot*sin(pitch),
		travel+pivot*(1.0-cos(pitch))+0.11*sin(pitch))

# Keep a small bend through full extension, with a continuous rate of change
# at the threshold. A hard reach clamp can snap the knee in a single frame.
static func soft_reach(start: Vector3, target: Vector3, reach: float, margin := .09) -> Vector3:
	var ratio := start.distance_to(target) / reach
	var start_ratio := 1.0 - margin
	if ratio <= start_ratio: return target
	var span := .90 * margin
	var softened := start_ratio + span * tanh((ratio-start_ratio)/span)
	return start + start.direction_to(target) * (softened*reach)

func _leg(rig: Node3D, side: String, phase: float, stride: float, running: bool, shift: Vector3, hip_turn: Quaternion) -> Dictionary:
	var joints: Dictionary = rig.bones
	var thigh: int = joints["leg_"+side]
	var shin: int = joints["knee_"+side]
	var foot: int = joints["foot_"+side]
	var hip: Vector3 = rig.reference_points[thigh]
	var knee: Vector3 = rig.reference_points[shin]
	var ankle: Vector3 = rig.reference_points[foot]
	var center: Vector3 = rig.reference_points[pelvis]
	var start := center + hip_turn * (hip-center) + shift
	var path := foot_path(phase,stride,running)
	var sign_side := 1.0 if side == "l" else -1.0
	var target := ankle + Vector3(0,path.y,path.z) * rise
	# Bring the foot beneath the hip. Preserve some of a wide bind stance.
	target.x = lerpf(hip.x,ankle.x,0.45)
	var pole := Vector3(0.09*sign_side,0,1)
	var upper_length := hip.distance_to(knee)
	var lower_length := knee.distance_to(ankle)
	target = soft_reach(start,target,upper_length+lower_length,.09 if running else .044)
	var bent := Poses.middle_joint(start,target,upper_length,lower_length,pole)
	var upper := Quaternion(hip.direction_to(knee),start.direction_to(bent))
	var lower := Quaternion(knee.direction_to(ankle),bent.direction_to(target))
	return {thigh:hip_turn.inverse()*upper,shin:upper.inverse()*lower,
		foot:lower.inverse()*Quaternion(Vector3.RIGHT,path.x)}

func bake(rig: Node3D, clip: Animation, running: bool, brisk := false) -> void:
	if rise <= 0.0: return
	var sk: Skeleton3D = rig.skeleton
	var head: int = rig.bones.get("head",-1)
	var stride := RUN_STRIDE if running else (1.92 if brisk else 1.78)
	clip.set_meta("stride_ratio",stride)
	var tracks := {}
	var balance := _balance_track(rig,clip)
	var inherits_hips := _inherits(sk,chest,pelvis)
	var samples := RUN_SAMPLES if running else SAMPLES
	for sample in samples + 1:
		var phase := float(sample)/samples
		var angle := phase*TAU
		var step := sin(angle-0.15)
		var dip := 0.052 + 0.038*cos(2.0*angle-0.60)
		if running: dip = 0.064 + 0.048*cos(2.0*angle-1.35)
		var shift := Vector3((0.024 if running else 0.043)*step,-dip,0.0)*rise
		var hip_angles := Vector3(0,-(7.0 if running else 4.5)*cos(angle),1.7*step)
		var hip_turn := Basis.from_euler(hip_angles*PI/180).get_rotation_quaternion()
		var lean := (9.0 if running else 3.8) + 0.9*sin(2*angle-0.45)
		var shoulders := Vector3(lean,(7.0 if running else 5.5)*cos(angle + (.34 if running else -.21)),-1.7*step)
		var chest_turn := Basis.from_euler(shoulders*PI/180).get_rotation_quaternion()
		var turns := {pelvis:hip_turn,chest:hip_turn.inverse()*chest_turn if inherits_hips else chest_turn}
		if head >= 0 and _inherits(sk,head,chest):
			turns[head] = Quaternion.IDENTITY.slerp(chest_turn.inverse(),0.78)
		for side in SIDES:
			var t := fposmod(phase + (0.5 if side == "r" else 0.0),1.0)
			turns.merge(_leg(rig,side,t,stride,running,shift,hip_turn))
		for index in turns:
			if not tracks.has(index): tracks[index] = _rotation_track(rig,clip,index)
			Poses.insert_rotation(rig,clip,tracks[index],index,phase,turns[index])
		clip.position_track_insert_key(balance,phase*clip.length,root_position+root_space*shift)
