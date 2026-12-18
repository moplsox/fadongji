extends SceneTree
## Exercise the new controller and rays inside a separate 3D space, from Main.
const Actor = preload("res://scripts/ops/actor.gd")
const Shots = preload("res://scripts/ops/ballistics.gd")
const Catalog = preload("res://scripts/ops/catalog.gd")
var checks := 0
var failed := 0
var guns := Catalog.all()
var attacking := 0
var initial := 800
var phase := "live"
var arms = self
var world
var last_damage := 0.0
var shot_count := 0

func _initialize():
	run.call_deferred()

func make_hero(_hero,_team):
	return Node3D.new()

func event(_actor,_what):
	pass

func sound(_p,_actor,_range):
	pass

func fire(_actor):
	shot_count += 1

func hurt(_v,_a,amount,_zone,_w,_through):
	last_damage = amount

func check(ok,label):
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ",label)

func box(size,pos,material):
	var o := StaticBody3D.new()
	var s := CollisionShape3D.new()
	s.shape = BoxShape3D.new()
	s.shape.size = size
	o.add_child(s)
	o.position = pos
	o.set_meta("surface",material)
	world.add_child(o)
	return o

func fighter(idx,z):
	var a = Actor.new()
	world.add_child(a)
	a.setup(self,idx,0,"T")
	a.spawn(Vector3(0,0,z),true)
	return a

func run():
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	current_scene.add_child(viewport)
	world = Node3D.new()
	viewport.add_child(world)
	box(Vector3(50,1,50),Vector3(0,-.5,0),"concrete")
	var a = fighter(0,0.)
	fighter(5,-9.)
	fighter(6,-12.)
	await physics_frame
	await physics_frame
	var names := {}
	for item in guns:
		names[item.name] = true
	check(names.size()==21,"18 unique guns, blade, device, energy")
	a.inventory[0] = 9
	a.select(0,true)
	a.ammo = 25
	a.reserve = 75
	for i in 90:
		await physics_frame
		a.simulate(1./120)
	check(a.grounded,"grounded")
	var rest:float = a.accuracy()
	for test in [[0.,1.65,"头部"],[0.,1.29,"胸部"],[0.,.96,"腹部"],[.27,1.2,"手臂"],[.11,.45,"腿部"]]:
		var result = Shots.trace(self,a,Vector3(test[0],test[1],0),Vector3.FORWARD)
		check(result.hits.size()==2 and result.hits[0].zone==test[2] and result.hits[1].damage<result.hits[0].damage,test[2])
	var pane = box(Vector3(4,3,.16),Vector3(0,1.5,-4),"wood")
	await physics_frame
	var pass_through = Shots.trace(self,a,a.eye(),Vector3.FORWARD)
	check(pass_through.hits.size()==2 and pass_through.hits[0].damage < 160.,"wood")
	pane.set_meta("surface","steel")
	check(Shots.trace(self,a,a.eye(),Vector3.FORWARD).hits.is_empty(),"steel")
	pane.free()
	for i in 34:
		await physics_frame
		a.wish = Vector3.RIGHT
		a.simulate(1./120)
	check(a.accuracy()>rest+3. and absf(a.velocity.x-5.3)<.01,"movement")
	a.wish = Vector3.ZERO
	for i in 20:
		await physics_frame
		a.simulate(1./120)
	check(is_equal_approx(rest,a.accuracy()),"brake")
	a.jump = true
	a.simulate(1./120)
	check(a.accuracy() > rest + 4.,"jump")
	a.jump = false
	var top := 0.
	for i in 135:
		await physics_frame
		a.simulate(1./120)
		top = maxf(top,a.position.y)
	check(top>1.04 and top<1.17 and a.grounded,"jump height")
	a.duck = true
	a.shoot = true
	for i in 60:
		await physics_frame
		a.simulate(1./120)
	check(a.crouched and a.eye().y<1.1 and a.recoil.y>2. and a.ammo==20 and shot_count==5,"crouch and fire")
	a.shoot = false
	check(a.reload(),"reload start")
	for i in 310:
		await physics_frame
		a.simulate(1./120)
	check(a.ammo==25 and a.reserve==70 and a.recoil.is_zero_approx(),"ammo transfer and recovery")
	print("OPS_SHOTS ",checks-failed,"/",checks)
	quit(1 if failed>0 else 0)
