class_name SandboxConnections
extends Node3D
## Runtime welds and hinges. The anchor is stored in A's local coordinates so it
## follows the assembly when the assembly is moved before saving.

var records: Array[Dictionary] = []
var last_error: String = ""
var _joints: Dictionary = {}


func connect_props(a: RigidBody3D, b: RigidBody3D, type: String, world_anchor: Vector3, world_axis: Vector3 = Vector3.UP, connection_id: String = "") -> Dictionary:
	last_error = ""
	if not is_instance_valid(a) or not is_instance_valid(b) or a == b:
		return _fail("请分别选择两个不同的道具。")
	if not is_inside_tree() or not a.is_inside_tree() or not b.is_inside_tree():
		return _fail("连接失败：道具尚未进入物理场景。")
	if type != "weld" and type != "hinge":
		return _fail("不支持的连接类型：" + type)
	if not world_anchor.is_finite() or not world_axis.is_finite() or world_axis.length_squared() < 0.0001:
		return _fail("连接点或转轴无效。")
	var a_id: String = str(a.get_meta("instance_id", ""))
	var b_id: String = str(b.get_meta("instance_id", ""))
	if a_id.is_empty() or b_id.is_empty() or a_id == b_id:
		return _fail("连接失败：道具缺少独立实例编号。")
	var id: String = connection_id
	if id.is_empty():
		id = "joint_" + Crypto.new().generate_random_bytes(12).hex_encode()
	if _joints.has(id):
		return _fail("连接编号重复：" + id)
	var axis: Vector3 = world_axis.normalized()
	var joint: Joint3D
	if type == "hinge":
		var hinge := HingeJoint3D.new()
		hinge.set_flag(HingeJoint3D.FLAG_USE_LIMIT, false)
		hinge.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, false)
		joint = hinge
	else:
		var weld := Generic6DOFJoint3D.new()
		# The coincident zero-width limits lock each linear and angular axis.
		for axis_index in range(3):
			_set_weld_axis(weld, axis_index)
		joint = weld
	joint.name = "Connection_" + id.validate_node_name()
	joint.exclude_nodes_from_collision = true
	add_child(joint)
	# Godot's hinge revolves around the joint's local Z axis.
	var reference: Vector3 = Vector3.UP if absf(axis.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x_axis: Vector3 = reference.cross(axis).normalized()
	var y_axis: Vector3 = axis.cross(x_axis).normalized()
	joint.global_transform = Transform3D(Basis(x_axis, y_axis, axis), world_anchor)
	joint.node_a = joint.get_path_to(a)
	joint.node_b = joint.get_path_to(b)
	_joints[id] = joint
	var inverse_a: Basis = a.global_basis.inverse()
	var inverse_b: Basis = b.global_basis.inverse()
	var record: Dictionary = {
		"id": id, "type": type, "a": a_id, "b": b_id,
		"position": _array(world_anchor), "axis": _array(axis),
		"local_anchor": _array(a.to_local(world_anchor)),
		"local_axis": _array((inverse_a * axis).normalized()),
		"local_anchor_b": _array(b.to_local(world_anchor)),
		"local_axis_b": _array((inverse_b * axis).normalized())
	}
	records.append(record)
	a.sleeping = false
	b.sleeping = false
	return record.duplicate(true)


func _set_weld_axis(joint: Generic6DOFJoint3D, axis_index: int) -> void:
	var lower_linear: int = Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT
	var upper_linear: int = Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT
	var lower_angular: int = Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT
	var upper_angular: int = Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT
	match axis_index:
		0:
			joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
			joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
			joint.set_param_x(lower_linear, 0.0)
			joint.set_param_x(upper_linear, 0.0)
			joint.set_param_x(lower_angular, 0.0)
			joint.set_param_x(upper_angular, 0.0)
		1:
			joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
			joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
			joint.set_param_y(lower_linear, 0.0)
			joint.set_param_y(upper_linear, 0.0)
			joint.set_param_y(lower_angular, 0.0)
			joint.set_param_y(upper_angular, 0.0)
		2:
			joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
			joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
			joint.set_param_z(lower_linear, 0.0)
			joint.set_param_z(upper_linear, 0.0)
			joint.set_param_z(lower_angular, 0.0)
			joint.set_param_z(upper_angular, 0.0)


func remove_connection(id: String) -> bool:
	if not _joints.has(id):
		return false
	var joint: Joint3D = _joints[id]
	_joints.erase(id)
	if is_instance_valid(joint):
		# Free immediately: undo can recreate the same id this frame.
		joint.free()
	for index in range(records.size() - 1, -1, -1):
		if str(records[index].get("id", "")) == id:
			records.remove_at(index)
	return true


func remove_for_prop(instance_id: String) -> Array[Dictionary]:
	var removed: Array[Dictionary] = []
	for record in records.duplicate(true):
		if str(record.get("a", "")) == instance_id or str(record.get("b", "")) == instance_id:
			removed.append(record.duplicate(true))
			remove_connection(str(record.get("id", "")))
	return removed


func restore(saved_records: Array, bodies: Dictionary) -> bool:
	last_error = ""
	var ids: Dictionary = {}
	# Validate the complete list before changing the existing connections.
	for value in saved_records:
		if not value is Dictionary:
			last_error = "连接记录格式不正确。"
			return false
		var record: Dictionary = value
		var id: String = str(record.get("id", ""))
		var a_id: String = str(record.get("a", ""))
		var b_id: String = str(record.get("b", ""))
		if id.is_empty() or ids.has(id) or _joints.has(id):
			last_error = "连接编号缺失或重复：" + id
			return false
		ids[id] = true
		if not bodies.has(a_id) or not bodies.has(b_id) or a_id == b_id:
			last_error = "连接所需的道具缺失：" + a_id + " / " + b_id
			return false
		if not bodies[a_id] is RigidBody3D or not bodies[b_id] is RigidBody3D:
			last_error = "连接引用的对象不是物理道具。"
			return false
		var anchor_value: Variant = record.get("local_anchor", record.get("position", null))
		var axis_value: Variant = record.get("local_axis", record.get("axis", null))
		if not _valid_vec(anchor_value) or not _valid_vec(axis_value):
			last_error = "连接的锚点或转轴损坏：" + id
			return false
		if _vector(axis_value).length_squared() < 0.0001:
			last_error = "连接的转轴长度为零：" + id
			return false
		if str(record.get("type", "")) not in ["weld", "hinge"]:
			last_error = "连接类型不受支持：" + id
			return false
	var created: Array[String] = []
	for value in saved_records:
		var record: Dictionary = value
		var a: RigidBody3D = bodies[str(record["a"])]
		var b: RigidBody3D = bodies[str(record["b"])]
		var anchor: Vector3 = _vector(record.get("position", [0, 0, 0]))
		var axis: Vector3 = _vector(record.get("axis", [0, 1, 0]))
		if record.has("local_anchor"):
			anchor = a.to_global(_vector(record["local_anchor"]))
		if record.has("local_axis"):
			axis = (a.global_basis * _vector(record["local_axis"])).normalized()
		var restored: Dictionary = connect_props(a, b, str(record["type"]), anchor, axis, str(record["id"]))
		if restored.is_empty():
			var error: String = last_error
			for id in created:
				remove_connection(id)
			last_error = error
			return false
		created.append(str(restored["id"]))
	return true


func clear_all() -> void:
	for id in _joints.keys():
		remove_connection(str(id))
	records.clear()
	last_error = ""


func _fail(message: String) -> Dictionary:
	last_error = message
	return {}


func _array(value: Vector3) -> Array:
	return [value.x, value.y, value.z]


func _vector(value: Array) -> Vector3:
	return Vector3(float(value[0]), float(value[1]), float(value[2]))


func _valid_vec(value: Variant) -> bool:
	if not value is Array or value.size() != 3:
		return false
	for number in value:
		if not (number is int or number is float) or not is_finite(float(number)):
			return false
	return true
