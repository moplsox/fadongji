extends Node3D
## The player faces −Z. Imported humanoids and theatre actors face +Z.
const Rig := preload("res://scripts/npc_rig.gd")
const Poses := preload("res://scripts/body_poses.gd")
const REQUIRED := Rig.Mapping.REQUIRED
var game: Node
var asset_id := ""
var last_error := ""
var rig: Node3D
var held: Node3D
var upper_action := ""
var _source_visual: Node3D
var _punch_remaining := 0.0
var _crouch_weight := 0.0
var _arm_span := 0.0

func setup(host: Node) -> void:
	game = host
	rotation.y = PI

func set_model(id: String) -> bool:
	last_error = ""
	var model: Node3D = game.assets.make_character(id)
	if not model:
		last_error = game.assets.last_error
		return false
	var bounds: AABB = game.assets.get_bounds(model)
	var skeleton := Rig.skeleton_of(model)
	var joints := Rig.identify(skeleton,id)
	if not bounds.size.is_finite() or bounds.size.y < 0.001 or not joints.has_all(REQUIRED):
		model.free()
		last_error = "需要带双臂、手腕和双腿的人形骨架。可在「主角 → 匹配骨骼」手动指定关节。"
		return false
	var candidate := Rig.new()
	candidate.name = "BodyRig"
	add_child(candidate)
	candidate.hide()
	model.name = "Visual"
	candidate.add_child(model)
	var factor := 1.7 / bounds.size.y
	model.scale *= factor
	model.position = -Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z) * factor
	# Correct a reversed horizontal bind orientation before deriving motion axes.
	var shoulder_axis := skeleton.get_bone_global_pose(joints.arm_l).origin - skeleton.get_bone_global_pose(joints.arm_r).origin
	var side := candidate.global_basis.inverse() * skeleton.global_basis * shoulder_axis
	if absf(side.x) + absf(side.z) > 0.001:
		model.transform = Transform3D(Basis(Vector3.UP, atan2(side.z,side.x)), Vector3.ZERO) * model.transform
	candidate.build(model,id,true)
	candidate.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	candidate.player.advance(0)
	if rig: rig.free()
	rig = candidate
	rig.show()
	asset_id = id
	_crouch_weight = 0.0
	_punch_remaining = 0.0
	_source_visual = null
	held = null
	upper_action = ""
	_arm_span = INF
	for suffix in ["l","r"]:
		var upper: Vector3 = rig.reference_points[joints["arm_"+suffix]]
		var elbow: Vector3 = rig.reference_points[joints["elbow_"+suffix]]
		var wrist: Vector3 = rig.reference_points[joints["hand_"+suffix]]
		_arm_span = minf(_arm_span,upper.distance_to(elbow) + elbow.distance_to(wrist))
	return true

func trigger_punch() -> void:
	_punch_remaining = Rig.LENGTHS.punch

func _sync_accessory() -> void:
	var view: Node3D = game.melee._visual
	if is_instance_valid(view) and is_instance_valid(_source_visual) and view == _source_visual: return
	if is_instance_valid(held): held.free()
	held = null
	_source_visual = view
	if is_instance_valid(view):
		# Reuse the fitted visual, including the GLB author's attachment points.
		held = view.duplicate()
		held.name = "ThirdPersonProp"
		rig.add_child(held)
		held.show()

func _joint(key: String) -> Vector3:
	var skeleton: Skeleton3D = rig.skeleton
	return rig.to_local(skeleton.to_global(skeleton.get_bone_global_pose(rig.bones[key]).origin))

func _rotate_link(key: String, child: String, target: Vector3) -> void:
	var start := _joint(key)
	var from := start.direction_to(_joint(child))
	var to := start.direction_to(target)
	if from.is_zero_approx() or to.is_zero_approx(): return
	var skeleton: Skeleton3D = rig.skeleton
	var index: int = rig.bones[key]
	var frame := rig.global_basis.inverse() * skeleton.global_basis
	var parent := skeleton.get_bone_parent(index)
	if parent >= 0: frame = frame * skeleton.get_bone_global_pose(parent).basis
	var basis := frame.orthonormalized().get_rotation_quaternion()
	var pose := basis.inverse() * Quaternion(from,to) * basis * skeleton.get_bone_pose_rotation(index)
	skeleton.set_bone_pose_rotation(index,pose.normalized())

func _reach(side: String, target: Vector3) -> void:
	var upper := _joint("arm_"+side)
	var joint := _joint("elbow_"+side)
	var wrist := _joint("hand_"+side)
	var a := upper.distance_to(joint)
	var b := joint.distance_to(wrist)
	if minf(a,b) < 0.001: return
	var end := upper + (target-upper).limit_length((a+b)*0.995)
	var pole := Vector3(0.63 if side == "l" else -0.63,-1.0,-0.25)
	var elbow := Poses.middle_joint(upper,end,a,b,pole)
	_rotate_link("arm_"+side,"elbow_"+side,elbow)
	_rotate_link("elbow_"+side,"hand_"+side,end)

