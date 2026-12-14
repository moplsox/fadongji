extends RefCounted
## Scout the player's actual world. The audience looks down local −Z, while
## every performer's two possible marks (walk forward/back) stay over a floor.
const BLOCKERS := 1 | 2 | 8
const HARBOR_IDS := ["author_map_harbor_sports_v1", "match_harbor_sports_v1"]
var _space: PhysicsDirectSpaceState3D
var _hidden: Array[Node3D] = []
var _lane := PhysicsShapeQueryParameters3D.new()
var _lens := PhysicsShapeQueryParameters3D.new()

static func has_park(host: Node) -> bool:
	return host.playing and is_instance_valid(host.map_root) and host.map_root.get_meta("asset_id","") in HARBOR_IDS

func prepare(host: Node, stage: Node3D, actors: Array, location: String, wide_distance: float) -> bool:
	_space = stage.get_world_3d().direct_space_state
	var box := BoxShape3D.new()
	box.size = Vector3(1.05,2.32,1.78)
	_lane.shape = box
	_lane.collision_mask = BLOCKERS
	var lens := SphereShape3D.new()
	lens.radius = 0.105
	_lens.shape = lens
	_lens.collision_mask = BLOCKERS
	if location == "park":
		if not has_park(host): return false
		stage.global_transform = Transform3D(Basis(Vector3.UP,PI),Vector3(6,0.68,121))
		return _fits(stage,actors,wide_distance)
	var player: Node3D = host.player
	var forward := -player.global_basis.z
	forward.y = 0
	forward = forward.normalized()
	var basis := Basis.looking_at(forward,Vector3.UP)
	# Prefer the current line of sight. Search closer and slightly to either
	# side before asking the director to move. Never place behind a wall.
	for offset in [0.0,1.65,-1.65,3.1,-3.1]:
		for distance in [wide_distance+0.5,4.0,3.15,6.5,8.0]:
			var point: Vector3 = player.global_position + forward * distance + basis.x * offset
			if not _clear(player.global_position+Vector3.UP*1.35,point+Vector3.UP*1.35): continue
			stage.global_transform = Transform3D(basis,point)
			if _fits(stage,actors,wide_distance): return true
	return false

func _clear(a: Vector3, b: Vector3) -> bool:
	return _space.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,BLOCKERS)).is_empty()

func _fits(stage: Node3D, actors: Array, wide: float) -> bool:
	var feet := PackedFloat32Array()
	for actor in actors:
		var mark: Vector3 = actor.origin
		var y := 0.0
		for z in [-0.25,0.15,0.55]:
			var point := stage.to_global(mark+Vector3.BACK*z)
			var floor_hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(
				point+Vector3.UP*0.90,point-Vector3.UP*2.6,1))
			if not floor_hit or floor_hit.normal.y < 0.995: return false
			if z == -0.25: y = floor_hit.position.y
			if absf(floor_hit.position.y-y) > 0.035: return false
			if not feet.is_empty() and absf(feet[0]-y) > 0.16: return false
		var center := stage.to_global(mark+Vector3.BACK*0.15)
		center.y = y+1.24
		_lane.transform = Transform3D(stage.global_basis,center)
		if not _space.intersect_shape(_lane,1).is_empty(): return false
		feet.append(y)
	var eye := stage.to_global(Vector3(0,0.94+wide*0.095,0.12+wide))
	eye.y += feet[0]-stage.global_position.y
	for i in actors.size():
		var shoulder := stage.to_global(actors[i].origin)
		shoulder.y = feet[i]+1.2
		if not _clear(shoulder,eye) or not _clear(shoulder-Vector3.UP*0.85,eye): return false
	stage.global_position.y = feet[0]
	for i in actors.size():
		actors[i].origin.y = feet[i]-feet[0]+0.006
	return true

func clear_frame(stage: Node3D, from: Vector3, to: Vector3) -> float:
	var motion := stage.global_basis * (to-from)
	_lens.transform = Transform3D(Basis.IDENTITY,stage.to_global(from))
	_lens.motion = motion
	return _space.cast_motion(_lens)[0]

func hide_interruptions(host: Node) -> void:
	_hide(host.player)
	for group in ["harbor_gates","theater_extras","sandbox_npc"]:
		for obj in host.get_tree().get_nodes_in_group(group):
			if not host.is_ancestor_of(obj): continue
			if group == "sandbox_npc":
				_hide(obj.title)
				_hide(obj.speech)
			else: _hide(obj)

func _hide(obj: Node3D) -> void:
	if obj.visible:
		_hidden.append(obj)
		obj.hide()

func restore() -> void:
	for obj in _hidden:
		if is_instance_valid(obj): obj.show()
	_hidden.clear()
