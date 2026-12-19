class_name SandboxAssets
extends RefCounted
## Runtime-only GLB library. No EditorImportPlugin or res:// import cache is needed.
## A map with COLLIDER_ meshes uses ONLY those meshes for static collision.

const ModelFit = preload("res://scripts/model_fit.gd")
const OsakaFit = preload("res://scripts/osaka_fit.gd")
const AutoRig = preload("res://scripts/auto_rig.gd")
const ROOT := "user://assets"
const INDEX := ROOT + "/index.json"
const MAX_BYTES := 256 * 1024 * 1024
const MAX_FACE_VERTICES := 3000000
const MAX_EXTENT := 10000.0

var entries: Dictionary = {}
# Rest-pose geometry is immutable per source revision and shared by all instances.
var _fits: Dictionary = {}
var _skins: Dictionary = {}
const MAX_CACHED_FITS := 12
var last_error := ""


func configure() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT))
	entries.clear()
	if not FileAccess.file_exists(INDEX):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	if not parsed is Dictionary or int(parsed.get("version", 0)) != 1:
		last_error = "资源库索引无法读取。原文件已保留，请检查 user://assets/index.json。"
		return
	var stored = parsed.get("assets", {})
	if stored is Dictionary:
		for key in stored:
			if stored[key] is Dictionary and _valid_id(str(key)):
				entries[str(key)] = stored[key]


func has_asset(id: String) -> bool:
	return entries.has(id) and FileAccess.file_exists(str(entries[id].get("path", "")))


func get_entry(id: String) -> Dictionary:
	return entries.get(id, {}).duplicate(true)


