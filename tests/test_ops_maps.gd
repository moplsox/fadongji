extends SceneTree
## Run with godot --headless --fixed-fps 120 --script res://tests/test_ops_maps.gd
const Arena = preload("res://scripts/ops/maps.gd")
const Actor = preload("res://scripts/ops/actor.gd")
const Catalog = preload("res://scripts/ops/catalog.gd")
const DT := 1./120.
var guns := Catalog.all()
var actors := []
var phase := "live"
var attacking := 0
var initial := 800
var arms = self
var count := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func make_hero(_hero,_team) -> Node3D:
	return Node3D.new()

func event(_actor,_name) -> void:
	pass

func sound(_p,_actor,_radius) -> void:
	pass

func check(ok: bool,label: String) -> void:
	count += 1
	if ok: return
	failures += 1
	printerr("FAIL ",label)

func pathway(m,start: Vector3,end: Vector3) -> bool:
	var p := start
	var steps: Array = m.path(p,end)
	if steps.is_empty(): return false
	for waypoint in steps:
		var segment: bool = m._nav.clear(Vector2(p.x,p.z),Vector2(waypoint.x,waypoint.z))
		if not segment: return false
		p = waypoint
	return p.distance_to(end) < .1

func spatial(m) -> void:
	check(m.routes.size()==5 and m.sites.size()==(3 if m.index==1 else 2),"layout")
	for team in m.spawns:
		check(team.size()==5,"team size")
		for start in team:
			for target in m.sites:
				check(pathway(m,start,target),"spawn %s -> %s"%[start,target])
	for route in m.routes:
		for j in range(1,route.size()):
			check(pathway(m,route[j-1],route[j]),"route %s -> %s"%[route[j-1],route[j]])
	for start in m.cover:
		for target in m.sites:
			check(pathway(m,start,target),"cover %s -> %s"%[start,target])
	var space: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	for x in [-32.,32.]:
		for z in range(-18,19):
			var p := Arena.Nav.floor_point(Vector2(x,z))
			var q := PhysicsRayQueryParameters3D.create(p+Vector3.UP*.35,p-Vector3.UP*.25,1)
			var hit := space.intersect_ray(q)
			check(not hit.is_empty() and absf(hit.position.y-p.y)<.05,"grade %s"%p)

func door_and_glass(m,a) -> void:
	var center: Vector3 = m._shut-Vector3.UP*1.6
	a.position = center+Vector3.RIGHT*1.42
	check(m.prompt(a)=="关闭闸门" and m.interact(a),"door button")
	for i in 120: m.tick(DT,self)
	check(m._door.position.is_equal_approx(m._shut) and m._closed,"door closes")
	check(m.path(a.position,center-Vector3.RIGHT*1.42).size()>1,"door detour")
	check(m.interact(a),"door opens")
	for i in 120: m.tick(DT,self)
	check(m.path(a.position,center-Vector3.RIGHT*1.42).size()==1,"open path")
	a.position = center
	m.interact(a)
	m.tick(DT,self)
	check(not m._closed,"door interlock")
	var pane: Vector3 = m._window.position-Vector3.UP*1.325
	check(m._window.get_meta("hp")==30. and not m._nav.usable(pane),"pane solid")
	m._window.queue_free()
	m.tick(DT,self)
	check(m._nav.usable(pane),"pane passable")
	m.reset_round()
	check(is_instance_valid(m._window) and not m._nav.usable(pane),"pane restored")

func ride(m,a) -> void:
	a.spawn(m.deck,true)
	for i in 10:
		await physics_frame
		m.tick(DT,self)
		a.simulate(DT)
	check(m.interact(a),"lift or cable button")
	for i in 246:
		await physics_frame
		m.tick(DT,self)
		a.simulate(DT)
		a.reset_controls()
	check(absf(a.position.y-2.45)<.08 and a.grounded,"upper landing %s"%a.position)
	if m.index==1:
		check(m.interact(a),"lift returns")
		for i in 230:
			await physics_frame
			m.tick(DT,self)
			a.simulate(DT)
		check(absf(a.position.y)<.06 and a.grounded,"lower landing %s"%a.position)
	else:
		check(a.position.x < -30. or not m._climbing.is_empty(),"cable exit")
		a.spawn(m.deck,true)
		m.interact(a)
		a.jump = true
		m.tick(DT,self)
		check(m._climbing.is_empty(),"jump releases cable")
	m.reset_round()

func run() -> void:
	for index in 3:
		var m := Arena.new()
		root.add_child(m)
		m.build(index)
		var a := Actor.new()
		m.add_child(a)
		actors.assign([a])
		a.setup(self,0,0,"MapTest")
		a.spawn(m.spawns[0][0],true)
		await physics_frame
		await physics_frame
		spatial(m)
		door_and_glass(m,a)
		if index>0: await ride(m,a)
		print(m.name," nav nodes ",m.cover.size()," checks ",count)
		actors.clear()
		m.queue_free()
		await process_frame
	print("ops maps ",count," checks, ",failures," failures")
	quit(1 if failures else 0)
