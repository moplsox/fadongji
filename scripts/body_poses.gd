extends RefCounted
## Directional keyframes in the actor's frame (+Z forward). A-pose, T-pose
## and already bent limbs can use the same curves without sharing bind axes.

const DOWN := Vector3.DOWN
const FORWARD := Vector3.BACK
const SAMPLES := 12
const STRIDE_SAMPLES := 40

static func _arm_directions(state: String, side: float, phase: float) -> Array:
	var rhythm := cos(phase * TAU)
	var swing := rhythm * side
	var upper := Vector3(side * 0.46, -1, -0.075).normalized()
	var lower := Vector3(side * 0.24, -1, 0.24).normalized()
	var beat := sin(phase * PI)
	match state:
		"walk", "run", "crouch_walk":
			# The shoulder reverses first. The forearm follows, flexing further
			# in front, and the elbow opens out as the sleeve passes the hip.
			var t := TAU * phase + (PI if side < 0.0 else 0.0)
			var back := cos(t - 0.14)
			var passing := sin(t-0.23) ** 2
			var pitch := 8.0 + 24.0*back + 1.6*sin(2.0*t-0.5)
			var flex := 22.0 - 10.0*cos(t-0.59)
			var open := 27.0 + 2.8*passing
			var wrist := 14.0 + 2.0*passing + 1.4*back
			if state == "run":
				# Lead foot contact with the shoulder. The wrist follows the elbow.
				back = cos(t+.47)
				pitch = 14.0 + 36.0*back
				flex = 79.0 - 12.0*cos(t+.13)
				open = 19.0 + 3.0*passing
				wrist = 1.5 + 9.0*cos(t+.20)
			elif state == "crouch_walk":
				pitch = 9.0 + 18.0*back
				flex = 42.0 - 9.0*cos(t-0.49)
			upper = Vector3(side*tan(deg_to_rad(open)), -1, 0).rotated(Vector3.RIGHT, deg_to_rad(pitch))
			lower = Vector3(side*tan(deg_to_rad(wrist)), -1, 0).rotated(Vector3.RIGHT, deg_to_rad(pitch-flex))
		"idle":
			lower.z += rhythm * 0.055
		"jump":
			upper = Vector3(side * (0.5 + beat), -0.75 + beat * 0.42, side * 0.65)
			lower = Vector3(side * 0.6, -0.8 + beat * 0.55, 0.65 + side * 0.4)
		"crouch":
			upper = Vector3(side * 0.55,-1,0.06)
			lower = Vector3(-side * 0.11,-0.33,0.9)
		"wave":
			if side < 0:
				upper = Vector3(-1,0.36,0.24)
				lower = Vector3(-0.12 + 0.61 * sin(phase * TAU * 2),1,0.37)
		"talk":
			var open := 0.5 + 0.5 * swing
			upper = Vector3(side * 0.50, -1, 0.1 + open * 0.46)
			lower = Vector3(-side * 0.2, -0.7 + open * 1.22, 0.84)
		"volley":
			var contact := smoothstep(0.0,0.39,phase) * (1.0 - smoothstep(0.52,1.0,phase))
			upper = upper.lerp(Vector3(side * 0.19,0.73,0.85),contact)
			lower = Vector3(-side * 0.14,0.05 + contact * 0.85,0.9)
		"punch", "attack":
			if side < 0:
				var arc := smoothstep(0.21,0.48,phase) * (1.0 - smoothstep(0.53,1.0,phase))
				upper = upper.lerp(Vector3(-0.25,-0.93,0.27),beat)
				lower = lower.lerp(Vector3(0.23,0.55,0.95),beat)
				if state == "punch":
					upper = upper.lerp(Vector3(-0.10,-0.10,1.0),arc)
					lower = lower.lerp(Vector3(0.08,0.16,1.0),arc)
				else:
					var sweep := smoothstep(0.24,0.58,phase)
					upper = upper.lerp(Vector3(-0.85+sweep*1.36,-0.19,0.78),beat)
					lower = lower.lerp(Vector3(-0.56+sweep,0.95-sweep*1.25,0.87),beat)
			else:
				upper.z -= beat * 0.47
				lower.z += beat * 0.68
		"hold","shoot":
			var recoil := sin(PI * sqrt(phase)) if state == "shoot" else 0.0
			upper = Vector3(side * 0.38,-0.84,0.52 + side * 0.35 - recoil * 0.1)
			lower = Vector3(-side * 0.38,0.53 + recoil * 0.24,0.9)
		"hit":
			upper.x += side * beat * 0.56
			lower.z += beat * 0.90
	return [upper.normalized(),lower.normalized()]