func import_glb(path: String, kind: String, preferred_id: String = "", require_skeleton := false, preview_only := false) -> String:
	last_error = ""
	if kind != "map" and kind != "prop":
		last_error = "请选择作为地图或作为道具导入。"
		return ""
	if not preferred_id.is_empty() and not _valid_id(preferred_id):
		last_error = "指定的资源 ID 不合法；只允许英文字母、数字、短横线和下划线。"
		return ""
	var data := _read_valid_glb(path)
	if data.is_empty():
		return ""
	var gltf_json: Dictionary = JSON.parse_string(data.slice(20, 20 + data.decode_u32(12)).get_string_from_utf8())
	var author_id := ""
	var gltf_asset = gltf_json.get("asset", {})
	if gltf_asset is Dictionary:
		var extras = gltf_asset.get("extras", {})
		if extras is Dictionary and extras.has("fieldworks_id"):
			if not extras.fieldworks_id is String or not _valid_id(extras.fieldworks_id):
				last_error = "GLB 的 fieldworks_id 无效；请使用英文字母、数字、短横线或下划线，不能填写路径。"
				return ""
			author_id = extras.fieldworks_id
			if not _valid_id("author_" + kind + "_" + author_id):
				last_error = "GLB 的 fieldworks_id 太长；加上资源类型后不得超过 96 个字符。"
				return ""
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	hash_context.update(data)
	var checksum := hash_context.finish().hex_encode()
	var id := preferred_id
	if id.is_empty():
		id = "author_" + kind + "_" + author_id if not author_id.is_empty() else "glb_" + kind + "_" + checksum.substr(0, 24)
	var turns: Array = entries.get(id, {}).get("orientation_quarters", [0, 0, 0])
	var scene := _parse_scene(path)
	if scene == null:
		return ""
	var rigged := not scene.find_children("*","Skeleton3D",true,false).is_empty()
	var records := _mesh_records(scene)
	if not _validate_geometry(records):
		scene.free()
		return ""
	# Validate the intended physical interpretation BEFORE touching the library.
	var usable := false
	var suggested_collision := "convex"
	if kind == "map":
		usable = _map_faces(records).size() >= 3
	else:
		var fit := _get_fit(scene, records, checksum)
		var points: PackedVector3Array = ModelFit.adjusted_pose(fit, turns) * fit.points
		scene.set_meta("preview_bounds", ModelFit.bounds_of(points))
		if require_skeleton and not rigged and not AutoRig.plausible(scene.get_meta("preview_bounds"),points):
			scene.free()
			last_error = AutoRig.ERROR
			return ""
		var collision_bounds := _bounds_of_points(points)
		# A flat mesh has a real, deliberately thickened box alternative. Do not
		# register an asset whose only available collision interpretation is invalid.
		usable = not points.is_empty() and collision_bounds.size.is_finite() and collision_bounds.size.length() > 0.001
		if usable and (fit.rig or not _has_volume(points) or points.size() > 100000):
			suggested_collision = "box"
	if not usable:
		last_error = "模型没有可生成碰撞的有效网格。请检查三角面、比例和 COLLIDER_ 网格。"
		scene.free()
		return ""
	var bounds := get_bounds(scene)
	scene.free()
	if entries.has(id) and str(entries[id].get("kind", "")) != kind:
		last_error = "该稳定 ID 已用于另一种资源类型，请使用新的变体 ID。"
		return ""
	# The fitting screen uses its own short-lived store. Validate identically
	# but do not overwrite a published revision until the user applies it.
	if preview_only:
		entries[id] = {"name":path.get_file().get_basename(),"kind":kind,"path":path,
			"sha256":checksum,"orientation_quarters":turns,"id":id}
		return id
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT))
	var destination := ROOT + "/" + id + ".glb"
	var pending := destination + ".pending"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:
		last_error = "无法复制资源到本机资源库，请检查磁盘空间。"
		return ""
	file.store_buffer(data)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		last_error = "资源复制未完成，原资源库未改变。"
		DirAccess.remove_absolute(ProjectSettings.globalize_path(pending))
		return ""
	# Keep a previous revision until both the blob and index are committed.
	var backup := destination + ".previous"
	var had_previous := FileAccess.file_exists(destination)
	if had_previous:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(backup))
		if DirAccess.rename_absolute(ProjectSettings.globalize_path(destination), ProjectSettings.globalize_path(backup)) != OK:
			last_error = "旧资源无法备份，导入已取消。"
			DirAccess.remove_absolute(ProjectSettings.globalize_path(pending))
			return ""
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(pending), ProjectSettings.globalize_path(destination)) != OK:
		if had_previous:
			DirAccess.rename_absolute(ProjectSettings.globalize_path(backup), ProjectSettings.globalize_path(destination))
		last_error = "无法完成资源复制，原资源已保留。"
		return ""
	var old_entries := entries.duplicate(true)
	entries[id] = {
		"id": id, "name": path.get_file().get_basename(), "kind": kind,
		"path": destination, "sha256": checksum, "bytes": data.size(),
		"size": [bounds.size.x, bounds.size.y, bounds.size.z],
		"origin_center": [bounds.get_center().x, bounds.get_center().y, bounds.get_center().z],
		"rigged": rigged, "author_id": author_id, "suggested_collision": suggested_collision, "orientation_quarters": turns,
		"imported_at": Time.get_datetime_string_from_system(true),
	}
	if not _write_index():
		entries = old_entries
		DirAccess.remove_absolute(ProjectSettings.globalize_path(destination))
		if had_previous:
			DirAccess.rename_absolute(ProjectSettings.globalize_path(backup), ProjectSettings.globalize_path(destination))
		return ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(backup))
	return id


func make_visual(id: String) -> Node3D:
	last_error = ""
	if not has_asset(id):
		last_error = "资源缺失：%s（%s）。请重新导入对应的 GLB。" % [str(entries.get(id, {}).get("name", id)), id]
		return null
	var root := _parse_scene(str(entries[id]["path"]))
	if root == null:
		return null
	var records := _mesh_records(root)
	for record in records:
		if bool(record.collider):
			(record.node as MeshInstance3D).visible = false
	if entries[id].get("kind") == "prop":
		var fit := _get_fit(root, records, str(entries[id].get("sha256", id)))
		var pose: Transform3D = ModelFit.adjusted_pose(fit, entries[id].get("orientation_quarters", [0, 0, 0]))
		var child := root.get_child(0) as Node3D
		child.transform = pose * child.transform
		var fitted: PackedVector3Array = pose * fit.points
		root.set_meta("preview_bounds", ModelFit.bounds_of(fitted))
		root.set_meta("collision_points", fitted)
		root.set_meta("is_rig", fit.rig)
	return root

