extends SceneTree
## Exercises live controller data without requiring a GPU, a map, or save files.
const Arms = preload("res://scripts/ops/arms.gd")
const Actor = preload("res://scripts/ops/actor.gd")
const Audio = preload("res://scripts/ops/arms_audio.gd")
const Catalog = preload("res://scripts/ops/catalog.gd")
var guns := Catalog.all()
var initial := 800
var attacking := 0
var camera := Camera3D.new()
var viewer
var arms := Arms.new()
var checks := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func make_hero(_id,_ally):
	return Node3D.new()

func check(ok:bool,label:String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL ",label," on weapon ",arms.index)

func actor(id:int, hero:int):
	var a = Actor.new()
	root.add_child(a)
	a.setup(self,id,hero,"test")
	a.spawn(Vector3.ZERO,true)
	return a

func equip(id:int) -> void:
	viewer.inventory[0] = id
	viewer.select(0,true)
	viewer.equipping = 0.
	viewer.ammo = viewer.gun.mag
	viewer.reserve = viewer.gun.reserve
	arms.tick(.02,viewer)

func reload_at(t:float) -> void:
	viewer.reloading = viewer.gun.reload*(1.-t)
	arms.tick(.016,viewer)

func gun_check(id:int) -> void:
	for part in ["Frame","Magazine","Bolt","Slide","Trigger","Optic","Muzzle","Ejection"]:
		check(arms.gun.has_node(part) and arms.gun.get_node(part).mesh!=null,part)
	var reticle:Vector3 = arms.gun.get_meta("reticle")
	viewer.ads = 2 if id==14 else 1
	arms.tick(.18,viewer)
	var sight := arms.rig.transform*reticle
	check(absf(sight.x)<.0001 and absf(sight.y)<.0001,"optic alignment")
	if id==14:
		check(arms.optic.magnification==2 and not arms.rig.visible,"high zoom")
		viewer.ads = 1
		arms.tick(.18,viewer)
		check(arms.optic.magnification==1 and not arms.rig.visible,"low zoom")
	viewer.ads = 0
	arms.tick(.18,viewer)
	var before:int = arms.fx.cases.size()
	arms.fire(viewer,Vector3.FORWARD*8.,"air",Vector3.BACK,true)
	arms.tick(.027,viewer)
	check(arms.gun.get_node("Trigger").rotation.x<-.2,"trigger squeeze")
	check(arms.shot_timer<.04 and arms.kick>0.,"recoil")
	if id in [7,14]:
		check(arms.case_pending and arms.fx.cases.size()==before,"delayed ejection")
		arms.tick(.46 if id==14 else .22,viewer)
		if id==14: check(arms.right.position.x>.03,"hand on bolt")
		else: check(arms.gun.get_node("Pump").position.z>arms.parts.Pump.z+.05,"pump")
	check(arms.fx.cases.size()==mini(18,before+int(id!=20)),"case count")
	before = arms.fx.cases.size()
	arms.fire(viewer,Vector3.FORWARD*8.,"flesh",Vector3.BACK,true,true)
	check(arms.fx.cases.size()==before and arms.fx.holes.is_empty(),"extra pellet")
	arms.tick(1.5,viewer)
	check(arms.gun.get_node("Bolt").position.is_equal_approx(arms.parts.Bolt),"bolt back home")
	viewer.ammo = 0
	check(viewer.reload(),"empty reload")
	reload_at(.27)
	var fresh:Node3D = arms.gun.get_node("Magazine")
	check(arms.old_mag.visible and not fresh.visible and arms.old_mag.position.y<arms.parts.Magazine.y-.1,"magazine removed")
	reload_at(.49)
	check(fresh.visible and not arms.old_mag.visible and fresh.position.y<arms.parts.Magazine.y-.1,"loaded magazine approaches")
	check(arms.gun.get_node("Round").visible,"feed round")
	reload_at(.77)
	check(fresh.position.is_equal_approx(arms.parts.Magazine) and not arms.gun.get_node("Round").visible,"seated")
	check(arms.gun.get_node("Bolt").position.z>arms.parts.Bolt.z+.02,"open bolt")
	reload_at(.93)
	check(arms.gun.get_node("Bolt").position.is_equal_approx(arms.parts.Bolt),"bolt reset")
	viewer.reloading = 0.
	viewer.ammo = 1
	check(viewer.reload() and not arms.reload_empty,"tactical reload")
	reload_at(.22)
	if id not in [7,14]: check(arms.gun.get_node("Bolt").position.is_equal_approx(arms.parts.Bolt),"chamber retained")
	check(Audio.clip(str(id)).get_length()>.12,"PCM sound")

func run() -> void:
	root.add_child(camera)
	root.add_child(arms)
	arms.setup(self)
	viewer = actor(0,0)
	check(arms.view.own_world_3d and arms.view.transparent_bg and arms.view.find_world_3d()!=root.world_3d,"independent depth")
	for id in guns.size():
		equip(id)
		var distant := Arms.build(id,true)
		check(distant.get_child_count()==1,"single compact mesh")
		check(distant.get_meta("muzzle")==arms.gun.get_meta("muzzle"),"same muzzle")
		distant.free()
		check(arms.index==id and arms.visible and arms.right.visible and arms.left.visible,"two hands")
		check(arms.sleeve_l.transform.is_finite() and arms.sleeve_r.transform.is_finite(),"sleeves")
		if id!=18 and id!=19: gun_check(id)
	check(viewer.select(2),"switch while reloading")
	arms.tick(.01,viewer)
	check(arms.holstering and arms.index==20,"holster before draw")
	viewer.equipping = .12
	arms.tick(.12,viewer)
	check(arms.index==18 and not arms.holstering and not viewer.reloading,"blade drawn")
	viewer.equipping = 0.
	arms.event(viewer,"melee")
	arms.tick(.16,viewer)
	check(arms.melee_time>0. and arms.rig.position.x<.1,"slash")
	equip(9)
	viewer.inspecting = 2.
	arms.event(viewer,"inspect")
	viewer.inspecting = 1.35
	arms.tick(.65,viewer)
	check(arms.rig.rotation.y>.9,"inspection")
	viewer.inspecting = 0.
	viewer.rotation.y = .2
	viewer.velocity = Vector3(0,5,0)
	arms.tick(.02,viewer)
	check(arms.sway.x>.01 and arms.velocity_y>.5,"turn and jump")
	viewer.casting = .5
	arms.event(viewer,"skill")
	arms.tick(.21,viewer)
	check(arms.left==arms.grips.Cast,"skill gesture")
	viewer.casting = 0.
	arms.tick(.5,viewer)
	for op in ["plant","defuse"]:
		viewer.interaction = op
		viewer.progress = 1.
		arms.tick(.01,viewer)
		arms.tick(.8,viewer)
		check(arms.index==19 and arms.left==arms.grips.Cast,"core")
		check(arms.lit_segments==(3 if op=="plant" else 8),"progress display")
	viewer.interaction = ""
	arms.tick(.1,viewer)
	check(arms.index==9 and arms.operation.is_empty(),"cancel interaction")
	for surface in ["flesh","glass","air","wood","concrete","steel","metal","plaster"]:
		arms.fx.impact(Vector3.FORWARD,Vector3.UP,surface,false)
	check(arms.fx.holes.size()==5,"solid surfaces only")
	viewer = actor(2,3)
	arms.tick(.01,viewer)
	check(arms.hero==3 and arms.index==0 and arms.sway.is_zero_approx(),"spectator")
	viewer.alive = false
	arms.tick(.01,viewer)
	check(not arms.visible and arms.view.render_target_update_mode==SubViewport.UPDATE_DISABLED,"dead")
	arms.reset()
	await process_frame
	await process_frame
	check(arms.fx.get_child_count()==0 and arms.fx.holes.is_empty() and arms.fx.cases.is_empty(),"round cleanup")
	for frame in 6:
		OS.delay_msec(35)
		await process_frame
	print("OPS_ARMS ",checks-failed,"/",checks)
	quit(1 if failed>0 else 0)