static func insert_rotation(rig: Node3D, anim: Animation, track: int, index: int, phase: float, delta_rotation: Quaternion) -> void:
	var parent: Quaternion = rig.parent_frames[index]
	var pose: Quaternion = parent.inverse() * delta_rotation * parent * rig.rest_rotation[index]
	anim.rotation_track_insert_key(track, anim.length * phase, pose.normalized())

static func arm_track(rig: Node3D, anim: Animation, track: int, role: String, state: String) -> bool:
	var side := role.right(1)
	var arm: int = rig.bones.get("arm_"+side,-1)
	var elbow: int = rig.bones.get("elbow_"+side,-1)
	var wrist: int = rig.bones.get("hand_"+side,-1)
	if arm < 0 or elbow < 0 or wrist < 0: return false
	var upper := Vector3(rig.reference_points[elbow] - rig.reference_points[arm]).normalized()
	var lower := Vector3(rig.reference_points[wrist] - rig.reference_points[elbow]).normalized()
	if upper.is_zero_approx() or lower.is_zero_approx(): return false
	var samples := STRIDE_SAMPLES if state in ["walk","run","crouch_walk"] else SAMPLES
	for sample in samples + 1:
		var phase := float(sample) / samples
		var directions := _arm_directions(state, 1.0 if side == "l" else -1.0, phase)
		var rotation := Quaternion(upper,directions[0])
		if rig.bones[role] == elbow:
			# The forearm inherits the rotation of the upper arm and twist bones.
			rotation = Quaternion(lower, (rotation.inverse() * directions[1]).normalized())
		insert_rotation(rig,anim,track,rig.bones[role],phase,rotation)
	return true

# The same two-link solver is used for planted feet and grip targets.
static func middle_joint(start: Vector3, end: Vector3, a: float, b: float, pole: Vector3) -> Vector3:
	var direction := start.direction_to(end)
	var distance := clampf(start.distance_to(end),absf(a-b)+0.0001,a+b-0.0001)
	var projection := (a*a - b*b + distance*distance) / (2.0 * distance)
	var height := sqrt(maxf(0.0,a*a - projection*projection))
	var bend := pole.slide(direction).normalized()
	return start + direction * projection + bend * height

static func crouch_drop(rig: Node3D) -> float:
	var leg: int = rig.bones.get("leg_l",-1)
	var foot: int = rig.bones.get("foot_l",-1)
	if leg < 0 or foot < 0: return 0.20
	return clampf((rig.reference_points[leg].y - rig.reference_points[foot].y) * 0.56,0.15,0.413)

static func lower_track(rig: Node3D, anim: Animation, track: int, role: String, state: String) -> bool:
	if not role.get_slice("_",0) in ["leg","knee","foot"]: return false
	var side := role.right(1)
	var thigh: int = rig.bones.get("leg_"+side,-1)
	var knee: int = rig.bones.get("knee_"+side,-1)
	var foot: int = rig.bones.get("foot_"+side,-1)
	var index: int = rig.bones[role]
	if thigh < 0 or knee < 0: return false
	var handed := 1.0 if side == "l" else -1.0
	for sample in SAMPLES + 1:
		var phase := float(sample) / SAMPLES
		var swing := cos(phase * TAU) * handed
		var lift := maxf(0.0,-sin(phase * TAU) * handed)
		var rotation := Quaternion.IDENTITY
		if state == "run" or foot < 0:
			var thigh_angle := -41.0 * swing - 11.0 if state == "run" else -52.0
			var knee_angle := 16.0 + 75.0 * lift if state == "run" else 95.0
			var angle := thigh_angle if index == thigh else knee_angle
			if index == foot: angle = -0.48 * (thigh_angle+knee_angle)
			rotation = Quaternion(Vector3.RIGHT,deg_to_rad(angle))
		else:
			var hip: Vector3 = rig.reference_points[thigh]
			var joint: Vector3 = rig.reference_points[knee]
			var ankle: Vector3 = rig.reference_points[foot]
			var target := ankle + Vector3.UP * crouch_drop(rig) + Vector3(0.05 * handed,0,-0.04)
			if state == "crouch_walk": target += Vector3(0,0.052 * lift,0.14 * swing)
			var bent := middle_joint(hip,target,hip.distance_to(joint),joint.distance_to(ankle),Vector3(0.22*handed,0,1))
			var upper := Quaternion(hip.direction_to(joint),hip.direction_to(bent))
			var lower := Quaternion(joint.direction_to(ankle),bent.direction_to(target))
			if index == thigh: rotation = upper
			elif index == knee: rotation = upper.inverse() * lower
			else: rotation = lower.inverse()
		insert_rotation(rig,anim,track,index,phase,rotation)
	return true