func rig_signature(id: String) -> String:
	var turns: Array = entries[id].get("orientation_quarters",[0,0,0])
	return str(entries[id].get("sha256",id)) + str(Vector3i(turns[0],turns[1],turns[2]))

func character_source(id: String) -> Node3D:
	var model := make_visual(id)
	if model and entries[id].kind == "prop" and entries[id].get("sha256","") == OsakaFit.SHA:
		OsakaFit.prepare(model,entries[id].get("orientation_quarters",[0,0,0]))
	return model

func make_character(id: String, allow_static := false) -> Node3D:
	var model := character_source(id)
	if not model or model.get_meta("is_rig",false): return model
	if not model.has_meta("collision_points"):
		model.free()
		last_error = "请导入人形模型。"
		return null
	if not AutoRig.plausible(get_bounds(model),model.get_meta("collision_points")):
		if allow_static: return model
		model.free()
		last_error = AutoRig.ERROR
		return null
	var signature := rig_signature(id)
	var joints := AutoRig.read(id,signature,model)
	var key := signature + str(joints)
	if not _skins.has(key):
		if _skins.size() >= 4: _skins.erase(_skins.keys()[0])
		_skins[key] = {}
	var problem := AutoRig.bind(model,joints,_skins[key])
	if problem != "" and not allow_static:
		model.free()
		last_error = problem
		return null
	return model

func _get_fit(root: Node3D, records: Array[Dictionary], checksum: String) -> Dictionary:
	if not _fits.has(checksum):
		if _fits.size() >= MAX_CACHED_FITS:
			_fits.erase(_fits.keys()[0])
		_fits[checksum] = ModelFit.analyze(root, records, checksum)
	return _fits[checksum]

func set_orientation(id: String, axis_quarter_turns: Vector3i) -> bool:
	last_error = ""
	if not has_asset(id) or entries[id].get("kind") != "prop":
		last_error = "请选择已导入的模型调整朝向。"
		return false
	var turn := Vector3i(posmod(axis_quarter_turns.x, 4), posmod(axis_quarter_turns.y, 4), posmod(axis_quarter_turns.z, 4))
	var old: Dictionary = entries[id].duplicate(true)
	entries[id]["orientation_quarters"] = [turn.x, turn.y, turn.z]
	var visual := make_visual(id)
	if visual == null:
		entries[id] = old
		return false
	var bounds := get_bounds(visual)
	visual.free()
	entries[id]["size"] = [bounds.size.x, bounds.size.y, bounds.size.z]
	var center := bounds.get_center()
	entries[id]["origin_center"] = [center.x, center.y, center.z]
	if not _write_index():
		entries[id] = old
		return false
	return true


func make_map(id: String) -> Node3D:
	var root := make_visual(id)
	if root == null:
		return null
	var records := _mesh_records(root)
	if not _validate_geometry(records):
		root.free()
		return null
	var faces := _map_faces(records)
	if faces.size() < 3:
		last_error = "地图没有有效的静态碰撞三角面。"
		root.free()
		return null
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var body := StaticBody3D.new()
	body.name = "RuntimeMapCollision"
	body.collision_layer = 1
	body.collision_mask = 2 | 4
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	root.add_child(body)
	root.set_meta("asset_id", id)
	root.set_meta("bounds", get_bounds(root))
	var spawn := _find_spawn(root, Transform3D.IDENTITY)
	root.set_meta("has_spawn", bool(spawn.found))
	if bool(spawn.found):
		root.set_meta("spawn_transform", spawn.transform)
	return root


