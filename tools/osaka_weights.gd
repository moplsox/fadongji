extends SceneTree
## Bake the same weights as the sandbox, in the input GLB's vertex order.
const Binder := preload("res://scripts/auto_rig.gd")
const Osaka := preload("res://scripts/osaka_fit.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Use tools/repair_osaka.py to supply the source geometry.")
		quit(2)
		return
	var folder := args[0]
	var input := FileAccess.open(folder.path_join("mesh.bin"),FileAccess.READ)
	if not input or input.get_length()!=368*20:
		quit(2)
		return
	var points := input.get_buffer(368*12).to_vector3_array()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_TEX_UV] = input.get_buffer(368*8).to_vector2_array()
	var joints := Osaka.joints()
	Binder._weights(points,joints,arrays)
	Osaka.finish_weights(points,arrays)
	var out := FileAccess.open(folder.path_join("rig.bin"),FileAccess.WRITE)
	out.store_buffer(joints.to_byte_array())
	out.store_buffer(arrays[Mesh.ARRAY_BONES].to_byte_array())
	out.store_buffer(arrays[Mesh.ARRAY_WEIGHTS].to_byte_array())
	out.close()
	var info := FileAccess.open(folder.path_join("bones.json"),FileAccess.WRITE)
	info.store_string(JSON.stringify([Binder.JOINTS,Binder.PARENT]))
	info.close()
	quit()
