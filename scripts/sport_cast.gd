extends Node3D
## Match participants stay outside the sandbox NPC service: the referee
## supplies their positions and this node only animates their visible bodies.
const Rig = preload("res://scripts/npc_rig.gd")
const Athlete = preload("res://scripts/player_avatar.gd")
const Ball = preload("res://scripts/sport_ball.gd")
const POMNI_SHA := "46e9c1a31afcc7b8d69d0e66143e102a64555cb252e919b7c27a4e3a4b115600"
const POMNI := "pomni-no-labels.glb"
const GURA := "gawr_gura.glb"
const NUMBERS := [10,7,9,4,1,11,6,8,3,1]
const AZURE := Color("22b8ff")
const TANGERINE := Color("ff741f")

var game: Node
var runners: Array = []
var ball := Ball.new()
var last_error := ""
var _rigs: Array = []
var _last_positions: Array[Vector3] = []
var _kit_cache := {}
var _player_kit: Node3D
var _numbers: Array[Dictionary] = []

func setup(host: Node, kind: String) -> bool:
	game = host
	var indoor := kind == "volleyball"
	add_child(ball)
	ball.setup(indoor)
	runners.append(game.player)
	_rigs.append(game.avatar.rig)
	_last_positions.append(Vector3.INF)
	var checksum: String = game.assets.get_entry(game.avatar.asset_id).get("sha256", "")
	var sample := ""
	if checksum == POMNI_SHA: sample = POMNI
	elif checksum == preload("res://scripts/model_fit.gd").GURA_SHA: sample = GURA
	var models := {}
	if not indoor and not sample.is_empty():
		# The chosen role already owns a normalised sample and its full set
		# of textures. Reuse that source for the rest of the squad, too.
		var source: Node3D = game.avatar.rig
		models[sample] = {"id": game.avatar.asset_id, "model": source.get_node("Visual"), "source":source}
	for index in range(1, 2 if indoor else 10):
		var file := GURA if index in [1,3] else POMNI
		if indoor: file = GURA if sample == POMNI else POMNI
		if not models.has(file):
			var id: String = game.bundled_character(file)
			var proto: Node3D = game.assets.make_visual(id) if not id.is_empty() else null
			if not proto:
				last_error = "球员模型无法加载 · " + str(game.assets.last_error)
				break
			models[file] = {"id": id, "model": proto, "bounds": game.assets.get_bounds(proto)}
		var info: Dictionary = models[file]
		if not _add_athlete(index,info,file,indoor): break
	for info in models.values():
		if not info.has("source"): info.model.free()
	if not last_error.is_empty(): return false
	if not indoor:
		_player_kit = _kit(game.avatar.rig, 0, sample)
		if sample == POMNI: _recolour(game.avatar.rig,0)
	return true

func _add_athlete(index: int, info: Dictionary, file: String, indoor: bool) -> bool:
	# Only the skeleton and instance overrides are unique per NPC. The GLB
	# mesh buffers, skins and texture resources belong to a shared prototype.
	var runner := Athlete.new()
	runner.asset_id = info.id
	runner.name = "Athlete%d" % index
	add_child(runner)
	var rig := Rig.new()
	rig.name = "Rig"
	rig.rotation.y = PI
	runner.add_child(rig)
	runner.rig = rig
	var body: Node3D = info.model.duplicate()
	body.name = "Visual"
	if info.has("source"):
		# The avatar may already have sampled its idle clip. The new rig
		# needs the reference pose before its own animation tracks are built.
		var skeleton := Rig.skeleton_of(body)
		for bone in info.source.bones.values():
			skeleton.set_bone_pose_rotation(bone, info.source.rest_rotation[bone])
	else:
		var bounds: AABB = info.bounds
		var factor := 1.7 / maxf(0.001, bounds.size.y)
		body.position = -Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)*factor
		body.scale *= factor
	rig.add_child(body)
	if not rig.build(body,info.id,true):
		last_error = "球员缺少骨架 · " + file
		return false
	rig.player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	rig.player.advance(index*0.16)
	runners.append(runner)
	_rigs.append(rig)
	_last_positions.append(Vector3.INF)
	if not indoor:
		if file == POMNI: _recolour(body,index)
		_kit(rig,index,file)
	# The supplied outline shell duplicates every skinned triangle. It is
	# invisible on distant runners and does not need another shadow pass.
	for mesh: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
		if mesh.get_active_material(0).resource_name == "OH_Outline_Material":
			mesh.hide()
	return true