func _pose_held() -> void:
	# Solve against the animated shoulders, so both hands follow the prop
	# throughout locomotion, airborne transitions and compressed crouch poses.
	var right := _joint("arm_r")
	var left := _joint("arm_l")
	var center := (left+right)*0.5
	var scale_factor := clampf(_arm_span/0.49,0.58,1.22)
	var kick: float = minf(1.0,game.melee.gun._kick)
	var dip: float = sin(PI * game.melee.gun.reload_time / game.melee.gun.RELOAD_TIME)
	var pitch := clampf(float(game.player.pitch),-0.82,0.74) + 0.08 * kick - 0.33 * dip
	var yaw := clampf((left.x-right.x)*0.72,0.10,0.38)
	var forward := Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))
	var offset := Vector3(-0.11,-0.145 - 0.055*dip,0.22 - 0.028*kick)
	var grip := center + offset.rotated(Vector3.RIGHT,-0.68*pitch) * scale_factor
	var support := grip + forward * (0.205 * scale_factor)
	_reach("r",grip - Vector3(0.012,0.030,0.036) * scale_factor)
	_reach("l",support + Vector3(0.026,-0.048,-0.03) * scale_factor)
	held.transform = Transform3D(Basis.looking_at(forward,Vector3.UP).scaled(Vector3.ONE * scale_factor),grip)

func muzzle_position() -> Vector3:
	if is_instance_valid(held) and held.has_meta("muzzle"):
		return held.to_global(held.get_meta("muzzle"))
	return game.player.camera.global_position

func _overlay(state: String, fraction: float) -> void:
	var clip: Animation = rig.clips.get_animation(state)
	for role in rig.bones:
		if role.get_slice("_",0) not in ["arm","elbow","finger","thumb","hand"]: continue
		var index: int = rig.bones[role]
		var track := clip.find_track(rig.track_path(index),Animation.TYPE_ROTATION_3D)
		if track < 0: continue
		var q := clip.rotation_track_interpolate(track,clip.length * clampf(fraction,0.0,1.0))
		rig.skeleton.set_bone_pose_rotation(index,q)

func update_pose(delta: float, crouching: bool) -> void:
	if not rig: return
	_sync_accessory()
	var actor: CharacterBody3D = game.player
	var velocity := Vector2(actor.velocity.x,actor.velocity.z).length()
	var state := "idle"
	if actor.get_meta("kick_time", 0.0) > 0.0: state = "kick"
	elif not actor.is_on_floor(): state = "jump"
	elif crouching: state = "crouch_walk" if velocity > 0.15 else "crouch"
	elif velocity > 5.15: state = "run"
	elif velocity > 0.15: state = "walk"
	_crouch_weight = move_toward(_crouch_weight,float(crouching),delta * 7.5)
	var drop := Poses.crouch_drop(rig)
	# Short-legged characters need a little more torso compression for clearance.
	var scale_y := lerpf(1.0,clampf(1.225 / (1.7-drop),0.8,1.0),_crouch_weight)
	rig.scale = Vector3(1.0,scale_y,1.0)
	rig.position.y = -drop * scale_y * _crouch_weight
	rig.play_state(state)
	var pace := 1.0
	if state in ["run","walk","crouch_walk"]:
		pace = rig.pace(velocity,clampf(velocity / (5.6 if state == "run" else 2.75),0.66,1.85))
	rig.player.advance(delta * pace)
	upper_action = ""
	_punch_remaining = maxf(0.0,_punch_remaining - delta)
	var volley: float = actor.get_meta("volley_time",0.0)
	if held: held.visible = volley <= 0 and state != "kick"
	if state == "kick":
		upper_action = "kick"
	elif volley > 0:
		upper_action = "volley"
		_overlay(upper_action,1.0 - volley/0.38)
	elif held and game.melee.kind == "gun":
		upper_action = "shoot" if game.melee.gun._cooldown > 0 else "hold"
		_pose_held()
	elif held:
		var attack: int = game.melee._attack
		var progress := 0.0
		if attack >= 0:
			upper_action = "attack"
			progress = game.melee._age / float(game.melee.ATTACKS[attack].duration)
			_overlay("attack",progress)
		else:
			upper_action = "hold"
		var sweep := sin(PI * progress)
		held.position = _joint("hand_r") + Vector3(-0.015,-0.025,0.032)
		held.rotation = Vector3(0.7 + sweep*1.12,0.0,0.62 - sweep*1.1)
	elif _punch_remaining > 0:
		upper_action = "punch"
		_overlay(upper_action,1.0 - _punch_remaining / Rig.LENGTHS.punch)

# Advance an imported model without using the sandbox player's weapon overlay.
# The wrapper faces -Z, with the soles at local zero. Can be used by bots too.
func pose_combat(delta: float, speed: float, crouched: bool, airborne: bool, firing: bool) -> void:
	if not rig: return
	var state := "idle"
	if airborne: state = "jump"
	elif crouched: state = "crouch_walk" if speed > 0.15 else "crouch"
	elif speed > 3.7: state = "run"
	elif speed > 0.15: state = "walk"
	_crouch_weight = move_toward(_crouch_weight,float(crouched),delta*8.5)
	rig.position.y = -Poses.crouch_drop(rig) * _crouch_weight
	rig.play_state(state)
	var pace := 1.0
	if state in ["walk","run","crouch_walk"]:
		pace = rig.pace(speed,clampf(speed / (5.3 if state == "run" else 1.8),0.65,1.9))
	rig.player.advance(delta*pace)
	if firing: _punch_remaining = Rig.LENGTHS.shoot
	_punch_remaining = maxf(0.0,_punch_remaining-delta)
	upper_action = "shoot" if _punch_remaining > 0 else "hold"
	_overlay(upper_action,1.0-_punch_remaining/Rig.LENGTHS.shoot)
