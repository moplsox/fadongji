extends RefCounted
## Convert the imported display space to a hand-relative frame (+Y towards tip).
## Authors can place GripPoint and TipPoint empties to override automatic fitting.

static func fit(visual: Node3D, bounds: AABB, length_m: float = 0.88) -> Node3D:
	var handle := Node3D.new()
	handle.name = "HeldModel"
	var longest := bounds.size.max_axis_index()
	var direction := Vector3.ZERO
	direction[longest] = 1.0
	var axis_length := maxf(bounds.size[longest], 0.001)
	var grip := bounds.get_center()
	var near_section := AABB()
	var far_section := AABB()
	var grip_marker := visual.find_child("GripPoint", true, false) as Node3D
	var tip_marker := visual.find_child("TipPoint", true, false) as Node3D
	if grip_marker and tip_marker:
		grip = _relative_pose(grip_marker, visual).origin
		var to_tip := _relative_pose(tip_marker, visual).origin - grip
		if to_tip.length_squared() > 0.000001:
			direction = to_tip.normalized()
			axis_length = to_tip.length()
	else:
		# Compare cross-sections inside each end. A flared knob at the very end
		# of the supplied bat is wider than its shaft, so end bounds alone fail.
		var near_at := bounds.position[longest] + axis_length * 0.17
		var far_at := bounds.end[longest] - axis_length * 0.17
		var sections := _sections(visual, longest, near_at, far_at)
		near_section = sections[0]
		far_section = sections[1]
		var near_is_grip := near_section.size.length_squared() <= far_section.size.length_squared()
		if not near_is_grip:
			direction = -direction
		var section: AABB = near_section if near_is_grip else far_section
		if section.size.length_squared() > 0.0:
			grip = section.get_center()
		grip[longest] = near_at if near_is_grip else far_at
	var rotation_to_hand := Basis(Quaternion(direction, Vector3.UP))
	var basis := rotation_to_hand.scaled(Vector3.ONE * length_m / axis_length)
	visual.transform = Transform3D(basis, -(basis * grip))
	handle.add_child(visual)
	return handle

static func _relative_pose(node: Node3D, root: Node3D) -> Transform3D:
	var transform_to_root := Transform3D.IDENTITY
	var cursor: Node = node
	while cursor != null and cursor != root:
		if cursor is Node3D:
			transform_to_root = cursor.transform * transform_to_root
		cursor = cursor.get_parent()
	return transform_to_root

static func _sections(root: Node3D, axis: int, near_at: float, far_at: float) -> Array[AABB]:
	var sections: Array[AABB] = [AABB(), AABB()]
	var seen: Array[bool] = [false, false]
	for item in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := item as MeshInstance3D
		if not mesh_node.visible or mesh_node.mesh == null: continue
		var pose := _relative_pose(mesh_node, root)
		var vertices := mesh_node.mesh.get_faces()
		# Bounded cost for detailed exhibition meshes used as handheld props.
		var stride := maxi(1, ceili(float(vertices.size()) / 30000.0)) * 3
		for index in range(0, vertices.size() - 2, stride):
			var tri := [pose * vertices[index], pose * vertices[index + 1], pose * vertices[index + 2]]
			for edge in 3:
				var a: Vector3 = tri[edge]
				var b: Vector3 = tri[(edge + 1) % 3]
				var span := b[axis] - a[axis]
				if absf(span) < 0.000001: continue
				for end_index in 2:
					var plane := near_at if end_index == 0 else far_at
					var t := (plane - a[axis]) / span
					if t < 0.0 or t > 1.0: continue
					var at := a.lerp(b, t)
					sections[end_index] = sections[end_index].expand(at) if seen[end_index] else AABB(at, Vector3.ZERO)
					seen[end_index] = true
	return sections
