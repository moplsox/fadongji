extends SceneTree
## godot --headless --path . --fixed-fps 120 --script tests/model_fit.gd -- <gawr_gura.glb> <latias.glb>
const Store = preload("res://scripts/asset_store.gd")
const Fit = preload("res://scripts/model_fit.gd")
var results := {}
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var ground := StaticBody3D.new()
	stage.add_child(ground)
	var collider := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(80, 1, 80)
	collider.shape = floor_box
	ground.add_child(collider)
	ground.position.y = -0.5
	_check_inverted_rig()
	var library := Store.new()
	library.configure()
	for path in OS.get_cmdline_user_args():
		var id := library.import_glb(path, "prop")
		if id.is_empty():
			record(path.get_file(), false, {"error":library.last_error})
			continue
		library.set_orientation(id, Vector3i.ZERO)
		var fitted := library.make_visual(id)
		var visual_bounds := library.get_bounds(fitted)
		var checksum := FileAccess.get_sha256(path)
		var skeleton := fitted.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var forward := Vector3.ZERO
		if checksum == Fit.LATIAS_SHA:
			var frame := Fit.local_to_root(skeleton, fitted)
			var head := frame * skeleton.get_bone_global_pose(skeleton.find_bone("Head_023")).origin
			var tail := frame * skeleton.get_bone_global_pose(skeleton.find_bone("Tail_010")).origin
			forward = (head-tail).normalized()
			record("latias_head_to_tail_axis", forward.z < -0.9, {"tail_to_head":str(forward)})
		fitted.free()
		for mode in ["box", "convex"]:
			var body := library.make_prop(id, mode)
			if not body:
				record(path.get_file()+"_"+mode, false, {"error":library.last_error})
				continue
			var visual := body.get_child(0) as Node3D
			var posed_points := PackedVector3Array()
			for mesh in visual.find_children("*", "MeshInstance3D", true, false):
				if mesh.visible:
					posed_points.append_array(Fit.vertices(mesh, visual))
			var start := body.global_basis if body.is_inside_tree() else Basis.IDENTITY
			stage.add_child(body)
			body.position.y = -visual_bounds.position.y + 0.45
			for i in 450: await physics_frame
			var actual := Fit.bounds_of(body.global_transform * posed_points)
			var upright := body.global_basis.y.normalized().dot(start.y)
			record(path.get_file()+"_"+mode+"_floor", absf(actual.position.y)<0.045 and upright > 0.90,
				{"sole_height_m":actual.position.y, "up_dot":upright, "bounds_m":str(visual_bounds), "vel":body.linear_velocity.length()})
			body.free()
		# Apply a manual half turn, restart the library, and verify the same rig.
		if checksum == Fit.LATIAS_SHA:
			var changed := library.set_orientation(id, Vector3i(2,0,0))
			var reload := Store.new()
			reload.configure()
			var oriented := reload.make_visual(id)
			var sk := oriented.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
			var frame := Fit.local_to_root(sk, oriented)
			var direction := frame.basis * (sk.get_bone_global_pose(sk.find_bone("Head_023")).origin - sk.get_bone_global_pose(sk.find_bone("Tail_010")).origin)
			record("manual_flip_after_restart", changed and direction.normalized().dot(forward) < -0.99, {"tail_to_head":str(direction.normalized())})
			oriented.free()
			library.set_orientation(id, Vector3i.ZERO)
	var output := FileAccess.open("res://evidence/model_fit.json", FileAccess.WRITE)
	output.store_string(JSON.stringify({"checks":results, "failures":failures, "godot":Engine.get_version_info().string}, "\t"))
	print("MODEL_FIT failures=",failures)
	quit(int(failures>0))

func record(label: String, passed: bool, data: Dictionary) -> void:
	data.passed = passed
	results[label] = data
	if not passed: failures += 1
	print(label, " ", data)

func _check_inverted_rig() -> void:
	var wrapper := Node3D.new()
	var sk := Skeleton3D.new()
	sk.rotation.x = PI
	wrapper.add_child(sk)
	for item in [["Head", Vector3(0, 1.5, 0)], ["LeftFoot", Vector3(0.08, 0.05, 0)], ["RightArm", Vector3(-0.22, 0.9, 0)]]:
		sk.add_bone(item[0])
		var index := sk.get_bone_count()-1
		sk.set_bone_rest(index, Transform3D(Basis.IDENTITY, item[1]))
		sk.reset_bone_pose(index)
	var head_to_foot := sk.transform.basis * (sk.get_bone_global_pose(0).origin - sk.get_bone_global_pose(1).origin)
	var corrected: Vector3 = Fit._humanoid_basis([sk], wrapper) * head_to_foot.normalized()
	record("inverted_humanoid_skeleton", corrected.dot(Vector3.UP)>0.99, {"up_before":str(head_to_foot.normalized()), "up_after":str(corrected)})
	wrapper.free()