func make_prop(id: String, collision_mode: String = "convex", uniform_scale: float = 1.0) -> RigidBody3D:
	last_error = ""
	if collision_mode != "convex" and collision_mode != "box":
		last_error = "碰撞方式必须为凸包或盒形。"
		return null
	if not is_finite(uniform_scale) or uniform_scale < 0.01 or uniform_scale > 100.0:
		last_error = "道具比例须在 0.01 到 100 之间。"
		return null
	var visual := make_visual(id)
	if visual == null:
		return null
	var points: PackedVector3Array = visual.get_meta("collision_points", PackedVector3Array())
	if points.is_empty():
		points = _prop_points(_mesh_records(visual), 1.0)
	points = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * uniform_scale), Vector3.ZERO) * points
	if points.is_empty():
		last_error = "道具没有可见网格。COLLIDER_ 网格只用于地图碰撞。"
		visual.free()
		return null
	var box := _bounds_of_points(points)
	if box.size.max_axis_index() >= 0 and box.size[box.size.max_axis_index()] > 300.0:
		last_error = "缩放后道具超过 300 米，请降低比例。"
		visual.free()
		return null
	var collision := CollisionShape3D.new()
	if collision_mode == "box":
		var shape := BoxShape3D.new()
		shape.size = Vector3(maxf(box.size.x, 0.025), maxf(box.size.y, 0.025), maxf(box.size.z, 0.025))
		collision.shape = shape
		collision.position = box.get_center()
	else:
		if not _has_volume(points):
			last_error = "道具网格近似平面，无法生成稳定凸包。请选择盒形碰撞，或在 Blender 中增加厚度。"
			visual.free()
			collision.free()
			return null
		if points.size() > 100000 and visual.get_meta("is_rig", false):
			points = ModelFit.decimate_hull(points, box)
		if points.size() > 100000:
			last_error = "道具网格过于复杂（超过 10 万个碰撞点），请使用盒形碰撞或简化网格。"
			visual.free()
			collision.free()
			return null
		var shape := ConvexPolygonShape3D.new()
		shape.points = points
		collision.shape = shape
	var body := RigidBody3D.new()
	body.name = "ImportedProp"
	body.collision_layer = 2
	body.collision_mask = 1 | 2 | 4
	body.mass = clampf(box.size.x * box.size.y * box.size.z * 20.0, 0.3, 80.0)
	if visual.get_meta("is_rig", false):
		# Keep tall display figures and tail-heavy flyers stable on release.
		body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		body.center_of_mass = ModelFit.support_center(points, box)
	body.continuous_cd = true
	body.linear_damp = 0.25
	body.angular_damp = 0.6
	var material := PhysicsMaterial.new()
	material.friction = 0.8
	material.bounce = 0.06
	body.physics_material_override = material
	visual.scale = Vector3.ONE * uniform_scale
	body.add_child(visual)
	body.add_child(collision)
	body.set_meta("asset_id", id)
	body.set_meta("collision_mode", collision_mode)
	body.set_meta("asset_scale", uniform_scale)
	body.set_meta("bounds", box)
	return body


func get_bounds(node: Node3D) -> AABB:
	if node.has_meta("preview_bounds"):
		return node.get_meta("preview_bounds")
	if node.has_meta("bounds"):
		return node.get_meta("bounds")
	var points := PackedVector3Array()
	for record in _mesh_records(node):
		if bool(record.collider):
			continue
		var mesh_node := record.node as MeshInstance3D
		var box := mesh_node.mesh.get_aabb()
		var transform: Transform3D = record.transform
		for i in 8:
			points.append(transform * box.get_endpoint(i))
	return _bounds_of_points(points)


func map_spawn(root: Node3D) -> Transform3D:
	if root.has_meta("spawn_transform"):
		return root.get_meta("spawn_transform") as Transform3D
	var result := _find_spawn(root, Transform3D.IDENTITY)
	root.set_meta("has_spawn", bool(result.found))
	return result.transform as Transform3D


func _read_valid_glb(path: String) -> PackedByteArray:
	if path.get_extension().to_lower() != "glb":
		last_error = "第一版只支持自包含的 .glb 文件。请从 Blender 导出 glTF Binary。"
		return PackedByteArray()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		last_error = "无法打开文件，请确认文件仍在原位置且允许读取。"
		return PackedByteArray()
	var length := file.get_length()
	if length < 20 or length > MAX_BYTES:
		last_error = "GLB 文件无效或超过 256 MB 限制。"
		return PackedByteArray()
	var bytes := file.get_buffer(length)
	file.close()
	if bytes.size() != length or bytes.decode_u32(0) != 0x46546C67 or bytes.decode_u32(4) != 2 or bytes.decode_u32(8) != length:
		last_error = "文件不是完整的 glTF 2.0 GLB，可能已损坏或被截断。"
		return PackedByteArray()
	var json_length := bytes.decode_u32(12)
	if bytes.decode_u32(16) != 0x4E4F534A or json_length <= 0 or json_length + 20 > length:
		last_error = "GLB 缺少有效的场景数据。"
		return PackedByteArray()
	var json = JSON.parse_string(bytes.slice(20, 20 + json_length).get_string_from_utf8())
	if not json is Dictionary:
		last_error = "GLB 场景数据损坏，无法解析。"
		return PackedByteArray()
	for category in ["buffers", "images"]:
		for item in json.get(category, []):
			if item is Dictionary and item.has("uri") and not str(item.uri).begins_with("data:"):
				last_error = "文件包含外部贴图或缓冲区：%s。请在 Blender 中打包并导出自包含 GLB。" % str(item.uri)
				return PackedByteArray()
	return bytes