func _recolour(body: Node3D, index: int) -> void:
	var colours := [Color("0096ef"), Color("113a84"), Color("b5f4ff")] if index < 5 else [Color("f34917"),Color("ff9516"),Color("fff1cc")]
	if index in [4,9]:
		colours[0] = Color("012b52") if index == 4 else Color("a51a0a")
	for mesh: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
		var original := mesh.get_active_material(0) as StandardMaterial3D
		if not original: continue
		var slot := ["material","Blue","Yellow"].find(original.resource_name)
		if slot < 0: continue
		var tint: Color = colours[slot]
		if not _kit_cache.has(tint):
			var kit := original.duplicate() as StandardMaterial3D
			kit.albedo_color = tint
			kit.roughness = 0.68
			kit.metallic = 0.0
			_kit_cache[tint] = kit
		mesh.set_surface_override_material(0,_kit_cache[tint])

func _kit(rig: Node3D, index: int, file: String) -> Node3D:
	var kit := Node3D.new()
	kit.name = "MatchKit"
	rig.add_child(kit)
	var colour := AZURE if index < 5 else TANGERINE
	var stripe := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.36
	ring.outer_radius = 0.398
	ring.rings = 40
	ring.ring_segments = 6
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = colour
	ring.material = mat
	stripe.mesh = ring
	stripe.position.y = 0.02
	stripe.scale.y = 0.16
	stripe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kit.add_child(stripe)
	if file.is_empty() or not rig.bones.has("spine"): return kit
	# Race numbers stay fixed to the back instead of hovering above heads.
	var number := Label3D.new()
	number.name = "ShirtNumber"
	number.text = str(NUMBERS[index])
	number.font_size = 96
	number.outline_size = 19
	number.modulate = Color.WHITE
	number.outline_modulate = Color("00305c") if index < 5 else Color("ab2400")
	number.pixel_size = 0.00185 if NUMBERS[index] < 10 else 0.00165
	number.double_sided = false
	number.rotation.y = PI
	number.position = Vector3(0.08,0.82,-0.091) if file == POMNI else Vector3(0,1.035,-0.056)
	kit.add_child(number)
	var anchor := _spine_transform(rig).affine_inverse() * number.transform
	_numbers.append({"rig":rig, "node":number, "anchor":anchor})
	return kit

func _spine_transform(rig: Node3D) -> Transform3D:
	var skeleton: Skeleton3D = rig.skeleton
	var spine := skeleton.get_bone_global_pose(rig.bones.spine)
	return rig.global_transform.affine_inverse() * skeleton.global_transform * spine

func tick(delta: float) -> void:
	if delta <= 0.0: return
	ball.tick(delta)
	game.avatar.update_pose(delta,false)
	for i in runners.size():
		var actor: Node3D = runners[i]
		var kick: float = actor.get_meta("kick_time",0.0)
		var volley: float = actor.get_meta("volley_time",0.0)
		if i > 0:
			var rig: Node3D = _rigs[i]
			var previous := _last_positions[i]
			var move := actor.position - previous if previous.is_finite() else Vector3.ZERO
			var speed := Vector2(move.x,move.z).length()/delta
			_last_positions[i] = actor.position
			var serving: bool = actor.get_meta("serve_ready",false)
			var state := "idle"
			if kick > 0.0: state = "kick"
			elif volley > 0.0 or serving: state = "volley"
			elif actor.position.y > 0.15: state = "jump"
			elif speed > 3.0: state = "run"
			elif speed > 0.15: state = "walk"
			var pace := 1.0
			if state in ["walk","run"]:
				pace = clampf(speed / (5.1 if state == "run" else 2.6),0.60,1.67)
			elif state == "volley":
				pace = Rig.LENGTHS.volley / 0.38
			rig.play_state(state)
			if serving:
				rig.player.seek(0.08,true)
			else:
				rig.player.advance(delta * pace)
			if actor.get_meta("keeper_hold",false):
				# Reuse the player's two-link IK after the keeper's stride.
				var target := rig.to_local(ball.global_position)
				actor._reach("r",target+Vector3(-0.118,-0.058,-0.066))
				actor._reach("l",target+Vector3(0.118,-0.058,-0.066))
		if kick > 0.0: actor.set_meta("kick_time",maxf(0.0,kick-delta))
		if volley > 0.0: actor.set_meta("volley_time",maxf(0.0,volley-delta))
	for tag in _numbers:
		tag.node.transform = _spine_transform(tag.rig) * tag.anchor

func _exit_tree() -> void:
	if is_instance_valid(_player_kit): _player_kit.queue_free()
