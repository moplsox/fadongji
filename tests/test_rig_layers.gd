extends SceneTree
## Export two overlapping copies of Tern on distinct armatures, then import the
## GLB as an avatar. Compare deformed vertices, not the unused second skeleton.
const Rig := preload("res://scripts/npc_rig.gd")
const Fit := preload("res://scripts/model_fit.gd")
const Layers := preload("res://scripts/rig_layers.gd")
const Store := preload("res://scripts/asset_store.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	printerr("FAIL ",label)

func _export(store, path: String) -> void:
	var id: String = store.import_glb("res://samples/models/tern_unrigged.glb","prop","",true,true)
	var model: Node3D = store.make_character(id)
	root.add_child(model)
	var body := Rig.skeleton_of(model)
	var copy := body.duplicate()
	model.add_child(copy)
	for sk in [body,copy]:
		var wrapper := Node3D.new()
		model.add_child(wrapper)
		sk.reparent(wrapper,false)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	check(doc.append_from_scene(model,state)==OK and doc.write_to_filesystem(state,path)==OK,"export two layers")
	model.free()

func _gap(a: MeshInstance3D,b: MeshInstance3D,model: Node3D) -> float:
	var pa := Fit.vertices(a,model)
	var pb := Fit.vertices(b,model)
	if pa.is_empty() or pa.size()!=pb.size(): return INF
	var peak := 0.0
	for i in pa.size(): peak = maxf(peak,pa[i].distance_to(pb[i]))
	return peak

func _animate(game: Node, id: String) -> void:
	var avatar = preload("res://scripts/player_avatar.gd").new()
	game.add_child(avatar)
	avatar.setup(game)
	check(avatar.set_model(id),"avatar replacement")
	if not avatar.rig:
		avatar.free()
		return
	var model := avatar.rig.get_node("Visual") as Node3D
	var copies := model.find_children("*","Skeleton3D",true,false)
	check(copies.size()==2,"two GLB skeletons")
	if copies.size()!=2:
		avatar.free()
		return
	var body: Skeleton3D = copies[0]
	var layer: Skeleton3D = copies[1]
	var boot: MeshInstance3D = body.get_node("Boot")
	var glove: MeshInstance3D = body.get_node("Glove")
	var outer_boot: MeshInstance3D = layer.get_child(boot.get_index())
	var outer_glove: MeshInstance3D = layer.get_child(glove.get_index())
	check(outer_boot.get_parent()==layer and outer_boot.get_node(outer_boot.skeleton)==body,"retarget skin in place")
	# Keep an unlinked control from the same boot to reproduce the failure.
	var control: MeshInstance3D = outer_boot.duplicate()
	control.skeleton = NodePath("..")
	control.hide()
	layer.add_child(control)
	var unlinked := 0.0
	var peak := 0.0
	var movement := 0.0
	var rest := Fit.vertices(boot,model)[0]
	for i in 80:
		avatar.pose_combat(0.01,5.3,false,false,false)
		if i%3==0: avatar._reach("r",Vector3(-.16,1.1,.3))
		var gap := maxf(_gap(boot,outer_boot,model),_gap(glove,outer_glove,model))
		check(gap<.0001,"same posed vertices at run frame %d"%i)
		peak = maxf(peak,gap)
		unlinked = maxf(unlinked,_gap(boot,control,model))
		movement = maxf(movement,rest.distance_to(Fit.vertices(boot,model)[0]))
	check(movement>.15 and avatar.rig.slot=="run","run actually deforms boot")
	check(unlinked>.15,"unlinked control separates")
	print("RIG_LAYERS max_gap=",peak," unlinked=",unlinked," movement=",movement)
	avatar.free()

func _guards(store, id: String) -> void:
	var model: Node3D = store.make_visual(id)
	root.add_child(model)
	var list := model.find_children("*","Skeleton3D",true,false)
	var body: Skeleton3D = list[0]
	var layer: Skeleton3D = list[1]
	var garment: MeshInstance3D = layer.get_child(0)
	var named := Skin.new()
	for i in garment.skin.get_bind_count():
		named.add_named_bind(layer.get_bone_name(garment.skin.get_bind_bone(i)),garment.skin.get_bind_pose(i))
	garment.skin = named
	var offset := garment.transform
	var prop := MeshInstance3D.new()
	prop.mesh = BoxMesh.new()
	prop.position = Vector3(3.0,1.0,-1.0)
	layer.add_child(prop)
	var broken: MeshInstance3D = layer.get_child(1)
	broken.skin = broken.skin.duplicate()
	broken.skin.set_bind_pose(1,Transform3D.IDENTITY)
	var parent := layer.get_parent() as Node3D
	var original := parent.transform
	parent.position.x += .25
	Layers.attach(model,body)
	check(garment.get_node(garment.skeleton)==layer,"separate character transform")
	parent.transform = original
	var name := layer.get_bone_name(2)
	layer.set_bone_name(2,"AnotherHead")
	Layers.attach(model,body)
	check(garment.get_node(garment.skeleton)==layer,"different bone name")
	layer.set_bone_name(2,name)
	var old_parent := layer.get_bone_parent(2)
	layer.set_bone_parent(2,0)
	Layers.attach(model,body)
	check(garment.get_node(garment.skeleton)==layer,"different hierarchy")
	layer.set_bone_parent(2,old_parent)
	var rest := layer.get_bone_rest(3)
	layer.set_bone_rest(3,rest.translated(Vector3.UP*.12))
	Layers.attach(model,body)
	check(garment.get_node(garment.skeleton)==layer,"different resting arm")
	layer.set_bone_rest(3,rest)
	layer.set_bone_pose_rotation(3,Quaternion(Vector3.RIGHT,.2))
	Layers.attach(model,body)
	check(garment.get_node(garment.skeleton)==layer,"different live pose")
	layer.reset_bone_pose(3)
	Layers.attach(model,body)
	check(garment.get_node(garment.skeleton)==body and garment.transform==offset,"named bind follows body")
	check(garment.skin.get_bind_name(0)==body.get_bone_name(0) and named.get_bind_name(0)==layer.get_bone_name(0),"shared resources untouched")
	check(garment.skin.get_bind_pose(1)==named.get_bind_pose(1),"local bind preserved")
	check(prop.get_parent()==layer and prop.skin==null and prop.position.is_equal_approx(Vector3(3,1,-1)),"static child untouched")
	check(broken.get_node(broken.skeleton)==layer,"different bind space")
	model.free()

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var game = current_scene
	var path := ProjectSettings.globalize_path("user://dual_rig_%d.glb"%Time.get_ticks_usec())
	var store := Store.new()
	_export(store,path)
	var id := store.import_glb(path,"prop","",true,true)
	check(not id.is_empty(),"read double rig")
	if not id.is_empty():
		var previous = game.assets
		game.assets = store
		_animate(game,id)
		_guards(store,id)
		game.assets = previous
	DirAccess.remove_absolute(path)
	print("RIG_LAYERS ",checks-failures,"/",checks)
	quit(1 if failures else 0)