func _parse_scene(path: String) -> Node3D:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var error := document.append_from_file(path, state)
	if error != OK:
		last_error = "GLB 解析失败（错误 %d）。请重新从 Blender 导出，确认网格和贴图已打包。" % error
		return null
	var generated := document.generate_scene(state)
	if generated == null:
		last_error = "GLB 无法生成场景，文件可能缺少有效节点。"
		return null
	var wrapper := Node3D.new()
	wrapper.name = "ImportedGLB"
	wrapper.add_child(generated)
	_enable_vertex_paint(wrapper)
	_sanitize_nodes(generated)
	return wrapper


func _enable_vertex_paint(scene: Node) -> void:
	# Runtime GLTFDocument may load COLOR_0 but leave the material flag off.
	# glTF colours are linear factors multiplied by the base colour and texture.
	# Only replace painted surfaces, as unpainted ones can share the material.
	var variants := {}
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = node.mesh
		if not mesh:
			continue
		for i in mesh.get_surface_count():
			if not (mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR):
				continue
			var original := mesh.surface_get_material(i)
			if original and (not original is BaseMaterial3D or original.vertex_color_use_as_albedo):
				continue
			if not variants.has(original):
				var painted: BaseMaterial3D = original.duplicate() if original else StandardMaterial3D.new()
				painted.vertex_color_use_as_albedo = true
				painted.vertex_color_is_srgb = false
				variants[original] = painted
			mesh.surface_set_material(i, variants[original])


func _sanitize_nodes(node: Node) -> void:
	# Never inherit exported physics or autoplay animations: this game owns physics.
	if node is AnimationPlayer:
		(node as AnimationPlayer).stop()
	if node is CollisionObject3D:
		(node as CollisionObject3D).collision_layer = 0
		(node as CollisionObject3D).collision_mask = 0
	if node is RigidBody3D:
		(node as RigidBody3D).freeze = true
	if node is CollisionShape3D:
		(node as CollisionShape3D).disabled = true
	if node is CollisionPolygon3D:
		(node as CollisionPolygon3D).disabled = true
	for child in node.get_children():
		_sanitize_nodes(child)


func _mesh_records(root: Node3D) -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	_collect_meshes(root, Transform3D.IDENTITY, false, records, true)
	return records


func _collect_meshes(node: Node, parent_transform: Transform3D, hidden_collider: bool, records: Array[Dictionary], is_root: bool = false) -> void:
	var transform := parent_transform
	if node is Node3D and not is_root:
		transform = parent_transform * (node as Node3D).transform
	var collider := hidden_collider or str(node.name).begins_with("COLLIDER_")
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		records.append({"node": node, "transform": transform, "collider": collider})
	for child in node.get_children():
		_collect_meshes(child, transform, collider, records)


func _validate_geometry(records: Array[Dictionary]) -> bool:
	if records.is_empty():
		last_error = "文件没有网格。请确认 Blender 导出选项包含网格物体，而不只有空物体或灯光。"
		return false
	var count := 0
	var valid_count := 0
	for record in records:
		var mesh := (record.node as MeshInstance3D).mesh
		var transform: Transform3D = record.transform
		if not transform.origin.is_finite() or not transform.basis.x.is_finite() or not transform.basis.y.is_finite() or not transform.basis.z.is_finite():
			last_error = "模型节点含无效坐标或缩放，请在 Blender 中清理变换后重新导出。"
			return false
		var faces := mesh.get_faces()
		count += faces.size()
		if count > MAX_FACE_VERTICES:
			last_error = "模型超过 100 万个三角面的导入上限，请先简化网格。"
			return false
		for point in faces:
			var p := transform * point
			if not p.is_finite() or p.abs().max_axis_index() < 0 or p.abs()[p.abs().max_axis_index()] > MAX_EXTENT:
				last_error = "模型坐标超出 10 千米范围或包含无效数值。请统一为米制并检查原点。"
				return false
		for i in range(0, faces.size() - 2, 3):
			var a := transform * faces[i]
			var b := transform * faces[i + 1]
			var c := transform * faces[i + 2]
			if (b - a).cross(c - a).length_squared() > 0.000000000001:
				valid_count += 3
	if valid_count < 3:
		last_error = "网格没有三角面。请将曲线、文字等转换为网格后重新导出。"
		return false
	return true


