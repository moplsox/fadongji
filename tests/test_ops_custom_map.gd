extends SceneTree
## Use a disposable XDG_DATA_HOME. Exercise the main entry's real GLB library
## and the isolated SubViewport used by the tactical match.
const Arena = preload("res://scripts/ops/custom_map.gd")
var game
var failed := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ",label)

func arena_for(id: String, markers: Dictionary = {}, expect_ok := true):
	var arena := Arena.new()
	game.add_child(arena)
	var error := arena.build_custom(game.host.assets,id,markers)
	check(error.is_empty()==expect_ok,"build %s %s" % [id,error])
	if not error.is_empty():
		if not expect_ok: check(arena.bounds.has_area(),"bounds available for calibration")
		arena.free()
		return null
	return arena

func verify_layout(arena, count: int) -> void:
	check(arena.spawns.size()==2 and arena.sites.size()==count,"team and site count")
	check(arena.routes.size()==5 and arena.walls and arena.cover,"routes and radar")
	check(arena.get_node("ImportedGLB/RuntimeMapCollision").collision_layer==1,"live collision")
	var physics: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var used := []
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.8
	capsule.radius = .3
	var hull := PhysicsShapeQueryParameters3D.new()
	hull.shape = capsule
	hull.collision_mask = 1
	for group in arena.spawns:
		check(group.size()==5,"roster size")
		for p: Vector3 in group:
			for other in used: check(p.distance_to(other)>1.3,"spawn separation")
			used.append(p)
			for site: Vector3 in arena.sites:
				var path: Array[Vector3] = arena.path(p,site)
				check(not path.is_empty() and path.back().distance_to(site)<.4,"complete path to site")
	for p: Vector3 in used+arena.sites+arena.training_spawns:
		var hit := physics.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*.3,p-Vector3.UP*.3,1))
		check(not hit.is_empty() and hit.position.distance_to(p)<.01,"floor under point %s" % p)
		hull.transform = Transform3D(Basis.IDENTITY,p+Vector3.UP*.925)
		check(physics.intersect_shape(hull,1).is_empty(),"standing clearance %s" % p)
	for i in count:
		check(arena.region(arena.sites[i])==char(65+i)+" 点","site name")

func marked_glb(marker_count := 5, collision_only := false) -> String:
	# A larger disconnected roof must lose to named markers on the lower floor.
	var scene := Node3D.new()
	scene.name = "Compound"
	for upper in [false,true]:
		if upper and collision_only: continue
		var slab := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(46,.5,42) if upper else Vector3(36,.5,32)
		slab.mesh = mesh
		slab.name = "Roof" if upper else "Floor"
		if collision_only: slab.name = "COLLIDER_Ground"
		slab.position = Vector3(17,8.75 if upper else 2.75,5)
		scene.add_child(slab)
	var parent := Node3D.new()
	parent.name = "Survey"
	parent.position = Vector3(17,3,5)
	scene.add_child(parent)
	var points := [Vector3(0,0,12),Vector3(0,0,-12),Vector3(-11,0,0),Vector3(11,0,0),Vector3.ZERO]
	for i in marker_count:
		var node := Node3D.new()
		node.name = Arena.KEYS[i]
		node.position = points[i]
		parent.add_child(node)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var path := ProjectSettings.globalize_path("user://survey.glb")
	check(doc.append_from_scene(scene,state)==OK and doc.write_to_filesystem(state,path)==OK,"fixture GLB")
	scene.free()
	return game.host.assets.import_glb(path,"map")

func run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	for button in current_scene.find_children("*","Button",true,false):
		if button.text.begins_with("弧光行动") and button.is_visible_in_tree():
			button.pressed.emit()
			break
	if not current_scene.ops:
		printerr("FAIL main entry")
		quit(1)
		return
	game = current_scene.ops.match_game
	var draft: Dictionary = game.draft_file("res://assets/maps/test_yard.glb","map")
	check(not draft.is_empty() and game.commit_file(draft),"import via tactical profile")
	if draft.is_empty():
		quit(1)
		return
	var id: String = draft.asset
	var yard = arena_for(id)
	if yard:
		verify_layout(yard,2)
		check(yard.training_spawns.size()==5 and yard.kill_y< -8.,"training and kill plane")
		check(yard.find_children("*","DirectionalLight3D",true,false).size()==1,"fallback sunlight")
		check(yard.find_child("Ground",true,false).visible and not yard.find_child("COLLIDER_Ground",true,false).visible,"mesh visibility")
		for goal in [Vector3(-7,2.2,-8),Vector3(5,1.55,-3.3)]:
			var route: Array[Vector3] = yard.path(yard.spawns[0][0],goal)
			check(route.size()>1 and route.back().distance_to(goal)<.25,"ramp / stair access")
		yard.free()
	var elevated = arena_for(id,{"SiteA":Vector3(-7,0,-8)})
	if elevated:
		check(elevated.sites[0].distance_to(Vector3(-7,2.2,-8))<.15,"click finds walkable platform")
		elevated.free()
	arena_for(id,{"SiteA":Vector3(999,0,900)},false)
	var marked = arena_for(marked_glb(),{"SiteA":Vector3(5,300,6)})
	if marked:
		verify_layout(marked,3)
		check(marked.spawns[0][0].distance_to(Vector3(17,3,17))<.1,"nested attack marker")
		check(marked.spawns[1][0].distance_to(Vector3(17,3,-7))<.1,"nested defense marker")
		check(marked.sites[0].distance_to(Vector3(5,3,6))<.1,"manual overrides and floor correction")
		check(marked.sites[1].distance_to(Vector3(28,3,5))<.1 and marked.sites[2].distance_to(Vector3(17,3,5))<.1,"B and optional C")
		marked.free()
	# Moving the only named point must not switch navigation to the larger roof.
	var adjusted = arena_for(marked_glb(1),{"SpawnAttack":Vector3(20,0,16)})
	if adjusted:
		check(adjusted.spawns[0][0].distance_to(Vector3(20,3,16))<.1,"manual move keeps authored floor")
		for p in adjusted.spawns[1]+adjusted.sites:
			check(absf(p.y-3.)<.1,"generated positions stay on the same floor")
		adjusted.free()
	var hidden := Arena.new()
	game.add_child(hidden)
	var error := hidden.build_custom(game.host.assets,marked_glb(0,true))
	check(error.contains("可见网格") and hidden.spawns.is_empty(),"reject invisible collision-only map")
	hidden.free()
	var index: int = game.remember_map(draft,{},2)
	check(index>=game.CUSTOM_START,"map registered in lobby")
	game.rng.seed = 125
	game.start("training",index,0,1)
	for frame in 12: await physics_frame
	check(game.actors.size()==10 and game.visible_to(game.me,game.actors[7]),"training target visible")
	game.start("quick",index,0,1)
	for frame in 8: await physics_frame
	check(game.actors.size()==10 and game.phase=="buy","quick match")
	game.skip_buy()
	for frame in 52: await physics_frame
	var moving := 0
	for a in game.actors:
		if a.global_position.distance_to(game.arena.spawns[a.team][a.id%5])>.35: moving += 1
	check(moving>1,"bots traverse custom map")
	game.leave()
	print("Custom map: %d checks, %d failures" % [checks,failed])
	# Fixed FPS advances faster than the audio thread releases stopped voices.
	for frame in 6:
		OS.delay_msec(35)
		await process_frame
	quit(1 if failed else 0)
