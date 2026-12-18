extends Node3D

const Actor = preload("res://scripts/npc_actor.gd")
const Rig = preload("res://scripts/npc_rig.gd")
const Social = preload("res://scripts/npc_social.gd")
const LIMIT := 32
const ModelFit = preload("res://scripts/model_fit.gd")
var game: Node
var last_error := ""
var social := Social.new()

func setup(host: Node) -> void:
	game = host
	social.setup(self)

func _physics_process(delta: float) -> void:
	if game and game.playing and not game.ui.is_open():
		social.tick(delta)

func handle_social_input(event: InputEvent) -> bool:
	return social.handle_input(event)

func social_hint() -> String:
	return social.hint()

static func is_gura_entry(entry: Dictionary) -> bool:
	# Recognise the supplied model by contents, including older cached imports and renamed files.
	return entry.get("sha256","") == ModelFit.GURA_SHA or entry.get("id","") == "glb_prop_" + ModelFit.GURA_SHA.left(24)

func is_unarmed_only(asset_id: String) -> bool:
	return is_gura_entry(game.assets.get_entry(asset_id))

func spawn_npc(asset_id: String, weapon_id := "") -> bool:
	last_error = ""
	if get_child_count() >= LIMIT: return _fail("每个沙盒最多可放置 32 个 NPC。")
	var forward: Vector3 = -game.player.global_basis.z
	for distance in [3.1,4.5,2.1]:
		for side in [0.0,1.3,-1.3]:
			var center: Vector3 = game.player.global_position+forward*distance+game.player.global_basis.x*side
			var ray := PhysicsRayQueryParameters3D.create(center+Vector3.UP*2.8,center-Vector3.UP*5,1)
			var floor_hit := get_world_3d().direct_space_state.intersect_ray(ray)
			if floor_hit.is_empty() or floor_hit.normal.y < 0.73: continue
			var point: Vector3 = floor_hit.position+Vector3.UP*0.04
			var space := PhysicsShapeQueryParameters3D.new()
			var capsule := CapsuleShape3D.new()
			capsule.radius = 0.32
			capsule.height = 1.72
			space.shape = capsule
			space.transform.origin = point+Vector3.UP*0.87
			space.collision_mask = 15
			if not get_world_3d().direct_space_state.intersect_shape(space,1).is_empty(): continue
			return _spawn(asset_id,weapon_id,point,atan2(-forward.x,-forward.z),100,Crypto.new().generate_random_bytes(10).hex_encode())
	return _fail("前方没有可供 NPC 站立的空地，请换一个位置。")

func _spawn(id: String, weapon_id: String, point: Vector3, yaw: float, hp: int, uid: String) -> bool:
	var visual: Node3D = game.assets.make_character(id)
	if not visual: return _fail(game.assets.last_error)
	if not Rig.skeleton_of(visual):
		visual.free()
		return _fail("NPC 需要带 Skeleton3D 骨骼的 GLB。")
	var mesh_bounds: AABB = game.assets.get_bounds(visual)
	if mesh_bounds.size.y < 0.00001:
		visual.free()
		return _fail("角色的高度无效。")
	var use_fists := is_unarmed_only(id)
	if use_fists: weapon_id = ""
	var weapon: Node3D
	var weapon_bounds := AABB()
	if not weapon_id.is_empty():
		weapon = game.assets.make_visual(weapon_id)
		if not weapon:
			visual.free()
			return _fail(game.assets.last_error)
		weapon_bounds = game.assets.get_bounds(weapon)
	var actor := Actor.new()
	actor.name = ("NPC_"+uid).validate_node_name()
	add_child(actor)
	actor.position = point
	actor.rotation.y = yaw
	actor.setup(self,visual,mesh_bounds,id,weapon,weapon_bounds,weapon_id,hp,uid,use_fists)
	return true

func forget_target(target: Node3D) -> void:
	for actor in get_children():
		if not actor.is_in_group("sandbox_npc"): continue
		if actor.aggressor and actor.aggressor.get_ref() == target: actor.aggressor = null
		if actor.aim_for == target:
			actor.aim_for = null
			actor.swing = 0.0
			actor.seek_in = 0.0

func clear_all() -> void:
	social.reset()
	for actor in get_children():
		remove_child(actor)
		actor.queue_free()

func snapshot() -> Array:
	var states := []
	for actor in get_children():
		if actor is CharacterBody3D and actor.hp > 0 and not actor.is_queued_for_deletion():
			var p: Vector3 = actor.position
			states.append({"asset_id":actor.asset_id,"weapon_id":actor.weapon_id,"position":[p.x,p.y,p.z],"yaw":actor.rotation.y,"hp":actor.hp,"instance_id":actor.instance_id})
	return states

func restore(states: Array) -> bool:
	if states.size() > LIMIT: return _fail("NPC 数量超过上限。")
	var existing := get_children()
	for state in states:
		var p: Array = state.position
		if not _spawn(state.asset_id,state.weapon_id,Vector3(p[0],p[1],p[2]),state.yaw,int(state.hp),state.instance_id):
			for actor in get_children():
				if actor not in existing:
					remove_child(actor)
					actor.queue_free()
			return false
	social.reset()
	for actor in existing:
		remove_child(actor)
		actor.queue_free()
	return true

func import_motion(path: String, id: String, slot: String) -> bool:
	if slot == "attack" and is_unarmed_only(id): return _fail("Gura 使用固定的普通挥拳动作，请为她选择待机、行走或受击动作槽。")
	if not slot in Rig.SLOTS: return _fail("动作槽必须是待机、行走、挥击或受击。")
	var bytes: PackedByteArray = game.assets._read_valid_glb(path)
	if bytes.is_empty(): return _fail(game.assets.last_error)
	var source_doc := GLTFDocument.new()
	var state := GLTFState.new()
	if source_doc.append_from_buffer(bytes,"",state) != OK: return _fail("无法解析动作 GLB。")
	var source := source_doc.generate_scene(state) as Node3D
	if not source: return _fail("动作 GLB 没有场景。")
	var target: Node3D = game.assets.make_character(id)
	if not target:
		source.free()
		return _fail(game.assets.last_error)
	var temporary := Rig.new()
	temporary.name = "Rig"
	target.name = "Visual"
	add_child(temporary)
	temporary.hide()
	temporary.add_child(target)
	temporary.add_child(source)
	var converted: Animation
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	var source_hash := digest.finish().hex_encode()
	if temporary.build(target,id):
		converted = temporary.retarget(source,slot,slot == "walk" and source_hash == Rig.BRISK_SHA256)
	temporary.free()
	if not converted: return _fail("找不到与目标骨架相匹配的旋转动画轨道。")
	converted.set_meta("source_glb_sha256",source_hash)
	var dest: String = Rig.motion_path(id,slot)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dest.get_base_dir()))
	var pending := dest.get_basename()+".tmp.res"
	if ResourceSaver.save(converted,pending) != OK or DirAccess.rename_absolute(pending,dest) != OK:
		return _fail("无法写入本机动作库。")
	for actor in get_children():
		if actor is CharacterBody3D and actor.asset_id == id:
			actor.rig.install(slot,converted)
	return true

func _fail(message: String) -> bool:
	last_error = message
	return false