func _map_faces(records: Array[Dictionary]) -> PackedVector3Array:
	var explicit_collision := false
	for record in records:
		if bool(record.collider):
			explicit_collision = true
			(record.node as MeshInstance3D).visible = false
	var result := PackedVector3Array()
	for record in records:
		if explicit_collision and not bool(record.collider):
			continue
		var mesh_node := record.node as MeshInstance3D
		var transform: Transform3D = record.transform
		var faces := mesh_node.mesh.get_faces()
		for i in range(0, faces.size() - 2, 3):
			var a := transform * faces[i]
			var b := transform * faces[i + 1]
			var c := transform * faces[i + 2]
			if (b - a).cross(c - a).length_squared() > 0.000000000001:
				result.append(a)
				result.append(b)
				result.append(c)
	return result


func _prop_points(records: Array[Dictionary], uniform_scale: float) -> PackedVector3Array:
	var result := PackedVector3Array()
	var seen: Dictionary = {}
	for record in records:
		if bool(record.collider):
			continue
		var mesh_node := record.node as MeshInstance3D
		var transform: Transform3D = record.transform
		for vertex in mesh_node.mesh.get_faces():
			var point := (transform * vertex) * uniform_scale
			var key := point.snapped(Vector3.ONE * 0.0001)
			if not seen.has(key):
				seen[key] = true
				result.append(point)
	return result


func _has_volume(points: PackedVector3Array) -> bool:
	if points.size() < 4:
		return false
	var a := points[0]
	var b := a
	var max_distance := 0.0
	for point in points:
		var distance := a.distance_squared_to(point)
		if distance > max_distance:
			max_distance = distance
			b = point
	if max_distance < 0.000001:
		return false
	var ab := (b - a).normalized()
	var normal := Vector3.ZERO
	max_distance = 0.0
	for point in points:
		var cross := ab.cross(point - a)
		if cross.length_squared() > max_distance:
			max_distance = cross.length_squared()
			normal = cross
	if max_distance < 0.00000001:
		return false
	normal = normal.normalized()
	for point in points:
		if absf(normal.dot(point - a)) > 0.0001:
			return true
	return false


func _bounds_of_points(points: PackedVector3Array) -> AABB:
	if points.is_empty():
		return AABB()
	var result := AABB(points[0], Vector3.ZERO)
	for point in points:
		result = result.expand(point)
	return result


func _find_spawn(node: Node, parent_transform: Transform3D, is_root: bool = true) -> Dictionary:
	var transform := parent_transform
	if node is Node3D and not is_root:
		transform = parent_transform * (node as Node3D).transform
	if str(node.name) == "SpawnPoint":
		return {"found": true, "transform": transform}
	for child in node.get_children():
		var result := _find_spawn(child, transform, false)
		if bool(result.found):
			return result
	return {"found": false, "transform": Transform3D.IDENTITY}


func _valid_id(id: String) -> bool:
	if id.is_empty() or id.length() > 96:
		return false
	for character in id:
		if not ((character >= "a" and character <= "z") or (character >= "A" and character <= "Z") or (character >= "0" and character <= "9") or character == "_" or character == "-"):
			return false
	return true


func _write_index() -> bool:
	var temporary := INDEX + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		last_error = "无法写入资源库索引，导入已取消。"
		return false
	file.store_string(JSON.stringify({"version": 1, "assets": entries}, "\t"))
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		last_error = "资源库索引写入失败，导入已取消。"
		return false
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(INDEX)) != OK:
		last_error = "资源库索引替换失败，导入已取消。"
		return false
	return true
