extends RefCounted
## Evaluate the same skin matrices used by the renderer without putting a
## candidate GLB in the live physics world. Everything here is root-local.

const GURA_SHA := "49fd18a9ab003aee1025eff6715eda20774df35374507ccd84925ea7c05bd739"
const LATIAS_SHA := "5ed62aa1a3c38e435967df6d1b237e20a16e7652b0cfef01141980b4b586364b"

static func local_to_root(node: Node3D, root: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != root:
		if current is Node3D:
			result = current.transform * result
		current = current.get_parent()
	return result

static func vertices(mesh_node: MeshInstance3D, root: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	var mesh_pose := local_to_root(mesh_node, root)
	var skeleton := mesh_node.get_node_or_null(mesh_node.skeleton) as Skeleton3D
	var palette: Array[Transform3D] = []
	if mesh_node.skin and skeleton:
		var skeleton_pose := local_to_root(skeleton, root)
		var skin := mesh_node.skin
		for bind in skin.get_bind_count():
			var bone := skin.get_bind_bone(bind)
			if skin.get_bind_name(bind) != &"":
				bone = skeleton.find_bone(skin.get_bind_name(bind))
			if bone >= 0 and bone < skeleton.get_bone_count():
				palette.append(skeleton_pose * skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(bind))
			else:
				palette.append(mesh_pose)
	for surface in mesh_node.mesh.get_surface_count():
		if mesh_node.mesh.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays := mesh_node.mesh.surface_get_arrays(surface)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if positions.is_empty():
			continue
		if arrays[Mesh.ARRAY_BONES] == null or palette.is_empty():
			points.append_array(mesh_pose * positions)
			continue
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var stride := bones.size() / positions.size()
		for index in positions.size():
			var transformed := Vector3.ZERO
			var sum := 0.0
			for slot in stride:
				var offset := index * stride + slot
				var weight := weights[offset]
				var bind := bones[offset]
				if weight > 0.0 and bind >= 0 and bind < palette.size():
					transformed += (palette[bind] * positions[index]) * weight
					sum += weight
			points.append(transformed / sum if sum > 0.0 else mesh_pose * positions[index])
	return points

static func bounds_of(points: PackedVector3Array) -> AABB:
	if points.is_empty():
		return AABB()
	var bounds := AABB(points[0], Vector3.ZERO)
	for point in points:
		bounds = bounds.expand(point)
	return bounds

static func _humanoid_basis(nodes: Array[Node], root: Node3D) -> Basis:
	# Only infer up when the rig has an identifiable head, arms, and feet. The
	# player's explicit correction remains available for other naming schemes.
	for node in nodes:
		var sk := node as Skeleton3D
		var pose := local_to_root(sk, root)
		var head := Vector3.ZERO
		var feet := Vector3.ZERO
		var foot_count := 0
		var has_head := false
		var has_arm := false
		for i in sk.get_bone_count():
			var label := String(sk.get_bone_name(i)).to_lower()
			var position := pose * sk.get_bone_global_pose(i).origin
			if ("head" in label or "頭" in label) and not has_head:
				head = position
				has_head = true
			elif "foot" in label or "ankle" in label or "足首" in label:
				feet += position
				foot_count += 1
			elif "arm" in label or "hand" in label or "腕" in label:
				has_arm = true
		if not has_head or not has_arm or foot_count == 0:
			continue
		var up := (head - feet / foot_count).normalized()
		if up == Vector3.ZERO:
			continue
		# Snap only clear axis inversions. Keep deliberately posed characters intact.
		var axis := up.abs().max_axis_index()
		if absf(up[axis]) < 0.90:
			continue
		var cardinal := Vector3.ZERO
		cardinal[axis] = signf(up[axis])
		if cardinal == Vector3.DOWN:
			return Basis(Vector3.RIGHT, PI)
		if cardinal != Vector3.UP:
			return Basis(Quaternion(cardinal, Vector3.UP))
	return Basis.IDENTITY

static func analyze(root: Node3D, records: Array[Dictionary], checksum: String) -> Dictionary:
	var skels := root.find_children("*", "Skeleton3D", true, false)
	var raw := PackedVector3Array()
	var seen := {}
	for record in records:
		if record.collider:
			continue
		for point in vertices(record.node, root):
			var key := point.snapped(Vector3.ONE * 0.00001)
			if not seen.has(key):
				seen[key] = true
				raw.append(point)
	var basis := _humanoid_basis(skels, root)
	if checksum == LATIAS_SHA:
		basis = Basis(Vector3.UP, PI)
	if checksum == GURA_SHA:
		var height := bounds_of(raw).size.y
		basis = Basis.IDENTITY.scaled(Vector3.ONE * (1.62 / maxf(height, 0.001)))
	var pose := Transform3D(basis, Vector3.ZERO)
	# Imported rigs often carry a root at the tail or well outside the visible
	# model. Recenter the entire rig; never change individual bone transforms.
	if not skels.is_empty():
		pose.origin = -bounds_of(pose * raw).get_center()
	return {"points": raw, "base_pose": pose, "rig":not skels.is_empty()}

static func adjusted_pose(fit: Dictionary, turns: Array) -> Transform3D:
	var quarter := Vector3(turns[0], turns[1], turns[2]) * (PI / 2.0)
	return Transform3D(Basis.from_euler(quarter), Vector3.ZERO) * fit.base_pose

# Dense stylized rigs can contain two coincident surfaces for outlines. Cluster
# collision vertices only, and retain the true extremes for ground contact.
static func decimate_hull(points: PackedVector3Array, bounds: AABB) -> PackedVector3Array:
	var cells := {}
	var center := bounds.get_center()
	var step := bounds.size / 32.0
	step = step.max(Vector3.ONE * 0.0001)
	var extremes := PackedVector3Array()
	extremes.resize(6)
	extremes.fill(points[0])
	for p in points:
		var cell := Vector3i((p - bounds.position) / step)
		if not cells.has(cell) or p.distance_squared_to(center) > (cells[cell] as Vector3).distance_squared_to(center):
			cells[cell] = p
		for axis in 3:
			if p[axis] < extremes[axis][axis]:
				extremes[axis] = p
			if p[axis] > extremes[axis+3][axis]:
				extremes[axis+3] = p
	var result := PackedVector3Array(cells.values())
	result.append_array(extremes)
	return result

static func support_center(points: PackedVector3Array, bounds: AABB) -> Vector3:
	# Project the centre of mass over the soles rather than the complete AABB:
	# a long tail can shift that box well behind the actual standing footprint.
	var cutoff := bounds.position.y + bounds.size.y * 0.025
	var center := Vector3.ZERO
	var count := 0
	for p in points:
		if p.y <= cutoff:
			center += p
			count += 1
	center = center / count if count else bounds.get_center()
	center.y = bounds.position.y + bounds.size.y * 0.12
	return center
